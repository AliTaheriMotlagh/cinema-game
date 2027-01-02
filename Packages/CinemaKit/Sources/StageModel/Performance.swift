import Foundation
import simd

/// What an actor plays. Each one selects body language, face and voice.
public enum Emotion: String, Codable, CaseIterable, Sendable {
    case neutral, warm, amused, tender, sad, angry, nervous, afraid, determined, suspicious

    public var name: String { rawValue.capitalized }

    /// The note a director would give: a verb to play, not a feeling to show.
    public var direction: String {
        switch self {
        case .neutral: "Just tell them."
        case .warm: "Welcome them in."
        case .amused: "Tease them."
        case .tender: "Let them off the hook."
        case .sad: "Try not to let it show."
        case .angry: "Corner them."
        case .nervous: "Change the subject."
        case .afraid: "Get them out of the room."
        case .determined: "Make them agree."
        case .suspicious: "Catch them lying."
        }
    }

    /// Weights for the fifteen expression shapes that follow the visemes.
    var face: [Float] {
        // inner brow, outer brow, brow lower, lid raise, cheek, lid tight, nose, smile, frown, chin, stretch, tighten, press, jaw, blink
        switch self {
        case .neutral: [0.03, 0.02, 0.05, 0, 0, 0.05, 0, 0.04, 0, 0, 0, 0, 0.04, 0, 0]
        case .warm: [0.10, 0.10, 0, 0.05, 0.30, 0.10, 0, 0.42, 0, 0, 0, 0, 0, 0, 0]
        case .amused: [0.05, 0.22, 0, 0.05, 0.50, 0.22, 0, 0.72, 0, 0, 0, 0, 0.05, 0.04, 0]
        case .tender: [0.35, 0.05, 0, 0, 0.18, 0.16, 0, 0.26, 0, 0, 0, 0, 0, 0, 0]
        case .sad: [0.85, 0, 0.30, 0, 0.08, 0.18, 0, 0, 0.55, 0.28, 0, 0, 0.12, 0, 0.06]
        case .angry: [0, 0, 0.95, 0.30, 0, 0.55, 0.22, 0, 0.18, 0.12, 0, 0.38, 0.28, 0, 0]
        case .nervous: [0.55, 0.25, 0.18, 0.22, 0, 0, 0, 0.05, 0.10, 0, 0.32, 0, 0.26, 0, 0]
        case .afraid: [0.85, 0.65, 0.25, 0.85, 0, 0, 0, 0, 0.12, 0, 0.50, 0, 0, 0.16, 0]
        case .determined: [0, 0, 0.48, 0.10, 0, 0.40, 0, 0, 0.05, 0.12, 0, 0.32, 0.22, 0, 0]
        case .suspicious: [0, 0.10, 0.55, 0, 0.06, 0.66, 0.06, 0, 0.22, 0.10, 0, 0.12, 0.10, 0, 0]
        }
    }

    /// Seconds between blinks. Nerves speed them up, a hard stare slows them.
    var blinkInterval: Double {
        switch self {
        case .nervous: 1.7
        case .sad: 2.6
        case .angry, .determined, .suspicious: 6.2
        case .afraid: 4.8
        default: 3.8
        }
    }

    /// Speaking speed relative to normal.
    public var pace: Double {
        switch self {
        case .nervous, .afraid: 1.12
        case .angry: 1.06
        case .sad, .tender: 0.88
        case .suspicious: 0.93
        default: 1
        }
    }

    /// Voice pitch relative to normal.
    public var pitch: Double {
        switch self {
        case .angry, .determined, .suspicious: 0.94
        case .nervous, .afraid: 1.08
        case .sad: 0.95
        case .amused, .warm: 1.03
        default: 1
        }
    }

    public func clip(_ activity: ActorTrack.Activity, female: Bool, variant: Int) -> String {
        let prefix = female ? "f_" : "m_"
        let name: String = switch activity {
        case .talk:
            switch self {
            case .neutral: variant.isMultiple(of: 2) ? "gestic_talk_neutral_01" : "gestic_talk_neutral_02"
            case .warm, .tender: "gestic_talk_relaxed_01"
            case .amused: female ? "gestic_talk_relaxed_01" : "gestic_talk_cool"
            case .sad: "gestic_talk_sad_01"
            case .angry: female ? "gestic_talk_angry_01" : "gestic_talk_excited_01"
            case .nervous, .afraid: "gestic_talk_nervous_01"
            case .determined: female ? "gestic_talk_self-assured_01" : "gestic_talk_neutral_02"
            case .suspicious: "gestic_talk_neutral_02"
            }
        case .listen:
            switch self {
            case .sad: "gestic_listen_sad_01"
            case .angry, .determined: "gestic_listen_angry_01"
            case .nervous, .afraid: "gestic_listen_nervous_01"
            case .warm, .amused, .tender: "gestic_listen_relaxed_01"
            case .neutral, .suspicious: "gestic_listen_neutral_01"
            }
        case .idle:
            switch self {
            case .nervous, .afraid: "idle_nervous_01"
            case .angry: "idle_angry_01"
            case .sad, .tender: "idle_breathe_03"
            default: "idle_breathe_03"
            }
        case .sit:
            switch self {
            case .nervous, .afraid: female ? "sit_chair_idle_waiting_01" : "sit_chair_idle_nervous_01"
            case .warm, .amused, .tender: "sit_chair_idle_relaxed_01"
            case .sad: "sit_chair_gestic_thoughtful"
            default: "sit_chair_idle_neutral_01"
            }
        }
        return prefix + name
    }
}

