import StudioCore
import SwiftUI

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
        }
        .safeAreaPadding(.all, Device.margin)
        .background(Theme.black.ignoresSafeArea())
        .animation(.easeInOut(duration: 0.28), value: game.path)
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .alert("Something went wrong", isPresented: Binding(get: { game.problem != nil }, set: { if !$0 { game.problem = nil } })) {
            Button("OK") {}
        } message: { Text(game.problem ?? "") }
        .onLeave(perform: game.path.isEmpty ? nil : { game.path.removeLast() })
        .task { openRequestedScreen() }
    }

    @ViewBuilder private var screen: some View {
        switch game.path.last {
        case nil: TitleScreen()
        case .career: CareerScreen()
        case let .role(id): RoleScreen(role: .named(id))
        case let .lesson(id): if let lesson = Lesson.named(id) { LessonScreen(lesson: lesson, isBriefed: game.skipsBriefs) }
        case .films: FilmsScreen()
        case let .film(id): if game.film(id) != nil { FilmScreen(id: id) }
        case let .job(id, job): if let film = game.film(id) { JobScreen(film: film, job: job) }
        case let .premiere(id): if let film = game.film(id) { PremiereScreen(film: film) }
        case .notices: NoticesScreen()
        }
    }

    /// Lets tests and screenshots start on any screen. See LaunchPlan.
    private func openRequestedScreen() {
        let plan = LaunchPlan.current
        if plan.tours {
            Task { await Tour.run(game, isFull: plan.toursFully) }
            return
        }
        guard plan.goesSomewhere else { return }
        game.setName("Ada Reel")
        if let id = plan.lesson, let lesson = Lesson.named(id) {
            game.path = [.career, .role(lesson.role), .lesson(id)]
        } else if let role = plan.role {
            game.path = [.career, .role(role)]
        } else if let story = plan.film {
            let film = game.newFilm(.named(story))
            game.path = [.films, .film(film.id)]
            if let job = plan.job { game.path.append(.job(film.id, job)) } else if plan.opensPremiere { game.path.append(.premiere(film.id)) }
        } else if plan.opensCareer {
            game.path = [.career]
        } else if plan.opensFilms {
            game.path = [.films]
        }
    }
}

/// Leaves a screen.
struct BackButton: View {
    @Environment(Game.self) private var game
    var symbol = "chevron.left"
    var body: some View {
        MonitorButton(symbol: symbol, label: "Back") { if !game.path.isEmpty { game.path.removeLast() } }.accessibilityIdentifier("back")
    }
}
