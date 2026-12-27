import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Light on somebody's skin, as a camera with these settings sees it.
public enum FloorLight {
    /// Stops from middle grey.
    public static func stops(_ meter: MeterResult, _ camera: CameraState) -> Double {
        Exposure.stopsFromMiddleGrey(max(meter.lux, 1e-4) / .pi * Exposure.middleGrey * camera.exposure.luminanceScale)
    }

    /// The brighter side of a face.
    public static func stops(of person: String, _ meters: [String: MeterResult], _ camera: CameraState) -> Double? {
        let sides = ["left", "right", "front"].compactMap { meters["\(person).\($0)"] }
        return sides.isEmpty ? nil : sides.map { stops($0, camera) }.max()
    }
}

/// A take of a scene: what everybody did, on a clock of its own, and what a script supervisor wrote down about it.
public struct ActedTake: Sendable {
    public var scene: ScriptScene
    /// The part of the player. Nil when the company played and the player did something else.
    public var part: String?
    /// The body of the player. Nobody of the company has the same one that day.
    public var cast: String
    public var performance: Performance
    public var reading: Reading
    public var cues: [ScenePlay.Cue]
    public var number: Int

    /// Silence before the first word, so that an editor has something to cut.
    public static let handle = 1.0

    /// Who played a part in it.
    public func member(_ part: String) -> String { part == self.part ? cast : SetDay.partner(in: scene, as: part, cast: cast) }

    /// The scene of a film with this take in it. Angles and cuts are for somebody else to make.
    public func work(from work: SceneWork) -> SceneWork {
        var out = work
        out.performance = performance
        out.reading = reading.isEmpty ? nil : reading
        out.shots = []
        out.cuts = []
        out.start = 0.3
        out.end = nil
        for i in out.state.actors.indices {
            guard let track = performance.tracks[out.state.actors[i].id] else { continue }
            out.state.actors[i].cast = member(out.state.actors[i].id)
            out.state.actors[i].position = track.start
            out.state.actors[i].facing = track.facing
            out.state.actors[i].posture = track.posture
        }
        return out
    }
}

public extension FloorWorld {
    /// Cuts out what people did between two moments and gives them the names of their parts. `names` says who had which.
    func take(_ names: [String: String], from start: Double, to end: Double) -> Performance {
        var tracks: [String: ActorTrack] = [:]
        for (id, name) in names {
            guard let track = floor[id]?.track else { continue }
            var piece = track.piece(from: start, to: end)
            for i in piece.gazes.indices { if case let .actor(other) = piece.gazes[i].target { piece.gazes[i].target = .actor(names[other] ?? other) } }
            tracks[name] = piece
        }
        return Performance(duration: end - start, tracks: tracks)
    }
}

/// One thing that was looked at, how much it counts, and what somebody says about it when it was good and when it was not.
struct SheetNote: Sendable {
    var part: FloorVerdict.Part
    var weight: Double
    var good: String
    var bad: String
    /// How much it cost.
    var loss: Double { (1 - part.share) * weight }

    init(_ name: String, _ share: Double, _ note: String, weight: Double, good: String, bad: String) {
        part = .init(name, min(1, max(0, share)), note)
        (self.weight, self.good, self.bad) = (weight, good, bad)
    }
}

extension FloorVerdict {
    /// One note at a time, because nobody can work on three: the best thing when it went well, and the most expensive one when not.
    init(_ notes: [SheetNote], by: String) {
        self.init(parts: notes.map(\.part), weights: notes.map(\.weight), by: by, remark: "")
        let worst = notes.max { $0.loss < $1.loss }, best = notes.max { $0.part.share * $0.weight < $1.part.share * $1.weight }
        remark = (score >= 88 ? best?.good : worst?.bad) ?? "Once more, please."
    }
}

/// What a director sees in a take.
public enum TakeSheet {
    /// 1 while a value is within reach of what is wanted, and less the further it is away.
    static func near(_ value: Double, _ wanted: Double, within: Double, gone: Double) -> Double {
        let over: Double = abs(value - wanted) - within, width: Double = max(gone - within, 1e-6)
        return min(1, max(0, 1 - over / width))
    }

    static func mean(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }

    public static func verdict(_ play: ScenePlay) -> FloorVerdict {
        let mine = play.cues.filter { $0.part == play.part }, beats = play.scene.beats
        let lines = beats.indices.filter { i in
            guard case .line = beats[i].kind else { return false }
            return beats[i].part == play.part
        }
        // Whoever opens the scene answers nobody.
        let opener = beats.first?.part == play.part ? lines.first : nil
        let answers = mine.filter { $0.beat != opener }
        var entries = [cues(answers.filter { $0.wanted < 0.8 }), silences(answers.filter { $0.wanted >= 0.8 }), marks(play.arrivals)].compactMap(\.self)
        let spoken = play.samples.filter(\.isSpeaking)
        entries += [light(spoken.compactMap(\.stops)), frame(spoken), verbs(mine, beats)].compactMap(\.self)
        if mine.count < lines.count {
            // What was never said was not played.
            let share = Double(mine.count) / Double(max(lines.count, 1))
            entries.append(SheetNote("The words", share, say("\(mine.count) of \(lines.count) lines"), weight: 6 - 5 * share, good: "Word for word.", bad: "You dried. It happens to the best. Anna has the page."))
        }
        var verdict = FloorVerdict(entries, by: "frank")
        guard play.wandered > 2.5 else { return verdict }
        verdict.score = max(0, verdict.score - Int(min(12, (play.wandered - 2.5) * 3)))
        // Feet that go for a walk are only worth a note when there is nothing worse.
        if verdict.score < 88 {
            let worst = entries.max { $0.loss < $1.loss }
            let isFeet = play.wandered > 4 && (worst?.part.share ?? 1) > 0.6
            verdict.remark = isFeet ? "You walk because you are nervous, not because they are. Stand still, and say it." : worst?.bad ?? verdict.remark
        }
        return verdict
    }