/// Everything one actor does in a scene.
public struct ActorTrack: Codable, Hashable, Sendable {
    public enum Activity: String, Codable, Sendable { case idle, talk, listen, sit }
    public enum Gait: String, Codable, Sendable { case slow, normal, fast, run }

    public struct ClipCue: Codable, Hashable, Sendable {
        public var time: Double
        public var clip: String
        public var offset: Double
        /// Seconds until the body has left what it did before. Nil is unhurried.
        public var fade: Double?

        public init(time: Double, clip: String, offset: Double, fade: Double? = nil) {
            self.time = time
            self.clip = clip
            self.offset = offset
            self.fade = fade
        }
    }

    /// One moment of somebody who goes where they like, as a player leads them.
    public struct Step: Codable, Hashable, Sendable {
        public var time: Double
        public var position: SIMD3<Float>
        public var facing: Float
        /// How often both feet have come down, and how far they are on the way to the next time.
        public var phase: Float
        /// Metres a second over the floor.
        public var speed: Float

        public init(time: Double, position: SIMD3<Float>, facing: Float, phase: Float = 0, speed: Float = 0) {
            self.time = time
            self.position = position
            self.facing = facing
            self.phase = phase
            self.speed = speed
        }
    }

    /// Something the arms, the shoulders and the head do while the legs go on with whatever they were doing.
    public struct Gesture: Codable, Hashable, Sendable {
        public var time: Double
        public var duration: Double
        public var clip: String
        public var offset: Double

        public init(time: Double, duration: Double, clip: String, offset: Double = 0) {
            self.time = time
            self.duration = duration
            self.clip = clip
            self.offset = offset
        }

        /// How much of it shows at a time.
        func weight(at now: Double) -> Float {
            let edge = min(0.35, duration / 3)
            let x = Float(min(1, max(0, min(now - time, time + duration - now) / edge)))
            return x * x * (3 - 2 * x)
        }
    }

    /// A hand that goes to a thing and stays on it.
    public struct Grasp: Codable, Hashable, Sendable {
        public enum Hand: String, Codable, Sendable { case left, right }

        public var time: Double
        public var hand: Hand
        /// Where the hand is, seen from the feet of whoever has it: left, up and ahead. Nil lets go.
        public var place: SIMD3<Float>?
        /// Which way the thing runs that the hand closes round, seen from there as well. Nil for a hand that only lies on it.
        public var along: SIMD3<Float>?

        public init(time: Double, hand: Hand, place: SIMD3<Float>?, along: SIMD3<Float>? = nil) {
            self.time = time
            self.hand = hand
            self.place = place
            self.along = along
        }
    }

    /// A back that bends: from this time on somebody leans forward by so much, in radians.
    public struct Lean: Codable, Hashable, Sendable {
        public var time: Double
        public var angle: Float
        /// Seconds that it takes.
        public var fade: Double

        public init(time: Double, angle: Float, fade: Double = 0.6) {
            self.time = time
            self.angle = angle
            self.fade = fade
        }
    }

    /// Up or down: from this time on somebody stands or sits.
    public struct Stance: Codable, Hashable, Sendable {
        public var time: Double
        public var posture: Mark.Posture

        public init(time: Double, posture: Mark.Posture) {
            self.time = time
            self.posture = posture
        }
    }

    /// Another head on the same body from this time on, by the name of its files: a face without its mask.
    public struct Change: Codable, Hashable, Sendable {
        public var time: Double
        public var cast: String

        public init(time: Double, cast: String) {
            self.time = time
            self.cast = cast
        }
    }

    public struct Move: Codable, Hashable, Sendable {
        public var start: Double
        public var end: Double
        public var from: SIMD3<Float>
        public var to: SIMD3<Float>
        public var finalFacing: Float
        public var gait: Gait
        /// The stairs on the way.
        public var climb: Climb?

        public init(start: Double, end: Double, from: SIMD3<Float>, to: SIMD3<Float>, finalFacing: Float, gait: Gait, climb: Climb? = nil) {
            self.start = start
            self.end = end
            self.from = from
            self.to = to
            self.finalFacing = finalFacing
            self.gait = gait
            self.climb = climb
        }
    }

    public struct Gaze: Codable, Hashable, Sendable {
        public enum Target: Codable, Hashable, Sendable {
            case actor(String)
            case point(SIMD3<Float>)
            case away
        }

        public var time: Double
        public var target: Target

        public init(time: Double, target: Target) {
            self.time = time
            self.target = target
        }
    }

    public struct Line: Codable, Hashable, Sendable {
        public var time: Double
        public var duration: Double
        public var text: String
        public var visemes: [VisemeKey]
        /// Index of the script line, so sound and picture can be matched.
        public var index: Int

        public init(time: Double, duration: Double, text: String, visemes: [VisemeKey], index: Int) {
            self.time = time
            self.duration = duration
            self.text = text
            self.visemes = visemes
            self.index = index
        }
    }

    public struct Mood: Codable, Hashable, Sendable {
        public var time: Double
        public var emotion: Emotion
        public var strength: Float

        public init(time: Double, emotion: Emotion, strength: Float = 1) {
            self.time = time
            self.emotion = emotion
            self.strength = strength
        }
    }

    public var start: SIMD3<Float>
    public var facing: Float
    public var posture: Mark.Posture
    public var isFemale: Bool
    public var clips: [ClipCue] = []
    public var moves: [Move] = []
    public var gazes: [Gaze] = []
    public var lines: [Line] = []
    public var moods: [Mood] = []
    /// The way of somebody who is led by a player. It takes the place of `moves`.
    public var path: [Step]?
    public var gestures: [Gesture]?
    public var grasps: [Grasp]?
    public var leans: [Lean]?
    /// When somebody sat down and stood up. Without it `posture` holds for the whole scene.
    public var stances: [Stance]?
    public var changes: [Change]?
    /// The steps of the set, so that feet stand on them.
    public var treads: [Tread]?
    /// How this character walks when nobody is in a hurry, such as "cool" or "drunk".
    public var manner: String?

