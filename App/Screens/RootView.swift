import StudioCore
import SwiftUI
import Wording

/// Shows one screen at a time. The stage is heavy, so nothing waits behind the screen in front.
struct RootView: View {
    @Environment(Game.self) private var game

    var body: some View {
        @Bindable var game = game
        GeometryReader { geometry in
            ZStack {
                Theme.black.ignoresSafeArea()
                screen.id(game.path).transition(.opacity)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .environment(\.room, geometry.size)
            .environment(\.wings, max(0, min(geometry.safeAreaInsets.leading, geometry.safeAreaInsets.trailing) - px(22)))
        }
        .safeAreaPadding(.all, Device.margin)
        .background(Theme.black.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.28), value: game.path)
        .foregroundStyle(.white)
        .id(game.language)
        .environment(\.locale, game.language.locale)
        .reads()
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .alert(say("Something went wrong"), isPresented: Binding(get: { game.problem != nil }, set: { if !$0 { game.problem = nil } })) {
            Button(say("OK")) {}
        } message: { Text(game.problem ?? "") }
        .staysAwake(isOnSet)
        .onLeave(perform: game.path.isEmpty ? nil : { game.path.removeLast() })
        .task { openRequestedScreen() }
    }

    private var isOnSet: Bool {
        switch game.path.last {
        case .lesson, .shift, .job, .dub, .premiere, .voice, .menu, .floor, .inside, .cameras, .cuts: true
        default: false
        }
    }

    @ViewBuilder private var screen: some View {
        switch game.path.last {
        case nil: TitleScreen()
        case .career: CareerScreen()
        case let .role(id): RoleScreen(role: .named(id))
        case let .lesson(id): if let lesson = Lesson.named(id) { LessonScreen(lesson: lesson, isBriefed: game.skipsBriefs) }
        case let .shift(id): if let shift = Shift.named(id) { ShiftScreen(shift: shift) }
        case .films: FilmsScreen()
        case let .film(id): if game.film(id) != nil { FilmScreen(id: id) }
        case let .job(id, job): if let film = game.film(id) { JobScreen(film: film, job: job) }
        case let .dub(id): if let film = game.film(id) { JobScreen(film: film, job: .sound, page: .dub) }
        case let .call(id, job): if game.film(id) != nil { CallScreen(film: id, job: job) }
        case let .premiere(id): if let film = game.film(id) { PremiereScreen(film: film) }
        case let .cuts(id): CutGameScreen(story: .named(id))
        case let .crossroads(id): if let film = Classic.named(id) { CrossroadScreen(film: film).id(id) }
        case let .script(id): if let film = game.film(id), film.isOwn { ScriptScreen(film: film) }
        case let .page(id, scene): if let film = game.film(id), film.isOwn { PageScreen(film: film, scene: scene) }
        case let .location(id, key): if let film = game.film(id), let place = film.own?.locations?.first(where: { $0.key == key }) { LocationScreen(film: id, place: place) }
        case let .plan(id): if let film = game.film(id) { PlanScreen(film: film) }
        case let .cameras(id): if let film = game.film(id) { CameraTestScreen(film: film) }
        case .house: HouseScreen()
        case let .item(id): if let item = Equipment.named(id) { ItemScreen(item: item) }
        case let .assembly(id, model): if let item = Equipment.named(id) { AssemblyScreen(item: item, model: model) }
        case let .rental(quiz): RentalScreen(quiz: quiz)
        case let .menu(id): MenuScreen(menu: .named(id))
        case .sets: SetsScreen()
        case let .floor(scene): FloorScreen(scene: .named(scene), game: game)
        case let .inside(scene): FloorScreen(scene: .named(scene), game: game, job: .inside)
        case .voices: VoicesScreen()
        case let .voice(quiz): VoiceScreen(quiz: quiz)
        case .classics: ClassicsScreen()
        case let .classic(id): if let film = Classic.named(id) { ClassicScreen(film: film) }
        case .notices: NoticesScreen()
        }
    }

    /// Lets tests and screenshots start on any screen. See LaunchPlan.
    private func openRequestedScreen() {
        let plan = LaunchPlan.current
        if let tour = plan.tour {
            Task { await Tour.run(game, tour) }
            return
        }
        guard plan.goesSomewhere else { return }
        game.setName("Ada Reel")
        if let id = plan.lesson, let lesson = Lesson.named(id) {
            game.path = [.career, .role(lesson.role), .lesson(id)]
        } else if let role = plan.shift {
            game.path = [.career, .role(role), .shift(role)]
        } else if let role = plan.role {
            game.path = [.career, .role(role)]
        } else if let story = plan.film {
            let film = game.newFilm(.named(story))
            game.path = [.films, .film(film.id)]
            if plan.opensDub { game.path.append(.dub(film.id)) } else if let job = plan.job { game.path.append(.job(film.id, job)) } else if plan.opensCameras { game.path.append(.cameras(film.id)) } else if plan.opensPremiere { game.path.append(.premiere(film.id)) }
        } else if let story = plan.cuts {
            game.path = [.films, .cuts(story)]
        } else if plan.opensOwnPlan {
            let id = game.newFilm(.blank(title: "")).id
            game.rewrite(id, as: .example())
            game.path = [.films, .film(id), .plan(id)]
        } else if let id = plan.item {
            game.path = [.house, .item(id)]
        } else if let id = plan.assembly {
            game.path = [.house, .item(id), .assembly(id, Equipment.named(id)?.models.first?.id ?? "")]
        } else if let quiz = plan.rental {
            game.path = [.house, .rental(quiz)]
        } else if let id = plan.menu {
            game.path = [.house, .item("camera"), .menu(id)]
        } else if let scene = plan.floor {
            game.path = [.sets, .floor(scene)]
        } else if let scene = plan.inside {
            game.path = [.sets, .inside(scene)]
        } else if plan.opensSets {
            game.path = [.sets]
        } else if let quiz = plan.voice {
            game.path = [.voices, .voice(quiz)]
        } else if plan.opensVoices {
            game.path = [.voices]
        } else if plan.opensHouse {
            game.path = [.house]
        } else if let film = plan.crossroads {
            game.path = [.classics, .crossroads(film)]
        } else if plan.opensClassics {
            game.path = [.classics]
        } else if plan.opensCareer {
            game.path = [.career]
        } else if plan.opensFilms {
            game.path = [.films]
        }
    }
}

