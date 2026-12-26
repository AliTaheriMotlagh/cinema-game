import Foundation
import simd
import StageModel

/// A take that is in the can: what everybody did in it, and through whose eyes it was seen.
public struct FloorPrint: Sendable {
    enum Eyes: Sendable {
        /// The company covers the scene from every side.
        case crew
        /// Every place that somebody with a finder gave the camera, in the order in which it was shot.
        case setups([Tracking])
        /// One picture from the first word to the last, by whoever had the camera on the shoulder.
        case shoulder(CameraTake, AutoCrew.Angle)
    }

    public var take: ActedTake
    var eyes: Eyes
    /// The lamps that burned, when somebody set one of them by hand.
    var lamps: [FilmLight]?

    /// The places of the camera that somebody chose, as an editor calls them.
    public var angles: [AutoCrew.Angle] {
        switch eyes {
        case .crew: []
        case let .setups(all): all.map(\.angle)
        case let .shoulder(_, angle): [angle]
        }
    }

    /// The jobs of a film that were done with it.
    public var jobs: Set<FilmProject.Job> {
        let light: Set<FilmProject.Job> = lamps == nil ? [] : [.lighting]
        return switch eyes {
        case .crew: light
        case .setups: light.union([.direction, .camera])
        case .shoulder: light.union([.camera])
        }
    }
}

/// What a camera did, on the clock of the floor.
struct Negative: Sendable {
    private var frames: [(time: Double, camera: CameraState)] = []

    mutating func expose(_ camera: CameraState, at time: Double) { frames.append((time, camera)) }

    /// A piece of it, with a clock of its own.
    func take(from start: Double, to end: Double) -> CameraTake? {
        guard var before = frames.first else { return nil }
        var out: CameraTake?, next = 0
        for i in 0 ... max(1, Int(((end - start) * CameraTake.sampleRate).rounded(.up))) {
            let time = start + Double(i) / CameraTake.sampleRate
            while next < frames.count, frames[next].time <= time {
                before = frames[next]
                next += 1
            }
            var camera = before.camera
            // Between two moments the hand was between two places.
            if next < frames.count, frames[next].time - before.time > 1e-4 {
                let after = frames[next].camera, share = Float(min(1, max(0, (time - before.time) / (frames[next].time - before.time))))
                camera.position += (after.position - camera.position) * share
                camera.yaw += Walker.difference(camera.yaw, after.yaw) * share
                camera.pitch += (after.pitch - camera.pitch) * share
                camera.focusDistance += (after.focusDistance - camera.focusDistance) * Double(share)
            }
            if out == nil { out = CameraTake(base: camera) }
            out?.record(camera)
        }
        return out
    }
}

extension Tracking {
    /// What this setup sees of a whole performance: legs that stand still, and a head that turns after the faces with a calm hand.
    func shoot(_ performance: Performance, stock: CameraState, people: (Double) -> People) -> CameraTake? {
        guard var camera = aimed(stock, people(0)) else { return nil }
        var take = CameraTake(base: camera)
        let step = 1 / CameraTake.sampleRate, count = Int((performance.duration * CameraTake.sampleRate).rounded(.up))
        var wanted = camera, spin = SIMD2<Float>.zero
        for i in 0 ... count {
            // Ten readings a second are enough, because the hand smooths them.
            if i.isMultiple(of: 3), let aim = aimed(stock, people(Double(i) * step)) { wanted = aim }
            let gap = SIMD2(Walker.difference(camera.yaw, wanted.yaw), wanted.pitch - camera.pitch), dt = Float(step)
            let force: SIMD2<Float> = gap * 14 - spin * 7.5
            spin += force * dt
            camera.yaw += spin.x * dt
            camera.pitch += spin.y * dt
            camera.focusDistance += (wanted.focusDistance - camera.focusDistance) * 0.12
            take.record(camera)
        }
        return take
    }
}

public extension CrewCall {
    /// The scene with this take in it, cut together from the pictures that belong to it. In a film the company adds the
    /// angles that one picture from beginning to end leaves out.
    func assemble(_ print: FloorPrint, into work: SceneWork, isForFilm: Bool = false) -> SceneWork {
        var out = print.take.work(from: work)
        if let lamps = print.lamps { (out.state.lights, out.isLitByPlayer) = (lamps, true) }
        guard let play = out.performance else { return out }
        let step = 0.1, count = Int((play.duration / step).rounded(.up)) + 1, state = out.state
        let all = (0 ... count).map { people(state, play, at: Double($0) * step) }
        let seen: (Double) -> People = { time in all[min(count, max(0, Int((time / step).rounded())))] }
        switch print.eyes {
        case .crew: cover(&out)
        case let .setups(setups):
            for (i, setup) in setups.enumerated() {
                guard let take = setup.shoot(play, stock: work.state.camera, people: seen) else { continue }
                out.shots.append(Shot(id: "directed.\(i + 1)", name: setup.angle.name, angle: setup.angle, take: take, isPlayers: true))
            }
        case let .shoulder(take, angle):
            let mine = Shot(id: "shoulder", name: angle.name, angle: angle, take: take, isPlayers: true)
            guard isForFilm else {
                out.shots = [mine]
                out.cuts = [Cut(time: out.range.lowerBound, shot: mine.id)]
                return out
            }
            cover(&out)
            out.shots.removeAll { $0.angle == angle }
            out.shots.insert(mine, at: 0)
        }
        guard !out.shots.isEmpty else { return out }
        out.cuts = AutoCrew.edit(out, people: seen)
        return out
    }
}