    public init(start: SIMD3<Float>, facing: Float, posture: Mark.Posture, isFemale: Bool) {
        self.start = start
        self.facing = facing
        self.posture = posture
        self.isFemale = isFemale
    }

    func move(at time: Double) -> Move? { moves.last { $0.start <= time && time < $0.end } }

    /// Where the actor stands and faces, how far they have walked in the current move, and how much they are walking.
    public func place(at time: Double) -> (position: SIMD3<Float>, facing: Float, walked: Double, stride: Float, gait: Gait) {
        if let step = step(at: time) {
            let gait: Gait = step.speed > 2 ? .run : step.speed > 1.3 ? .fast : step.speed > 0.95 ? .normal : .slow
            return (step.position, step.facing, Double(step.phase), min(1, step.speed / 0.5), gait)
        }
        var position = start, facing = facing
        for move in moves {
            guard time >= move.start else { break }
            let length = max(move.end - move.start, 0.01)
            let direction = move.to - move.from
            let heading = atan2(direction.x, direction.z)
            let distance = Double(simd_length(direction))
            if time < move.end {
                let x = (time - move.start) / length
                // Even pace in the middle with a short lean into and out of the walk.
                let ramp = min(0.35 / length, 0.3), top = 1 / (1 - ramp)
                let progress: Double = if x < ramp {
                    top * x * x / (2 * ramp)
                } else if x > 1 - ramp {
                    1 - top * (1 - x) * (1 - x) / (2 * ramp)
                } else {
                    top * (x - ramp / 2)
                }
                let turnIn = Float(min(1, (time - move.start) / 0.45)), turnOut = Float(min(1, max(0, (time - move.end + 0.5) / 0.5)))
                var direction = Self.mixAngle(facing, heading, turnIn * turnIn * (3 - 2 * turnIn))
                direction = Self.mixAngle(direction, move.finalFacing, turnOut * turnOut * (3 - 2 * turnOut))
                let edge = Float(min(1, min(time - move.start, move.end - time) / 0.28))
                if let climb = move.climb, let treads {
                    let a = SIMD2(move.from.x, move.from.z), way = SIMD2(move.to.x, move.to.z) - a, long = Double(simd_length(way))
                    let gone = climb.distance(progress * climb.effort(long)), at = a + way * Float(gone / long)
                    // Whoever stands near an edge stands on that step, and not on the mean of two: they leave it and come to it little by little.
                    func mean(_ p: SIMD2<Float>) -> Float { treads.slope(at: p, along: way, over: Float(climb.run)) }
                    func near(_ distance: Double) -> Float { let x = Float(max(0, 1 - distance / climb.run)); return x * x * (3 - 2 * x) }
                    let b = a + way, height = mean(at) + (treads.height(at: a) - mean(a)) * near(gone) + (treads.height(at: b) - mean(b)) * near(long - gone)
                    return (SIMD3(at.x, height, at.y), direction, gone, edge, move.gait)
                }
                return (move.from + (move.to - move.from) * Float(progress), direction, progress * distance, edge, move.gait)
            }
            position = move.to
            facing = move.finalFacing
        }
        return (position, facing, 0, 0, .normal)
    }

    /// Where a led actor is, between two of the moments that were written down.
    public func step(at time: Double) -> Step? {
        guard let path, let first = path.first, let last = path.last else { return nil }
        if time <= first.time { return first }
        if time >= last.time { return last }
        var low = 0, high = path.count - 1
        while high - low > 1 {
            let middle = (low + high) / 2
            if path[middle].time <= time { low = middle } else { high = middle }
        }
        let a = path[low], b = path[high], t = Float((time - a.time) / max(b.time - a.time, 1e-6))
        return Step(
            time: time, position: a.position + (b.position - a.position) * t, facing: Self.mixAngle(a.facing, b.facing, t), phase: a.phase + (b.phase - a.phase) * t, speed: a.speed + (b.speed - a.speed) * t
        )
    }

    /// How far the back is bent forward at a time.
    func lean(at time: Double) -> Float {
        guard let leans, let i = leans.lastIndex(where: { $0.time <= time }) else { return 0 }
        let before = i > 0 ? leans[i - 1].angle : 0, x = Float(min(1, (time - leans[i].time) / max(leans[i].fade, 0.01)))
        return before + (leans[i].angle - before) * x * x * (3 - 2 * x)
    }

    /// As whom they are drawn at a time, if not as themselves.
    public func cast(at time: Double) -> String? { changes?.last { $0.time <= time }?.cast }

    /// Whether they sit or stand at a time.
    public func stance(at time: Double) -> Mark.Posture { stances?.last { $0.time <= time }?.posture ?? posture }

    static func mixAngle(_ a: Float, _ b: Float, _ t: Float) -> Float {
        var d = (b - a).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
        return a + d * t
    }

    public func mood(at time: Double) -> (current: Mood, previous: Mood?, mix: Float) {
        let base = Mood(time: 0, emotion: .neutral, strength: 1)
        guard let i = moods.lastIndex(where: { $0.time <= time }) else { return (moods.first ?? base, nil, 1) }
        let t = Float(min(1, (time - moods[i].time) / 0.7))
        return (moods[i], i > 0 ? moods[i - 1] : nil, t * t * (3 - 2 * t))
    }

