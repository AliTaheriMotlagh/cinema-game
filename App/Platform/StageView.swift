import MetalKit
import SwiftUI

/// The monitor: the one view that shows what the film camera sees. The same Metal view runs on every platform.
struct StageView {
    @Environment(Stage.self) private var stage

    func makeCoordinator() -> Coordinator { Coordinator(stage: stage) }

    private func makeView(_ coordinator: Coordinator) -> MTKView {
        let view = MonitorView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .invalid
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 60
        view.delegate = coordinator
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        return view
    }

    private static func close(_ view: MTKView) {
        view.isPaused = true
        view.delegate = nil
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let stage: Stage
        init(stage: Stage) { self.stage = stage }
        func mtkView(_: MTKView, drawableSizeWillChange _: CGSize) {}
        func draw(in view: MTKView) { stage.draw(in: view) }
    }
}

#if os(macOS)
extension StageView: NSViewRepresentable {
    func makeNSView(context: Context) -> MTKView { makeView(context.coordinator) }
    func updateNSView(_: MTKView, context _: Context) {}
    static func dismantleNSView(_ view: MTKView, coordinator _: Coordinator) { close(view) }
}

/// Takes the keyboard while a set is on screen, so walking the camera with W, A, S and D does not beep.
private final class MonitorView: MTKView {
    override var acceptsFirstResponder: Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
    }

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

    func updateUIView(_: MTKView, context _: Context) {}
    static func dismantleUIView(_ view: MTKView, coordinator _: Coordinator) { close(view) }
}

private final class MonitorView: MTKView {}
#endif
