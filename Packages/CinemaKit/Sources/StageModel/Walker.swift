import Foundation
import simd

/// Somebody who walks about: legs with weight, shoulders that do not go through walls, and a chair when there is one.
/// It only knows what a player or a crew member wants right now, and writes down what comes of it.
public struct Walker: Sendable {
    /// What the hand on the stick asks for.
    public struct Wish: Hashable, Sendable {
        /// Which way over the floor, and how much of a walk: length 1 is a brisk one.
        public var go: SIMD2<Float>
        public var isRunning: Bool
        /// Where to turn to while standing, in radians. Nil stays as it is.
        public var face: Float?
        /// Keeps facing there while walking, as actors do who do not take their eyes off somebody.
        public var isBound: Bool

        public init(go: SIMD2<Float> = .zero, isRunning: Bool = false, face: Float? = nil, isBound: Bool = false) {
            self.go = go
            self.isRunning = isRunning
            self.face = face
            self.isBound = isBound
        }
    }

    public enum Posture: String, Codable, Sendable { case standing, sitting, crouching }

    /// Another body, or a lamp on its stand.
    public struct Obstacle: Hashable, Sendable {
        public var at: SIMD2<Float>
        public var radius: Float

        public init(at: SIMD2<Float>, radius: Float) {
            self.at = at
            self.radius = radius
        }
    }

    public static let walk: Float = 1.35
    public static let run: Float = 2.8
    /// Seconds between two moments that are written down.
    private static let beat = 1.0 / 30 - 0.002

    public private(set) var position: SIMD3<Float>
    public private(set) var facing: Float
    /// Metres a second, as a direction over the floor.
    public private(set) var velocity = SIMD2<Float>.zero
    public private(set) var phase: Float = 0
    public private(set) var posture = Posture.standing
    public let isFemale: Bool
    public var manner: String?

    /// A clip that leads the body somewhere: round, down or up.
    private struct Lead {
        var clip: String
        var began: Double
        var length: Double
        var from: SIMD3<Float>
        var facing: Float
        /// How much further or less far than recorded.
        var turn: Float
        var shift: SIMD3<Float>
        var then: Posture
    }

    private var lead: Lead?
    /// How high the floor is under whoever sits.
    private var floor: Float
    /// How high the deck is that they stand on while it rolls. Nil on their own feet.
    private var deck: Float?

    public init(at position: SIMD3<Float>, facing: Float, isFemale: Bool, posture: Posture = .standing) {
        self.position = position
        self.facing = facing
        self.isFemale = isFemale
        self.posture = posture
        floor = position.y
    }

    public var place: SIMD2<Float> { SIMD2(position.x, position.z) }
    public var speed: Float { simd_length(velocity) }
    /// On the way down, up or round. Nobody can walk away in the middle of it.
    public var isBusy: Bool { lead != nil }
    public var ahead: SIMD2<Float> { SIMD2(sin(facing), cos(facing)) }

    public static func angle(from a: SIMD2<Float>, to b: SIMD2<Float>) -> Float { atan2(b.x - a.x, b.y - a.y) }
    /// The short way round.
    public static func difference(_ a: Float, _ b: Float) -> Float {
        var d = (b - a).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
        return d
    }

    /// One moment. Returns how many feet came down.
    @discardableResult
    public mutating func step(_ wish: Wish, at time: Double, dt: Float, ground: Ground, others: [Obstacle] = [], troupe: Troupe, into track: inout ActorTrack) -> Int {
        let before = (phase * 2).rounded(.down)
        if let now = lead { follow(now, at: time, troupe: troupe, into: &track) } else if posture == .standing {
            walk(wish, at: time, dt: dt, ground: ground, others: others, troupe: troupe, into: &track)
        } else {
            velocity = .zero
        }
        // Up a step with the leg, not with a jerk.
        if posture == .standing { position.y += ((deck ?? ground.height(at: place)) - position.y) * (1 - exp(-dt * 14)) }
        write(at: time, into: &track)
        return speed > 0.25 ? max(0, Int((phase * 2).rounded(.down) - before)) : 0
    }