    /// Face shapes at a time: emotion, small living changes, speech and blinks.
    public func face(at time: Double, seed: Double) -> [Float] {
        let mood = mood(at: time)
        let previous = mood.previous ?? mood.current
        let breath = Float(0.9 + 0.1 * sin(time * 0.8 + seed) + 0.08 * sin(time * 2.3 + seed * 3))
        let leaving: Float = previous.strength * (1 - mood.mix) * breath, arriving: Float = mood.current.strength * mood.mix * breath
        var expression = zip(previous.emotion.face, mood.current.emotion.face).map { a, b -> Float in min(1, a * leaving + b * arriving) }
        var visemes = [Float](repeating: 0, count: Viseme.allCases.count)
        for line in lines where time > line.time - 0.15 && time < line.time + line.duration + 0.2 {
            visemes = LipSync.weights(line.visemes, at: time - line.time, strength: 0.85 + 0.15 * min(1.4, mood.current.strength))
        }
        let speaking = min(1, visemes.reduce(0, +))
        // Lips cannot press together and speak at once.
        for i in [11, 12, 13] { expression[i] *= 1 - 0.85 * speaking }
        expression[7] *= 1 - 0.35 * speaking

        let interval = mood.current.emotion.blinkInterval
        let cycle = (time + seed * 1.37) / interval, index = cycle.rounded(.down)
        let jitter = 0.5 + 0.4 * sin(index * 12.9898 + seed * 78.233)
        let since = (cycle - index - jitter) * interval
        if since > 0, since < 0.24 {
            expression[14] = max(expression[14], Float(since < 0.07 ? since / 0.07 : max(0, 1 - (since - 0.09) / 0.15)))
        }
        return visemes + expression
    }
}

public extension ActorTrack {
    /// A piece of what somebody did, on a clock of its own that starts with the piece. Whatever had begun before goes on in it.
    func piece(from start: Double, to end: Double) -> ActorTrack {
        var out = self
        /// Everything that begins inside of the piece, and the last thing before it.
        func kept<T>(_ all: [T], _ time: KeyPath<T, Double>) -> [T] {
            let first = all.lastIndex { $0[keyPath: time] <= start } ?? 0
            return all.dropFirst(first).filter { $0[keyPath: time] < end }
        }
        out.clips = kept(clips, \.time).map { cue in
            // A motion that is half over is half over in the piece as well.
            let past = max(0, start - cue.time)
            return ClipCue(time: max(0, cue.time - start), clip: cue.clip, offset: cue.offset + past, fade: cue.fade)
        }
        out.moods = kept(moods, \.time).map { Mood(time: max(0, $0.time - start), emotion: $0.emotion, strength: $0.strength) }
        out.gazes = kept(gazes, \.time).map { Gaze(time: max(0, $0.time - start), target: $0.target) }
        out.lines = lines.filter { $0.time + $0.duration > start && $0.time < end }.map { Line(time: $0.time - start, duration: $0.duration, text: $0.text, visemes: $0.visemes, index: $0.index) }
        out.moves = moves.filter { $0.end > start && $0.start < end }.map { Move(start: $0.start - start, end: $0.end - start, from: $0.from, to: $0.to, finalFacing: $0.finalFacing, gait: $0.gait, climb: $0.climb) }
        if let leans { out.leans = kept(leans, \.time).map { Lean(time: max(0, $0.time - start), angle: $0.angle, fade: $0.fade) } }
        out.gestures = gestures?.filter { $0.time + $0.duration > start && $0.time < end }.map { Gesture(time: $0.time - start, duration: $0.duration, clip: $0.clip, offset: $0.offset) }
        if let grasps {
            let before = [Grasp.Hand.left, .right].compactMap { hand in grasps.last { $0.hand == hand && $0.time <= start } }.map { Grasp(time: -1, hand: $0.hand, place: $0.place, along: $0.along) }
            out.grasps = before + grasps.filter { $0.time > start && $0.time < end }.map { Grasp(time: $0.time - start, hand: $0.hand, place: $0.place, along: $0.along) }
        }
        if stances != nil {
            out.posture = stance(at: start)
            out.stances = [Stance(time: 0, posture: stance(at: start))] + (stances ?? []).filter { $0.time > start && $0.time < end }.map { Stance(time: $0.time - start, posture: $0.posture) }
        }
        if let changes {
            let now = changes.last { $0.time <= start }.map { [Change(time: 0, cast: $0.cast)] } ?? []
            out.changes = now + changes.filter { $0.time > start && $0.time < end }.map { Change(time: $0.time - start, cast: $0.cast) }
        }
        if let path, let first = step(at: start), let last = step(at: end) {
            func moved(_ step: Step) -> Step { Step(time: step.time - start, position: step.position, facing: step.facing, phase: step.phase, speed: step.speed) }
            out.path = [first].map { Step(time: 0, position: $0.position, facing: $0.facing, phase: $0.phase, speed: $0.speed) } + path.filter { $0.time > start && $0.time < end }.map(moved)
            if end > start { out.path?.append(Step(time: end - start, position: last.position, facing: last.facing, phase: last.phase, speed: last.speed)) }
        }
        let place = place(at: start)
        (out.start, out.facing) = (place.position, place.facing)
        return out
    }

