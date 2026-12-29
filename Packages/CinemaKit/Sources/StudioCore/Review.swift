import FilmScience
import Foundation
import StageModel
import Wording

/// One line of the notes a player reads after a take.
public struct ReviewNote: Hashable, Sendable {
    public var phrase: Phrase
    public var isGood: Bool

    public init(_ phrase: Phrase, isGood: Bool) {
        self.phrase = phrase
        self.isGood = isGood
    }

    public var text: String { phrase.said }
}

public extension Scoring {
    /// What it costs to be shown the answer, or to have a board checked.
    static let helpCost = 8

    /// Takes the price of help off a score, but never turns finished work into a fail.
    static func helped(_ score: Int, helps: Int) -> Int {
        let after = score - max(0, helps) * helpCost
        return score >= pass ? max(pass, after) : max(0, after)
    }

    /// A rolling take: the setup is read many times, and what counts is how well it held.
    static func take(_ samples: [[Goal.Result]]) -> Int {
        guard !samples.isEmpty else { return 0 }
        return samples.map(stage).reduce(0, +) / samples.count
    }

    /// The weakest moment of every goal during a take: what the notes should talk about.
    static func worst(_ samples: [[Goal.Result]]) -> [Goal.Result] {
        guard var out = samples.first else { return [] }
        for sample in samples { for i in out.indices where i < sample.count && sample[i].closeness < out[i].closeness { out[i] = sample[i] } }
        return out
    }

    /// Questions: full marks for the first answer, half for the second, a fifth for the third.
    static func spot(tries: [Int]) -> Int {
        guard !tries.isEmpty else { return 0 }
        let worth = tries.map { $0 <= 1 ? 1 : $0 == 2 ? 0.5 : $0 == 3 ? 0.2 : 0 }
        return Int((worth.reduce(0, +) / Double(tries.count) * 100).rounded())
    }
}

/// Writes the notes for each kind of lesson. Good or bad, every note says why it matters.
public enum Review {
    public static func stage(_ goals: [Goal], _ results: [Goal.Result], helps: Int) -> [ReviewNote] {
        zip(goals, results).map { goal, result in
            ReviewNote("\(goal.phrase): \(result.reading). \(result.isMet ? goal.metric.praise : goal.metric.warning)", isGood: result.isMet)
        } + help(helps)
    }

    public static func cues(taps: [Double], moments: [Double], tolerance: Double) -> [ReviewNote] {
        let (hits, stray) = Scoring.hits(taps: taps, moments: moments, tolerance: tolerance)
        let errors = hits.compactMap(\.error)
        var notes = [ReviewNote("\(errors.count) of \(hits.count) landed.", isGood: errors.count == hits.count)]
        if !errors.isEmpty {
            let mean = errors.reduce(0, +) / Double(errors.count), hundredths = Int((abs(mean) * 100).rounded())
            if abs(mean) < tolerance * 0.34 {
                notes.append(ReviewNote("On the frame. Nobody will know you were there, which is the point.", isGood: true))
            } else {
                notes.append(ReviewNote(mean < 0 ? "On average \(hundredths) hundredths of a second early. Wait for it." : "On average \(hundredths) hundredths of a second late. Start moving before the moment, not on it.", isGood: false))
            }
            let spread = (errors.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(errors.count)).squareRoot()
            if errors.count > 2 { notes.append(ReviewNote(spread < tolerance * 0.3 ? "Steady rhythm from first to last." : "The timing wanders. Listen for the pulse of the scene.", isGood: spread < tolerance * 0.3)) }
        }
        if stray > 0 { notes.append(ReviewNote(stray == 1 ? "1 extra tap. Every one is a noise somebody has to remove." : "\(stray) extra taps. Every one is a noise somebody has to remove.", isGood: false)) }
        return notes
    }

