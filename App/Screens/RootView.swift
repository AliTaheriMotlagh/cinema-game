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
            .overlay(alignment: .bottom) { ProbeLabel() }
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
        case .lesson, .shift, .job, .premiere: true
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
        case let .call(id, job): if game.film(id) != nil { CallScreen(film: id, job: job) }
        case let .premiere(id): if let film = game.film(id) { PremiereScreen(film: film) }
        case let .script(id): if let film = game.film(id), film.isOwn { ScriptScreen(film: film) }
        case let .page(id, scene): if let film = game.film(id), film.isOwn { PageScreen(film: film, scene: scene) }
        case let .location(id, key): if let film = game.film(id), let place = film.own?.locations?.first(where: { $0.key == key }) { LocationScreen(film: id, place: place) }
        case let .plan(id): if let film = game.film(id) { PlanScreen(film: film) }
        case .notices: NoticesScreen()
        }
    }

    /// Lets tests and screenshots start on any screen. See LaunchPlan.
    private func openRequestedScreen() {
        let plan = LaunchPlan.current
        if plan.tours {
            Task { await Tour.run(game, plan) }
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
            if let job = plan.job { game.path.append(.job(film.id, job)) } else if plan.opensPremiere { game.path.append(.premiere(film.id)) }
        } else if plan.opensOwnPlan {
            let id = game.newFilm(.blank(title: "")).id
            game.rewrite(id, as: .example())
            game.path = [.films, .film(id), .plan(id)]
        } else if plan.opensCareer {
            game.path = [.career]
        } else if plan.opensFilms {
            game.path = [.films]
        }
    }
}

/// Which of several ways to build the way out is tried. Only on the branch "probe".
@Observable @MainActor
final class Probe {
    static let variant = Int(UserDefaults.standard.string(forKey: "variant") ?? "0") ?? 0
    static let shared = Probe()
    static var presses = 0 { didSet { shared.presses = presses } }
    var presses = 0
    var downs = 0
    var touch = "no touch"
}

struct ProbeLabel: View {
    @Environment(Game.self) private var game
    var body: some View {
        Text(verbatim: "depth \(game.path.count) presses \(Probe.shared.presses) downs \(Probe.shared.downs) \(Probe.shared.touch)").font(.system(size: 7)).accessibilityIdentifier("probe")
            .allowsHitTesting(false)
            #if os(iOS)
            .background { if UserDefaults.standard.string(forKey: "spy") != nil { SpyView().allowsHitTesting(false) } }
            #endif
    }
}

#if os(iOS)
import UIKit

/// Watches every finger on the window without taking part, and says which view it met and who else was listening.
private struct SpyView: UIViewRepresentable {
    final class Holder: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, !(window.gestureRecognizers ?? []).contains(where: { $0 is Spy }) else { return }
            let spy = Spy()
            spy.delegate = spy
            spy.cancelsTouchesInView = false
            spy.delaysTouchesEnded = false
            window.addGestureRecognizer(spy)
        }
    }

    func makeUIView(context _: Context) -> Holder { Holder() }
    func updateUIView(_: Holder, context _: Context) {}
}

private final class Spy: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var note = "", others: [UIGestureRecognizer] = []
    func gestureRecognizer(_: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith _: UIGestureRecognizer) -> Bool { true }

    private func short(_ thing: Any) -> String { String(String(describing: type(of: thing)).prefix(34)) }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = touches.first, let window = view as? UIWindow else { return }
        let at = touch.location(in: window)
        var chain: [String] = [], next = touch.view
        while let one = next, chain.count < 4 { chain.append(short(one)); next = one.superview }
        others = touch.gestureRecognizers ?? []
        note = "at \(Int(at.x)),\(Int(at.y)) of \(Int(window.bounds.width)) on \(chain.joined(separator: "<")) hears \(Set(others.map(short)).sorted().joined(separator: "+"))"
        Probe.shared.touch = note
    }

    override func touchesEnded(_: Set<UITouch>, with _: UIEvent) { finish("up") }
    override func touchesCancelled(_: Set<UITouch>, with _: UIEvent) { finish("cancelled") }

    private func finish(_ how: String) {
        let states = others.filter { !($0 is Spy) }.map { "\(short($0).prefix(18)):\($0.state.rawValue)" }.joined(separator: " ")
        Probe.shared.touch = "\(how) \(note) states \(states)"
        state = .failed
    }
}
#endif

/// Leaves a screen.
struct BackButton: View {
    @Environment(Game.self) private var game
    @Environment(\.isCovered) private var isCovered
    var symbol = "chevron.backward"

    private func act() {
        Probe.presses += 1
        if !game.path.isEmpty { game.path.removeLast() }
    }

    var body: some View {
        if Probe.variant == 1, isCovered {
            Color.clear.frame(width: px(44), height: px(44)).accessibilityHidden(true)
        } else if Probe.variant == 2 {
            Button(action: act) { Image(systemName: symbol).frame(width: px(44), height: px(44)).background(.gray, in: .circle) }.buttonStyle(.plain).accessibilityIdentifier("back")
        } else if Probe.variant == 3 {
            Image(systemName: symbol).frame(width: px(44), height: px(44)).background(.gray, in: .circle).onTapGesture(perform: act).accessibilityIdentifier("back")
        } else {
            MonitorButton(symbol: symbol, label: "Back", action: act).accessibilityIdentifier("back").comesLast()
        }
    }
}

extension View {
    /// The way out stands in the corner of the glass, not in the corner of the safe area.
    func inCorner() -> some View { modifier(Corner()) }
}

private struct Corner: ViewModifier {
    @Environment(\.wings) private var wings
    func body(content: Content) -> some View { content.padding(.top, px(12)).padding(.leading, wings > 0 && Probe.variant != 4 ? -wings : px(16)) }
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

extension View {
    /// Keeps a remote from starting on something the player seldom wants first.
    func comesLast() -> some View { modifier(LastChoice()) }
}
