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

    func clip(_ activity: ActorTrack.Activity, female: Bool, variant: Int) -> String {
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
    }

    public struct Move: Codable, Hashable, Sendable {
        public var start: Double
        public var end: Double
        public var from: SIMD3<Float>
        public var to: SIMD3<Float>
        public var finalFacing: Float
        public var gait: Gait
    }

    public struct Gaze: Codable, Hashable, Sendable {
        public enum Target: Codable, Hashable, Sendable {
            case actor(String)
            case point(SIMD3<Float>)
            case away
        }

        public var time: Double
        public var target: Target
    }

    public struct Line: Codable, Hashable, Sendable {
        public var time: Double
        public var duration: Double
        public var text: String
        public var visemes: [VisemeKey]
        /// Index of the script line, so sound and picture can be matched.
        public var index: Int
    }

    public struct Mood: Codable, Hashable, Sendable {
        public var time: Double
        public var emotion: Emotion
        public var strength: Float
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

    public init(start: SIMD3<Float>, facing: Float, posture: Mark.Posture, isFemale: Bool) {
        self.start = start
        self.facing = facing
        self.posture = posture
        self.isFemale = isFemale
    }

    /// Where the actor stands and faces, how far they have walked in the current move, and how much they are walking.
    public func place(at time: Double) -> (position: SIMD3<Float>, facing: Float, walked: Double, stride: Float, gait: Gait) {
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
                return (move.from + (move.to - move.from) * Float(progress), direction, progress * distance, edge, move.gait)
            }
            position = move.to
            facing = move.finalFacing
        }
        return (position, facing, 0, 0, .normal)
    }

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

    public init(_ actor: String, _ action: Action, _ emotion: Emotion = .neutral, hold: Double = 0) {
        self.actor = actor
        self.action = action
        self.emotion = emotion
        self.hold = hold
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
        var tracks: [String: ActorTrack] = [:]
        for actor in actors {
            var track = ActorTrack(
                start: actor.position, facing: actor.facing, posture: actor.posture, isFemale: isFemale[actor.cast] ?? false
            )
            let opening = cues.first { $0.actor == actor.id }?.emotion ?? .neutral
            track.moods = [.init(time: 0, emotion: opening, strength: intensity * 0.7)]
            track.clips = [cue(at: 0, for: actor.id, opening, .idle, in: track)]
            if let other = actors.first(where: { $0.id != actor.id }) { track.gazes = [.init(time: 0, target: .actor(other.id))] }
            tracks[actor.id] = track
        }

        var clock = Self.handle, busyUntil = clock
        for (index, item) in cues.enumerated() {
            guard var track = tracks[item.actor] else { continue }
            switch item.action {
            case let .speak(text):
                let recording = recordings[index]
                let duration = recording?.duration ?? LipSync.estimatedDuration(text, pace: item.emotion.pace)
                let visemes = recording?.visemes ?? LipSync.keys(for: text, duration: duration)
                track.lines.append(.init(time: clock, duration: duration, text: text, visemes: visemes, index: index))
                track.moods.append(.init(time: max(0, clock - 0.35), emotion: item.emotion, strength: intensity))
                track.clips.append(cue(at: max(0, clock - 0.25), for: item.actor, item.emotion, .talk, in: track))
                if let listener = actors.first(where: { $0.id != item.actor }) {
                    // People glance away while they find words and look back to land them.
                    track.gazes.append(.init(time: clock - 0.1, target: .actor(listener.id)))
                    if duration > 2.6 {
                        track.gazes.append(.init(time: clock + duration * 0.3, target: .away))
                        track.gazes.append(.init(time: clock + duration * 0.3 + 0.7, target: .actor(listener.id)))
                    }
                }
                tracks[item.actor] = track
                for other in actors where other.id != item.actor {
                    guard var listener = tracks[other.id] else { continue }
                    let mood = listener.moods.last?.emotion ?? .neutral
                    listener.clips.append(cue(at: clock + 0.15, for: other.id, mood, .listen, in: listener))
                    listener.moods.append(.init(time: clock + 0.3, emotion: mood, strength: intensity * 0.65))
                    listener.gazes.append(.init(time: clock + 0.2, target: .actor(item.actor)))
                    tracks[other.id] = listener
                }
                clock += duration + 0.28 + item.hold
            case let .pause(seconds):
                // A look that takes the place of a line, or a silence that is played, shows in the face.
                if seconds > 0, item.emotion != track.moods.last?.emotion {
                    track.moods.append(.init(time: clock, emotion: item.emotion, strength: intensity * 0.9))
                    tracks[item.actor] = track
                }
                clock += seconds + item.hold
            case let .walk(mark, gait, overlaps):
                let from = track.place(at: clock).position
                let distance = Double(simd_distance(from, mark.position))
                let start = max(clock, track.moves.last?.end ?? 0)
                let duration = max(0.7, distance / Self.speed(gait) + 0.35)
                track.moves.append(.init(
                    start: start, end: start + duration, from: from, to: mark.position, finalFacing: mark.facing, gait: gait
                ))
                track.posture = mark.posture
                track.clips.append(cue(at: start + duration - 0.25, for: item.actor, item.emotion, .idle, in: track))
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
        return Performance(duration: busyUntil + Self.handle, tracks: tracks)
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
        at time: Double, for actor: String, _ emotion: Emotion, _ activity: ActorTrack.Activity, in track: ActorTrack
    ) -> ActorTrack.ClipCue {
        let seated = track.posture == .sit
        let variant = track.clips.count
        // Start each use of a clip at a different place, so gestures do not repeat on cue.
        let offset = Double((variant * 37 + (actor.unicodeScalars.first.map { Int($0.value) } ?? 0) * 11) % 13)
        return .init(time: time, clip: emotion.clip(seated ? .sit : activity, female: track.isFemale, variant: variant), offset: offset)
    }
}
