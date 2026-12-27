import StudioCore
import SwiftUI
import Wording

/// The production board: cards go in columns until every note is satisfied.
struct BoardStation: View {
    @Environment(\.room) private var size
    @Environment(Game.self) private var game
    @Environment(\.timeIsUp) private var timeIsUp
    var lesson: Lesson
    var board: BoardLesson
    var finish: (Take) -> Void

    @State private var placed: [String: [String]] = [:]
    @State private var picked: String?
    @State private var drag: (id: String, place: CGPoint)?
    @State private var frames: [String: CGRect] = [:]
    @State private var checked: [Bool]?
    @State private var checks = 0
    @State private var helps = 0
    @State private var refusals = 0

    private static let space = "board"
    private var loose: [BoardLesson.Card] { board.cards.filter { card in !placed.values.contains { $0.contains(card.id) } } }
    private var isTight: Bool { size.isShallow }
    private var isTall: Bool { size.height > size.width }
    private func card(_ id: String) -> BoardLesson.Card { board.cards.first { $0.id == id } ?? board.cards[0] }

    var body: some View {
        VStack(spacing: px(8)) {
            header.remoteRegion()
            if isTall {
                VStack(spacing: px(10)) { bin.frame(maxHeight: size.height * 0.24); columns; notes }
            } else {
                HStack(alignment: .top, spacing: px(12)) {
                    VStack(spacing: px(8)) { bin; if !isTight { notes } }.frame(width: size.width * (isTight ? 0.3 : 0.28)).remoteRegion(fills: false)
                    columns.remoteRegion()
                    if isTight { notes.frame(width: size.width * 0.23) }
                }
            }
        }
        .padding(.horizontal, px(12)).padding(.vertical, px(8))
        .background(Theme.slate.ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            // The finger knows no language: places on the glass are counted from the left.
            if let drag {
                BoardCard(card: card(drag.id), unit: board.unit, isPicked: true).frame(width: px(190), height: cardHeight).rotationEffect(.degrees(-2)).shadow(radius: 12)
                    .position(drag.place).allowsHitTesting(false).keepsItsSides()
            }
        }
        .coordinateSpace(.named(Self.space))
        .animation(.snappy(duration: 0.22), value: placed)
        .onChange(of: timeIsUp) { if timeIsUp { hand(Scoring.board(board, placed)) } }
    }

    private func hand(_ score: Int) { finish(Take(score: Scoring.helped(score, helps: max(0, checks - 1) + helps), notes: Review.board(board, placed, checks: max(checks, 1), helps: helps), picture: nil)) }

    private var cardHeight: CGFloat {
        let most = isTight ? size.height - px(118) : (size.height - px(190)) * (isTall ? 0.5 : 1)
        // Six cards must fit in one column.
        return min(max(most / 6 - px(5), px(34)), px(64))
    }

