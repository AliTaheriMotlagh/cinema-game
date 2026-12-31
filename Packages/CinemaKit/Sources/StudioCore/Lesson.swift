import FilmScience
import Foundation
import StageModel
import simd

/// Controls a stage lesson hands to the player.
public enum Tool: String, Codable, CaseIterable, Sendable {
    case move, height, lens, iris, focus, shutter, frameRate, sensitivity, filter, whiteBalance, roll, support, aspect, family, diffusion
    case lights, grip, practicals, hour, haze, rain, paint, wardrobe, powder, dressing, blocking, grade, key
}

/// A set to dress, light and photograph until every goal is met.
public struct StageLesson: Sendable {
    public var tools: [Tool]
    public var goals: [Goal]
    public var start: Setup
    /// Puts the camera and lamps in their opening places, once the actors stand on their marks.
    public var prepare: @Sendable (inout Setup, People) -> Void
    /// One good answer. Tests use it to prove the lesson can be won.
    public var solve: @Sendable (inout Setup, People) -> Void
    /// What the actors play while the player works. Empty means they wait on their marks.
    public var cues: [SceneCue]
    /// Scopes the monitor offers, and whether the first view is false colour.
    public var showsFalseColour: Bool
}

/// Something must be done at the right moment while a scene plays.
public struct CueLesson: Sendable {
    public enum Moments: Hashable, Sendable {
        case footsteps(String)
        /// Starts of an actor's lines, `lead` seconds early.
        case lines(String, lead: Double)
        /// `lag` seconds after somebody has finished saying something to this actor.
        case hearing(String, lag: Double)
        /// The end of every silence, `lead` seconds before the next word, and a breath after the last one.
        case silences(lead: Double)
        case fixed([Double])
    }

    public var scene: String
    public var prompt: String
    public var button: String
    public var moments: Moments
    /// Seconds either side that still count.
    public var tolerance: Double
    public var sound: String
    /// Changes the lit set for this lesson. It is given everyone on their first marks.
    public var dress: @Sendable (inout StageState, People) -> Void = { _, _ in }
}

/// Keep something right, continuously, while a scene plays.
public struct FollowLesson: Sendable {
    public enum Control: Hashable, Sendable {
        /// Turn the focus ring to hold whoever matters, listed as (time, actor).
        case focus([FocusCue])
        /// Pan to keep an actor at a place across the frame.
        case pan(String, x: Double)
        /// Keep the microphone over whoever speaks, and above the frame line.
        case boom
        /// Push the dolly so the actor stays the same size.
        case dolly(String)
    }

    public struct FocusCue: Hashable, Sendable {
        public var time: Double
        public var actor: String
    }

    public var scene: String
    public var prompt: String
    public var control: Control
    /// The spoken line, counted from nought, with which the take begins, where the lesson needs only the end of a scene.
    public var opens: Int?
    /// Seconds after which the take is over, where the scene goes on for longer than the lesson needs.
    public var lasts: Double?
    /// Changes the lit set for this lesson. It is given everyone where they are when the take begins.
    public var dress: @Sendable (inout StageState, People) -> Void
    public var camera: @Sendable (CameraState, People) -> CameraState

    public init(
        scene: String, prompt: String, control: Control, opens: Int? = nil, lasts: Double? = nil, dress: @escaping @Sendable (inout StageState, People) -> Void = { _, _ in },
        camera: @escaping @Sendable (CameraState, People) -> CameraState
    ) {
        self.scene = scene
        self.prompt = prompt
        self.control = control
        self.opens = opens
        self.lasts = lasts
        self.dress = dress
        self.camera = camera
    }

    /// The second of the performance at which the take begins: a breath before the line.
    public func start(in play: Performance) -> Double {
        guard let opens, case let lines = play.lines, lines.indices.contains(opens) else { return 0 }
        return max(0, lines[opens].line.time - 0.7)
    }
}

/// Arrange cards in columns under the pressure of rules.
public struct BoardLesson: Sendable {
    public struct Card: Identifiable, Hashable, Sendable {
        public var id: String
        public var title: String
        public var detail: String
        public var size: Double
        public var tint: Int
    }

