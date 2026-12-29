import QuartzCore
import SoundLab
import StudioCore

/// Runs the sound of a film and its time together. Nothing starts before the stage has shown the scene, and nothing
/// runs on while the picture hangs.
@MainActor
final class Playhead {
    private enum Phase { case still, waiting(pictures: Int, looks: Int), running }

    private let sound: SoundStage
    private var clock = FilmClock()
    private var film: SoundStage.Programme?
    private var phase = Phase.still

    init(sound: SoundStage) { self.sound = sound }

    /// Gets ready to play from a moment. The first picture starts it, unless the scene is on the screen already.
    func start(_ film: SoundStage.Programme?, from time: Double, isShowing: Bool = false) {
        self.film = film
        clock.start(at: time, wall: CACurrentMediaTime())
        if isShowing { roll(); return }
        sound.stopProgramme()
        phase = .waiting(pictures: 0, looks: 0)
    }

    func stop() {
        if case .running = phase { sound.stopProgramme() }
        phase = .still
    }

    /// The stage asks at the beginning of every picture. When it asks again, the one before has been drawn.
    func picture() -> Double {
        if case let .waiting(pictures, looks) = phase {
            if pictures > 0 { roll() } else { phase = .waiting(pictures: 1, looks: looks) }
        }
        return look()
    }

    /// Everybody else asks between the pictures.
    func tick() -> Double {
        if case let .waiting(pictures, looks) = phase {
            // Nobody draws: something lies over the stage. The film does not wait for ever.
            if looks > 60 { roll() } else { phase = .waiting(pictures: pictures, looks: looks + 1) }
        }
        return look()
    }

    private func look() -> Double {
        guard case .running = phase else { return clock.time }
        if clock.look(wall: CACurrentMediaTime(), heard: sound.programmeTime) {
            LaunchPlan.log(String(format: "the picture hung, the film goes on at %.2f s", clock.time))
            roll()
        }
        return clock.time
    }

    /// Sound and time set off together.
    private func roll() {
        if let film { sound.start(film, from: clock.time) }
        clock.start(at: clock.time, wall: CACurrentMediaTime())
        phase = .running
    }
}