    private var header: some View {
        HStack(spacing: px(10)) {
            BackButton(symbol: "xmark")
            Text(board.prompt.said).font(.title(isTight ? 19 : 24)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
            Spacer(minLength: px(6))
            MonitorButton(symbol: "lightbulb", label: say("Place one card for me. Costs \(Scoring.helpCost) points"), action: help).accessibilityIdentifier("showMe").comesLast()
            ActionButton(title: loose.isEmpty ? say("Check the board") : say("\(loose.count) left"), symbol: "checkmark") { check() }.disabled(!loose.isEmpty && !leavesSomething).accessibilityIdentifier("check")
        }
    }

    /// Some boards are right with a card left over.
    private var leavesSomething: Bool { !board.demands.contains { $0.rule == .placeAll } }

    private var bin: some View {
        PanelScroll {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: px(isTall ? 170 : 150)), spacing: px(6))], spacing: px(6)) {
                ForEach(loose) { cell($0) }
            }
            .padding(px(8))
        }
        .scrollDisabled(drag != nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.28), in: .rect(cornerRadius: px(6)))
        .overlay { if loose.isEmpty { Text(say("All placed")).font(.label(14)).foregroundStyle(Theme.dim) } }
        .contentShape(.rect)
        .onTapGesture { if let picked { put(picked, in: nil, at: 0) } }
        .modifier(DropFrame(id: "bin", space: Self.space, frames: $frames))
    }

    private var columns: some View {
        HStack(alignment: .top, spacing: px(8)) {
            ForEach(board.slots) { slot in column(slot) }
        }
        .frame(maxHeight: .infinity)
    }

    private func column(_ slot: BoardLesson.Slot) -> some View {
        let ids = placed[slot.id] ?? [], load = ids.reduce(0) { $0 + card($1).size }, isOver = load > slot.capacity + 1e-9
        return VStack(alignment: .leading, spacing: px(5)) {
            // Three columns are too narrow for a name and a number beside each other.
            let layout = board.slots.count > 2 ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: px(4)))
            layout {
                Text(slot.title.said).font(.label(14)).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading)
                if slot.capacity < 100, board.slots.count > 1 || !board.unit.isEmpty { Text(BoardCard.amount(load, of: slot.capacity, board.unit)).font(.gear(15)).lineLimit(1).fixedSize().foregroundStyle(isOver ? Theme.record : Theme.dim) }
            }
            .frame(minHeight: px(24))
            ForEach(ids, id: \.self) { cell(card($0)) }
            if picked != nil || drag != nil || !Device.canPoint {
                Button { if let picked { put(picked, in: slot.id, at: ids.count) } } label: {
                    RoundedRectangle(cornerRadius: px(4)).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])).foregroundStyle(.white.opacity(0.4)).frame(height: min(cardHeight, px(40))).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityLabel(say("Place in \(slot.title)")).accessibilityIdentifier("place.\(slot.id)")
            }
            Spacer(minLength: 0)
        }
        .padding(px(7)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.black.opacity(0.28), in: .rect(cornerRadius: px(6)))
        .overlay(RoundedRectangle(cornerRadius: px(6)).stroke(target == slot.id ? Theme.lamp : isOver ? Theme.record : Theme.line, lineWidth: target == slot.id ? 2 : 1))
        .contentShape(.rect)
        .onTapGesture { if let picked { put(picked, in: slot.id, at: ids.count) } }
        .modifier(DropFrame(id: slot.id, space: Self.space, frames: $frames))
        .accessibilityElement(children: .contain).accessibilityLabel(slot.title.said).accessibilityIdentifier("slot.\(slot.id)")
    }

    private var notes: some View {
        PanelScroll {
            VStack(alignment: .leading, spacing: px(isTight ? 6 : 9)) {
                Text(say("Notes from the office")).font(.label(13)).foregroundStyle(Theme.dim)
                ForEach(Array(board.demands.enumerated()), id: \.offset) { i, demand in
                    HStack(alignment: .firstTextBaseline, spacing: px(7)) {
                        let state = checked?[i]
                        Image(systemName: state == nil ? "circle" : state == true ? "checkmark" : "xmark").font(.symbol(11, .bold)).foregroundStyle(state == nil ? Theme.dim : state == true ? Theme.good : Theme.record).frame(width: px(14))
                        Text(demand.text.said).font(.label(isTight ? 13 : 15)).foregroundStyle(state == false ? .white : .white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine).accessibilityValue(checked.map { $0[i] ? say("satisfied") : say("not satisfied") } ?? say("not checked yet"))
                }
                if checks > 0, checked?.allSatisfy(\.self) == false { Text(say("Each check costs \(Scoring.helpCost) points.")).font(.label(12)).foregroundStyle(Theme.lamp) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: isTall ? px(210) : .infinity)
        .keyframeAnimator(initialValue: 0.0, trigger: refusals) { view, x in view.offset(x: x) } keyframes: { _ in
            KeyframeTrack { CubicKeyframe(-7, duration: 0.07); CubicKeyframe(6, duration: 0.09); CubicKeyframe(0, duration: 0.09) }
        }
    }

    private func cell(_ card: BoardLesson.Card) -> some View {
        Button { tap(card.id) } label: { BoardCard(card: card, unit: board.unit, isPicked: picked == card.id).frame(height: cardHeight) }
            .buttonStyle(Press()).opacity(drag?.id == card.id ? 0.25 : 1)
            #if !os(tvOS)
            .simultaneousGesture(DragGesture(minimumDistance: 7, coordinateSpace: .named(Self.space)).onChanged { g in
                if drag == nil { Haptics.click(); picked = nil }
                drag = (card.id, g.location)
            }.onEnded { g in
                drag = nil
                drop(card.id, at: g.location)
            })
            #endif
            .accessibilityLabel([card.title.said, card.detail.said, board.unit.isEmpty ? "" : BoardCard.amount(card.size, board.unit)].filter { !$0.isEmpty }.joined(separator: ". ")).accessibilityAddTraits(picked == card.id ? .isSelected : []).accessibilityIdentifier("card.\(card.id)")
            .accessibilityActions { ForEach(board.slots) { slot in Button(say("Move to \(slot.title)")) { put(card.id, in: slot.id, at: placed[slot.id]?.count ?? 0) } } }
    }

    // MARK: Moves

    private var target: String? { drag.flatMap { d in frames.first { $0.value.contains(d.place) }?.key } }

    private func tap(_ id: String) {
        Haptics.click()
        // With one card in hand, tapping another takes its place in the order.
        if let held = picked, held != id, let slot = placed.first(where: { $0.value.contains(id) }) {
            put(held, in: slot.key, at: slot.value.firstIndex(of: id) ?? 0)
        } else {
            picked = picked == id ? nil : id
        }
    }

    private func drop(_ id: String, at point: CGPoint) {
        guard let slot = frames.first(where: { $0.value.contains(point) })?.key else { return }
        guard slot != "bin", let frame = frames[slot] else { put(id, in: nil, at: 0); return }
        let row = Int(((point.y - frame.minY - px(36)) / (cardHeight + px(5))).rounded(.toNearestOrAwayFromZero))
        put(id, in: slot, at: row)
    }

    private func put(_ id: String, in slot: String?, at index: Int) {
        for key in placed.keys { placed[key]?.removeAll { $0 == id } }
        if let slot {
            var column = placed[slot] ?? []
            column.insert(id, at: min(max(index, 0), column.count))
            placed[slot] = column
        }
        picked = nil
        checked = nil
        Haptics.thump()
    }

    private func check() {
        checks += 1
        let result = board.demands.map { board.isMet($0, by: placed) }
        checked = result
        if result.allSatisfy(\.self) {
            hand(100)
        } else {
            refusals += 1
            Haptics.failure()
        }
    }

    /// Puts the first card that is out of place where it belongs.
    private func help() {
        for slot in board.slots {
            let want = board.solution[slot.id] ?? []
            for (i, id) in want.enumerated() where placed[slot.id]?.indices.contains(i) != true || placed[slot.id]?[i] != id {
                helps += 1
                put(id, in: slot.id, at: i)
                return
            }
        }
    }
}

/// Remembers where a column is, so a dragged card knows what it is over.
private struct DropFrame: ViewModifier {
    var id: String
    var space: String
    @Binding var frames: [String: CGRect]
    func body(content: Content) -> some View { content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { frames[id] = $0 } }
}

/// A strip from a production board.
struct BoardCard: View {
    var card: BoardLesson.Card
    var unit: String
    var isPicked = false

    /// How much room a card takes, and how much of the column is used.
    static func amount(_ size: Double, of whole: Double? = nil, _ unit: String) -> String {
        func number(_ v: Double) -> String { numeral(v, digits: v == v.rounded() ? 0 : 1) }
        guard let whole else { return say("\(number(size)) \(unit)") }
        return unit.isEmpty ? say("\(number(size)) of \(number(whole))") : say("\(number(size)) of \(number(whole)) \(unit)")
    }

    @ViewBuilder private var amount: some View { if !unit.isEmpty { Text(Self.amount(card.size, unit)).font(.gear(14.5)).lineLimit(1).fixedSize() } }

    /// The colours of production strips.
    private static let tints: [Color] = [Color(red: 0.97, green: 0.96, blue: 0.92), Color(red: 0.99, green: 0.89, blue: 0.55), Color(red: 0.66, green: 0.80, blue: 0.93), Color(red: 0.72, green: 0.88, blue: 0.70), Color(red: 0.96, green: 0.74, blue: 0.64), Color(red: 0.85, green: 0.74, blue: 0.90)]

    var body: some View {
        // With everything on it where there is room, and with its name alone in a narrow column.
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 0) {
                Text(card.title.said).font(.label(13.5)).fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: px(6)) {
                    if !card.detail.isEmpty { Text(card.detail.said).font(.script(11)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.8) }
                    Spacer(minLength: 0)
                    amount
                }
            }
            HStack(spacing: px(6)) {
                Text(card.title.said).font(.label(12.5)).lineLimit(2).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                amount
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Theme.ink).padding(.horizontal, px(9)).padding(.vertical, px(3)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Self.tints[card.tint % Self.tints.count], in: .rect(cornerRadius: px(3)))
        .overlay(RoundedRectangle(cornerRadius: px(3)).stroke(isPicked ? Theme.record : .clear, lineWidth: px(3)))
        .contentShape(.rect)
    }
}