    private mutating func walk(_ wish: Wish, at time: Double, dt: Float, ground: Ground, others: [Obstacle], troupe: Troupe, into track: inout ActorTrack) {
        let push = min(1, simd_length(wish.go))
        let top = wish.isRunning ? Self.run : Self.walk
        let wanted = push > 0.08 ? simd_normalize(wish.go) * push * top : .zero
        // Quicker to stop than to start, and slow to change course in a run.
        let haste: Float = push > 0.08 ? (speed > 2 ? 4 : 6.5) : 9
        velocity += (wanted - velocity) * (1 - exp(-dt * haste))
        if push <= 0.08, speed < 0.06 { velocity = .zero }

        if speed > 0.12, !wish.isBound {
            // The body turns into the way it goes, faster when it hardly moves.
            let d = Self.difference(facing, atan2(velocity.x, velocity.y)), rate: Float = 9 - min(speed, 2.8) * 1.2
            facing += d * (1 - exp(-dt * rate))
        } else if let face = wish.face {
            let d = Self.difference(facing, face)
            if speed < 0.12, abs(d) > 0.7, turn(by: d, at: time, troupe: troupe, into: &track) { return }
            facing += d * (1 - exp(-dt * 5))
        }

        guard speed > 0 else { return }
        let old = place
        var next = old + velocity * dt
        next = ground.settle(next)
        for other in others {
            let gap = next - other.at, reach = other.radius + Ground.shoulder, far = simd_length(gap)
            if far < reach, far > 1e-4 { next = ground.settle(other.at + gap / far * reach) }
        }
        let gone = next - old, covered = simd_length(gone)
        position = SIMD3(next.x, position.y, next.y)
        // Whoever leans against a wall does not walk on the spot: what is left is the way along it.
        let real = covered / max(dt, 1e-4)
        if real < speed * 0.85 { velocity += (gone / max(dt, 1e-4) - velocity) * (1 - exp(-dt * 45)) }
        // Backwards the feet go backwards too.
        let sense: Float = simd_dot(gone, ahead) < -0.3 * covered ? -1 : 1
        phase += sense * covered / troupe.pace(at: speed, female: isFemale, manner: manner)
    }

    private mutating func turn(by angle: Float, at time: Double, troupe: Troupe, into track: inout ActorTrack) -> Bool {
        let degrees = abs(angle) * 180 / .pi, best = [60, 90, 120, 180].min { abs(Float($0) - degrees) < abs(Float($1) - degrees) } ?? 90
        let clip = "\(isFemale ? "f_" : "m_")turn_\(angle > 0 ? "left" : "right")_\(best)"
        guard troupe.library.clips[clip]?.way != nil else { return false }
        let whole = troupe.library.way(clip, at: 100).z
        begin(Lead(clip: clip, began: time, length: troupe.library.duration(clip), from: position, facing: facing, turn: angle / whole, shift: .zero, then: .standing), into: &track)
        return true
    }

    /// Sits down on a chair whose seat is here, with the back to its back. Walk there first: this only does the last half metre.
    /// A seat that is higher or lower than a kitchen chair has its feet above or below the floor.
    public mutating func sit(on seat: SIMD3<Float>, facing: Float, at time: Double, troupe: Troupe, into track: inout ActorTrack) {
        guard posture == .standing, lead == nil else { return }
        let clip = "\(isFemale ? "f_" : "m_")sit_down_chair_01", way = troupe.library.way(clip, at: 100)
        self.facing = facing
        velocity = .zero
        floor = position.y
        // The recorded chair stood a little nearer or further away. The difference is spread over the whole movement.
        let turn = simd_quatf(angle: facing, axis: SIMD3(0, 1, 0)), end = position + turn.act(SIMD3(way.x, 0, way.y))
        begin(Lead(clip: clip, began: time, length: troupe.library.duration(clip), from: position, facing: facing, turn: 1, shift: seat - end, then: .sitting), into: &track)
    }

