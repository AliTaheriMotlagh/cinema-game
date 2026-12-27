import StageModel
import SwiftUI
import Wording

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
            .accessibilityElement().accessibilityLabel(say("The picture")).accessibilityHint(say("Actions turn the camera")).accessibilityIdentifier("picture")
            .accessibilityActions {
                if isEnabled {
                    Button(say("Pan left")) { stage.look(0.1, 0) }
                    Button(say("Pan right")) { stage.look(-0.1, 0) }
                    Button(say("Tilt up")) { stage.look(0, 0.1) }
                    Button(say("Tilt down")) { stage.look(0, -0.1) }
                    Button(say("Push in")) { stage.push(0.25) }
                    Button(say("Pull out")) { stage.push(-0.25) }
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
                Text(label.said).font(.label(15)).lineLimit(1)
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
        case nil: say("Operate")
        case .aim: say("Swipe to aim")
        case .walk: say("Swipe to walk")
        case .lift: say("Swipe to lift")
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

/// Nothing to see: it lies exactly where the picture is, so that a test can find out whether it stands where it should.
private struct PicturePlace: View {
    @Environment(Stage.self) private var stage
    var size: CGSize

    var body: some View {
        let place = stage.pictureFrame(in: size)
        Color.clear.frame(width: place.width, height: place.height).accessibilityElement().accessibilityIdentifier("picturePlace").position(x: place.midX, y: place.midY).allowsHitTesting(false)
    }
}

/// The set, the picture's place on it, and controls laid round that place.
///
/// With room, panels stand on both sides of the picture. On a phone the stick and the shutter go into the corners, where
/// the thumbs are, and everything between them belongs to the picture.
struct SetScreen<Overlay: View, Top: View, Leading: View, Trailing: View, Bottom: View, Stick: View, Shutter: View>: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.wings) private var wings
    @Environment(\.isCovered) private var isCovered
    var canLook = false
    var showsThirds = false
    var isRolling = false
    /// The leading side holds a panel that wants all the height it can get.
    var hasPanel = false
    /// What stands under the picture needs the whole width, panel or not.
    var isDeskWide = false
    /// What is drawn over the picture reaches past its edge, where the controls would cover it.
    var hasTallMarks = false
    @ViewBuilder var overlay: (CGSize) -> Overlay
    @ViewBuilder var top: Top
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var bottom: Bottom
    /// Walks the camera. On a phone it gives way to an open panel.
    @ViewBuilder var stick: Stick
    /// The button that rolls.
    @ViewBuilder var shutter: Shutter
    @State private var whole = CGRect.zero
    /// The gap for the picture in each arrangement. While a device turns, the old one is still there for a moment, and it
    /// speaks last: with only one place to write to, the picture of an iPad ended in a corner.
    @State private var gaps: [Arrangement: CGRect] = [:]
    @State private var id = UUID()
    /// How high the lowest row stands on a phone.
    @State private var desk: CGFloat = 0

    var body: some View {
        ZStack {
            ZStack {
                StageView().accessibilityHidden(true)
                LookPad(isEnabled: canLook, size: whole.size)
                FrameLines(size: whole.size, showsThirds: showsThirds, isRolling: isRolling)
                if LaunchPlan.current.logs { PicturePlace(size: whole.size) }
                if !hasTallMarks { overlay(whole.size) }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { whole = $0; place() }
            .ignoresSafeArea()
            Group {
                switch arrangement {
                case .standing: standing
                case .handheld, .beside: handheld
                case .roomy: roomy
                }
            }
            // Exactly the room there is. Whatever is too big for it runs out at the bottom, never over the way out at the top.
            .frame(width: room.width, height: room.height, alignment: .top)
            .opacity(isCovered ? 0 : 1).accessibilityHidden(isCovered)
            if hasTallMarks { overlay(whole.size).ignoresSafeArea().allowsHitTesting(false) }
        }
        .keepsItsSides()
        .onAppear { stage.screen = id; place() }
        .onDisappear { if stage.screen == id { stage.screen = nil } }
        .onChange(of: stage.isReady) { place() }
        .onChange(of: edges) { place() }
    }

    /// Beside is a phone on its side with an open panel.
    private enum Arrangement { case standing, handheld, beside, roomy }
    private var arrangement: Arrangement { room.isTall ? .standing : !room.isHandheld ? .roomy : hasPanel && !isDeskWide ? .beside : .handheld }

    private var hasSides: Bool { Leading.self != EmptyView.self || Trailing.self != EmptyView.self || Stick.self != EmptyView.self || Shutter.self != EmptyView.self }

    /// The gap between the controls, which is where the picture goes.
    private func finder(_ way: Arrangement) -> some View {
        Color.clear.allowsHitTesting(false).frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gaps[way] = $0 }
    }

    private var left: some View { VStack(alignment: .leading, spacing: px(8)) { leading; if !hasPanel { Spacer(minLength: 0); stick } } }
    private var right: some View { VStack(alignment: .trailing, spacing: px(8)) { trailing; shutter } }

    private var roomy: some View {
        VStack(spacing: px(6)) {
            top.remoteRegion()
            HStack(spacing: px(8)) { left.remoteRegion(fills: false); finder(.roomy); right.remoteRegion(fills: false) }.remoteRegion()
            bottom.remoteRegion()
        }
        .padding(.horizontal, px(10)).padding(.vertical, px(8))
    }

    /// Standing up, the picture takes the top of the glass and the tools lie under it.
    private var standing: some View {
        VStack(spacing: px(6)) {
            top
            finder(.standing)
            if hasSides { HStack(alignment: .bottom, spacing: px(8)) { left; Spacer(minLength: 0); right }.frame(height: room.height * 0.42) }
            bottom
        }
        .padding(.horizontal, px(10)).padding(.vertical, px(8))
    }

    private var handheld: some View {
        // Rows along the top and the bottom reach into the corners of the glass. The middle keeps clear of the cut-out.
        // A desk that is taller than the corner would come up beside the cut-out, and the cut-out would lie on it.
        let reach = wings > 0 ? -wings : px(10), side = wings > 0 ? 0 : px(10), isTallDesk = Stick.self == EmptyView.self && desk > room.height / 2 - px(95)
        return VStack(spacing: px(6)) {
            top.padding(.horizontal, reach)
            if hasPanel, !isDeskWide {
                HStack(spacing: px(8)) {
                    leading
                    VStack(spacing: px(6)) {
                        finder(.beside)
                        HStack(alignment: .bottom, spacing: px(8)) { bottom; trailing.environment(\.liesDown, true); shutter }.frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, reach)
                    }
                }
                .padding(.leading, side)
            } else {
                HStack(spacing: px(8)) {
                    // The stick stands a little higher than its row. The picture keeps clear of it, and stays in the middle.
                    if Stick.self != EmptyView.self, !hasPanel { Color.clear.frame(width: px(44)) }
                    leading
                    finder(.handheld)
                    trailing
                }
                .padding(.horizontal, side)
                HStack(alignment: .bottom, spacing: px(10)) { if !hasPanel { stick }; bottom; shutter }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { desk = $0 }.padding(.horizontal, isTallDesk ? side : reach)
            }
        }
        .padding(.top, px(10))
    }

    /// What the controls take from the view on every side.
    private var edges: EdgeInsets? { gaps[arrangement].flatMap { whole.edges(around: $0) } }

    /// Tells the stage which part of the view the recorded picture may use.
    private func place() {
        guard let edges, stage.screen == id || stage.screen == nil else { return }
        if stage.insets != edges { stage.insets = edges }
    }
}

extension SetScreen where Stick == EmptyView, Shutter == EmptyView {
    init(
        canLook: Bool = false, showsThirds: Bool = false, isRolling: Bool = false, hasPanel: Bool = false, isDeskWide: Bool = false, hasTallMarks: Bool = false, @ViewBuilder overlay: @escaping (CGSize) -> Overlay,
        @ViewBuilder top: () -> Top, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing, @ViewBuilder bottom: () -> Bottom
    ) {
        self.init(canLook: canLook, showsThirds: showsThirds, isRolling: isRolling, hasPanel: hasPanel, isDeskWide: isDeskWide, hasTallMarks: hasTallMarks, overlay: overlay, top: top, leading: leading, trailing: trailing, bottom: bottom, stick: { EmptyView() }, shutter: { EmptyView() })
    }
}

/// Small round buttons beside a picture: a column where there is height, a row where there is none.
struct SideButtons<Content: View>: View {
    @Environment(\.liesDown) private var liesDown
    @ViewBuilder var content: Content

    var body: some View {
        let layout = liesDown ? AnyLayout(HStackLayout(spacing: px(6))) : AnyLayout(VStackLayout(spacing: px(6)))
        layout { content }
    }
}
