import StudioCore
import SwiftUI
import Wording

/// What somebody looks for on the shelf.
struct ClassicsLook: Equatable {
    enum Shelf: Hashable { case all, iranian, world, unseen }

    var shelf = Shelf.all
    var craft: Department?
    var search = ""
}

/// A shelf of famous films, Iranian ones first. The game shows none of their pictures: a title, who made it, and where in the
/// game one can try out what they did.
struct ClassicsScreen: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room

    @FocusState private var isTyping: Bool

    /// How many of them can be played here, because nobody has to be asked.
    private static let free = Set(Story.films.compactMap(\.source?.film.id)).count

    private var found: [Classic] {
        Classic.all.filter { film in
            let isOnShelf = switch game.look.shelf {
            case .all: true
            case .iranian: film.isIranian
            case .world: !film.isIranian
            case .unseen: !game.progress.hasSeen(film)
            }
            return isOnShelf && (game.look.craft.map { film.departments.contains($0) } ?? true) && film.matches(game.look.search)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Returning { if case let .classic(id) = $0 { id } else { nil } } list: { ScrollView {
                VStack(alignment: .leading, spacing: px(16)) {
                    VStack(alignment: .leading, spacing: px(3)) {
                        Text(say("Famous films")).font(.title(34)).accessibilityAddTraits(.isHeader)
                        Text(say("Everything in this game was learnt from somebody. Here is from whom, and where you can try it yourself.")).font(.label(15)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.leading, px(58))
                    filters
                    let films = found
                    if game.look == ClassicsLook() {
                        Button { open(.ofTheDay()) } label: { Tonight(film: .ofTheDay()) }.buttonStyle(Press()).accessibilityIdentifier("tonight").comesFirst(game.marks[game.path] == nil)
                        let layout = room.width > px(760) ? AnyLayout(HStackLayout(alignment: .top, spacing: px(12))) : AnyLayout(VStackLayout(spacing: px(12)))
                        layout {
                            CrossroadCard(film: game.progress.nextCrossroads, isForAll: true)
                            EyeCard()
                        }
                        row("Iranian films", Classic.iranian)
                        row("Films of the world", Classic.world)
                    } else if films.isEmpty {
                        Text(say("No film like that is on this shelf.")).font(.label(16)).foregroundStyle(Theme.dim).padding(.vertical, px(30)).frame(maxWidth: .infinity).accessibilityIdentifier("noFilm")
                    } else { grid(films) }
                    Text(say("\(Self.free) of these films belong to nobody any more. Their scenes are in this game, word for word. The others belong to the people who made them, and the game shows none of their pictures and uses none of their lines or music. The best thing to do with this list is to watch them all.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).frame(maxWidth: px(680), alignment: .leading).padding(.top, px(10)).readByRemote()
                }
                .padding(.horizontal, px(20)).padding(.top, px(20)).padding(.bottom, px(40)).frame(maxWidth: px(1240)).frame(maxWidth: .infinity)
            } }
            BackButton().inCorner()
        }
        .background(Theme.black)
        .onAppear { game.sound.ambience(set: nil) }
    }

    private var filters: some View {
        @Bindable var game = game
        return VStack(alignment: .leading, spacing: px(4)) {
            let layout = room.isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(6))) : AnyLayout(HStackLayout(spacing: px(12)))
            layout {
                Choices(options: [(ClassicsLook.Shelf.all, "All films"), (.iranian, "Iranian"), (.world, "The rest of the world"), (.unseen, "Not seen yet")], selection: $game.look.shelf).fixedSize(horizontal: !room.isNarrow, vertical: false)
                if Device.canPoint {
                    HStack(spacing: px(8)) {
                        Image(systemName: "magnifyingglass").font(.symbol(14)).foregroundStyle(Theme.dim)
                        TextField(say("Title, director or year"), text: $game.look.search).font(.label(15)).fieldInABox().focused($isTyping).submitLabel(.search).autocorrectionDisabled().accessibilityIdentifier("searchFilms")
                        if !game.look.search.isEmpty { Button { game.look.search = "" } label: { Image(systemName: "xmark.circle.fill").font(.symbol(15)).foregroundStyle(Theme.dim).frame(width: px(30), height: px(38)).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(say("Empty the search")) }
                    }
                    .padding(.horizontal, px(12)).frame(maxWidth: px(320)).frame(height: px(38)).background(Theme.key, in: .rect(cornerRadius: px(5)))
                }
            }
            Choices<Department?>(options: [(nil, "Every craft")] + Department.allCases.map { ($0, $0.name) }, selection: $game.look.craft)
        }
        .remoteRegion()
    }

    @ViewBuilder private func row(_ title: String, _ films: [Classic]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: px(9)) {
            Text(title.said).font(.title(22)).accessibilityAddTraits(.isHeader)
            Text(say("\(films.count { game.progress.hasSeen($0) }) of \(films.count) seen")).font(.label(13)).foregroundStyle(Theme.dim)
        }
        .padding(.top, px(8))
        grid(films)
    }

    private func grid(_ films: [Classic]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: px(room.isShallow ? 170 : 200)), spacing: px(12), alignment: .top)], spacing: px(12)) {
            ForEach(films) { film in
                Button { open(film) } label: { ClassicCard(film: film, isSeen: game.progress.hasSeen(film)) }.buttonStyle(Press()).accessibilityIdentifier("classic.\(film.id)").comesFirst(game.marks[game.path] == .classic(film.id))
            }
        }
        .remoteRegion()
    }

    private func open(_ film: Classic) {
        isTyping = false
        game.path.append(.classic(film.id))
        Haptics.click()
    }
}

