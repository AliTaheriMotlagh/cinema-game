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
        // Whoever has a second face may show it at any time.
        for id in cast.reduce(into: Set<String>(), { $0.formUnion(Act.all(of: $1)) }) {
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
            let stance = performance.tracks[actor.id]?.stance(at: time) ?? actor.posture, isSeated = stance == .sit && place.stride == 0
            let isLow = place.stride == 0 && performance.tracks[actor.id]?.clips.last { $0.time <= time }?.clip.contains("crouch") == true
            heads[actor.id] = stance == .lie ? place.position - SIMD3(sin(place.facing), 0, cos(place.facing)) * (rig.manifest.height * 0.935) : place.position + SIMD3(0, rig.manifest.height * (isSeated ? 0.66 : isLow ? 0.6 : 0.935), 0)
        }
        var poses: [String: BodyPose] = [:]
        for (order, actor) in actors.enumerated() {
            guard let rig = rigs[actor.cast] else { continue }
            let track = performance.tracks[actor.id]
                ?? ActorTrack(start: actor.position, facing: actor.facing, posture: actor.posture, isFemale: false)
            // Another face may hold something, and then it has a bone more.
            let turned = track.changes?.last { $0.time <= time }, before = track.changes?.last { $0.time <= (turned?.time ?? 0) && $0 != turned }?.cast ?? actor.cast
            let now = turned.flatMap { rigs[$0.cast] } ?? rig, had = rigs[before]?.manifest.carries != nil, has = now.manifest.carries != nil
            let x = turned.map { $0.time > 0 ? Float(min(1, max(0, (time - $0.time) / 0.3))) : 1 } ?? 1, closed = had == has ? (has ? 1 : 0) : has ? x * x * (3 - 2 * x) : 1 - x * x * (3 - 2 * x)
            poses[actor.id] = pose(now, track: track, time: time, heads: heads, own: actor.id, seed: Double(order) * 2.7 + 1, grip: closed)
            poses[actor.id]?.cast = turned?.cast
        }
        return poses
    }

    private func pose(
        _ rig: ActorRig, track: ActorTrack, time: Double, heads: [String: SIMD3<Float>], own: String, seed: Double, grip: Float
    ) -> BodyPose {
        let place = track.place(at: time)
        var blends: [ActorRig.Blend] = [], footing: Footing?
        if let i = track.clips.lastIndex(where: { $0.time <= time }) ?? track.clips.indices.first {
            let cue = track.clips[i]
            let fade = Float(min(1, max(0, (time - cue.time) / (cue.fade ?? 0.65))))
            if i > 0, fade < 1 {
                let old = track.clips[i - 1]
                blends.append(.init(clip: old.clip, time: time - old.time + old.offset, weight: 1 - fade))
            }
            let eased = i > 0 ? fade * fade * (3 - 2 * fade) : 1
            blends.append(.init(clip: cue.clip, time: time - cue.time + cue.offset, weight: max(eased, 0.0011)))
        }
        if let step = track.step(at: time) {
            if place.stride > 0 {
                for i in blends.indices { blends[i].weight *= 1 - place.stride }
                blends += legs(step, female: track.isFemale, manner: track.manner, weight: place.stride)
            }
        } else if place.stride > 0 {
            let clip = Self.walkClip(place.gait, female: track.isFemale)
            let speed = Double(library.clips[clip]?.speed ?? 1.1)
            if let move = track.move(at: time), let climb = move.climb {
                let gait = library.gait(clip), length = gait.cycle * gait.speed / 2, weight = place.stride * climb.stride(at: place.walked, length: length)
                for i in blends.indices { blends[i].weight *= 1 - weight }
                blends.append(.init(clip: clip, time: gait.left + climb.steps(at: place.walked, length: length) / 2 * gait.cycle, weight: weight))
                footing = Self.footing(move, climb, rig, treads: track.treads ?? [], gone: place.walked, length: length, weight: place.stride * climb.share(at: place.walked))
            } else {
                // Feet advance with the ground covered, so they never skate.
                for i in blends.indices { blends[i].weight *= 1 - place.stride }
                blends.append(.init(clip: clip, time: place.walked / speed, weight: place.stride))
            }
        }
        // Whoever lies there does not shift from one leg to the other, and looks at nobody.
        let lies = track.stance(at: time) == .lie
        if lies { for i in blends.indices { blends[i].time = track.clips.first?.offset ?? 0 } }
        let look = lies ? nil : look(track, time: time, heads: heads, own: own, seed: seed, walking: place.stride)
        let gestures = (track.gestures ?? []).filter { time > $0.time && time < $0.time + $0.duration }.map {
            ActorRig.Blend(clip: $0.clip, time: time - $0.time + $0.offset, weight: $0.weight(at: time))
        }
        return rig.pose(
            blends: blends, over: gestures, library: library, position: place.position, facing: place.facing, lean: lies ? 0 : track.lean(at: time) * (1 - place.stride), lies: lies, look: look,
            reaches: grasps(track, time: time, position: place.position, facing: place.facing, lies: lies), grip: grip, treads: lies ? [] : track.treads ?? [], footing: footing, morphs: track.face(at: time, seed: seed)
        )
    }

    /// Both feet of somebody on stairs, each on its step or on its way to the one after the next.
    private static func footing(_ move: ActorTrack.Move, _ climb: Climb, _ rig: ActorRig, treads: [Tread], gone: Double, length: Double, weight: Float) -> Footing {
        let start = SIMD2(move.from.x, move.from.z), road = SIMD2(move.to.x, move.to.z) - start, whole = Double(simd_length(road)), way = simd_normalize(road), aside = SIMD2(way.y, -way.x)
        func foot(_ leg: [Int], isLeft: Bool) -> Footing.Foot {
            let now = climb.foot(isLeft: isLeft, at: gone, of: whole, length: length) { treads.height(at: start + way * Float($0)) }
            let ankle = rig.restPositions[leg[2]], at = start + way * Float(now.gone) + aside * (ankle.x * 0.8)
            return .init(ankle: SIMD3(at.x, now.height + ankle.y + now.heel, at.y), heel: now.heel)
        }
        return Footing(left: foot(rig.legs[0], isLeft: true), right: foot(rig.legs[1], isLeft: false), weight: weight)
    }

    /// The gaits on either side of a speed, in step with each other, so that somebody can walk at any pace.
    private func legs(_ step: ActorTrack.Step, female: Bool, manner: String?, weight: Float) -> [ActorRig.Blend] {
        var ladder = [ActorTrack.Gait.slow, .normal, .fast, .run].map { Self.walkClip($0, female: female) }
        if let manner, case let own = "\(female ? "f_" : "m_")walk_\(manner)", library.clips[own] != nil { (ladder[0], ladder[1]) = (own, own) }
        let speeds = ladder.map { Float(library.clips[$0]?.speed ?? 1.1) }, speed = abs(step.speed)
        var low = 0
        while low < ladder.count - 2, speed > speeds[low + 1] { low += 1 }
        let share = speeds[low + 1] > speeds[low] ? min(1, max(0, (speed - speeds[low]) / (speeds[low + 1] - speeds[low]))) : 1
        func blend(_ i: Int, _ weight: Float) -> ActorRig.Blend {
            let gait = library.gait(ladder[i])
            return .init(clip: ladder[i], time: gait.left + Double(step.phase) * gait.cycle, weight: weight)
        }
        if ladder[low] == ladder[low + 1] || share > 0.999 { return [blend(low + 1, weight)] }
        return [blend(low, weight * (1 - share)), blend(low + 1, weight * share)]
    }

    /// Metres that both feet together cover at a speed. Whoever moves somebody asks, so that feet never skate.
    public func pace(at speed: Float, female: Bool, manner: String? = nil) -> Float {
        let step = ActorTrack.Step(time: 0, position: .zero, facing: 0, phase: 0, speed: speed)
        let parts = legs(step, female: female, manner: manner, weight: 1)
        let total = parts.reduce(Float(0)) { sum, part in
            let gait = library.gait(part.clip)
            return sum + part.weight * Float(gait.cycle * gait.speed)
        }
        return max(0.3, total)
    }

    /// Where the hands are that hold on to something.
    private func grasps(_ track: ActorTrack, time: Double, position: SIMD3<Float>, facing: Float, lies: Bool) -> [ActorRig.Reach] {
        guard let grasps = track.grasps else { return [] }
        // An arm that somebody lifts who lies there goes up slowly.
        let turn = ActorRig.turn(facing, lies: lies)
        return [ActorTrack.Grasp.Hand.left, .right].compactMap { hand in
            guard let i = grasps.lastIndex(where: { $0.hand == hand && $0.time <= time }) else { return nil }
            let now = grasps[i], last = grasps[..<i].last { $0.hand == hand }, before = last?.place
            let x = Float(min(1, (time - now.time) / (lies ? 2.6 : 0.4))), eased = x * x * (3 - 2 * x)
            guard let place = now.place ?? before else { return nil }
            let from = now.place != nil ? before : nil, at = from.map { $0 + (place - $0) * eased } ?? place
            // Whoever lies there has lain there before the film begins.
            let weight: Float = now.place == nil ? 1 - eased : before == nil && !lies ? eased : 1
            return .init(hand: hand, target: position + turn.act(at), weight: weight, along: (now.along ?? (now.place == nil ? last?.along : nil)).map(turn.act))
        }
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
        if let path = track.path {
            // A foot comes down with every half of the cycle.
            return zip(path, path.dropFirst()).flatMap { a, b -> [Double] in
                let first = (a.phase * 2).rounded(.down), last = (b.phase * 2).rounded(.down)
                return last > first && b.speed > 0.25 ? [b.time] : []
            }
        }
        return track.moves.flatMap { move -> [Double] in
            guard let clip = library.clips[Self.walkClip(move.gait, female: track.isFemale)], clip.speed > 0 else { return [] }
            let cycle = Double(clip.frames - 1) / library.rate
            if let climb = move.climb {
                let length = cycle * Double(clip.speed) / 2
                func taken(_ t: Double) -> Int { Int(climb.steps(at: track.place(at: t).walked, length: length).rounded(.down)) }
                let times = Array(stride(from: move.start + 0.02, to: move.end, by: 1.0 / 60))
                return zip(times, times.dropFirst()).compactMap { taken($1) > taken($0) ? $1 : nil }
            }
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
