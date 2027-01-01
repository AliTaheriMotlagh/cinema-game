import StudioCore
import SwiftUI
import Wording

/// The desk of somebody who walks about in a scene: a key each for the light, the camera, the lens, the hour, the colours and
/// the cuts, every way to do them, and under each way the reason for it.
struct InsideDesk: View {
    @Environment(\.room) private var room
    var host: FloorHost
    var board: InsideBoard

    /// Where there is room beside the actors, the ways to do something stand at the edge, and nobody's face is behind them.
    static func isAside(in room: CGSize) -> Bool { !room.isTall && !room.isShallow && room.width >= px(880) && room.height >= px(560) }

    /// A phone has room for the ways or for the keys.
    private var isFull: Bool { board.open != nil && board.card == nil && (room.isShallow || room.isTall && room.height < px(760)) }

    var body: some View {
        VStack(spacing: px(8)) {
            if let card = board.card { ReasonPaper(card: card).transition(.move(edge: .bottom).combined(with: .opacity)) } else if let station = board.open, !Self.isAside(in: room) {
                WaysPanel(host: host, board: board, station: station).transition(.move(edge: .bottom).combined(with: .opacity))
            }
            // Whoever looks through the camera of the film has nothing to change there.
            if !board.isVisiting {
                VStack(spacing: px(8)) {
                    // Lying, the film and one's own version stand beside the strip, so that eight keys have room for their names.
                    if room.isTall { SceneTape(host: host, board: board) } else { HStack(spacing: px(12)) { SceneTape(host: host, board: board); if !isFull { extras.fixedSize() } } }
                    if isFull { EmptyView() } else if room.isTall { VStack(spacing: px(9)) { keys; HStack(spacing: px(9)) { extras; Spacer(minLength: 0); finish } } } else { HStack(alignment: .center, spacing: px(12)) { keys; Spacer(minLength: 0); finish.fixedSize() } }
                }
                .padding(.horizontal, px(11)).padding(.vertical, px(9)).background(.black.opacity(0.62), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
            }
        }
        .reads().animation(.snappy(duration: 0.25), value: board.open).animation(.snappy(duration: 0.25), value: board.card).animation(.easeOut(duration: 0.2), value: board.isVisiting)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { host.desk = $0 }.onDisappear { host.desk = nil }
        .accessibilityElement(children: .contain).accessibilityIdentifier("insideDesk")
    }

    /// One key for everything that somebody can change.
    private var keys: some View {
        HStack(alignment: .top, spacing: px(5)) {
            ForEach(Array(board.stations.enumerated()), id: \.element) { i, station in
                let isOpen = board.open == station, isChanged = board.changed.contains(station)
                Button { host.pick("station.\(station.rawValue)") } label: {
                    VStack(spacing: px(3)) {
                        Image(systemName: station.symbol).font(.symbol(17, .medium)).foregroundStyle(isOpen ? Theme.black : .white).frame(maxWidth: .infinity).frame(height: px(40))
                            .background(isOpen ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(isChanged ? Theme.lamp : Theme.line, lineWidth: isChanged ? px(1.5) : 1))
                            .overlay(alignment: .topLeading) { if board.open == nil, let cap = host.hands.cap(at: i) { Text(cap).font(.gear(11)).foregroundStyle(.white.opacity(0.7)).padding(px(4)).accessibilityHidden(true) } }
                        // On a phone that lies the keys have to do without their names.
                        if !room.isShallow { Text(station.short.said).font(.label(11.5)).foregroundStyle(isOpen ? .white : isChanged ? Theme.lamp : Theme.dim).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .frame(maxWidth: px(room.isTall ? .infinity : 66)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityLabel(station.name.said).accessibilityValue(isChanged ? say("Changed") : say("As in the film")).accessibilityAddTraits(isOpen ? .isSelected : []).accessibilityIdentifier("station.\(station.rawValue)")
            }
        }
    }

    /// The film as it was, and one's own version to take home.
    private var extras: some View {
        HStack(spacing: px(9)) {
            if !board.changed.isEmpty || board.about != nil {
                Button { host.pick("compare") } label: {
                    HStack(spacing: px(6)) {
                        Image(systemName: board.isComparing ? "film.fill" : "film").font(.symbol(15, .semibold))
                        Text(say("The film")).font(.label(14)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(board.isComparing ? Theme.black : .white).padding(.horizontal, px(11)).frame(minHeight: px(42)).background(board.isComparing ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(8)))
                    .overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityLabel(say("Compare with the film")).accessibilityAddTraits(board.isComparing ? .isSelected : []).accessibilityIdentifier("compare")
                BesideKey(host: host)
            }
            KeepKey(host: host, isShort: true)
        }
    }

    /// What the director hears of all this.
    private var finish: some View {
        HStack(spacing: px(9)) {
            if let wish = board.wish {
                Button { host.pick("skip") } label: { Image(systemName: "forward.end.fill").font(.symbol(14, .semibold)).foregroundStyle(Theme.dim).frame(width: px(36), height: px(42)).contentShape(.rect) }
                    .buttonStyle(Press()).disabled(!board.isHeard).accessibilityLabel(say("Another wish")).accessibilityIdentifier("skipWish")
                main(say("Show Frank"), "eye.fill", dots: wish) { host.pick("show") }.disabled(!board.isHeard).accessibilityIdentifier("showFrank")
            } else {
                main(say("I have seen enough"), "checkmark", dots: board.wishes + 1) { host.pick("enough") }.disabled(!board.isHeard).accessibilityIdentifier("enough")
            }
        }
    }

    /// The button that goes on, with a light for every wish.
    private func main(_ title: String, _ symbol: String, dots: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: px(4)) {
                HStack(spacing: px(6)) {
                    Image(systemName: symbol).font(.symbol(14, .semibold))
                    Text(title).font(.label(15)).lineLimit(1).minimumScaleFactor(0.7)
                }
                if board.wishes > 0 { HStack(spacing: px(4)) { ForEach(1 ... board.wishes, id: \.self) { i in Capsule().fill(Theme.black.opacity(i < dots ? 0.85 : i == dots ? 0.45 : 0.15)).frame(width: px(i == dots ? 13 : 7), height: px(4)) } }.accessibilityHidden(true) }
            }
            .foregroundStyle(Theme.black).padding(.horizontal, px(13)).frame(minHeight: px(42)).background(Theme.lamp, in: .rect(cornerRadius: px(8))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityValue(board.wish.map { say("Wish \($0) of \(board.wishes)") } ?? "")
    }
}

/// One's own version of a scene becomes a film with one press, and with the next one somebody stands before it.
struct KeepKey: View {
    @Environment(Game.self) private var game
    var host: FloorHost
    /// Beside many other keys there is no room for many words.
    var isShort = false

    var body: some View {
        Group {
            switch host.keeping {
            case .nothing: EmptyView()
            case .possible: key("square.and.arrow.down", isShort ? say("Keep it") : say("Keep it as a film")) { host.keep() }.accessibilityHint(say("Your version becomes a film of your own.")).accessibilityIdentifier("keepVersion")
            case .busy: key("hourglass", say("The crew is at it")) {}.disabled(true)
            case let .done(film): key("film.stack", say("Open my film"), isMain: !isShort) { Haptics.click(); game.path = [.films, .film(film)] }.accessibilityIdentifier("openMine")
            }
        }
        .transition(.opacity).animation(.easeOut(duration: 0.2), value: host.keeping)
    }

    private func key(_ symbol: String, _ text: String, isMain: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: px(6)) {
                Image(systemName: symbol).font(.symbol(14, .semibold))
                Text(text).font(.label(isShort ? 14 : 15)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(isMain ? Theme.black : .white).padding(.horizontal, px(isShort ? 11 : 14)).frame(minHeight: px(42)).background(isMain ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(isShort ? 8 : 9)))
            .overlay(RoundedRectangle(cornerRadius: px(isShort ? 8 : 9)).stroke(isMain ? .clear : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

/// The scene as a strip: how far it is, where the picture jumps, and the buttons of a tape machine.
struct SceneTape: View {
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var host: FloorHost
    var board: InsideBoard
    @State private var width: CGFloat = 1

    var body: some View {
        HStack(spacing: px(7)) {
            key(board.isRunning ? "pause.fill" : "play.fill", board.isRunning ? "Stop the scene" : "Let the scene go on", isOn: !board.isRunning) { host.pick("reel.pause") }.accessibilityIdentifier("reelPause")
            key("backward.end.fill", "From the beginning") { host.pick("reel.top") }.accessibilityIdentifier("reelTop")
            strip
            key("tortoise.fill", "Slow motion", isOn: board.isSlow) { host.pick("reel.slow") }.accessibilityIdentifier("reelSlow")
        }
        .keepsItsSides()
    }

    private var strip: some View {
        Canvas { [picture = stage.pictures, cuts = board.cuts] context, size in
            guard picture >= 0, let living = host.day?.world.living else { return }
            let high = px(6), bar = CGRect(x: 0, y: (size.height - high) / 2, width: size.width, height: high), x = size.width * min(1, max(0, living.share))
            context.fill(Path(roundedRect: bar, cornerRadius: high / 2), with: .color(.white.opacity(0.18)))
            context.fill(Path(roundedRect: CGRect(x: 0, y: bar.minY, width: x, height: high), cornerRadius: high / 2), with: .color(.white.opacity(0.55)))
            // A cut is a gap in the strip.
            for cut in cuts { context.fill(Path(CGRect(x: size.width * cut - px(1), y: bar.minY - px(4), width: px(2), height: high + px(8))), with: .color(cut <= living.share ? .white : .white.opacity(0.5))) }
            context.fill(Path(roundedRect: CGRect(x: min(size.width - px(2), max(px(2), x)) - px(2), y: bar.minY - px(7), width: px(4), height: high + px(14)), cornerRadius: px(2)), with: .color(Theme.lamp))
        }
        .frame(height: px(room.isShallow ? 26 : 30)).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }.contentShape(.rect)
        #if !os(tvOS)
        .gesture(DragGesture(minimumDistance: 0).onChanged { host.wind(to: Double($0.location.x / max(width, 1))) })
        #endif
        .accessibilityElement().accessibilityLabel(say("The scene")).accessibilityValue(say("\((host.day?.world.living?.share ?? 0) * 100, digits: 0)%")).accessibilityIdentifier("reel")
        .accessibilityAdjustableAction { way in host.wind(to: (host.day?.world.living?.share ?? 0) + (way == .increment ? 0.1 : -0.1)) }
    }

    private func key(_ symbol: String, _ label: String, isOn: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.symbol(13, .semibold)).foregroundStyle(isOn ? Theme.black : .white).frame(width: px(38), height: px(30)).background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(7))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(label.said).accessibilityAddTraits(isOn ? .isSelected : [])
        #if os(macOS) || os(visionOS)
        .help(label.said)
        #endif
    }
}

/// Every way to do one thing about a scene. The one that is chosen says what it does to people, and why.
struct WaysPanel: View {
    @Environment(\.room) private var room
    var host: FloorHost
    var board: InsideBoard
    var station: Variation.Station
    /// It stands at the edge, and is as narrow as a page out of a notebook.
    var isAside = false
    static var width: CGFloat { px(330) }

    var body: some View {
        VStack(alignment: .leading, spacing: px(room.isShallow ? 6 : 8)) {
            HStack(alignment: .firstTextBaseline, spacing: px(8)) {
                Text(station.question.said).font(.label(16)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { host.pick("close") } label: { Image(systemName: "xmark").font(.symbol(12, .bold)).foregroundStyle(Theme.dim).frame(width: px(30), height: px(24)).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(say("Close")).accessibilityIdentifier("closeStation")
            }
            row { ForEach(Array(board.ways.enumerated()), id: \.element.id) { i, way in chip(way.name.said, isOn: way.id == board.way?.id, cap: host.hands.cap(at: i)) { host.pick("way.\(way.id)") }.id(way.id).accessibilityIdentifier("way.\(way.id)") } }
            if let way = board.way { Text(way.why.said).font(.script(14.5)).lineSpacing(px(2)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("wayReason").transition(.opacity).id(way.id) }
            if let note = board.note { Text(note).font(.label(12.5)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("wayNote") }
            if station == .print {
                Breaker(title: "The whole set in these colours", isOn: Binding(get: { board.isEverywhere }, set: { _ in host.pick("everywhere") }))
            } else if board.parts.count > 1 {
                let title = Text(say("Stay with")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize()
                if isAside { VStack(alignment: .leading, spacing: px(5)) { title; Flow(spacing: px(5)) { people } } } else { HStack(spacing: px(8)) { title; RowScroll { HStack(spacing: px(5)) { people } } } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).monitorPanel(12).animation(.easeOut(duration: 0.18), value: board.way)
        .accessibilityElement(children: .contain).accessibilityIdentifier("ways")
    }

    /// Whom the picture is about.
    @ViewBuilder private var people: some View {
        chip(say("Whoever the cuts go to"), isOn: board.about == nil, isSmall: true) { host.pick("about.\(Version.film)") }.accessibilityIdentifier("about.film")
        ForEach(board.parts) { part in chip(part.name, isOn: board.about == part.id, isSmall: true) { host.pick("about.\(part.id)") }.accessibilityIdentifier("about.\(part.id)") }
    }

    /// Everything at a glance where there is room, and one row to push on a phone.
    @ViewBuilder private func row(@ViewBuilder _ chips: () -> some View) -> some View {
        if room.isShallow || room.isNarrow {
            let chips = chips()
            ScrollViewReader { place in RowScroll { HStack(spacing: px(6)) { chips } }.onAppear { place.scrollTo(board.way?.id, anchor: .center) }.onChange(of: board.way?.id) { withAnimation { place.scrollTo(board.way?.id, anchor: .center) } } }
        } else { Flow(spacing: px(6)) { chips() } }
    }

    private func chip(_ name: String, isOn: Bool, isSmall: Bool = false, cap: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: px(6)) {
                if let cap { Text(cap).font(.gear(11)).opacity(0.6).accessibilityHidden(true) }
                Text(name).font(.label(isSmall ? 13 : 14.5)).lineLimit(1)
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(isSmall ? 10 : 12)).frame(minHeight: px(isSmall ? 32 : 38)).background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A page out of the director's book: why the film looks from here, or what somebody in the scene wants.
struct ReasonPaper: View {
    var card: InsideBoard.Card

    var body: some View {
        VStack(alignment: .leading, spacing: px(3)) {
            Text(card.title).font(.script(13, bold: true)).opacity(0.75)
            Text(card.text).font(.script(15.5)).lineSpacing(px(2)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink).padding(.horizontal, px(18)).padding(.vertical, px(11)).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.paper(.camera), in: .rect(cornerRadius: px(3))).shadow(color: .black.opacity(0.5), radius: 8, y: 4)
        .accessibilityElement(children: .combine).accessibilityIdentifier("reason")
    }
}
