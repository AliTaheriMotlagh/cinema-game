import MetalKit
import StageEngine
import SwiftUI

/// The monitor: the one view that shows what the film camera sees. The same Metal view runs on every platform.
struct StageView {
    @Environment(Stage.self) private var stage
    @Environment(\.isCovered) private var isCovered
    @Environment(\.scenePhase) private var phase

    func makeCoordinator() -> Coordinator { Coordinator(stage: stage) }

    private func makeView(_ coordinator: Coordinator) -> MonitorView {
        let view = MonitorView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.prepare(isBright: false)
        view.depthStencilPixelFormat = .invalid
        view.framebufferOnly = true
        view.autoResizeDrawable = false
        view.preferredFramesPerSecond = 30
        view.delegate = coordinator
        return view
    }

    /// Nobody draws for a game that lies behind another one. A phone even forbids it, and takes away what is half done.
    private func update(_ view: MTKView, _ coordinator: Coordinator) {
        coordinator.isCovered = isCovered
        view.isPaused = phase == .background
    }

    private static func close(_ view: MTKView) {
        view.isPaused = true
        view.delegate = nil
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let stage: Stage
        /// A page lies over the picture.
        var isCovered = false
        init(stage: Stage) { self.stage = stage }
        func mtkView(_: MTKView, drawableSizeWillChange _: CGSize) {}
        func draw(in view: MTKView) {
            guard let view = view as? MonitorView, view.isSeen else { return }
            view.keep(stage.pace(isCovered: isCovered, screenRate: view.screenRate))
            stage.draw(in: view)
        }
    }
}

extension MTKView {
    /// How far past white the screen can go at this moment. It changes with the brightness of the room and the battery.
    var headroom: Float {
        guard colorPixelFormat == .rgba16Float else { return 1 }
        #if os(iOS)
        return Float(window?.screen.currentEDRHeadroom ?? 1)
        #elseif os(macOS)
        return Float(window?.screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1)
        #else
        return 1
        #endif
    }
}

#if os(macOS)
extension StageView: NSViewRepresentable {
    func makeNSView(context: Context) -> MTKView { makeView(context.coordinator) }
    func updateNSView(_ view: MTKView, context: Context) { update(view, context.coordinator) }
    static func dismantleNSView(_ view: MTKView, coordinator _: Coordinator) { close(view) }
}

/// Takes the keyboard while a set is on screen, so walking the camera with W, A, S and D does not beep.
final class MonitorView: MTKView {
    fileprivate var pace: Pace?

    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        fit()
    }

    override func layout() {
        super.layout()
        fit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        fit()
    }

    fileprivate var brightest: CGFloat { window?.screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1 }
    fileprivate var glass: CGSize { convertToBacking(bounds.size) }
    fileprivate var screenRate: Int { window?.screen?.maximumFramesPerSecond ?? 60 }
    /// A window that lies behind others, or in the Dock, shows nobody anything.
    fileprivate var isSeen: Bool { window?.occlusionState.contains(.visible) ?? false }

    override func keyDown(with event: NSEvent) {
        // Command keys and Escape still belong to the menus and buttons.
        if event.modifierFlags.contains(.command) || event.keyCode == 53 { super.keyDown(with: event) }
    }

    override func hitTest(_: NSPoint) -> NSView? { nil }
}
#else
extension StageView: UIViewRepresentable {
    func makeUIView(context: Context) -> MTKView {
        let view = makeView(context.coordinator)
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) { update(view, context.coordinator) }
    static func dismantleUIView(_ view: MTKView, coordinator _: Coordinator) { close(view) }
}

final class MonitorView: MTKView {
    fileprivate var pace: Pace?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        fit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit()
    }

    #if os(iOS)
    fileprivate var brightest: CGFloat { window?.screen.potentialEDRHeadroom ?? 1 }
    #else
    fileprivate var brightest: CGFloat { 1 }
    #endif
    fileprivate var glass: CGSize { CGSize(width: bounds.width * contentScaleFactor, height: bounds.height * contentScaleFactor) }
    #if os(visionOS)
    fileprivate var screenRate: Int { 90 }
    #else
    fileprivate var screenRate: Int { window?.screen.maximumFramesPerSecond ?? 60 }
    #endif
    fileprivate var isSeen: Bool { window != nil }
}
#endif

private extension MonitorView {
    /// Takes on how often there is to be a picture, and how large and how bright.
    func keep(_ new: Pace) {
        guard new != pace else { return }
        pace = new
        if new.rate > 0 { preferredFramesPerSecond = new.rate }
        fit()
    }

    /// The picture may have fewer lines than the glass. The screen stretches it, and nobody has to work out what no eye can see.
    func fit() {
        guard window != nil, bounds.width > 1, bounds.height > 1 else { return }
        prepare(isBright: brightest > 1.4 && pace?.goesPastWhite ?? false)
        let glass = glass, share = min(1, CGFloat(pace?.screenLines ?? 1080) / glass.height)
        let size = CGSize(width: (glass.width * share).rounded(), height: (glass.height * share).rounded())
        if size != drawableSize { drawableSize = size }
    }

    /// A screen that can go past white gets pictures with room for it. Others get the usual kind, which costs half as much.
    func prepare(isBright: Bool) {
        let format: MTLPixelFormat = isBright ? .rgba16Float : .bgra8Unorm
        guard colorPixelFormat != format || colorspaceIsUnset else { return }
        let layer = layer as? CAMetalLayer
        colorPixelFormat = format
        layer?.colorspace = CGColorSpace(name: isBright ? CGColorSpace.extendedSRGB : CGColorSpace.sRGB)
        #if os(iOS) || os(macOS)
        layer?.wantsExtendedDynamicRangeContent = isBright
        #endif
    }

    private var colorspaceIsUnset: Bool { (layer as? CAMetalLayer)?.colorspace == nil }
}