    /// Lets go of what is over and done with. Somebody who works on a set all day would otherwise remember every step.
    mutating func forget(before time: Double) {
        func drop<T>(_ all: inout [T], _ when: KeyPath<T, Double>) {
            // The last two stay: one may still be fading into the other.
            if let i = all.lastIndex(where: { $0[keyPath: when] <= time }), i > 1 { all.removeFirst(i - 1) }
        }
        drop(&clips, \.time)
        drop(&moods, \.time)
        drop(&gazes, \.time)
        lines.removeAll { $0.time + $0.duration < time - 1 }
        gestures?.removeAll { $0.time + $0.duration < time }
        if var leans { drop(&leans, \.time); self.leans = leans }
        if var path { drop(&path, \.time); self.path = path }
        if var stances { drop(&stances, \.time); self.stances = stances }
        if let all = grasps, all.count > 8 {
            let left = all.filter { $0.hand == .left }.suffix(3), right = all.filter { $0.hand == .right }.suffix(3)
            grasps = (left + right).sorted { $0.time < $1.time }
        }
    }
}

/// A rehearsed scene: every actor's track on one clock.
public struct Performance: Codable, Hashable, Sendable {
    public var duration: Double
    public var tracks: [String: ActorTrack]

    public init(duration: Double, tracks: [String: ActorTrack]) {
        self.duration = duration
        self.tracks = tracks
    }

    /// Actors standing at their marks with nothing to say. What they feel shows in the face and in the way they stand.
    public static func waiting(_ actors: [ActorState], isFemale: (String) -> Bool, emotion: Emotion = .neutral, duration: Double = 60) -> Performance {
        var tracks: [String: ActorTrack] = [:]
        for (i, actor) in actors.enumerated() {
            var track = ActorTrack(start: actor.position, facing: actor.facing, posture: actor.posture, isFemale: isFemale(actor.cast))
            track.moods = [.init(time: 0, emotion: emotion, strength: 1)]
            let activity: ActorTrack.Activity = actor.posture == .sit ? .sit : .idle
            track.clips = [.init(time: 0, clip: emotion.clip(activity, female: track.isFemale, variant: i), offset: Double(i) * 3.1)]
            if actors.count > 1 {
                track.gazes = [.init(time: 0, target: .actor(actors[(i + 1) % actors.count].id))]
            } else {
                track.gazes = [.init(time: 0, target: .point(actor.position + SIMD3(sin(actor.facing) * 4, 1.62, cos(actor.facing) * 4)))]
            }
            tracks[actor.id] = track
        }
        return Performance(duration: duration, tracks: tracks)
    }
}

/// One instruction in a scene, in playing order.
public struct SceneCue: Codable, Hashable, Sendable {
    public enum Action: Codable, Hashable, Sendable {
        case speak(String)
        case pause(Double)
        /// Walk to a mark. The next cue starts straight away when `overlaps` is true.
        case walk(to: Mark, gait: ActorTrack.Gait, overlaps: Bool)
        case look(ActorTrack.Gaze.Target)
    }

    public var actor: String
    public var action: Action
    public var emotion: Emotion
    /// Silence kept after a line or a pause, in seconds.
    public var hold: Double
    /// What the body does meanwhile. Nil leaves it to the feeling.
    public var act: Act?

    public init(_ actor: String, _ action: Action, _ emotion: Emotion = .neutral, hold: Double = 0, act: Act? = nil) {
        self.actor = actor
        self.action = action
        self.emotion = emotion
        self.hold = hold
        self.act = act
    }
}

/// Something that somebody does with a line or a silence, because it was done so in the film: a head against a wall, two
/// hands that clap. Whoever stands does it with the whole body, whoever sits with everything above the belt.
public struct Act: Codable, Hashable, Sendable {
    /// A motion of the library, without the letter for a man or a woman. Nil goes on with what the body did.
    public var motion: String?
    /// Seconds into the motion at which it begins.
    public var offset: Double
    /// Seconds after which it is done once more, until they do something else.
    public var again: Double?
    /// How far the back bends forward, in radians, and how far it comes up again before it is done once more.
    public var lean: Float?
    public var rise: Float?
    /// Where the hands lie, seen from the feet: left, up and ahead.
    public var left: SIMD3<Float>?
    public var right: SIMD3<Float>?
    /// Where the eyes are meanwhile. Nil leaves them on whoever they were on.
    public var sight: SIMD3<Float>?
    /// How far the hands go to and fro from where they lie, as they do on keys: to the left, up and ahead.
    public var wander: SIMD3<Float>?
    /// The face that they show from here on, by the name of its files. Whoever has no such face keeps their own.
    public var wears: String?
    /// The face that the one opposite shows from here on: when somebody takes a flower, the other one does not have it any more.
    public var gives: String?

    public init(_ motion: String? = nil, from offset: Double = 0, again: Double? = nil, lean: Float? = nil, rise: Float? = nil, left: SIMD3<Float>? = nil, right: SIMD3<Float>? = nil, wander: SIMD3<Float>? = nil, looks sight: SIMD3<Float>? = nil, wears: String? = nil, gives: String? = nil) {
        (self.motion, self.offset, self.again, self.lean, self.rise, self.left, self.right, self.wander, self.sight, self.wears, self.gives) = (motion, offset, again, lean, rise, left, right, wander, sight, wears, gives)
    }

    /// Who has a second face: an actor with a mask, and what is under it, or somebody with a rose in their hand. Both have the same body.
    public static let faces: [String: Set<String>] = ["anton": ["bare"], "stella": ["stella_rose"], "caspar": ["caspar_rose"]]

    /// All faces that somebody can show, whichever of them they show now.
    public static func all(of member: String) -> Set<String> {
        let first = faces.first { $0.value.contains(member) }?.key ?? member
        return (faces[first] ?? []).union([first])
    }

    /// The files of somebody who shows a certain face. Whoever does not have it keeps their own. Their first face is one of theirs too.
    public static func face(of member: String, wearing face: String?) -> String {
        let first = faces.first { $0.value.contains(member) }?.key ?? member
        return face.flatMap { $0 == first || faces[first]?.contains($0) == true ? $0 : nil } ?? member
    }

