import FilmScience
import Foundation
import StageModel
import simd

/// The rules of a continuous task: what the hand controls and how right it is from moment to moment.
public struct FollowSession: Sendable {
    public let lesson: FollowLesson
    public let performance: Performance
    public private(set) var camera: CameraState
    /// Microphone tip, for boom work.
    public private(set) var microphone = SIMD3<Float>(0, 2.2, 0)
    public private(set) var samples: [Double] = []

    private let start: CameraState
    private let wantedHeads: Double

    public init(lesson: FollowLesson, performance: Performance, base: CameraState, people: People) {
        self.lesson = lesson
        self.performance = performance
        camera = lesson.camera(base, people)
        start = camera
        if case let .dolly(id) = lesson.control, let subject = people[id]?.framed(by: camera) { wantedHeads = 1 / subject.headHeight } else { wantedHeads = 3 }
        if let a = people["a"], let b = people["b"] { microphone = (a.mouth + b.mouth) / 2 + SIMD3(0, 0.9, 0) }
    }

    /// Range of the hand control along each axis.
    public var controlRange: (x: ClosedRange<Double>, y: ClosedRange<Double>) {
        switch lesson.control {
        case .focus: (0.6 ... 9, 0 ... 0)
        case .pan: (Double(start.yaw) - 1.2 ... Double(start.yaw) + 1.2, 0 ... 0)
        case .boom: (0 ... 1, 1.75 ... 2.5)
        case .dolly: (0 ... 1, 0 ... 0)
        }
    }

    /// Who matters at a moment.
    public func subject(at time: Double) -> String {
        switch lesson.control {
        case let .focus(cues) where !cues.isEmpty: return cues.last { $0.time <= time }?.actor ?? cues[0].actor
        case let .pan(id, _), let .dolly(id): return id
        case .focus, .boom: return performance.speaker(around: time) ?? "a"
        }
    }

    /// While the player turns the focus ring somebody else operates, and keeps an actor who walks in the frame. Two
    /// people who talk share a frame that stays where it is.
    private func held(_ camera: CameraState, people: People) -> CameraState {
        guard case let .focus(cues) = lesson.control, let cue = cues.first, let person = people[cue.actor] else { return camera }
        var held = camera
        Operator.compose(&held, on: person.eyes, at: SIMD2(0.5, 0.36))
        return held
    }

    /// The seconds of the performance that are the take.
    public var span: ClosedRange<Double> {
        let first = lesson.start(in: performance)
        return first ... max(first, min(first + (lesson.lasts ?? .infinity), performance.duration))
    }
    /// How long the zoom takes, in seconds.
    private var zoomLength: Double { min(span.upperBound - span.lowerBound - 1, 14) }

    /// Applies the hand and returns how right this moment is, 0 to 1.
    @discardableResult
    public mutating func play(time: Double, x: Double, y: Double = 0, people: People, keeps: Bool = true) -> Double {
        let id = subject(at: time)
        var right = 0.0
        switch lesson.control {
        case .focus:
            camera = held(camera, people: people)
            camera.focusDistance = x
            if let p = people[id]?.framed(by: camera) { right = Composition.falloff(camera.softness(at: p.distance), inside: 0 ... 1.2, softness: 6) }
        case let .pan(_, place):
            camera.yaw = Float(x)
            if let p = people[id]?.framed(by: camera) {
                right = Composition.falloff(abs(p.eyes.x - place), inside: 0 ... 0.06, softness: 0.24)
                camera.focusDistance = p.distance
            }
        case .boom:
            if let a = people["a"], let b = people["b"] {
                microphone = simd_mix(a.mouth, b.mouth, SIMD3(repeating: Float(x)))
                microphone.y = Float(y)
                let isInShot = CameraGeometry(camera).project(microphone - SIMD3(0, 0.12, 0)).map { (0 ... 1).contains($0.frame.x) && $0.frame.y > 0 && $0.frame.y < 1 } ?? false
                let mouth = people[id]?.mouth ?? a.mouth
                right = isInShot ? 0 : Composition.falloff(Double(simd_distance(microphone, mouth)), inside: 0 ... 0.72, softness: 0.8)
            }
        case .dolly:
            let t = Ease.smooth(min(1, max(0, (time - span.lowerBound - 1) / zoomLength)))
            camera.focalLength = 85 + (32 - 85) * t
            if let p = people[id] {
                let far = start.position, away = simd_normalize(far - p.eyes), distance = simd_distance(far, p.eyes)
                camera.position = p.eyes + away * distance * Float(1 - x * 0.8)
                Operator.compose(&camera, on: p.eyes, at: SIMD2(0.5, 0.36))
                camera.focusDistance = Operator.focusDistance(camera, to: p.eyes)
                if let f = p.framed(by: camera) { right = Composition.falloff(abs(log2(1 / f.headHeight / wantedHeads)), inside: 0 ... 0.12, softness: 0.7) }
            }
        }
        if keeps { keep(right, until: time) }
        return right
    }

