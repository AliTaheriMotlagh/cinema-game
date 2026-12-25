import FilmScience
import Foundation
import simd
import StageModel

/// What a night, a lunch break or a helpful colleague does to a set that was ready.
///
/// The player finds the set as somebody left it, with every tool that can mend it in reach, and has to see for themselves
/// what is wrong.
public enum Mishap: Hashable, Sendable {
    /// Somebody leaned on the camera.
    case bumped
    /// A second team borrowed the camera, and gave it back with other settings.
    case glass, iris, filter
    /// A lamp was moved, turned down, or has died.
    case lampMoved, lampDimmed, lampOut
    /// The actors drifted off their marks.
    case drifted
    /// Whatever the lesson's own work had put right is gone: paint, props, dye, powder, grade, key, weather, hour.
    case undone

    func strike(_ now: inout Setup, before: Setup) {
        switch self {
        case .bumped:
            let side = SIMD3(cos(now.camera.yaw), 0, -sin(now.camera.yaw))
            now.camera.position += side * 0.38 + SIMD3(0, -0.12, 0)
            now.camera.yaw += 0.12
            now.camera.pitch -= 0.1
        case .glass:
            let set = now.camera.family.focalLengths, here = now.camera.focalLength
            now.camera.focalLength = set.last { $0 < here * 0.62 } ?? set.first ?? here
        case .iris:
            now.camera.exposure.tStop = min(now.camera.exposure.tStop * 2.8, 16)
        case .filter:
            now.camera.exposure.neutralDensity = max(0, now.camera.exposure.neutralDensity - 4)
        case .lampMoved: lamp(&now) { light, heart in
                // Round by a third of a circle, and lower.
                let from = light.position - heart, turn = simd_quatf(angle: 1.1, axis: SIMD3(0, 1, 0))
                light.position = heart + turn.act(from)
                light.position.y = max(1.1, light.position.y - 0.7)
                light.aim(at: heart)
            }
        case .lampDimmed: lamp(&now) { light, _ in light.dimmer *= 0.2 }
        case .lampOut: lamp(&now) { light, _ in light.isOn = false }
        case .drifted:
            for i in now.state.actors.indices { now.state.actors[i].position.x += i == 0 ? -0.75 : 0.75 }
        case .undone:
            // The camera and the lamps stay as they are: this is about everything in front of them.
            let camera = now.camera, lights = now.state.lights, grip = now.state.grip
            now = before
            (now.camera, now.state.lights, now.state.grip) = (camera, lights, grip)
        }
    }

    private func lamp(_ now: inout Setup, _ change: (inout FilmLight, SIMD3<Float>) -> Void) {
        guard let i = now.state.lights.firstIndex(where: \.isOn) ?? now.state.lights.indices.first else { return }
        let actor = now.state.actors.first?.position ?? .zero
        change(&now.state.lights[i], actor + SIMD3(0, 1.5, 0))
    }
}

public extension StageLesson {
    /// The same set and the same goals. It was right, and then this happened.
    func after(_ mishaps: [Mishap]) -> StageLesson {
        guard !mishaps.isEmpty else { return self }
        var lesson = self
        let prepare = prepare, solve = solve
        lesson.prepare = { setup, people in
            prepare(&setup, people)
            let before = setup
            solve(&setup, people)
            for mishap in mishaps { mishap.strike(&setup, before: before) }
        }
        return lesson
    }
}

public extension Work {
    /// The lesson behind this piece of work, in the state in which the player finds it today.
    var task: Lesson? {
        guard var lesson = Lesson.named(lesson) else { return nil }
        if case let .stage(stage) = lesson.activity { lesson.activity = .stage(stage.after(mishaps)) }
        return lesson
    }
}