extension Classic {
    /// Two colours of the dark for the card of a film. Always the same ones for the same film.
    var tint: (Color, Color) {
        let all: [(Color, Color)] = [
            (Color(red: 0.33, green: 0.09, blue: 0.10), Color(red: 0.12, green: 0.04, blue: 0.06)), (Color(red: 0.06, green: 0.24, blue: 0.27), Color(red: 0.03, green: 0.09, blue: 0.12)),
            (Color(red: 0.33, green: 0.22, blue: 0.08), Color(red: 0.12, green: 0.08, blue: 0.04)), (Color(red: 0.13, green: 0.16, blue: 0.34), Color(red: 0.05, green: 0.06, blue: 0.14)),
            (Color(red: 0.16, green: 0.25, blue: 0.13), Color(red: 0.06, green: 0.10, blue: 0.05)), (Color(red: 0.27, green: 0.12, blue: 0.27), Color(red: 0.10, green: 0.05, blue: 0.12)),
            (Color(red: 0.36, green: 0.16, blue: 0.07), Color(red: 0.13, green: 0.06, blue: 0.04)), (Color(red: 0.20, green: 0.21, blue: 0.23), Color(red: 0.08, green: 0.08, blue: 0.09)),
        ]
        return all[(id.unicodeScalars.reduce(year) { $0 &* 31 &+ Int($1.value) } & 0xFFFF) % all.count]
    }

    /// The title in the other language of the game, for whoever looks for the film somewhere else.
    var otherTitle: String { title.said(in: Wording.language == .persian ? .english : .persian) }
}

/// The black at the edge of the film, with its holes.
struct Perforation: View {
    var body: some View {
        Canvas { context, size in
            let hole = CGSize(width: size.width * 0.5, height: size.width * 0.36), step = size.width * 0.72
            var y = step * 0.4
            while y < size.height {
                context.fill(Path(roundedRect: CGRect(x: (size.width - hole.width) / 2, y: y, width: hole.width, height: hole.height), cornerRadius: hole.height * 0.25), with: .color(.white.opacity(0.17)))
                y += step
            }
        }
        .background(.black.opacity(0.55)).accessibilityHidden(true)
    }
}

/// A film as a card: the year large and pale, like the number on a leader, and the title over it.
private struct ClassicCard: View {
    @Environment(\.room) private var room
    var film: Classic
    var isSeen: Bool