    public static func follow(_ control: FollowLesson.Control, samples: [Double], helps: Int) -> [ReviewNote] {
        guard !samples.isEmpty else { return [ReviewNote("The take stopped before anything was recorded.", isGood: false)] }
        let steady = Double(samples.count { $0 >= 0.8 }), held = Int((steady / Double(samples.count) * 100).rounded())
        let (good, bad): (Phrase, Phrase) = switch control {
        case .focus: ("The eyes stay sharp, so the audience stays with them.", "When the eyes go soft the audience stops listening. Learn the distances before the take.")
        case .pan: ("The frame leads and the actor follows it.", "The frame chases the actor. Start the pan with the first step, not after it.")
        case .boom: ("Close enough to hear the breath, and never in the picture.", "Too far away and the room is louder than the voice. Come down to the edge of the frame.")
        case .dolly: ("The face holds still while the world stretches. That is the whole trick.", "The face changes size, so the audience sees a zoom. Match the dolly to the lens.")
        }
        var notes = [ReviewNote("Held for \(held)% of the take.", isGood: held >= 75), ReviewNote(held >= 60 ? good : bad, isGood: held >= 60)]
        // Longest stretch that was lost, at the rate the samples came.
        var run = 0, worst = 0, end = 0
        for (i, s) in samples.enumerated() {
            run = s < 0.4 ? run + 1 : 0
            if run > worst { (worst, end) = (run, i) }
        }
        let share = Double(worst) / Double(samples.count)
        if share > 0.08 {
            let place = Double(end) / Double(samples.count)
            notes.append(ReviewNote(place < 0.34 ? "You lost it early on, and it took a while to come back." : place < 0.67 ? "You lost it in the middle, and it took a while to come back." : "You lost it near the end, and it took a while to come back.", isGood: false))
        } else {
            notes.append(ReviewNote("Whenever it slipped, you caught it quickly.", isGood: true))
        }
        return notes + help(helps)
    }

    public static func board(_ lesson: BoardLesson, _ board: [String: [String]], checks: Int, helps: Int) -> [ReviewNote] {
        var notes = lesson.demands.map { ReviewNote(Phrase($0.text), isGood: lesson.isMet($0, by: board)) }
        if checks <= 1, helps == 0 { notes.append(ReviewNote("Right the first time. The trucks can load.", isGood: true)) }
        if checks > 1 { notes.append(ReviewNote("Checked \(checks) times. Read the notes before you ask the room.", isGood: false)) }
        return notes + help(helps)
    }

    public static func mix(_ readings: [MixLesson.Reading], helps: Int) -> [ReviewNote] {
        readings.map { r in
            ReviewNote("\(r.label): \(r.text), \(r.place).", isGood: r.isMet)
        } + help(helps)
    }

    public static func spot(_ lesson: SpotLesson, tries: [Int]) -> [ReviewNote] {
        zip(lesson.rounds, tries).map { round, count in
            let answer = round.options.first(where: \.isRight)
            return ReviewNote("\(answer?.title ?? ""): \(answer?.why ?? "")", isGood: count <= 1)
        }
    }

    static func help(_ count: Int) -> [ReviewNote] {
        count == 0 ? [] : [ReviewNote(count == 1 ? "You asked to be shown once. That costs \(Scoring.helpCost) points." : "You asked to be shown \(count) times. That costs \(count * Scoring.helpCost) points.", isGood: false)]
    }
}

public extension MixLesson.Reading {
    /// The value the way a meter would print it.
    var text: String { MixLesson.format(value, unit: unit) }
    /// Where it stands against the window it should be in.
    var place: String { isMet ? "just right" : value < target.lowerBound ? "too low" : "too high" }
    /// How far it is from there, measured in windows.
    var distance: Double { max(target.lowerBound - value, value - target.upperBound, 0) / max(target.upperBound - target.lowerBound, 1e-6) }
}

public extension MixLesson {
    /// What to do next.
    struct Step: Hashable, Sendable {
        /// What is furthest from right. Nil when a fader has to go somewhere before any reading can gain from it.
        public var reading: Reading?
        /// The fader that has the longest way to go and helps, and which way it goes.
        public var control: Int
        public var isUp: Bool
    }

    /// Nil when everything is right.
    func next(for values: [Double]) -> Step? {
        let now = model(values), wrong = now.indices.filter { !now[$0].isMet }.sorted { now[$0].distance > now[$1].distance }
        guard !wrong.isEmpty else { return nil }
        // How far every fader is from where it could be, and what the readings say when it goes a little of that way.
        let ways = controls.indices.map { abs(solution[$0] - values[$0]) / (controls[$0].range.upperBound - controls[$0].range.lowerBound) }
        let after = controls.indices.map { i in
            var tried = values
            tried[i] += (solution[i] - values[i]) * min(0.05 / max(ways[i], 1e-9), 1)
            return model(tried)
        }
        for reading in wrong {
            let helpful = controls.indices.filter { now[reading].distance - after[$0][reading].distance > 1e-9 }
            if let best = helpful.max(by: { ways[$0] < ways[$1] }) { return Step(reading: now[reading], control: best, isUp: solution[best] > values[best]) }
        }
        let furthest = controls.indices.max { ways[$0] < ways[$1] } ?? 0
        return Step(control: furthest, isUp: solution[furthest] > values[furthest])
    }