    /// Samples a second. Every second of a take counts the same, however fast the pictures come.
    public static let sampleRate = 30.0

    private mutating func keep(_ right: Double, until time: Double) {
        let due = Int((time - span.lowerBound) * Self.sampleRate) + 1
        if due > samples.count { samples += repeatElement(right, count: due - samples.count) }
    }

    /// Ends the take. What was never played was not held.
    public mutating func close() {
        let missing = Int((span.upperBound - span.lowerBound) * Self.sampleRate) - samples.count
        if !samples.isEmpty, Double(missing) > Self.sampleRate / 2 { samples += repeatElement(0, count: missing) }
    }

    /// Where a perfect hand would be now. Used for the hint line and to test that the lesson can be won.
    public func ideal(at time: Double, people: People) -> (x: Double, y: Double) {
        let id = subject(at: time)
        switch lesson.control {
        case .focus: return (people[id].map { Operator.focusDistance(held(camera, people: people), to: $0.eyes) } ?? 2, 0)
        case let .pan(_, place):
            guard let p = people[id] else { return (Double(camera.yaw), 0) }
            var c = camera
            Operator.compose(&c, on: p.eyes, at: SIMD2(place, 0.36))
            return (Double(c.yaw), 0)
        case .boom:
            var probe = self
            let x = id == "a" ? 0.0 : 1.0
            for y in stride(from: 1.75, through: 2.5, by: 0.03) where probe.play(time: time, x: x, y: y, people: people, keeps: false) > 0 { return (x, y + 0.03) }
            return (x, 2.5)
        case .dolly:
            var probe = self
            let best = stride(from: 0.0, through: 1, by: 0.01).max { probe.play(time: time, x: $0, people: people, keeps: false) < probe.play(time: time, x: $1, people: people, keeps: false) }
            return (best ?? 0, 0)
        }
    }

    public var score: Int { Scoring.follow(samples) }
}

public extension Performance {
    /// Who is speaking, or who speaks next.
    func speaker(around time: Double) -> String? {
        let lines = tracks.flatMap { id, track in track.lines.map { (id, $0.time - 0.25, $0.time + $0.duration) } }.sorted { $0.1 < $1.1 }
        return (lines.last { $0.1 <= time } ?? lines.first)?.0
    }

    /// Where nobody speaks for longer than it takes to draw a breath, the end of the scene included.
    var silences: [ClosedRange<Double>] {
        let lines = lines.map(\.line), ends = lines.map { $0.time + $0.duration }
        return zip(ends, lines.dropFirst().map(\.time) + [duration]).filter { $1 - $0 > 0.55 }.map { $0 ... $1 }
    }

    var lines: [(actor: String, line: ActorTrack.Line)] {
        tracks.flatMap { id, track in track.lines.map { (actor: id, line: $0) } }.sorted { $0.line.time < $1.line.time }
    }
}

public extension CueLesson {
    /// The moments to hit, read from the performance itself.
    func times(in performance: Performance, troupe: Troupe) -> [Double] { moments.times(in: performance, footsteps: troupe.footsteps) }
}

public extension CueLesson.Moments {
    func times(in performance: Performance, footsteps: (ActorTrack) -> [Double]) -> [Double] {
        switch self {
        case let .footsteps(id): performance.tracks[id].map(footsteps) ?? []
        case let .lines(id, lead): performance.lines.filter { $0.actor == id }.map { max(0.2, $0.line.time - lead) }
        case let .hearing(id, lag): performance.lines.filter { $0.actor != id }.map { $0.line.time + $0.line.duration + lag }
        case let .silences(lead): performance.silences.map { $0.upperBound < performance.duration ? max($0.lowerBound + 0.2, $0.upperBound - lead) : $0.lowerBound + 0.6 }
        case let .fixed(times): times
        }
    }
}
