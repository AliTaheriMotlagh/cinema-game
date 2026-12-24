import StageModel
import SwiftUI

/// The picture as a handle: drag to pan and tilt, pinch or scroll to push in. A remote takes hold of the camera first.
struct LookPad: View {
    @Environment(Stage.self) private var stage
    var isEnabled: Bool
    var size: CGSize
    @State private var last = CGSize.zero
    @State private var zoom = 1.0

    var body: some View {
        #if os(tvOS)
        Color.clear
        #else
        Color.clear.contentShape(.rect)
            .gesture(drag.simultaneously(with: pinch), isEnabled: isEnabled)
            .accessibilityElement().accessibilityLabel("The picture").accessibilityHint("Actions turn the camera").accessibilityIdentifier("picture")
            .accessibilityActions {
                if isEnabled {
                    Button("Pan left") { stage.look(0.1, 0) }
                    Button("Pan right") { stage.look(-0.1, 0) }
                    Button("Tilt up") { stage.look(0, 0.1) }
                    Button("Tilt down") { stage.look(0, -0.1) }
                    Button("Push in") { stage.push(0.25) }
                    Button("Pull out") { stage.push(-0.25) }
                }
            }
            #if os(macOS)
            .onScroll { move in if isEnabled { stage.push(Float(move.height) * 0.012) } }
            #endif
        #endif
    }

    #if !os(tvOS)
    private var drag: some Gesture {
        DragGesture(minimumDistance: 1).onChanged { g in
            let picture = stage.pictureFrame(in: size)
            stage.look((g.translation.width - last.width) / picture.width, (g.translation.height - last.height) / picture.height)
            last = g.translation
        }.onEnded { _ in last = .zero }
    }

    private var pinch: some Gesture {
        MagnifyGesture(minimumScaleDelta: 0.01).onChanged { g in
            stage.push(Float(log2(g.magnification / zoom)) * 1.6)
            zoom = g.magnification
        }.onEnded { _ in zoom = 1 }
    }
    #endif
}

#if os(tvOS)
/// Hands the camera to the remote until the player presses it again.
struct OperateButton: View {
    @Environment(Stage.self) private var stage

    var body: some View {
        let isHolding = stage.remote != nil
        Button { stage.remote = isHolding ? nil : .aim } label: {
            HStack(spacing: px(8)) {
                Image(systemName: isHolding ? "video.fill" : "video").font(.symbol(15))
                Text(label).font(.label(15)).lineLimit(1)
            }
            .foregroundStyle(isHolding ? Theme.black : .white).padding(.horizontal, px(14)).frame(minHeight: px(40))
            .background(isHolding ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(.black.opacity(0.5)), in: .rect(cornerRadius: px(5)))
        }
        .buttonStyle(Press())
        .onPlayPauseCommand {
            guard let now = stage.remote, let i = Stage.Remote.allCases.firstIndex(of: now) else { return }
            stage.remote = Stage.Remote.allCases[(i + 1) % Stage.Remote.allCases.count]
        }
        .onExitCommand(perform: isHolding ? { stage.remote = nil } : nil)
        .accessibilityIdentifier("operate")
    }

    private var label: String {
        switch stage.remote {
        case nil: "Operate"
        case .aim: "Swipe to aim"
        case .walk: "Swipe to walk"
        case .lift: "Swipe to lift"
        }
    }
}
#endif

/// Lines that mark the recorded picture, drawn over the look-around area.
struct FrameLines: View {
    @Environment(Stage.self) private var stage
    var size: CGSize
    var showsThirds = false
    var isRolling = false