    /// Women and men do not have quite the same motions. Whoever lacks one does what comes nearest to it.
    public static func clip(_ motion: String, female: Bool) -> String {
        let stand = female ? ["gestic_talk_cool": "gestic_talk_self-assured_01"] : ["gestic_talk_angry_01": "gestic_talk_excited_01", "gestic_talk_self-assured_01": "gestic_talk_cool"]
        return (female ? "f_" : "m_") + (stand[motion] ?? motion)
    }
}

/// Turns a scene's cues into a timed performance. The same cues always give the same performance, so angles shot
/// separately cut together.
public struct PerformanceBuilder: Sendable {
    /// Seconds of silence before the first cue and after the last, so an editor has something to trim.
    public static let handle = 1.0

    public var actors: [ActorState]
    public var isFemale: [String: Bool]
    /// Lengths of recorded lines, by cue index. Missing lines are estimated from their text.
    public var recordings: [Int: Recording]
    /// How big the actors play it: 1 as written, lower is more restrained.
    public var intensity: Float
    /// How somebody sits or stands at a mark for as long as they stay there, by its name: both arms on a table. Whoever has a motion for it keeps
    /// to it, whatever is said: somebody who has fallen does not get up to listen.
    public var rests: [String: Act] = [:]
    /// The marks on which everybody begins, by their part.
    public var marks: [String: String] = [:]
    /// What people do who have no part in the scene, from the cue on with which it begins. Nobody talks to them.
    public var extras: [String: [Int: Act]] = [:]
    /// Where somebody without a part goes with a cue, and as fast: beside whoever walks then.
    public var companions: [String: [Int: Mark]] = [:]
    /// The steps of the set.
    public var treads: [Tread]?

    public struct Recording: Hashable, Sendable {
        public var duration: Double
        public var visemes: [VisemeKey]?

        public init(duration: Double, visemes: [VisemeKey]? = nil) {
            self.duration = duration
            self.visemes = visemes
        }
    }

    public init(actors: [ActorState], isFemale: [String: Bool], recordings: [Int: Recording] = [:], intensity: Float = 1) {
        self.actors = actors
        self.isFemale = isFemale
        self.recordings = recordings
        self.intensity = intensity
    }

