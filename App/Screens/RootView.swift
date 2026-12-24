import StudioCore
import SwiftUI

/// Shows one screen at a time. The stage is heavy, so nothing waits behind the screen in front.
struct RootView: View {
    @Environment(Game.self) private var game

    var body: some View {
        @Bindable var game = game
        ZStack {
            Theme.black.ignoresSafeArea()
            screen.id(game.path).transition(.opacity)
        }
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
        case let .lesson(id): if let lesson = Lesson.named(id) { LessonScreen(lesson: lesson) }
        case .films: FilmsScreen()
        case let .film(id): if game.film(id) != nil { FilmScreen(id: id) }
        case let .job(id, job): if let film = game.film(id) { JobScreen(film: film, job: job) }
        case let .premiere(id): if let film = game.film(id) { PremiereScreen(film: film) }
        }
    }

    /// Lets tests and screenshots open a lesson directly.
    private func openRequestedScreen() {
        let arguments = ProcessInfo.processInfo.arguments
        if let i = arguments.firstIndex(of: "-openLesson"), i + 1 < arguments.count, Lesson.named(arguments[i + 1]) != nil {
            game.setName("Ada Reel")
            game.path = [.career, .lesson(arguments[i + 1])]
        }
        if let i = arguments.firstIndex(of: "-openFilm"), i + 1 < arguments.count {
            game.setName("Ada Reel")
            let film = game.newFilm(.named(arguments[i + 1]))
            game.path = [.films, .film(film.id)]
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
