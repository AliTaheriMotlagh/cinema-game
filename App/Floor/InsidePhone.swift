import StageModel
import StudioCore
import SwiftUI
import Wording

/// A scene on a small glass, or on one that stands. There is no room for everything at once, so it shows one thing at a time: at the top what somebody wants, beside it the
/// picture of the film camera, and along the lower edge what one does next. What is there and what is not is decided here, and nowhere else.
struct InsidePhone: View {
    @Environment(\.room) private var room
    var host: FloorHost
    /// The card shows all that was said, and offers a hint.
    @State private var isUnfolded = false
    /// How much of the glass the lower edge takes, and the card.
    @State private var low: CGFloat = 0
    @State private var high: CGFloat = 0

    static func isWanted(in room: CGSize) -> Bool { room.isShallow || room.isNarrow || room.isTall }

    /// What somebody is doing. Each of these has a glass of its own.
    private enum Page: Hashable { case arriving, learning, talking, visiting, looking, choosing, free }

    private var page: Page {
        guard let board = host.board else { return .arriving }
        if host.isTalking || !host.choices.isEmpty { return .talking }
        if board.isVisiting { return .visiting }
        if host.isInFinder { return .looking }
        if host.lesson != nil { return .learning }
        return board.open == nil ? .free : .choosing
    }