    var body: some View {
        let frame = stage.pictureFrame(in: size)
        Canvas { context, _ in
            let arm = min(px(26), frame.width * 0.1), w = px(2)
            var corners = Path()
            for (x, y, dx, dy) in [(frame.minX, frame.minY, 1.0, 1.0), (frame.maxX, frame.minY, -1, 1), (frame.minX, frame.maxY, 1, -1), (frame.maxX, frame.maxY, -1, -1)] {
                corners.move(to: CGPoint(x: x + arm * dx, y: y))
                corners.addLine(to: CGPoint(x: x, y: y))
                corners.addLine(to: CGPoint(x: x, y: y + arm * dy))
            }
            context.stroke(corners, with: .color(isRolling ? Theme.record : .white.opacity(0.85)), lineWidth: w)
            context.stroke(Path(frame), with: .color((isRolling ? Theme.record : .white).opacity(isRolling ? 0.8 : 0.18)), lineWidth: isRolling ? w : 1)
            if showsThirds {
                var thirds = Path()
                for i in 1 ... 2 {
                    let t = CGFloat(i) / 3
                    thirds.move(to: CGPoint(x: frame.minX + frame.width * t, y: frame.minY)); thirds.addLine(to: CGPoint(x: frame.minX + frame.width * t, y: frame.maxY))
                    thirds.move(to: CGPoint(x: frame.minX, y: frame.minY + frame.height * t)); thirds.addLine(to: CGPoint(x: frame.maxX, y: frame.minY + frame.height * t))
                }
                context.stroke(thirds, with: .color(.white.opacity(0.22)), lineWidth: 1)
            }
            let c = CGPoint(x: frame.midX, y: frame.midY), r = px(6)
            context.stroke(Path { $0.move(to: CGPoint(x: c.x - r, y: c.y)); $0.addLine(to: CGPoint(x: c.x + r, y: c.y)); $0.move(to: CGPoint(x: c.x, y: c.y - r)); $0.addLine(to: CGPoint(x: c.x, y: c.y + r)) }, with: .color(.white.opacity(0.35)), lineWidth: 1)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The set, the picture's place on it, and controls laid round that place.
struct SetScreen<Overlay: View, Top: View, Leading: View, Trailing: View, Bottom: View>: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.isCovered) private var isCovered
    var canLook = false
    var showsThirds = false
    var isRolling = false
    @ViewBuilder var overlay: (CGSize) -> Overlay
    @ViewBuilder var top: Top
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var bottom: Bottom
    @State private var whole = CGRect.zero
    @State private var window = CGRect.zero

    var body: some View {
        ZStack {
            ZStack {
                StageView().accessibilityHidden(true)
                LookPad(isEnabled: canLook, size: whole.size)
                FrameLines(size: whole.size, showsThirds: showsThirds, isRolling: isRolling)
                overlay(whole.size)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { whole = $0; place() }
            .ignoresSafeArea()
            VStack(spacing: px(6)) {
                top.remoteRegion()
                if room.isTall {
                    // Standing up, the picture takes the top of the glass and the tools lie under it.
                    finder
                    if hasSides { HStack(alignment: .bottom, spacing: px(8)) { leading; Spacer(minLength: 0); trailing }.frame(height: room.height * 0.42) }
                } else {
                    HStack(spacing: px(8)) { leading.remoteRegion(fills: false); finder; trailing.remoteRegion(fills: false) }.remoteRegion()
                }
                bottom.remoteRegion()
            }
            .padding(.horizontal, px(10)).padding(.vertical, px(8))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .opacity(isCovered ? 0 : 1)
        }
        .onAppear(perform: place)
        .onChange(of: stage.isReady) { place() }
    }

    private var hasSides: Bool { Leading.self != EmptyView.self || Trailing.self != EmptyView.self }

    /// The gap between the controls, which is where the picture goes.
    private var finder: some View {
        Color.clear.allowsHitTesting(false).frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { window = $0; place() }
    }

    /// Tells the stage which part of the view the recorded picture may use.
    private func place() {
        guard whole.width > 1, window.width > 1 else { return }
        let new = EdgeInsets(top: window.minY - whole.minY, leading: window.minX - whole.minX, bottom: whole.maxY - window.maxY, trailing: whole.maxX - window.maxX)
        if stage.insets != new { stage.insets = new }
    }
}