    public struct Slot: Identifiable, Hashable, Sendable {
        public var id: String
        public var title: String
        public var capacity: Double
    }

    public enum Rule: Hashable, Sendable {
        case placeAll
        case capacity
        case before(String, String)
        case inSlot(String, [String])
        case together([String])
        case apart(String, String)
        /// Cards must follow each other in exactly this order inside the board.
        case order([String])
    }

    public struct Demand: Hashable, Sendable {
        public var text: String
        public var rule: Rule
    }

    public var prompt: String
    public var unit: String
    public var cards: [Card]
    public var slots: [Slot]
    public var demands: [Demand]
    public var solution: [String: [String]]

    public func isMet(_ demand: Demand, by board: [String: [String]]) -> Bool {
        let order = slots.flatMap { board[$0.id] ?? [] }
        func place(_ id: String) -> Int? { order.firstIndex(of: id) }
        func slot(_ id: String) -> String? { slots.first { board[$0.id]?.contains(id) == true }?.id }
        switch demand.rule {
        case .placeAll: return Set(order) == Set(cards.map(\.id))
        case .capacity:
            return !order.isEmpty && slots.allSatisfy { s in (board[s.id] ?? []).reduce(0) { sum, id in sum + (cards.first { $0.id == id }?.size ?? 0) } <= s.capacity + 1e-9 }
        case let .before(a, b):
            guard let x = place(a), let y = place(b) else { return false }
            return x < y
        case let .inSlot(card, allowed): return slot(card).map(allowed.contains) ?? false
        case let .together(ids):
            guard let first = ids.first.flatMap(slot) else { return false }
            return ids.allSatisfy { slot($0) == first }
        case let .apart(a, b):
            guard let x = slot(a), let y = slot(b) else { return false }
            return x != y
        case let .order(ids):
            let places = ids.compactMap(place)
            return places.count == ids.count && places == places.sorted()
        }
    }
}

/// Sliders whose results pull against each other.
public struct MixLesson: Sendable {
    public struct Control: Identifiable, Hashable, Sendable {
        public var id: String
        public var title: String
        public var range: ClosedRange<Double>
        public var start: Double
        public var unit: String

        public init(id: String, title: String, range: ClosedRange<Double>, start: Double, unit: String) {
            self.id = id
            self.title = title
            self.range = range
            self.start = start
            self.unit = unit
        }
    }

    public struct Reading: Hashable, Sendable {
        public var label: String
        public var value: Double
        public var target: ClosedRange<Double>
        public var unit: String
        public var isMet: Bool { target.contains(value) }

        public init(label: String, value: Double, target: ClosedRange<Double>, unit: String) {
            self.label = label
            self.value = value
            self.target = target
            self.unit = unit
        }
    }

    /// What the speakers play while the player works.
    public enum Preview: Hashable, Sendable { case none, mix, score, budget }

    public var prompt: String
    public var controls: [Control]
    public var preview: Preview
    public var model: @Sendable ([Double]) -> [Reading]
    public var solution: [Double]
}

/// Look closely, then choose.
public struct SpotLesson: Sendable {
    public struct Option: Hashable, Sendable {
        public var title: String
        public var detail: String
        public var isRight: Bool
        public var why: String
    }

    /// A picture the stage can photograph, framed and lit once the actors stand on their marks.
    public struct Still: Sendable {
        public var setup: Setup
        public var emotion: Emotion
        public var frame: @Sendable (inout Setup, People) -> Void

        public init(_ setup: Setup, _ emotion: Emotion = .neutral, frame: @escaping @Sendable (inout Setup, People) -> Void = { _, _ in }) {
            self.setup = setup
            self.emotion = emotion
            self.frame = frame
        }
    }

    public struct Round: Sendable {
        public var question: String
        /// A picture that comes before the others, with its caption.
        public var first: Still?
        public var caption = ""
        /// One picture to study, two takes to compare, or one for every option.
        public var pictures: [Still]
        public var options: [Option]

        /// Every picture of the round, in the order they are looked at.
        public var stills: [Still] { (first.map { [$0] } ?? []) + pictures }
    }

    public var rounds: [Round]
}