    public func build(_ cues: [SceneCue]) -> Performance {
        var tracks: [String: ActorTrack] = [:], keeps = marks.compactMapValues { rests[$0]?.motion }
        for actor in actors {
            var track = ActorTrack(
                start: actor.position, facing: actor.facing, posture: actor.posture, isFemale: isFemale[actor.cast] ?? false
            )
            track.treads = treads
            let opening = cues.first { $0.actor == actor.id }?.emotion ?? .neutral, isExtra = extras[actor.id] != nil
            track.moods = [.init(time: 0, emotion: opening, strength: intensity * 0.7)]
            track.clips = [cue(at: 0, for: actor.id, opening, .idle, in: track, keeping: keeps[actor.id])]
            if isExtra {
                track.gazes = [.init(time: 0, target: .point(actor.position + SIMD3(sin(actor.facing), 0.9, cos(actor.facing))))]
            } else if let other = actors.first(where: { $0.id != actor.id && extras[$0.id] == nil }) {
                track.gazes = [.init(time: 0, target: .actor(other.id))]
            }
            tracks[actor.id] = track
        }

        var clock = Self.handle, busyUntil = clock
        // What bodies do beside the words is laid over it at the end, when it is known how long everything takes.
        var doings: [String: [Doing]] = [:], stays: [String: [Doing]] = [:], begins: [Double] = []
        for (id, mark) in marks { if let rest = rests[mark] { stays[id] = [Doing(from: 0, to: .infinity, act: rest)] } }
        for (index, item) in cues.enumerated() {
            begins.append(clock)
            guard var track = tracks[item.actor] else { continue }
            switch item.action {
            case let .speak(text):
                let recording = recordings[index]
                let duration = recording?.duration ?? LipSync.estimatedDuration(text, pace: item.emotion.pace)
                let visemes = recording?.visemes ?? LipSync.keys(for: text, duration: duration)
                track.lines.append(.init(time: clock, duration: duration, text: text, visemes: visemes, index: index))
                track.moods.append(.init(time: max(0, clock - 0.35), emotion: item.emotion, strength: intensity))
                if item.act?.motion == nil || track.posture == .sit { track.clips.append(cue(at: max(0, clock - 0.25), for: item.actor, item.emotion, .talk, in: track, keeping: keeps[item.actor])) }
                if let act = item.act { doings[item.actor, default: []].append(Doing(from: max(0, clock - 0.25), to: clock + duration, act: act)) }
                if let listener = actors.first(where: { $0.id != item.actor && extras[$0.id] == nil }) {
                    // People glance away while they find words and look back to land them.
                    track.gazes.append(.init(time: clock - 0.1, target: .actor(listener.id)))
                    if duration > 2.6 {
                        track.gazes.append(.init(time: clock + duration * 0.3, target: .away))
                        track.gazes.append(.init(time: clock + duration * 0.3 + 0.7, target: .actor(listener.id)))
                    }
                }
                tracks[item.actor] = track
                for other in actors where other.id != item.actor && extras[other.id] == nil {
                    guard var listener = tracks[other.id] else { continue }
                    let mood = listener.moods.last?.emotion ?? .neutral
                    listener.clips.append(cue(at: clock + 0.15, for: other.id, mood, .listen, in: listener, keeping: keeps[other.id]))
                    listener.moods.append(.init(time: clock + 0.3, emotion: mood, strength: intensity * 0.65))
                    listener.gazes.append(.init(time: clock + 0.2, target: .actor(item.actor)))
                    tracks[other.id] = listener
                }
                clock += duration + 0.28 + item.hold
            case let .pause(seconds):
                // A look that takes the place of a line, or a silence that is played, shows in the face.
                if seconds > 0, item.emotion != track.moods.last?.emotion { track.moods.append(.init(time: clock, emotion: item.emotion, strength: intensity * 0.9)) }
                if seconds > 0, let act = item.act {
                    // Whoever has done nothing yet is found at it when the picture opens.
                    let isFirst = cues[..<index].allSatisfy { $0.actor != item.actor }
                    if isFirst, act.motion != nil, track.posture == .stand { track.clips = [] }
                    if isFirst, act.sight != nil { track.gazes = [] }
                    doings[item.actor, default: []].append(Doing(from: isFirst ? 0 : clock, to: act.again == nil ? clock + seconds : .infinity, act: act))
                }
                tracks[item.actor] = track
                clock += seconds + item.hold
            case let .walk(mark, gait, overlaps):
                let from = track.place(at: clock).position
                let climb = treads.flatMap { Climb(from: from, to: mark.position, over: $0) }
                let distance = climb.map { $0.effort(Double(simd_distance(SIMD2(from.x, from.z), SIMD2(mark.position.x, mark.position.z)))) } ?? Double(simd_distance(from, mark.position))
                let start = max(clock, track.moves.last?.end ?? 0)
                let duration = max(0.7, distance / Self.speed(gait) + 0.35)
                track.moves.append(.init(
                    start: start, end: start + duration, from: from, to: mark.position, finalFacing: mark.facing, gait: gait, climb: climb
                ))
                // The head of whoever sits down is lower from then on, and everybody looks there.
                if track.posture != mark.posture { track.stances = (track.stances ?? [.init(time: 0, posture: track.posture)]) + [.init(time: mark.posture == .sit ? start + duration : start, posture: mark.posture)] }
                track.posture = mark.posture
                stays[item.actor] = (stays[item.actor] ?? []).map { Doing(from: $0.from, to: min($0.to, start), act: $0.act) }
                if let rest = rests[mark.id] { stays[item.actor, default: []].append(Doing(from: start + duration - 0.1, to: .infinity, act: rest)) }
                keeps[item.actor] = rests[mark.id]?.motion
                // An arm in another arm, or eyes that are somewhere else than the feet.
                if let act = item.act { doings[item.actor, default: []].append(Doing(from: start, to: start + duration, act: act)) }
                for (id, ways) in companions {
                    guard let place = ways[index], var other = tracks[id] else { continue }
                    other.moves.append(.init(start: start, end: start + duration, from: other.place(at: start).position, to: place.position, finalFacing: place.facing, gait: gait))
                    tracks[id] = other
                }
                track.clips.append(cue(at: start + duration - 0.25, for: item.actor, item.emotion, .idle, in: track, keeping: keeps[item.actor]))
                track.moods.append(.init(time: start, emotion: item.emotion, strength: intensity * 0.8))
                tracks[item.actor] = track
                busyUntil = max(busyUntil, start + duration)
                if !overlaps { clock = start + duration + 0.1 }
            case let .look(target):
                track.gazes.append(.init(time: clock, target: target))
                track.moods.append(.init(time: clock, emotion: item.emotion, strength: intensity * 0.8))
                tracks[item.actor] = track
            }
            busyUntil = max(busyUntil, clock)
        }
        for (id, work) in extras {
            let order = work.keys.sorted()
            doings[id] = order.enumerated().map { i, beat in
                func time(_ beat: Int) -> Double { beat <= 0 ? 0 : beat < begins.count ? begins[beat] : busyUntil }
                return Doing(from: time(beat), to: i + 1 < order.count ? time(order[i + 1]) : .infinity, act: work[beat]!)
            }
        }
        for id in tracks.keys { lay(doings[id] ?? [], staying: stays[id] ?? [], on: &tracks[id]!, isExtra: extras[id] != nil, until: busyUntil + Self.handle) }
        for actor in actors {
            // What goes from hand to hand changes owners when the hands have met.
            func when(_ one: Doing) -> Double { one.act.gives == nil ? one.from : one.from + 0.4 }
            let own = (doings[actor.id] ?? []).compactMap { one in one.act.wears.map { (when(one), $0) } }
            let given = extras[actor.id] != nil ? [] : doings.filter { $0.key != actor.id && extras[$0.key] == nil }.flatMap(\.value).compactMap { one in one.act.gives.map { (when(one), $0) } }
            let changes = (own + given).compactMap { time, face in Act.face(of: actor.cast, wearing: face) == face ? ActorTrack.Change(time: time, cast: face) : nil }
            if !changes.isEmpty { tracks[actor.id]?.changes = changes.sorted { $0.time < $1.time } }
        }
        return Performance(duration: busyUntil + Self.handle, tracks: tracks)
    }

    /// Something that is done from one time to another.
    private struct Doing { var from: Double, to: Double, act: Act }