/// A list that finds its place again: whoever comes back from one of its pages stands where they left.
struct Returning<List: View>: View {
    @Environment(Game.self) private var game
    /// Which entry of the list leads to that page.
    var entry: (Route) -> String?
    @ViewBuilder var list: List

    var body: some View {
        ScrollViewReader { place in
            list.onAppear { if let past = game.marks[game.path], let here = entry(past) { place.scrollTo(here, anchor: .center) } }
        }
    }
}

/// Leaves a screen.
struct BackButton: View {
    @Environment(Game.self) private var game
    @Environment(\.isCovered) private var isCovered
    var symbol = "chevron.backward"

    var body: some View {
        // Under a brief or a review there is a second way out on top of this one. A player who does not see the screen would
        // find both of them, so this one leaves nothing behind but its place.
        if isCovered {
            Color.clear.frame(width: px(44), height: px(44)).accessibilityHidden(true)
        } else {
            MonitorButton(symbol: symbol, label: "Back") { if !game.path.isEmpty { game.path.removeLast() } }.accessibilityIdentifier("back").comesLast()
        }
    }
}

/// From deep inside the studio straight back to the title. At one's work there is only the way out of it.
private struct HomeButton: View {
    @Environment(Game.self) private var game
    @Environment(\.isCovered) private var isCovered

    var body: some View {
        if game.path.count > 1, !isCovered { MonitorButton(symbol: "house.fill", label: "Back to the title") { game.path = [] }.accessibilityIdentifier("home").comesLast() }
    }
}

extension View {
    /// The way out stands in the corner of the glass, not in the corner of the safe area.
    func inCorner() -> some View { modifier(Corner()) }
}

extension BackButton {
    /// - Parameter isOverWords: The page begins right below the way back, so the way home stands beside it.
    func inCorner(isOverWords: Bool = false) -> some View { InCorner(back: self, isOverWords: isOverWords) }

    private struct InCorner: View {
        @Environment(\.room) private var room
        var back: BackButton
        var isOverWords: Bool

        var body: some View {
            // Beside a page there is room below the way back. On a narrow screen the page begins below both of them, and a
            // phone that lies down has them in its margin.
            let layout = room.isNarrow || isOverWords && !room.isShallow ? AnyLayout(HStackLayout(spacing: px(8))) : AnyLayout(VStackLayout(spacing: px(8)))
            layout {
                back
                if back.symbol == "chevron.backward" { HomeButton() }
            }
            .modifier(Corner())
        }
    }
}

extension View {
    /// Stands at the foot of a long page and stays in sight. The page goes out in the dark before it gets there, so that
    /// nothing has to be read round a button.
    func atTheFoot() -> some View {
        padding(.top, px(22)).padding(.bottom, px(12)).padding(.horizontal, px(20)).frame(maxWidth: .infinity)
            .background { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.95), location: 0.24)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }
            .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

private struct Corner: ViewModifier {
    @Environment(\.wings) private var wings
    func body(content: Content) -> some View { content.padding(.top, px(12)).padding(.leading, wings > 0 ? -wings : px(16)) }
}

extension View {
    /// For words, papers and lists: they begin where the language of the game begins.
    func reads() -> some View { environment(\.layoutDirection, Wording.language.isRightToLeft ? .rightToLeft : .leftToRight) }
    /// For anything that has a left and a right of its own, like a set, a lens ring or a piece of film. A camera does not
    /// turn round because its operator reads the other way.
    func keepsItsSides() -> some View { environment(\.layoutDirection, .leftToRight) }
}

/// A remote starts on the first thing it can reach, which would be the way out or a hint that costs points. So those
/// come a moment later than the rest, and take the highlight only where there is nothing else.
struct LastChoice: ViewModifier {
    #if os(tvOS)
    @Environment(\.isEnabled) private var isEnabled
    @State private var isAwake = false

    func body(content: Content) -> some View {
        content.disabled(!isAwake).task(id: isEnabled) {
            isAwake = false
            // In small steps: while a set is being built the clock runs on, but the highlight cannot move.
            for _ in 0 ..< 14 { try? await Task.sleep(for: .milliseconds(50)) }
            if !Task.isCancelled { isAwake = true }
        }
    }
    #else
    func body(content: Content) -> some View { content }
    #endif
}

/// Where a remote begins. What matters most may lie in the middle of a screen, and the highlight would start at an edge.
private struct FirstChoice: ViewModifier {
    var isOn: Bool
    #if os(tvOS)
    @FocusState private var isLit: Bool

    func body(content: Content) -> some View {
        content.focused($isLit).task {
            // The screen before this one is still fading, and holds on to the highlight for a moment.
            for _ in 0 ..< 8 where isOn && !isLit { try? await Task.sleep(for: .milliseconds(80)); isLit = true }
        }
    }
    #else
    func body(content: Content) -> some View { content }
    #endif
}

extension View {
    /// Keeps a remote from starting on something the player seldom wants first.
    func comesLast() -> some View { modifier(LastChoice()) }
    /// Lets a remote start here.
    func comesFirst(_ isOn: Bool = true) -> some View { modifier(FirstChoice(isOn: isOn)) }
}