    static func format(_ value: Double, unit: String) -> String {
        let digits = abs(value) < 10 && value != value.rounded() ? 1 : 0
        if unit.isEmpty { return say("\(value * 100, digits: 0)%") }
        if unit == "%" { return say("\(value, digits: digits)%") }
        return unit == "°" ? numeral(value, digits: digits, unit: unit) : say("\(value, digits: digits) \(unit)")
    }
}

public extension Metric {
    /// Why it matters, said when it went well.
    var praise: String { remark.good }
    /// Why it matters, said when it did not.
    var warning: String { remark.bad }

    private var remark: (good: String, bad: String) {
        switch self {
        case .headsInFrame, .sizeRatio: ("The size of the face tells us how much this matters.", "The size of a face tells us how much to care. This says the wrong amount.")
        case .headroom, .eyeY: ("The eyes sit where ours look first.", "Our eyes go to the upper third. Hers should already be there.")
        case .leadRoom, .thirds, .eyeX: ("The empty space has a job.", "The empty space is on the wrong side, and it feels like an accident.")
        case .heightAboveEyes, .tilt: ("The height of the camera has picked a side.", "At this height the camera has no opinion about them.")
        case .offEyeline: ("We stand where somebody stands, and see what they see.", "From here the camera is a third person in the room, and nobody invited it.")
        case .roll: ("The floor has gone before anyone has said so.", "Too little reads as a mistake, too much as a joke.")
        case .distance, .focalLength: ("The distance keeps the face honest.", "Distance bends a face. The lens only crops it.")
        case .tStop, .shutter, .frameRate, .sensitivity, .neutralDensity: ("The setting pays for what you wanted.", "Every stop you take here has to be paid back somewhere else.")
        case .softness, .softnessAt: ("Focus tells us who to listen to.", "Focus is a pointing finger, and this one points at the wrong thing.")
        case .faceStops, .pictureStops, .plateExposure: ("The light is where the lab can use it.", "Outside this range the lab has nothing left to work with.")
        case .contrast, .pictureContrast, .gradeContrast: ("The shadow side is doing its share of the acting.", "The shadow says how much is hidden. This hides the wrong amount.")
        case .rim: ("The edge lifts them off the background.", "Without that edge the head sinks into the wall.")
        case .keyAngle, .keyElevation: ("The nose shadow falls where painters put it.", "The angle of the key draws the face. Walk the lamp round and watch the nose shadow.")
        case .keySize: ("Large and close is what makes light soft.", "A small source cuts hard shadows, however dim it is.")
        case .warmth, .pictureWarmth: ("Skin looks the way the story needs it to.", "Audiences forgive a blue wall. They never forgive blue skin.")
        case .sameSide: ("They still look at each other across the cut.", "Cross the line and they both stare the same way.")
        case .angleFrom: ("The cut will feel like a new thought.", "Too close to the last angle, the cut becomes a hiccup.")
        case .inFrame: ("They are in the shot, which is where the scene is.", "They fell out of the frame.")
        case .offScreen: ("We cannot see them, so we make them up, and what we make up is stronger.", "As long as we can see them, there is nothing left to imagine.")
        case .flicker: ("Whole pulses of light in every frame.", "Each frame catches a different part of the pulse, and the wall throbs.")
        case .clipped: ("The highlights still hold detail.", "Burnt highlights hold nothing. No lab can bring them back.")
        case .haze, .wetness: ("The air and the ground carry the light.", "The lamp has nothing to catch on.")
        case .hour: ("The sun is giving you its best forty minutes.", "The trucks are ready and the sun is not.")
        case .aspect, .lensFamily: ("The glass and the frame fit the scene.", "The frame does not suit what has to fit in it.")
        case .support: ("The camera moves the way the scene feels.", "The way it moves tells the wrong story.")
        case .gap: ("The distance between them says it before they do.", "The space between them is telling a different story.")
        case .lampsOn: ("Every lamp has a reason.", "A lamp nobody can explain is a lamp the audience will notice.")
        case .gearInShot: ("Nobody will ever know it was there.", "The audience sees your gear, and from then on they see nothing else.")
        case .wardrobeSaturation, .hueDistance, .paintBrightness, .pictureSaturation: ("The colours keep the person in front of the wall.", "When the clothes match the wall, the actor becomes furniture.")
        case .struck: ("What is left on the shelf tells the truth.", "Everything in shot is evidence. This piece lies.")
        case .powder: ("Calm skin for a calm scene.", "Shine reads as fear. Chalk reads as theatre.")
        case .greenLeft, .spill: ("Nobody will ask where the green went.", "One green edge and the whole illusion goes.")
        case .plateBlur: ("The background sits behind the actor, where the lens would put it.", "The lens would never see the background this way.")
        case .look: ("The film has one mood, and this is it.", "The look has not taken hold yet.")
        }
    }
}