    /// Cues: a thought between two lines, and not a hole.
    private static func cues(_ answers: [ScenePlay.Cue]) -> SheetNote? {
        guard !answers.isEmpty else { return nil }
        let share = mean(answers.map { near($0.gap, $0.wanted + 0.15, within: 0.55, gone: 3.2) }), gap = mean(answers.map(\.gap))
        let late = "You wait until it is your turn. Listen to them, and the line comes by itself.", early = "You were faster than the thought. Let it land before you answer."
        return SheetNote("On cue", share, say("\(gap, digits: 1) seconds between two lines"), weight: 2.5, good: "You listened. The lines came because they had to.", bad: gap > 0.9 ? late : early)
    }

    /// Silences that belong to somebody.
    private static func silences(_ answers: [ScenePlay.Cue]) -> SheetNote? {
        guard !answers.isEmpty else { return nil }
        let shares = answers.map { cue -> Double in
            let reach: Double = cue.wanted * 0.4 + 0.2, end: Double = cue.wanted * 1.2 + 1.6
            return near(cue.gap, cue.wanted + 0.2, within: reach, gone: end)
        }
        let isShort = answers.map { $0.gap - $0.wanted }.reduce(0, +) < 0
        let short = "The silence is yours. Take it. Nobody in the cinema will leave.", long = "That was not a pause, that was a holiday. Shorter."
        return SheetNote("The silence", mean(shares), say("\(mean(answers.map(\.gap)), digits: 1) seconds held"), weight: 1.5, good: "That silence said more than the page.", bad: isShort ? short : long)
    }

    private static func marks(_ arrivals: [ScenePlay.Arrival]) -> SheetNote? {
        guard !arrivals.isEmpty else { return nil }
        let shares = arrivals.map { near($0.miss, 0, within: 0.18, gone: 1.1) * ($0.isInTime ? 1 : 0.5) }, worst = (arrivals.map(\.miss).max() ?? 0) * 100
        return SheetNote("On the mark", mean(shares), say("\(worst, digits: 0) cm off at worst"), weight: 2, good: "On the mark, and you never looked down.",
                         bad: "You missed the mark. Count your steps back from it, and next time your feet will know.")
    }

    private static func light(_ stops: [Double]) -> SheetNote? {
        guard !stops.isEmpty else { return nil }
        let shares = stops.map { value -> Double in
            if value < -2.4 { return max(0, 1 - (-2.4 - value) / 2.5) }
            return value > 1.6 ? max(0, 1 - (value - 1.6) / 1.6) : 1
        }
        let middle = stops.sorted()[stops.count / 2]
        return SheetNote("In the light|on a sheet", mean(shares), say("\(middle, digits: 1, isSigned: true) stops on the face"), weight: 1.5, good: "You found the light every time.",
                         bad: "Your face was in the dark. When you feel the lamp warm on your cheek, you are in it.")
    }

    private static func frame(_ spoken: [ScenePlay.Sample]) -> SheetNote? {
        guard !spoken.isEmpty else { return nil }
        let share = Double(spoken.count { $0.isInFrame && !$0.isCovered }) / Double(spoken.count)
        return SheetNote("In the frame", share, say("\(share * 100, digits: 0)% of your words with your face"), weight: 1.5, good: "The camera had you all the time.",
                         bad: "I lost you behind the other one. If you cannot see the lens, the lens cannot see you.")
    }

    /// Something to do to the other one with every line, and not always the same.
    private static func verbs(_ mine: [ScenePlay.Cue], _ beats: [ScriptScene.Beat]) -> SheetNote? {
        guard mine.count > 1, !mine.contains(where: \.isLive) else { return nil }
        let shares = mine.map { cue -> Double in
            let off: Double = abs(cue.verb.push - beats[cue.beat].emotion.push)
            return 1 - min(1, max(0, off - 0.3) / 1.1)
        }
        let isFlat = mine.count > 2 && Set(mine.map(\.verb)).count == 1
        let flat = "You played the same thing every time. When it does not work on them, try something else.", other = "On one line you went the other way than the scene. It is allowed. Know why."
        return SheetNote("Something to play", mean(shares) * (isFlat ? 0.6 : 1), mine.map { $0.verb.verb.said }.joined(separator: " · "), weight: 2.5,
                         good: "Every line did something to them. That is acting.", bad: isFlat ? flat : other)
    }
}