    /// Gets up. Who sits behind a table has no room in front of them: they get up `to` the place they came from.
    public mutating func standUp(at time: Double, to place: SIMD2<Float>? = nil, troupe: Troupe, into track: inout ActorTrack) {
        guard posture == .sitting, lead == nil else { return }
        let clip = "\(isFemale ? "f_" : "m_")sit_stand_up_chair_01"
        var shift = SIMD3<Float>(0, floor - position.y, 0)
        if let place {
            let way = troupe.library.way(clip, at: 100), end = position + simd_quatf(angle: facing, axis: SIMD3(0, 1, 0)).act(SIMD3(way.x, 0, way.y))
            (shift.x, shift.z) = (place.x - end.x, place.y - end.z)
        }
        begin(Lead(clip: clip, began: time, length: troupe.library.duration(clip), from: position, facing: facing, turn: 1, shift: shift, then: .standing), into: &track)
    }

    private mutating func begin(_ next: Lead, into track: inout ActorTrack) {
        lead = next
        track.clips.append(.init(time: next.began, clip: next.clip, offset: 0, fade: 0.22))
    }

    private mutating func follow(_ now: Lead, at time: Double, troupe: Troupe, into track: inout ActorTrack) {
        let gone = time - now.began, share = Float(min(1, gone / now.length)), way = troupe.library.way(now.clip, at: gone)
        let turn = simd_quatf(angle: now.facing, axis: SIMD3(0, 1, 0)), eased = share * share * (3 - 2 * share)
        let there = now.from + turn.act(SIMD3(way.x, 0, way.y))
        position = SIMD3(there.x + now.shift.x * eased, now.from.y + now.shift.y * eased, there.z + now.shift.z * eased)
        facing = now.facing + (now.clip.contains("turn_") ? way.z * now.turn : 0)
        velocity = .zero
        guard gone >= now.length - 0.25 else { return }
        posture = now.then
        if now.then == .sitting || now.clip.contains("stand_up") {
            if track.stances == nil { track.stances = [.init(time: -1, posture: track.posture)] }
            track.stances?.append(.init(time: time, posture: now.then == .sitting ? .sit : .stand))
        }
        let mood = track.moods.last?.emotion ?? .neutral
        track.clips.append(.init(time: time, clip: mood.clip(now.then == .sitting ? .sit : .idle, female: isFemale, variant: track.clips.count), offset: 0.4, fade: 0.3))
        lead = nil
    }

    /// Puts somebody somewhere without a way in between, as when a scene starts again from the top.
    public mutating func reset(to position: SIMD3<Float>, facing: Float, posture: Posture = .standing) {
        self.position = position
        self.facing = facing
        self.posture = posture
        floor = position.y
        velocity = .zero
        lead = nil
    }

    /// Stands on something that rolls, and goes where it goes without a step. Nil, and they are back on their own feet.
    public mutating func ride(to place: SIMD3<Float>?, facing: Float, dt: Float, into track: inout ActorTrack) {
        guard let place else { deck = nil; return }
        guard posture == .standing, lead == nil else { return }
        (position, deck, velocity) = (place, place.y, .zero)
        self.facing += Self.difference(self.facing, facing) * (1 - exp(-dt * 5))
        guard let count = track.path?.count, count > 0, let now = track.path?.last?.time else { return }
        track.path![count - 1] = ActorTrack.Step(time: now, position: position, facing: self.facing, phase: phase, speed: 0)
    }

    private func write(at time: Double, into track: inout ActorTrack) {
        let step = ActorTrack.Step(time: time, position: position, facing: facing, phase: phase, speed: speed)
        if track.path == nil { track.path = [] }
        let count = track.path!.count
        // Thirty moments a second are plenty. The last one always stands for now, and stays when it is far enough from the one before.
        if count > 1, track.path![count - 1].time - track.path![count - 2].time < Self.beat { track.path![count - 1] = step } else { track.path!.append(step) }
    }
}
