import StageModel
import StudioCore
import SwiftUI
import Wording

/// The turntable over the whole glass, with the words on the side where reading begins and the handles under the picture.
/// Standing up, the picture takes the top.
struct TableScreen<Words: View, Desk: View>: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.wings) private var wings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var table: Turntable
    var parts: [PartName]
    /// Names stand beside the thing, not only beside the part that is pointed out.
    var showsNames = false
    /// A finger on a part. Nil where parts have to be guessed.
    var pick: ((String?) -> Void)?
    @ViewBuilder var words: Words
    @ViewBuilder var desk: Desk
    @State private var whole = CGRect.zero
    /// The gap for the picture, for a device that stands and for one that lies. While it turns, both are there for a moment.
    @State private var gaps: [Bool: CGRect] = [:]
    @State private var board = LabelBoard()
    /// Few handles stand in the middle, many can be pushed sideways.
    @State private var strip = 0.0

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            ZStack {
                StageView().accessibilityHidden(true)
                PartLabels(table: table, parts: parts, board: board, showsAll: showsNames)
                #if !os(tvOS)
                TableHand(table: table, size: whole.size, pick: pick.map { pick in { point in pick(part(at: point)) } })
                #endif
            }
            .keepsItsSides()
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { whole = $0; place() }
            .ignoresSafeArea()
            Group { if room.isTall { standing } else { lying } }.frame(width: room.width, height: room.height, alignment: .top)
        }
        .onAppear { table.turnsByItself = !reduceMotion; place() }
        .onChange(of: stage.isReady) { place() }
        .onChange(of: edges) { place() }
        .onDisappear { table.leave(stage) }
    }

    private var standing: some View {
        VStack(spacing: 0) {
            finder(stands: true).frame(height: room.height * 0.4)
            handles.padding(.bottom, px(8))
            panel
        }
    }

    private var lying: some View {
        HStack(spacing: 0) {
            panel.frame(width: min(px(room.isSnug ? 330 : 410), room.width * 0.46))
            VStack(spacing: px(4)) {
                finder(stands: false).padding(.top, px(room.isShallow ? 6 : 26))
                handles
            }
            .padding(.bottom, px(10))
        }
    }

    /// The way out stands above the words, unless the corner of the glass has room for it beside them.
    private var top: CGFloat { wings > 0 && room.isShallow ? 20 : 66 }
    /// Words that begin beside the way out keep a little distance from it.
    private var side: CGFloat { wings > 0 && room.isShallow && !room.isTall ? max(px(20), px(44 + 12) - wings) : px(20) }

    private var panel: some View {
        ScrollView { words.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, side).padding(.trailing, px(20)).padding(.top, px(room.isTall ? 14 : top)).padding(.bottom, px(34)) }
            .scrollIndicators(.hidden).scrollClipDisabled(!room.isTall || !Device.canPoint).background {
                Rectangle().fill(.black.opacity(0.62)).overlay(alignment: room.isTall ? .top : .trailing) { Rectangle().fill(Theme.line).frame(width: room.isTall ? nil : 1, height: room.isTall ? 1 : nil) }.ignoresSafeArea()
            }
            .remoteRegion(fills: false)
    }

    private var handles: some View {
        RowScroll { HStack(alignment: .bottom, spacing: px(14)) { desk }.padding(.horizontal, px(16)).frame(minWidth: strip) }
            .onGeometryChange(for: Double.self) { $0.size.width } action: { strip = $0 }.remoteRegion()
    }

    private func finder(stands: Bool) -> some View {
        Color.clear.allowsHitTesting(false).frame(maxWidth: .infinity, maxHeight: .infinity).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { gaps[stands] = $0 }
    }

    /// What words and handles take from the glass on every side.
    private var edges: EdgeInsets? { gaps[room.isTall].flatMap { whole.edges(around: $0) } }

    /// Tells the stage which part of the glass is free.
    private func place() { if let edges, stage.insets != edges { stage.insets = edges } }

    private func part(at point: CGPoint) -> String? {
        if showsNames, let id = board.part(at: point) { return id }
        let picture = stage.pictureFrame(in: whole.size)
        return table.part(at: SIMD2((point.x - picture.minX) / picture.width, (point.y - picture.minY) / picture.height), stage.setup.camera)
    }
}

#if !os(tvOS)
/// Drag to turn, pinch or scroll to come closer, tap to point.
private struct TableHand: View {
    var table: Turntable
    var size: CGSize
    var pick: ((CGPoint) -> Void)?
    @State private var last = CGSize.zero
    @State private var pinch = 1.0

    var body: some View {
        Color.clear.contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 3).onChanged { g in
                table.drag(g.translation.width - last.width, g.translation.height - last.height)
                last = g.translation
            }.onEnded { g in
                // A push leaves it turning for a while.
                table.drag((g.predictedEndTranslation.width - g.translation.width) * 0.5, 0)
                last = .zero
            })
            .simultaneousGesture(MagnifyGesture(minimumScaleDelta: 0.01).onChanged { g in table.zoom(by: g.magnification / pinch); pinch = g.magnification }.onEnded { _ in pinch = 1 })
            .simultaneousGesture(SpatialTapGesture().onEnded { g in pick?(g.location) })
            #if os(macOS)
            .onScroll { table.zoom(by: exp(Double($0.height) * 0.006)) }
            #endif
            .accessibilityElement().accessibilityLabel(say("The turntable")).accessibilityHint(say("Actions turn it")).accessibilityIdentifier("table")
            .accessibilityActions {
                Button(say("Turn left")) { table.drag(-90, 0) }
                Button(say("Turn right")) { table.drag(90, 0) }
                Button(say("Closer")) { table.zoom(by: 1.3) }
                Button(say("Further away")) { table.zoom(by: 1 / 1.3) }
            }
    }
}
#endif

/// The handles that every table has where a remote or the eyes cannot drag.
struct TableSteps: View {
    var table: Turntable

    var body: some View {
        if Device.hasSteps {
            HStack(spacing: px(6)) {
                MonitorButton(symbol: "arrow.counterclockwise", label: "Turn left") { table.drag(-90, 0) }
                MonitorButton(symbol: "arrow.clockwise", label: "Turn right") { table.drag(90, 0) }
                MonitorButton(symbol: "plus.magnifyingglass", label: "Closer") { table.zoom(by: 1.3) }
                MonitorButton(symbol: "minus.magnifyingglass", label: "Further away") { table.zoom(by: 1 / 1.3) }
            }
        }
    }
}