    /// Lays what somebody does over what they play: the motion, the back, the hands and the eyes.
    private func lay(_ doings: [Doing], staying: [Doing], on track: inout ActorTrack, isExtra: Bool, until end: Double) {
        guard !doings.isEmpty || !staying.isEmpty else { return }
        let acts = doings.map { one -> Doing in
            guard one.to == .infinity else { return one }
            // It goes on until they do something else.
            let others = isExtra ? [] : [track.clips.first { $0.time > one.from + 0.01 }?.time, track.moves.first { $0.start > one.from }?.start]
            return Doing(from: one.from, to: (others + [doings.first { $0.from > one.from }?.from]).compactMap(\.self).min() ?? end, act: one.act)
        }
        for one in acts {
            if let motion = one.act.motion {
                let clip = Act.clip(motion, female: track.isFemale), length = one.act.again ?? one.to - one.from
                // Somebody begins to speak before they have quite sat down.
                let isSeated = track.stance(at: min(one.from + 0.5, one.to)) == .sit
                for start in stride(from: one.from, to: max(one.from + 0.01, one.to - 0.3), by: max(length, 0.3)) {
                    // Whoever sits stays seated, and does it with everything above the belt.
                    if isSeated {
                        track.gestures = (track.gestures ?? []) + [.init(time: start, duration: min(length, one.to - start) + 0.35, clip: clip, offset: one.act.offset)]
                    } else {
                        track.clips.append(.init(time: start, clip: clip, offset: one.act.offset, fade: start == one.from ? nil : min(0.4, length / 2)))
                    }
                }
                // Nobody claps for the rest of the scene.
                if !isSeated, !track.clips.contains(where: { $0.time > one.from + 0.01 && $0.time <= one.to + 0.3 && $0.clip != clip }) { track.clips.append(.init(time: one.to, clip: Emotion.neutral.clip(.idle, female: track.isFemale, variant: 0), offset: 3)) }
            }
            if let sight = one.act.sight { track.gazes.append(.init(time: one.from, target: .point(sight))) }
        }
        // What they look at from this mark, unless they come to it with something else in their eyes.
        for one in staying {
            guard let sight = one.act.sight, !acts.contains(where: { $0.from <= one.from && one.from < $0.to && $0.act.sight != nil }) else { continue }
            track.gazes.append(.init(time: one.from, target: .point(sight)))
        }
        // The back and the hands: as at this mark, unless something else is being done.
        var leans: [ActorTrack.Lean] = [], hands: [ActorTrack.Grasp] = [], bent: Float = 0, held: [ActorTrack.Grasp.Hand: SIMD3<Float>] = [:]
        for time in Set((acts + staying).flatMap { [$0.from, $0.to] }).filter({ $0 < end }).sorted() {
            let act = acts.last { $0.from <= time && time < $0.to }?.act, rest = staying.last { $0.from <= time && time < $0.to }?.act
            let angle = act?.lean ?? rest?.lean ?? 0
            if angle != bent { leans.append(.init(time: time, angle: angle, fade: time == 0 ? 0.01 : 0.6)); bent = angle }
            for (hand, own, usual) in [(ActorTrack.Grasp.Hand.left, act?.left, rest?.left), (.right, act?.right, rest?.right)] {
                let place = own ?? (act?.motion == nil ? usual : nil)
                if place != held[hand] { hands.append(.init(time: time, hand: hand, place: place)); held[hand] = place }
            }
        }
        for one in acts {
            guard let down = one.act.lean, let up = one.act.rise, let every = one.act.again else { continue }
            for start in stride(from: one.from + every, to: one.to - 0.2, by: every) { leans += [.init(time: start - every + 0.3, angle: up, fade: every - 0.6), .init(time: start - 0.26, angle: down, fade: 0.24)] }
        }
        // Hands on keys are never still, and never together.
        for one in acts + staying {
            guard let way = one.act.wander, let left = one.act.left, let right = one.act.right else { continue }
            let last = min(one.to, acts.first { $0.from > one.from && ($0.act.left ?? $0.act.right) != nil }?.from ?? end, end)
            for (hand, place, pace, shift) in [(ActorTrack.Grasp.Hand.left, left, 0.83, 0.0), (.right, right, 0.57, 2.1)] {
                var step = 0.0
                for time in stride(from: one.from + 0.45, to: last - 0.4, by: pace) {
                    step += 1
                    let a = Float(sin(step * 2.4 + shift)), b = Float(sin(step * 1.7 + shift * 2)), c = Float(sin(step * 3.1 + shift))
                    hands.append(.init(time: time, hand: hand, place: place + way * SIMD3(a, 0.5 + 0.5 * b, c)))
                }
            }
        }
        hands.sort { $0.time < $1.time }
        if !leans.isEmpty { track.leans = leans.sorted { $0.time < $1.time } }
        if !hands.isEmpty { track.grasps = hands }
        track.clips.sort { $0.time < $1.time }
        track.gazes.sort { $0.time < $1.time }
    }

    public static func speed(_ gait: ActorTrack.Gait) -> Double {
        switch gait {
        case .slow: 0.85
        case .normal: 1.1
        case .fast: 1.5
        case .run: 2.8
        }
    }

    private func cue(
        at time: Double, for actor: String, _ emotion: Emotion, _ activity: ActorTrack.Activity, in track: ActorTrack, keeping motion: String? = nil
    ) -> ActorTrack.ClipCue {
        let seated = track.posture == .sit
        if let motion, !seated {
            // The same motion goes on from where it was.
            let clip = Act.clip(motion, female: track.isFemale), last = track.clips.last { $0.clip == clip }
            return .init(time: time, clip: clip, offset: last.map { time - $0.time + $0.offset } ?? 0)
        }
        let variant = track.clips.count
        // Start each use of a clip at a different place, so gestures do not repeat on cue.
        let offset = Double((variant * 37 + (actor.unicodeScalars.first.map { Int($0.value) } ?? 0) * 11) % 13)
        return .init(time: time, clip: emotion.clip(seated ? .sit : activity, female: track.isFemale, variant: variant), offset: offset)
    }
}