public struct Lesson: Identifiable, Sendable {
    public enum Activity: Sendable {
        case stage(StageLesson)
        case cue(CueLesson)
        case follow(FollowLesson)
        case board(BoardLesson)
        case mix(MixLesson)
        case spot(SpotLesson)
        case floor(FloorLesson)
    }

    public var id: String
    public var role: String
    public var title: String
    /// Why it matters, in a few sentences.
    public var principle: String
    /// What to do, step by step.
    public var steps: [String]
    public var activity: Activity

    /// What a job asks of whoever learns it, in order. The director's road runs through other people's departments.
    public static func lessons(for role: String) -> [Lesson] { roads[role] ?? [] }

    private static let roads: [String: [Lesson]] = Dictionary(uniqueKeysWithValues: Role.all.map { role in
        (role.id, Chapter.path(of: role.id).map { $0.flatMap(\.lessons).compactMap(named) } ?? Curriculum.all.filter { $0.role == role.id })
    })
    public static func named(_ id: String) -> Lesson? { Curriculum.all.first { $0.id == id } }
}

/// Scores for each kind of activity, all from 0 to 100.
public enum Scoring {
    public static let pass = 60

    public static func stage(_ results: [Goal.Result]) -> Int {
        guard !results.isEmpty else { return 0 }
        let total: Double = results.map(\.closeness).reduce(0, +)
        return Int((total / Double(results.count) * 100).rounded(.down))
    }

    public struct Hit: Hashable, Sendable {
        public var moment: Double
        /// Early (negative) or late, in seconds. Nil when missed.
        public var error: Double?
    }

    /// Matches taps to moments, nearest first, each tap used once.
    public static func hits(taps: [Double], moments: [Double], tolerance: Double) -> (hits: [Hit], stray: Int) {
        var free = Set(taps.indices)
        var result = moments.map { Hit(moment: $0, error: nil) }
        var pairs: [(moment: Int, tap: Int, distance: Double)] = []
        for m in moments.indices { for t in taps.indices where abs(taps[t] - moments[m]) <= tolerance { pairs.append((m, t, abs(taps[t] - moments[m]))) } }
        pairs.sort { $0.distance < $1.distance }
        for (m, t, _) in pairs where result[m].error == nil && free.contains(t) {
            result[m].error = taps[t] - moments[m]
            free.remove(t)
        }
        return (result, free.count)
    }

    public static func cues(taps: [Double], moments: [Double], tolerance: Double) -> Int {
        guard !moments.isEmpty else { return 0 }
        let (hits, stray) = hits(taps: taps, moments: moments, tolerance: tolerance)
        // A perfect third of the window earns full marks, then the score falls to 40% at the edge.
        let total = hits.reduce(0.0) { sum, hit in
            guard let e = hit.error else { return sum }
            let beyond: Double = max(0, abs(e) / tolerance - 0.34) / 0.66
            return sum + 1 - 0.6 * beyond
        }
        return max(0, Int((total / Double(moments.count) * 100).rounded()) - stray * 4)
    }

    /// `samples` hold how right each moment was, 0 to 1.
    public static func follow(_ samples: [Double]) -> Int {
        guard !samples.isEmpty else { return 0 }
        return Int((samples.reduce(0, +) / Double(samples.count) * 100).rounded())
    }

    public static func board(_ lesson: BoardLesson, _ board: [String: [String]]) -> Int {
        lesson.demands.count { lesson.isMet($0, by: board) } * 100 / max(lesson.demands.count, 1)
    }

    public static func mix(_ readings: [MixLesson.Reading]) -> Int {
        guard !readings.isEmpty else { return 0 }
        let total = readings.reduce(0.0) { sum, r in
            if r.isMet { return sum + 1 }
            let miss: Double = r.value < r.target.lowerBound ? r.target.lowerBound - r.value : r.value - r.target.upperBound
            let window: Double = max(r.target.upperBound - r.target.lowerBound, 1e-6)
            return sum + max(0, 0.8 - miss / window * 0.5)
        }
        return Int((total / Double(readings.count) * 100).rounded(.down))
    }

    public static func stars(_ score: Int) -> Int { score >= 92 ? 3 : score >= 78 ? 2 : score >= pass ? 1 : 0 }
}