    var body: some View {
        HStack(spacing: 0) {
            Perforation().frame(width: px(15))
            VStack(alignment: .leading, spacing: px(3)) {
                HStack(alignment: .top) {
                    Text(numeral(film.year)).font(.gear(30)).foregroundStyle(.white.opacity(0.34))
                    Spacer(minLength: 0)
                    if isSeen { Image(systemName: "checkmark.circle.fill").font(.symbol(15)).foregroundStyle(Theme.lamp).accessibilityLabel(say("Seen|a film")) }
                }
                Spacer(minLength: 0)
                Text(film.title.said).font(.title(18)).lineLimit(3).minimumScaleFactor(0.7).layoutPriority(1)
                Text(film.director.said).font(.label(12.5)).opacity(0.72).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, px(11)).padding(.vertical, px(10)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading).foregroundStyle(.white).frame(height: px(room.isShallow ? 126 : 144))
        .background(LinearGradient(colors: [film.tint.0, film.tint.1], startPoint: .topLeading, endPoint: .bottomTrailing)).clipShape(.rect(cornerRadius: px(5))).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// One film for every evening.
private struct Tonight: View {
    @Environment(\.room) private var room
    var film: Classic

    var body: some View {
        HStack(spacing: 0) {
            Perforation().frame(width: px(20))
            VStack(alignment: .leading, spacing: px(5)) {
                Text(say("Film of the day")).font(.label(13)).foregroundStyle(Theme.lamp)
                HStack(alignment: .firstTextBaseline, spacing: px(12)) {
                    Text(film.title.said).font(.title(room.isShallow ? 26 : 32)).minimumScaleFactor(0.6).lineLimit(2)
                    Text(film.credit).font(.label(14)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(film.fame.said).font(.script(15)).opacity(0.88).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, px(18)).padding(.vertical, px(15)).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "arrow.forward").font(.symbol(18, .semibold)).foregroundStyle(Theme.lamp).padding(.trailing, px(18))
        }
        .multilineTextAlignment(.leading).foregroundStyle(.white).background(LinearGradient(colors: [film.tint.0, film.tint.1], startPoint: .leading, endPoint: .trailing)).clipShape(.rect(cornerRadius: px(6))).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// One film: what it is, why people still talk about it, and every place in the game that has learnt something from it.
struct ClassicScreen: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var film: Classic

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                // A phone that lies down is not high, so there as well the film stands beside what it teaches.
                let isBeside = room.isShallow || room.width >= px(820)
                let layout = isBeside ? AnyLayout(HStackLayout(alignment: .top, spacing: px(24))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(18)))
                layout {
                    front.frame(maxWidth: isBeside ? px(room.isShallow ? 230 : 330) : .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: px(12)) {
                        if !Crossroad.of(film.id).isEmpty { CrossroadCard(film: film).padding(.bottom, px(4)) }
                        Text(say("What to learn from it")).font(.label(16)).foregroundStyle(Theme.dim).accessibilityAddTraits(.isHeader)
                        ForEach(film.places, id: \.self) { place in if let homage = Homage.of(place) { PlaceCard(place: place, homage: homage) } }
                    }
                    .frame(maxWidth: px(700), alignment: .leading)
                }
                // An upright phone has its two buttons over the page and not beside it.
                .padding(.leading, px(room.isNarrow ? 20 : 74)).padding(.trailing, px(20)).padding(.top, px(room.isNarrow ? 62 : 20)).padding(.bottom, px(34)).frame(maxWidth: px(1160)).frame(maxWidth: .infinity)
            }
            BackButton().inCorner()
        }
        .background(LinearGradient(colors: [film.tint.0.opacity(0.75), Theme.black, Theme.black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
        .onAppear { game.sound.ambience(set: nil) }
    }

    private var front: some View {
        VStack(alignment: .leading, spacing: px(9)) {
            Text(numeral(film.year)).font(.gear(room.isShallow ? 34 : 64)).foregroundStyle(.white.opacity(0.4))
            Text(film.title.said).font(.title(room.isShallow ? 28 : 36)).fixedSize(horizontal: false, vertical: true).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader).accessibilityIdentifier("classicTitle")
            if film.otherTitle != film.title.said { Text(verbatim: film.otherTitle).font(.label(15)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            Text(say("Directed by \(film.director)")).font(.label(17)).fixedSize(horizontal: false, vertical: true)
            Text(film.fame.said).font(.script(16)).lineSpacing(px(3)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true).padding(.top, px(4))
            let isSeen = game.progress.hasSeen(film)
            QuietButton(title: isSeen ? "I have seen it" : "Mark as seen", symbol: isSeen ? "checkmark.circle.fill" : "circle") { game.change { $0.see(film, !isSeen) }; Haptics.click() }.padding(.top, px(6)).accessibilityIdentifier("seen")
        }
        .readByRemote()
    }
}

/// One thing that a film can teach, and the door to the place where one does it.
private struct PlaceCard: View {
    @Environment(Game.self) private var game
    var place: Homage.Place
    var homage: Homage

    var body: some View {
        VStack(alignment: .leading, spacing: px(9)) {
            HStack(spacing: px(8)) {
                Image(systemName: symbol).font(.symbol(14, .semibold))
                Text(kind).font(.label(14))
            }
            .foregroundStyle(place.department.map { Theme.paper($0) } ?? Theme.lamp)
            Text(homage.how.said).font(.script(15.5)).lineSpacing(px(3)).fixedSize(horizontal: false, vertical: true)
            if !homage.watch.isEmpty { WatchLine(text: homage.watch) }
            Flow(spacing: px(8)) {
                ForEach(Array(doors.enumerated()), id: \.offset) { i, door in
                    if i == 0 { ActionButton(title: door.title, symbol: door.symbol, action: door.go).accessibilityIdentifier("go.\(door.id)") } else { QuietButton(title: door.title, symbol: door.symbol, action: door.go).accessibilityIdentifier("go.\(door.id)") }
                }
            }
            .remoteRegion()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(px(16)).background(Theme.slate.opacity(0.92), in: .rect(cornerRadius: px(6))).overlay(RoundedRectangle(cornerRadius: px(6)).stroke(Theme.line))
        .accessibilityElement(children: .contain)
    }

    private var symbol: String {
        switch place {
        case let .lesson(id): Lesson.named(id)?.symbol ?? "graduationcap.fill"
        case .scene: "theatermasks.fill"
        case .day: "sun.horizon.fill"
        case .call: "phone.fill"
        case let .floor(id): FloorTask.named(id)?.symbol ?? "figure.walk"
        case .rule: "hand.raised.fill"
        case .dubbing: "mic.fill"
        }
    }

    private var kind: String {
        switch place {
        case let .lesson(id): say("Lesson: \(Role.named(Lesson.named(id)?.role ?? "").title)")
        case .scene: say("A scene to play")
        case let .day(role): say("A working day: \(Role.named(role).title)")
        case let .call(job): say("A decision in every film: \(FilmProject.Job(rawValue: job)?.title ?? "")")
        case .floor: say("A job on the set")
        case .rule: say("A rule for a film")
        case .dubbing: say("The dubbing room")
        }
    }

    private struct Door { var id: String, title: String, symbol: String, go: () -> Void }

    private var doors: [Door] {
        switch place {
        case let .lesson(id):
            guard let lesson = Lesson.named(id) else { return [] }
            return [Door(id: "lesson.\(id)", title: lesson.title, symbol: "graduationcap.fill") { game.path.append(.lesson(id)) }]
        case let .scene(id):
            guard let story = Story.all.first(where: { $0.scenes.contains { $0.id == id } }) else { return [] }
            let inside = Door(id: "inside.\(id)", title: FloorTask.inside.title, symbol: FloorTask.inside.symbol) { game.path.append(.inside(id)) }, cuts = Door(id: "cuts.\(id)", title: "Where does the film cut?", symbol: "scissors") { game.path.append(.cuts(story.id)) }
            return (story.source == nil ? [] : CallSheet.hasBothHands ? [inside, cuts] : [cuts]) + [
                Door(id: "film.\(story.id)", title: say("Film it: \(story.title)"), symbol: "film") { game.path = [.films, .film(game.begin(story).id)] },
                Door(id: "set.\(id)", title: "Walk on this set", symbol: "figure.walk") { game.path = [.sets, .floor(id)] },
            ]
        case let .day(role): return [Door(id: "day.\(role)", title: Shift.named(role)?.title ?? "", symbol: "sun.horizon.fill") { game.path.append(.shift(role)) }]
        case .call, .rule: return [Door(id: "films", title: "Make a film", symbol: "film") { game.path = [.films] }]
        case .floor(FloorTask.inside.id): return [Door(id: "sets", title: FloorTask.inside.title, symbol: "figure.walk") { game.path = [.sets, .inside(game.progress.nextInside().id)] }]
        case let .floor(id): return [Door(id: "sets", title: FloorTask.named(id)?.title ?? "Go on set", symbol: "figure.walk") { game.path = [.sets] }]
        case .dubbing: return [Door(id: "voices", title: "The dubbing room", symbol: "mic.fill") { game.path = [.voices] }]
        }
    }
}

/// What to look for the next time one sees the film.
struct WatchLine: View {
    var text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: px(8)) {
            Image(systemName: "eye").font(.symbol(13, .semibold)).foregroundStyle(Theme.lamp)
            Text(text.said).font(.label(14.5)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine).accessibilityLabel(say("Look out for: \(text)"))
    }
}

/// On the paper of a lesson or a call sheet: the film that did it first, and the door to its card.
struct HomageNote: View {
    @Environment(Game.self) private var game
    var homage: Homage

    var body: some View {
        Button { game.path.append(.classic(homage.film.id)); Haptics.click() } label: {
            HStack(alignment: .top, spacing: 0) {
                Rectangle().fill(homage.film.tint.0).frame(width: px(5))
                VStack(alignment: .leading, spacing: px(3)) {
                    HStack(alignment: .firstTextBaseline, spacing: px(8)) {
                        Text(homage.film.title.said).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                        Text(homage.film.credit).font(.label(12.5)).opacity(0.65).lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.symbol(12, .semibold)).opacity(0.5)
                    }
                    Text(homage.how.said).font(.script(14)).opacity(0.86).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, px(13)).padding(.vertical, px(10))
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).foregroundStyle(Theme.ink).background(Theme.ink.opacity(0.07), in: .rect(cornerRadius: px(4))).clipShape(.rect(cornerRadius: px(4))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityHint(say("Opens the card of the film")).accessibilityIdentifier("homage")
    }
}

/// On the dark: after the work is done, what the film did with it and what to look for in it.
struct HomageCard: View {
    var homage: Homage
    /// The words that tell what happened, or only what to watch for.
    var tells = true

    var body: some View {
        HStack(spacing: 0) {
            Perforation().frame(width: px(15))
            VStack(alignment: .leading, spacing: px(6)) {
                HStack(alignment: .firstTextBaseline, spacing: px(8)) {
                    Text(homage.film.title.said).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                    Text(homage.film.credit).font(.label(12.5)).opacity(0.65).lineLimit(1).minimumScaleFactor(0.7)
                }
                if tells { Text(homage.how.said).font(.label(14.5)).opacity(0.88).fixedSize(horizontal: false, vertical: true) }
                if !homage.watch.isEmpty { WatchLine(text: homage.watch) }
            }
            .padding(.horizontal, px(14)).padding(.vertical, px(11)).frame(maxWidth: .infinity, alignment: .leading)
        }
        // The strip of holes at the side would like to be as high as the screen.
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.white).background(LinearGradient(colors: [homage.film.tint.0, homage.film.tint.1], startPoint: .leading, endPoint: .trailing)).clipShape(.rect(cornerRadius: px(6)))
        .accessibilityElement(children: .combine).accessibilityIdentifier("homageCard")
    }
}