    var body: some View {
        ZStack {
            upper.padding(.top, px(10)).padding(.horizontal, px(12)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            lower.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { low = $0 }.covers(host, "lower").padding(.bottom, px(8)).padding(.horizontal, px(12)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        // Larger letters than these would push one thing over the other again.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .animation(.snappy(duration: 0.25), value: page).animation(.snappy(duration: 0.25), value: isUnfolded).animation(.easeOut(duration: 0.2), value: host.caption).animation(.easeOut(duration: 0.2), value: host.title)
        .onChange(of: page) { isUnfolded = false }.onChange(of: host.caption) { isUnfolded = false }
        .onDisappear { host.papers = [:] }
    }

    // MARK: At the top

    private var upper: some View {
        let size = picture
        return Group {
            if room.isTall {
                VStack(alignment: .trailing, spacing: px(8)) {
                    HStack(alignment: .top, spacing: px(8)) { back; card; Spacer(minLength: 0) }.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 }
                    if let size { feed(size) }
                }
            } else {
                HStack(alignment: .top, spacing: px(8)) {
                    back
                    card.frame(maxWidth: px(page == .choosing ? 270 : 330), alignment: .leading)
                    Spacer(minLength: 0)
                    if let size { feed(size) }
                }
            }
        }
    }

    /// The picture is small as long as somebody walks about, and as large as the glass allows while they change it.
    private var picture: CGSize? {
        guard host.isFeedWanted, page == .free || page == .choosing else { return nil }
        let edge = px(12), free = room.height - low - px(8 + 10 + 10)
        let width: CGFloat = switch (room.isTall, page == .free) {
        case (true, true): room.width * 0.58
        case (true, false): min(room.width - edge * 2, max(px(150), (free - high - px(8)) * 16 / 9))
        case (false, true): min(px(250), room.width * 0.31)
        case (false, false): min(max(px(180), free * 16 / 9), room.width - edge * 2 - px(44 + 8 + 200 + 8))
        }
        return CGSize(width: width, height: width * 9 / 16)
    }

    private func feed(_ size: CGSize) -> some View {
        VStack(alignment: .trailing, spacing: px(5)) {
            LivePicture(host: host, stands: room.isTall).frame(width: size.width, height: size.height)
                .overlay {
                    if host.canLook {
                        Button { host.take(.finder); Haptics.click() } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right").font(.symbol(12, .bold)).foregroundStyle(.white).frame(width: px(28), height: px(28)).background(.black.opacity(0.55), in: .circle).padding(px(4))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).contentShape(.rect)
                        }
                        .buttonStyle(Press()).accessibilityLabel(say("What the film camera sees")).accessibilityIdentifier("finder")
                    }
                }
                .animation(nil, value: page)
            if page == .free || room.isTall, host.caption == nil, let words = host.overheard { SceneWords(caption: words).frame(maxWidth: size.width, alignment: .trailing).transition(.opacity) }
        }
        .covers(host, "feed")
    }

    /// One step back, wherever one is. Only when there is nothing to close any more it is a break.
    private var back: some View {
        let isBreak = page == .free || page == .arriving || page == .learning
        return MonitorButton(symbol: isBreak ? "pause.fill" : "chevron.backward", label: isBreak ? "Pause" : "Back") { host.leave() }.environment(\.layoutDirection, .leftToRight).accessibilityIdentifier("back").comesLast()
    }

    /// Whoever speaks to the player has the card to themselves. As soon as they are done, it says in a few words what they want.
    @ViewBuilder private var card: some View {
        if page == .looking || page == .visiting { EmptyView() } else if let caption = host.caption { SpokenCard(caption: caption).covers(host, "card").transition(.opacity).id(caption) } else if page == .free || page == .choosing, let board = host.board, board.isHeard, !host.title.isEmpty {
            WishCard(host: host, board: board, isUnfolded: $isUnfolded).covers(host, "card").transition(.opacity)
        }
    }

    // MARK: Along the lower edge

    @ViewBuilder private var lower: some View {
        if let board = host.board {
            switch page {
            case .arriving: EmptyView()
            // Whoever has keys in their hands reads it, and everybody else sees a thumb on the glass.
            case .learning: if let step = host.lesson { FloorCoach(host: host, step: step, isOnGlass: false) }
            case .talking: Answers(host: host).frame(maxWidth: px(720)).transition(.move(edge: .bottom).combined(with: .opacity))
            case .visiting: visit(board).transition(.move(edge: .bottom).combined(with: .opacity))
            case .looking: look(board).transition(.move(edge: .bottom).combined(with: .opacity))
            case .choosing: if let station = board.open { StationSheet(host: host, board: board, station: station, next: next(board)).transition(.move(edge: .bottom).combined(with: .opacity)) }
            case .free: bar(board).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    /// The keys, what there is to do now, and the button that does it.
    private func bar(_ board: InsideBoard) -> some View {
        VStack(alignment: .trailing, spacing: px(8)) {
            // What happens to be within reach is quiet: only the next step has the colour of a lamp.
            if let prompt = host.prompt, !isNext(prompt) {
                Pill(symbol: FloorScreen.symbol(for: prompt), text: "\(prompt.verb.said) \(prompt.name.said)") { host.act(.use); Haptics.click() }.transition(.scale(scale: 0.9).combined(with: .opacity)).accessibilityIdentifier("use")
            }
            Group {
                if room.isTall {
                    VStack(spacing: px(9)) { next(board); keys(board) }
                } else {
                    HStack(alignment: .center, spacing: px(14)) { keys(board).frame(maxWidth: px(470)); next(board) }
                }
            }
            .panel()
        }
    }

    /// Whoever stands on a cross looks from there, and that is the next step already.
    private func isNext(_ prompt: FloorPrompt) -> Bool { host.board?.step == .walk && prompt.id.hasPrefix("place.") }

    private func next(_ board: InsideBoard) -> NextStep { NextStep(host: host, board: board, isAtPlace: host.prompt.map(isNext) ?? false, isTall: room.isTall) }

    /// Everything that somebody can change, by its name.
    private func keys(_ board: InsideBoard) -> some View {
        func row(_ stations: some RandomAccessCollection<Variation.Station>) -> some View {
            HStack(alignment: .top, spacing: px(5)) {
                ForEach(Array(stations), id: \.self) { station in StationKey(host: host, station: station, isChanged: board.changed.contains(station), isWanted: board.step == .begin(station)) }
            }
        }
        let half = (board.stations.count + 1) / 2
        // Upright, eight keys side by side would be narrower than a thumb.
        return Group { if room.isTall { VStack(spacing: px(8)) { row(board.stations.prefix(half)); row(board.stations.dropFirst(half)) } } else { row(board.stations) } }.reads()
    }

    /// The film from one of its own places, and why it looks from there.
    private func visit(_ board: InsideBoard) -> some View {
        let reason = Group { if let card = board.card { Scrolled { ReasonPaper(card: card) }.frame(maxWidth: px(560), maxHeight: px(room.isTall ? 260 : 118)) } }, back = Pill(symbol: "arrow.uturn.backward", text: say("Step back from the camera"), isMain: true) { host.act(.use); Haptics.click() }.accessibilityIdentifier("use")
        return Group { if room.isTall { VStack(spacing: px(10)) { reason; back } } else { HStack(alignment: .bottom, spacing: px(12)) { reason; back } } }.reads()
    }

    /// The whole glass is the picture, and below it lies the tape machine.
    private func look(_ board: InsideBoard) -> some View {
        VStack(spacing: px(8)) {
            if let words = host.caption ?? host.overheard { SceneWords(caption: words).frame(maxWidth: px(520)) }
            VStack(spacing: px(8)) {
                SceneTape(host: host, board: board)
                if !board.changed.isEmpty { HStack(spacing: px(10)) { CompareKey(host: host, board: board); BesideKey(host: host); Spacer(minLength: 0); KeepKey(host: host) }.reads() }
            }
            .panel()
        }
        .frame(maxWidth: px(640))
    }
}

/// What a phone has at its lower edge lies on glass that is dark enough to read on.
private extension View {
    func panel() -> some View { padding(.horizontal, px(10)).padding(.vertical, px(9)).background(.black.opacity(0.72), in: .rect(cornerRadius: px(12))).overlay(RoundedRectangle(cornerRadius: px(12)).stroke(Theme.line)) }

    /// Tells whoever draws names and arrows over the picture that there is something else already.
    func covers(_ host: FloorHost, _ name: String) -> some View { onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { host.papers[name] = $0 }.onDisappear { host.papers[name] = nil } }
}

/// What somebody says to the player, and who it is.
private struct SpokenCard: View {
    var caption: FloorHost.Caption

    var body: some View {
        VStack(alignment: .leading, spacing: px(2)) {
            Text(caption.name).font(.label(12.5)).foregroundStyle(Theme.lamp)
            Text(caption.text).font(.label(16)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .reads().padding(.horizontal, px(13)).padding(.vertical, px(9)).background(.black.opacity(0.76), in: .rect(cornerRadius: px(12))).overlay(RoundedRectangle(cornerRadius: px(12)).stroke(Theme.lamp.opacity(0.7)))
        .allowsHitTesting(false).accessibilityElement(children: .combine).accessibilityIdentifier("caption")
    }
}

/// What the director wants, in a few words, with the needle that belongs to it. A tap shows all that was said, and offers help.
private struct WishCard: View {
    var host: FloorHost
    var board: InsideBoard
    @Binding var isUnfolded: Bool

    private var needles: [FloorHost.Needle] { board.wish == nil ? [] : host.needles.filter(\.isWanted) }

    var body: some View {
        VStack(alignment: .leading, spacing: px(7)) {
            Button { isUnfolded.toggle(); Haptics.click() } label: {
                VStack(alignment: .leading, spacing: px(3)) {
                    if let wish = board.wish {
                        HStack(spacing: px(7)) {
                            Text(say("Frank wants")).font(.label(12.5)).foregroundStyle(Theme.lamp)
                            HStack(spacing: px(4)) { ForEach(1 ... max(1, board.wishes), id: \.self) { i in Circle().fill(i < wish ? Theme.good : i == wish ? Theme.lamp : .white.opacity(0.25)).frame(width: px(6), height: px(6)) } }.accessibilityHidden(true)
                            Spacer(minLength: 0)
                            Image(systemName: isUnfolded ? "chevron.up" : "chevron.down").font(.symbol(11, .bold)).foregroundStyle(Theme.dim).accessibilityHidden(true)
                        }
                    }
                    Text(host.title).font(.label(17)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(Press()).disabled(board.wish == nil).accessibilityValue(board.wish.map { say("Wish \($0) of \(board.wishes)") } ?? "").accessibilityIdentifier("floorTitle")
            if isUnfolded, board.wish != nil {
                if !host.hint.isEmpty { Text(host.hint).font(.label(14)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("floorHint") }
                Flow(spacing: px(7)) {
                    Pill(symbol: "lightbulb.fill", text: say("Give me a hint")) { host.pick("tip") }.accessibilityIdentifier("tip")
                    Pill(symbol: "forward.end.fill", text: say("Another wish")) { host.pick("skip") }.accessibilityIdentifier("skipWish")
                }
            } else { ForEach(needles) { NeedleScale(host: host, needle: $0) } }
        }
        .reads().padding(.horizontal, px(13)).padding(.vertical, px(9)).background(.black.opacity(0.72), in: .rect(cornerRadius: px(12))).overlay(RoundedRectangle(cornerRadius: px(12)).stroke(Theme.line))
    }
}

/// What the actors say, or what stands on the card of a silent film, as small as a subtitle.
private struct SceneWords: View {
    var caption: FloorHost.Caption

    var body: some View {
        (Text(caption.name + "\n").font(.label(11)).foregroundStyle(Theme.dim) + Text(caption.text).font(.label(13.5))).lineLimit(4).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            .padding(.horizontal, px(9)).padding(.vertical, px(4)).background(.black.opacity(0.6), in: .rect(cornerRadius: px(7))).reads()
            .allowsHitTesting(false).accessibilityElement(children: .combine).accessibilityIdentifier("sceneWords")
    }
}

/// A key with its name. The one with which to begin glows.
private struct StationKey: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var host: FloorHost
    var station: Variation.Station
    var isChanged: Bool
    var isWanted: Bool
    @State private var isBright = false

    var body: some View {
        Button { host.pick("station.\(station.rawValue)") } label: {
            VStack(spacing: px(4)) {
                Image(systemName: station.symbol).font(.symbol(18, .medium)).foregroundStyle(isWanted ? Theme.black : .white).frame(maxWidth: .infinity).frame(height: px(44))
                    .background(isWanted ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(9))).overlay(RoundedRectangle(cornerRadius: px(9)).stroke(isChanged ? Theme.lamp : Theme.line, lineWidth: isChanged ? px(1.5) : 1))
                    .overlay { if isWanted { RoundedRectangle(cornerRadius: px(11)).stroke(Theme.lamp, lineWidth: px(2.5)).padding(-px(4)).opacity(isBright ? 0.95 : 0.15) } }
                Text(station.short.said).font(.label(12)).foregroundStyle(isWanted || isChanged ? Theme.lamp : .white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.65)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(station.name.said).accessibilityValue(isChanged ? say("Changed") : say("As in the film")).accessibilityIdentifier("station.\(station.rawValue)")
        .onChange(of: isWanted, initial: true) {
            isBright = false
            if isWanted, !reduceMotion { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { isBright = true } } else { isBright = isWanted }
        }
    }
}

/// What there is to do now, in one sentence, and the button that does it.
private struct NextStep: View {
    var host: FloorHost
    var board: InsideBoard
    /// They stand where the camera of the film stood.
    var isAtPlace: Bool
    var isTall: Bool

    var body: some View {
        Group {
            if isTall { HStack(spacing: px(10)) { words; Spacer(minLength: 0); buttons } } else { VStack(alignment: .leading, spacing: px(6)) { words; HStack(spacing: px(8)) { buttons } }.frame(maxWidth: .infinity, alignment: .leading) }
        }
        .reads()
    }

    private var words: some View {
        let text = host.isShown ? say("This is how it is done. Touch anything, and it is your turn.") : isAtPlace ? say("Here stood the film camera") : board.step.words
        return Text(text).font(.label(14.5)).foregroundStyle(isBright ? Theme.lamp : .white).multilineTextAlignment(.leading).lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true).contentTransition(.opacity).accessibilityIdentifier("nextStep")
    }

    private var isBright: Bool { switch board.step { case .begin, .show(isThere: true?), .walk: true; default: false } }

    @ViewBuilder private var buttons: some View {
        switch board.step {
        case .watch, .begin, .choose: EmptyView()
        case .think: Pill(symbol: "lightbulb.fill", text: say("Give me a hint")) { host.pick("tip") }.accessibilityIdentifier("tip")
        case let .show(isThere): Pill(symbol: "eye.fill", text: say("Show Frank"), isMain: isThere != false) { host.pick("show") }.accessibilityIdentifier("showFrank")
        case .walk:
            if isAtPlace { Pill(symbol: "viewfinder", text: say("Look as the film looked"), isMain: true) { host.act(.use) }.accessibilityIdentifier("use") } else if host.canFollow { Pill(symbol: "figure.walk", text: say("Walk there"), isMain: true) { host.follow(); Haptics.click() }.accessibilityIdentifier("follow") }
            if board.found > 0 { enough(isMain: false) }
        case .leave: enough(isMain: true)
        }
    }

    private func enough(isMain: Bool) -> some View { Pill(symbol: "checkmark", text: say("I have seen enough"), isMain: isMain) { host.pick("enough") }.accessibilityIdentifier("enough") }
}

/// A button with its words beside the symbol. The one that goes on is the colour of a lamp.
private struct Pill: View {
    var symbol: String
    var text: String
    var isMain = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: px(7)) {
                Image(systemName: symbol).font(.symbol(14, .semibold))
                Text(text).font(.label(15)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(isMain ? Theme.black : .white).padding(.horizontal, px(14)).frame(minHeight: px(42)).background(isMain ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(9)))
            .overlay(RoundedRectangle(cornerRadius: px(9)).stroke(isMain ? .clear : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

/// The film as it was, and back again.
private struct CompareKey: View {
    var host: FloorHost
    var board: InsideBoard

    var body: some View {
        Pill(symbol: board.isComparing ? "film.fill" : "film", text: board.isComparing ? say("Back to mine") : say("The film")) { host.pick("compare") }
            .accessibilityLabel(say("Compare with the film")).accessibilityAddTraits(board.isComparing ? .isSelected : []).accessibilityIdentifier("compare")
    }
}

/// One thing about the scene, every way to do it in a row, and what the chosen one does to people.
private struct StationSheet: View {
    @Environment(\.room) private var room
    var host: FloorHost
    var board: InsideBoard
    var station: Variation.Station
    var next: NextStep

    var body: some View {
        VStack(alignment: .leading, spacing: px(7)) {
            HStack(spacing: px(9)) {
                Button { host.pick("close") } label: { Image(systemName: "xmark").font(.symbol(14, .bold)).foregroundStyle(.white).frame(width: px(38), height: px(38)).background(Theme.key, in: .circle).contentShape(.circle) }.buttonStyle(Press(shape: .circle)).accessibilityLabel(say("Close")).accessibilityIdentifier("closeStation")
                Text(station.question.said).font(.label(16)).lineLimit(2).minimumScaleFactor(0.75).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !room.isTall { ends }
            }
            ways
            Scrolled { reason }.frame(maxHeight: px(room.isTall ? 150 : 56), alignment: .top)
            if room.isTall { HStack(spacing: px(9)) { ends } }
        }
        .reads().panel().animation(.easeOut(duration: 0.18), value: board.way).accessibilityElement(children: .contain).accessibilityIdentifier("ways")
    }

    /// As long as nothing has been tried it says what to do, and afterwards there is something to compare and to show.
    @ViewBuilder private var ends: some View {
        if board.step == .choose || board.step == .watch, board.changed.isEmpty {
            Text(InsideStep.choose.words).font(.label(14)).foregroundStyle(Theme.lamp).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading).accessibilityIdentifier("nextStep")
        } else if !board.changed.isEmpty {
            CompareKey(host: host, board: board)
            BesideKey(host: host)
            if room.isTall { Spacer(minLength: 0) }
            if board.wish != nil, board.isHeard {
                let isThere = if case let .show(isThere) = board.step { isThere } else { Bool?.none }
                Pill(symbol: "eye.fill", text: say("Show Frank"), isMain: isThere != false) { host.pick("show") }.accessibilityIdentifier("showFrank")
            }
        }
    }

    private var ways: some View {
        ScrollViewReader { place in
            RowScroll {
                HStack(spacing: px(6)) {
                    ForEach(board.ways) { way in Chip(name: way.name.said, isOn: way.id == board.way?.id) { host.pick("way.\(way.id)") }.id(way.id).accessibilityIdentifier("way.\(way.id)") }
                    if station == .print {
                        gap
                        Chip(name: say("The whole set in these colours"), symbol: board.isEverywhere ? "checkmark.square.fill" : "square", isOn: board.isEverywhere) { host.pick("everywhere") }.accessibilityIdentifier("everywhere")
                    } else if station == .cuts, board.parts.count > 1 {
                        gap
                        Text(say("Stay with")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize()
                        Chip(name: say("Whoever the cuts go to"), isOn: board.about == nil) { host.pick("about.\(Version.film)") }.accessibilityIdentifier("about.film")
                        ForEach(board.parts) { part in Chip(name: part.name, isOn: board.about == part.id) { host.pick("about.\(part.id)") }.accessibilityIdentifier("about.\(part.id)") }
                    }
                }
                .padding(.vertical, 1)
            }
            .onAppear { place.scrollTo(board.way?.id, anchor: .center) }.onChange(of: board.way?.id) { withAnimation { place.scrollTo(board.way?.id, anchor: .center) } }
        }
    }

    private var gap: some View { Rectangle().fill(Theme.line).frame(width: 1, height: px(26)).padding(.horizontal, px(4)) }

    private var reason: some View {
        VStack(alignment: .leading, spacing: px(4)) {
            if let note = board.note { Text(note).font(.label(12.5)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("wayNote") }
            if let way = board.way { Text(way.why.said).font(.script(14)).lineSpacing(px(1)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("wayReason").transition(.opacity).id(way.id) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One way out of several.
private struct Chip: View {
    var name: String
    var symbol: String?
    var isOn: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: px(6)) {
                if let symbol { Image(systemName: symbol).font(.symbol(13)) }
                Text(name).font(.label(14.5)).lineLimit(1)
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(13)).frame(minHeight: px(38)).background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(8))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
