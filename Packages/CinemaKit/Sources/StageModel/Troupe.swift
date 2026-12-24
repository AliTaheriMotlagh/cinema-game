import FilmScience
import Foundation
import simd

/// The company of actors: bodies, motion library and the maths that brings a performance to life.
public final class Troupe: Sendable {
    public let library: ClipLibrary
    public let rigs: [String: ActorRig]

    public init(content: URL, cast: [String]) throws {
        let library = try ClipLibrary(folder: content)
        self.library = library
        var rigs: [String: ActorRig] = [:]
        for id in Set(cast) {
            let data = try Data(contentsOf: content.appending(path: "actors/\(id).json"))
            rigs[id] = try ActorRig(manifest: JSONDecoder().decode(ActorManifest.self, from: data), clipBones: library.bones)
        }
        self.rigs = rigs
    }

    /// Poses every actor at a time. Eyelines need everybody's head first, so this works in two passes.
    public func poses(_ actors: [ActorState], performance: Performance, time: Double) -> [String: BodyPose] {
        var heads: [String: SIMD3<Float>] = [:]
        for actor in actors {
            guard let rig = rigs[actor.cast] else { continue }
            let place = performance.tracks[actor.id]?.place(at: time) ?? (actor.position, actor.facing, 0, 0, .normal)
            let isSeated = (performance.tracks[actor.id]?.posture ?? actor.posture) == .sit && place.stride == 0
            heads[actor.id] = place.position + SIMD3(0, rig.manifest.height * (isSeated ? 0.66 : 0.935), 0)
        }
        var poses: [String: BodyPose] = [:]
        for (order, actor) in actors.enumerated() {
            guard let rig = rigs[actor.cast] else { continue }
            let track = performance.tracks[actor.id]
                ?? ActorTrack(start: actor.position, facing: actor.facing, posture: actor.posture, isFemale: false)
            poses[actor.id] = pose(rig, track: track, time: time, heads: heads, own: actor.id, seed: Double(order) * 2.7 + 1)
        }
        return poses
    }

    private func pose(
        _ rig: ActorRig, track: ActorTrack, time: Double, heads: [String: SIMD3<Float>], own: String, seed: Double
    ) -> BodyPose {
        let place = track.place(at: time)
        var blends: [ActorRig.Blend] = []
        if let i = track.clips.lastIndex(where: { $0.time <= time }) ?? track.clips.indices.first {
            let cue = track.clips[i]
            let fade = Float(min(1, max(0, (time - cue.time) / 0.65)))
            if i > 0, fade < 1 {
                let old = track.clips[i - 1]
                blends.append(.init(clip: old.clip, time: time - old.time + old.offset, weight: 1 - fade))
            }
            let eased = i > 0 ? fade * fade * (3 - 2 * fade) : 1
            blends.append(.init(clip: cue.clip, time: time - cue.time + cue.offset, weight: max(eased, 0.0011)))
        }
        if place.stride > 0 {
            let clip = Self.walkClip(place.gait, female: track.isFemale)
            let speed = Double(library.clips[clip]?.speed ?? 1.1)
            // Feet advance with the ground covered, so they never skate.
            for i in blends.indices { blends[i].weight *= 1 - place.stride }
            blends.append(.init(clip: clip, time: place.walked / speed, weight: place.stride))
        }
        let look = look(track, time: time, heads: heads, own: own, seed: seed, walking: place.stride)
        return rig.pose(
            blends: blends, library: library, position: place.position, facing: place.facing, look: look,
            morphs: track.face(at: time, seed: seed)
        )
    }

    private func look(
        _ track: ActorTrack, time: Double, heads: [String: SIMD3<Float>], own: String, seed: Double, walking: Float
    ) -> ActorRig.Look? {
        guard let head = heads[own] else { return nil }
        func point(_ gaze: ActorTrack.Gaze) -> SIMD3<Float> {
            switch gaze.target {
            case let .actor(id): return heads[id] ?? head + SIMD3(0, 0, 1)
            case let .point(p): return p
            case .away:
                let side: Float = Int(gaze.time * 10 + seed).isMultiple(of: 2) ? 1 : -1
                let angle = track.place(at: time).facing + 0.5 * side
                return head + SIMD3(sin(angle), -0.22, cos(angle)) * 2
            }
        }
        guard let i = track.gazes.lastIndex(where: { $0.time <= time }) ?? track.gazes.indices.first else { return nil }
        var target = point(track.gazes[i])
        if i > 0 {
            let t = Float(min(1, (time - track.gazes[i].time) / 0.38))
            target = simd_mix(point(track.gazes[i - 1]), target, SIMD3(repeating: t * t * (3 - 2 * t)))
        }
        // Eyes hop between a partner's eyes and mouth.
        let hop = (time * 0.9 + seed).rounded(.down)
        target += SIMD3(Float(sin(hop * 7.1)) * 0.022, Float(sin(hop * 3.3)) * 0.03 - 0.01, 0)
        return .init(target: target, headWeight: 0.78 * (1 - 0.45 * walking), eyeWeight: 0.95)
    }

    static func walkClip(_ gait: ActorTrack.Gait, female: Bool) -> String {
        let prefix = female ? "f_" : "m_"
        return switch gait {
        case .slow: prefix + "walk_slow_01"
        case .normal: prefix + "walk_neutral_01"
        case .fast: prefix + "walk_fast_01"
        case .run: prefix + "run_neutral_01"
        }
    }

    /// Times at which an actor's feet hit the floor, for the foley stage.
    public func footsteps(_ track: ActorTrack) -> [Double] {
        track.moves.flatMap { move -> [Double] in
            guard let clip = library.clips[Self.walkClip(move.gait, female: track.isFemale)], clip.speed > 0 else { return [] }
            let cycle = Double(clip.frames - 1) / library.rate
            var steps: [Double] = []
            var last = -1
            for t in stride(from: move.start, to: move.end, by: 1.0 / 60) {
                let phase = track.place(at: t).walked / Double(clip.speed)
                let count = clip.strikes.reduce(0) { $0 + Int(((phase - $1) / cycle).rounded(.down)) + 1 }
                if last >= 0, count > last { steps.append(t) }
                last = count
            }
            return steps
        }
    }
}

public extension Landmarks {
    /// Where this actor falls in a camera's frame. Nil when behind the camera.
    func framed(by camera: CameraState) -> FrameSubject? {
        let geometry = CameraGeometry(camera)
        guard let top = geometry.project(headTop), let chin = geometry.project(chin), let eyes = geometry.project(eyes) else {
            return nil
        }
        let feet = geometry.project(feet)?.frame ?? SIMD2(eyes.frame.x, 9)
        let right = camera.orientation.act(SIMD3<Float>(1, 0, 0))
        return FrameSubject(
            headTop: top.frame, chin: chin.frame, eyes: eyes.frame, feet: feet,
            gaze: Double(simd_dot(facing, right)), distance: eyes.depth
        )
    }
}
