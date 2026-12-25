import Foundation
import StageModel
import Wording

/// A day on the floor: one scene, two actors, a clock, and everything a director decides between breakfast and wrap.
public struct FloorLesson: Sendable {
    public var scene: String
    public var prompt: String
    /// Minutes between the first setup and the moment the crew goes home.
    public var minutes: Int
    /// How the actors play it before anybody has spoken to them, and why that is not enough.
    public var arrival: Reading
    public var opening: String
    public var aims: [Aim]
    /// Angles the editor cannot do without, and angles that would spoil it.
    public var needs: [AutoCrew.Angle]
    public var avoids: [AutoCrew.Angle] = []
    public var troubles: [Trouble]
    /// The sun on the way down: the hour at the start and at the end of the day, and the minute after which there is no
    /// sky left for a wide shot.
    public var sun: Sun?
    /// A day that goes well, for whoever asks to be shown and for the tests.
    public var solution: Solution

    public struct Sun: Hashable, Sendable {
        public var from: Double
        public var to: Double
        public var lastSky: Int
    }

    public struct Solution: Sendable {
        public var reading: Reading
        public var order: [AutoCrew.Angle]
        public var answers: [String: Int]
    }

    public var script: ScriptScene { .named(scene) }
}

/// Something the scene has to do to whoever watches it.
public struct Aim: Hashable, Sendable {
    public enum Rule: Hashable, Sendable {
        /// `from` leads until a line, and `to` leads from that line on.
        case turn(from: String, to: String, at: Int)
        /// These lines are played with one of these verbs, or not spoken at all.
        case play([Int], Set<Emotion>)
        /// Every line of a part pushes harder than the one before it.
        case climb(String, by: Double)
        /// Nobody plays the same verb twice running.
        case neverTwice
        /// At least so much silence after a line.
        case hold(after: Int, atLeast: Double)
        /// Exactly so many lines are taken out and left to the face.
        case silent(Int)
        /// Neighbouring lines push in different directions.
        case clash(Double, pairs: Int)
        /// One pause in the whole scene, and this is the line it comes before.
        case onePause(before: Int)
    }

    public var text: String
    public var why: String
    public var rule: Rule

    public init(_ text: String, _ rule: Rule, why: String) {
        self.text = text
        self.rule = rule
        self.why = why
    }

    /// How close a reading comes, 0 to 1. Only 1 is done.
    public func check(_ reading: Reading, in script: ScriptScene) -> Double {
        let lines = script.spoken(in: reading)
        func mean(_ part: String, _ keep: (Int) -> Bool) -> Double? {
            let pushes = lines.filter { $0.part == part && keep($0.beat) }.map(\.verb.push)
            return pushes.isEmpty ? nil : pushes.reduce(0, +) / Double(pushes.count)
        }
        switch rule {
        case let .turn(from, to, at):
            // A lead that nobody could miss.
            let clear = 0.3
            let before = mean(from) { $0 < at }.flatMap { a in mean(to) { $0 < at }.map { a - $0 } } ?? 0
            let after = mean(to) { $0 >= at }.flatMap { a in mean(from) { $0 >= at }.map { a - $0 } } ?? 0
            return (min(1, max(0, before / clear)) + min(1, max(0, after / clear))) / 2
        case let .play(beats, verbs):
            let right = beats.count { reading[$0].isCut || verbs.contains(script.verb($0, in: reading)) }
            return Double(right) / Double(max(beats.count, 1))
        case let .climb(part, by):
            let pushes = lines.filter { $0.part == part }.map(\.verb.push)
            guard pushes.count > 1, let first = pushes.first, let last = pushes.last else { return 0 }
            let steps = zip(pushes, pushes.dropFirst()), rising = Double(steps.count { $1 > $0 }) / Double(pushes.count - 1)
            return rising * 0.7 + 0.3 * min(1, max(0, (last - first) / by))
        case .neverTwice:
            var pairs = 0, fresh = 0
            for part in Set(lines.map(\.part)) {
                let verbs = lines.filter { $0.part == part }.map(\.verb)
                for (a, b) in zip(verbs, verbs.dropFirst()) { pairs += 1; if a != b { fresh += 1 } }
            }
            return pairs == 0 ? 0 : Double(fresh) / Double(pairs)
        case let .hold(after, seconds):
            return min(1, script.silence(after: after, in: reading) / seconds)
        case let .silent(count):
            let cut = script.beats.indices.count { if case .line = script.beats[$0].kind { reading[$0].isCut } else { false } }
            return cut == count ? 1 : cut > count ? 0.3 : Double(cut) / Double(max(count, 1))
        case let .clash(least, pairs):
            let good = zip(lines, lines.dropFirst()).count { abs($0.verb.push - $1.verb.push) >= least - 1e-9 }
            return min(1, Double(good) / Double(max(pairs, 1)))
        case let .onePause(line):
            var others = 0, isThere = false
            for (one, two) in zip(lines, lines.dropFirst()) {
                let silence = script.silence(after: one.beat, in: reading)
                if two.beat == line { isThere = silence >= 0.5 } else if silence > 0.05 { others += 1 }
            }
            return (isThere ? 0.5 : 0) + 0.5 / Double(1 + others * 2)
        }
    }

    public func isMet(_ reading: Reading, in script: ScriptScene) -> Bool { check(reading, in: script) > 0.999 }
}

/// Something goes wrong, or somebody needs an answer.
public struct Trouble: Identifiable, Hashable, Sendable {
    public struct Answer: Hashable, Sendable {
        public var text: String
        /// What came of it, and why.
        public var result: String
        public var isWise: Bool
        public var minutes = 0
        /// Trust won or lost, by part.
        public var trust: [String: Double] = [:]
        /// The day gets shorter by this much.
        public var lost = 0

        public init(_ text: String, _ result: String, isWise: Bool, minutes: Int = 0, trust: [String: Double] = [:], lost: Int = 0) {
            self.text = text
            self.result = result
            self.isWise = isWise
            self.minutes = minutes
            self.trust = trust
            self.lost = lost
        }
    }

    public var id: String
    /// The first quiet moment after this minute.
    public var minute: Int
    public var who: String
    public var text: String
    public var answers: [Answer]

    public init(_ id: String, at minute: Int, who: String, _ text: String, _ answers: [Answer]) {
        self.id = id
        self.minute = minute
        self.who = who
        self.text = text
        self.answers = answers
    }
}

/// What can spoil a take while everybody watches the actors.
public enum Fault: String, Codable, CaseIterable, Sendable {
    case boom, plane, focus, bump, lamp

    public var note: String {
        switch self {
        case .boom: "The microphone hangs in the top of the frame"
        case .plane: "An aeroplane flies through the words"
        case .focus: "The eyes go soft"
        case .bump: "Somebody walks into the camera"
        case .lamp: "A lamp goes out"
        }
    }

    /// Seconds it lasts. A lamp that has died stays dead.
    public var length: Double {
        switch self {
        case .boom: 1.8
        case .plane: 4.5
        case .focus: 1.9
        case .bump: 0.7
        case .lamp: 60
        }
    }
}

/// How somebody's work changes over a day in front of a camera.
public enum Temper: String, Sendable {
    /// Never better than the first time.
    case sprinter
    /// The same all day, and a little better in the middle.
    case steady
    /// Has to find it, and then does.
    case slowBurn

    public static func of(_ member: String) -> Temper {
        switch member {
        case "walter", "ruth", "theo": .sprinter
        case "sam", "otis": .slowBurn
        default: .steady
        }
    }

    public var note: String {
        switch self {
        case .sprinter: "Best the first time. Do not wear it out."
        case .steady: "The same every time. Shoot when it suits you."
        case .slowBurn: "Finds it late. Save the close-up."
        }
    }

    /// Quality, 0 to 1, after so many runs through the scene.
    func quality(after runs: Double) -> Double {
        let curve: [Double] = switch self {
        case .sprinter: [1, 1, 0.94, 0.84, 0.72, 0.6, 0.5]
        case .steady: [0.84, 0.9, 0.95, 0.95, 0.92, 0.88, 0.82, 0.74, 0.66]
        case .slowBurn: [0.55, 0.68, 0.82, 0.93, 1, 1, 0.98, 0.92, 0.84, 0.74]
        }
        let x = min(max(runs, 0), Double(curve.count - 1)), i = min(Int(x), curve.count - 2), t = x - Double(i)
        return curve[i] * (1 - t) + curve[i + 1] * t
    }
}

/// The rules of the floor. Nothing here draws or plays: the station asks what a decision costs, tells the day what was
/// decided, and shows what became of it.
public struct ShootingDay: Sendable {
    public enum Phase: Hashable, Sendable {
        /// Between takes: notes, rehearsals and the next setup.
        case floor
        case rolling
        /// A whole take is in the can. Print it, or go again.
        case judging
        case trouble(Trouble)
        case wrapped
    }

    public struct Take: Hashable, Sendable {
        public var number: Int
        public var angle: AutoCrew.Angle
        public var reading: Reading
        /// How good the people it looks at were, 0 to 1.
        public var quality: Double
        public var fault: Fault?
        /// Where in the scene the fault shows, as a share of its length.
        public var faultAt = 0.5
    }

    public struct Player: Hashable, Sendable {
        public var part: String
        public var member: String
        public var runs = 0.0
        public var trust = 0.75
        /// New notes since they last ran the scene.
        public var carrying = 0

        public var temper: Temper { .of(member) }
        public var isCrowded: Bool { carrying > ShootingDay.notesAtOnce }
        /// Trust won, or lost.
        mutating func believe(_ change: Double) { trust = min(1, max(0, trust + change)) }
        public var quality: Double { max(0.1, temper.quality(after: runs) * (0.7 + 0.3 * trust) - (isCrowded ? 0.2 : 0)) }
    }

    /// Notes an actor can carry into one run. The next one pushes the first one out.
    public static let notesAtOnce = 2
    public static let noteCost = 2, rehearsalCost = 6, takeCost = 8, setupCost = 20, turnInCost = 10

    public let lesson: FloorLesson
    public let script: ScriptScene
    public private(set) var phase = Phase.floor
    public private(set) var minute = 0
    public private(set) var minutes: Int
    public private(set) var reading: Reading
    public private(set) var angle: AutoCrew.Angle?
    public private(set) var players: [String: Player]
    /// The take the editor gets for each angle.
    public private(set) var prints: [AutoCrew.Angle: Take] = [:]
    public private(set) var takes = 0
    public private(set) var current: Take?
    /// What the floor says about the last thing that happened.
    public private(set) var word: Phrase
    public private(set) var helps = 0
    private var troubles: [Trouble]
    private var answers: [Trouble.Answer] = []
    /// Good calls and bad ones about stopping a take.
    private var goodCuts = 0, badCuts = 0
    private var lastFault: Int?
    private var dice: Dice
    /// Who was last given a note, by beat, since they last ran the scene.
    private var fresh: Set<Int> = []

    public init(lesson: FloorLesson, cast: [String: String], seed: UInt64) {
        self.lesson = lesson
        script = lesson.script
        minutes = lesson.minutes
        reading = lesson.arrival
        word = Phrase(lesson.opening)
        troubles = lesson.troubles.sorted { $0.minute < $1.minute }
        dice = Dice(seed: seed)
        players = Dictionary(uniqueKeysWithValues: script.marks.keys.map { ($0, Player(part: $0, member: cast[$0] ?? "mara")) })
    }

    // MARK: Reading the floor

    public var minutesLeft: Int { max(0, minutes - minute) }
    public var isOver: Bool { phase == .wrapped }
    /// The hour outside, when the sun is in the scene.
    public var hour: Double? { lesson.sun.map { $0.from + ($0.to - $0.from) * min(1, Double(minute) / Double(lesson.minutes)) } }
    public func isMet(_ aim: Aim) -> Bool { aim.isMet(reading, in: script) }
    /// Prints that still belong to the scene as it is played now. A shot played another way will not cut with the others.
    public func isMatching(_ take: Take) -> Bool { take.reading == reading }
    public var usable: [Take] { prints.values.filter(isMatching).sorted { $0.number < $1.number } }
    /// Whether the wide shot has lost its sky.
    public func isDark(_ angle: AutoCrew.Angle) -> Bool { lesson.sun.map { minute > $0.lastSky && angle.favours == nil } ?? false }

    /// Minutes until the camera is ready. From an angle on the same face it only has to turn in.
    public func cost(of next: AutoCrew.Angle) -> Int {
        guard let angle, angle != next else { return angle == next ? 0 : Self.setupCost }
        return angle.favours == next.favours ? Self.turnInCost : Self.setupCost
    }

    // MARK: Deciding

    /// Gives a note, changes one, or takes it back.
    public mutating func note(_ beat: Int, _ note: Reading.Note) {
        guard phase == .floor, script.beats.indices.contains(beat), reading[beat] != note else { return }
        reading[beat] = note
        guard var player = players[script.beats[beat].part] else { return }
        // Changing your mind before they have tried it costs a breath, not a note.
        if fresh.insert(beat).inserted {
            player.carrying += 1
            minute += Self.noteCost
        }
        let name = first(player.member)
        word = player.isCrowded ? "\(name) nods. That is one note too many, and the first one just fell out." : "\(name) nods."
        players[player.part] = player
        settle()
    }

    /// Everybody runs the scene without the camera. The notes sink in.
    public mutating func rehearse() {
        guard phase == .floor else { return }
        minute += Self.rehearsalCost
        for part in players.keys {
            if players[part]!.isCrowded { players[part]!.believe(-0.12) }
            players[part]!.runs += 0.5
            players[part]!.carrying = 0
        }
        fresh = []
        let done = lesson.aims.count { isMet($0) }
        word = done == lesson.aims.count ? "That is the scene. Lock it, and shoot it." : done == 0 ? "They know the words. It is not a scene yet." : "\(done) of \(lesson.aims.count) things are there now."
        settle()
    }

    /// The crew moves to an angle.
    public mutating func place(_ next: AutoCrew.Angle) {
        guard phase == .floor, next != angle, !isDark(next) else { return }
        minute += cost(of: next)
        word = angle.map { $0.favours == next.favours && next.favours != nil } == true ? "Same light. The camera only had to come closer." : "\(name(next)). The lamps have moved round."
        angle = next
        settle()
    }

    /// Roll. Returns what will go wrong, for the station to act out and never to announce.
    @discardableResult
    public mutating func roll() -> Take? {
        guard phase == .floor, let angle else { return nil }
        takes += 1
        let looked = angle.favours.map { [$0] } ?? players.keys.sorted()
        let quality = looked.compactMap { players[$0]?.quality }.reduce(0, +) / Double(max(looked.count, 1))
        var take = Take(number: takes, angle: angle, reading: reading, quality: quality)
        // Nothing goes wrong on the first take of the day, nor twice running.
        let isUnlucky = dice.next() < 0.45, kind = dice.next(), place = dice.next()
        if takes > 1, lastFault != takes - 1, isUnlucky {
            let kinds = Fault.allCases.filter { ($0 != .focus || angle.favours != nil) && ($0 != .lamp || lesson.sun == nil) }
            take.fault = kinds[min(kinds.count - 1, Int(kind * Double(kinds.count)))]
            take.faultAt = 0.25 + place * 0.45
            lastFault = takes
        }
        for part in players.keys {
            players[part]!.runs += angle.favours == nil || angle.favours == part ? 1 : 0.5
            if players[part]!.isCrowded { players[part]!.believe(-0.12) }
            players[part]!.carrying = 0
        }
        fresh = []
        current = take
        phase = .rolling
        return take
    }

    /// The director calls cut, at a share of the scene. Later than almost all of it is the end.
    public mutating func cut(at share: Double) {
        guard phase == .rolling, let take = current else { return }
        guard share < 0.96 else {
            minute += Self.takeCost
            phase = .judging
            word = remark(on: take)
            return
        }
        minute += 3 + Int((share * Double(Self.takeCost - 3)).rounded(.up))
        current = nil
        phase = .floor
        if let fault = take.fault, share >= take.faultAt {
            goodCuts += 1
            word = "Good eyes. \(fault.note)."
        } else {
            badCuts += 1
            for part in players.keys { players[part]!.believe(-0.08) }
            word = "There was nothing wrong with it. Now they have to find it again."
        }
        settle()
    }

    /// Prints the take, or goes again. Nobody says a word about what was in the shot: that is what the eyes are for.
    public mutating func judge(isPrinted: Bool) {
        guard phase == .judging, let take = current else { return }
        current = nil
        phase = .floor
        if isPrinted {
            prints[take.angle] = take
            word = "Printed: \(name(take.angle).asLater), take \(take.number)."
        } else if let fault = take.fault {
            goodCuts += 1
            word = "Right. \(fault.note)."
        } else {
            word = "Again, then. It was clean."
        }
        settle()
    }

    public mutating func answer(_ index: Int) {
        guard case let .trouble(trouble) = phase, trouble.answers.indices.contains(index) else { return }
        let answer = trouble.answers[index]
        answers.append(answer)
        minute += answer.minutes
        minutes -= answer.lost
        for (part, change) in answer.trust { players[part]?.believe(change) }
        word = Phrase(answer.result)
        phase = .floor
        settle()
    }

    /// Everybody goes home.
    public mutating func wrap() {
        guard phase == .floor else { return }
        phase = .wrapped
    }

    /// The scene as it could be, for a price.
    public mutating func showMe() -> Reading {
        helps += 1
        return lesson.solution.reading
    }

    /// Looks at the clock and at who is waiting for an answer.
    private mutating func settle() {
        guard phase == .floor else { return }
        if minute >= minutes {
            word = "That is wrap. The crew goes home."
            phase = .wrapped
        } else if let next = troubles.first, minute >= next.minute {
            troubles.removeFirst()
            phase = .trouble(next)
        }
    }

    /// What the crew calls an angle, with the name of whoever is in it.
    public func name(_ angle: AutoCrew.Angle) -> String {
        guard let part = angle.favours, let player = players[part] else { return angle == .master ? say("Wide") : say("Two-shot in profile") }
        return angle == .overA || angle == .overB ? say("Over the shoulder, on \(first(player.member))") : say("Close-up of \(first(player.member))")
    }

    private func first(_ member: String) -> String { CastMember.named(member).firstName }

    private func remark(on take: Take) -> Phrase {
        let who = take.angle.favours.flatMap { players[$0] } ?? players.values.min { $0.quality < $1.quality }!
        let name = first(who.member)
        return switch take.quality {
        case 0.9...: "\(name) was wonderful."
        case 0.78...: "\(name) was good."
        case 0.62...: who.temper == .slowBurn && who.runs < 4 ? "\(name) is still looking for it." : "\(name) was fine. Only fine."
        default: who.temper == .slowBurn && who.runs < 4 ? "\(name) has not found it yet." : "\(name) is tired."
        }
    }
}

// MARK: The morning after

public extension ShootingDay {
    struct Mark: Hashable, Sendable {
        public var name: String
        public var score: Double
    }

    /// The four things a day is judged by, each 0 to 1.
    var marks: [Mark] {
        let kept = usable
        guard !kept.isEmpty else { return ["The scene", "Coverage", "Performances", "The floor"].map { Mark(name: $0, score: 0) } }
        let scene = lesson.aims.map { $0.check(reading, in: script) }.reduce(0, +) / Double(max(lesson.aims.count, 1))
        let have = Set(kept.map(\.angle)), wrong = have.intersection(lesson.avoids).count
        // An editor can cut round a spoilt take, but only just.
        let worth = lesson.needs.map { angle in kept.first { $0.angle == angle }.map { $0.fault == nil ? 1 : 0.45 } ?? 0 }.reduce(0, +)
        let coverage = max(0, worth / Double(max(lesson.needs.count, 1)) - 0.35 * Double(wrong))
        let performances = kept.map(\.quality).reduce(0, +) / Double(kept.count)
        let spoilt = Double(kept.count { $0.fault != nil }), unwise = Double(answers.count { !$0.isWise })
        let floor = max(0, 1 - spoilt * 0.3 - unwise * 0.22 - Double(badCuts) * 0.1)
        return [Mark(name: "The scene", score: scene), Mark(name: "Coverage", score: coverage), Mark(name: "Performances", score: performances), Mark(name: "The floor", score: floor)]
    }

    var score: Int {
        let weights = [0.4, 0.2, 0.2, 0.2], marks = marks
        let total = zip(marks, weights).map { $0.score * $1 }.reduce(0, +) * 100
        // Perfect coverage of a scene that says nothing is not half a film, and neither is half a scene.
        return Scoring.helped(Int((total * (0.55 + 0.45 * min(marks[0].score, marks[1].score))).rounded()), helps: helps)
    }

    /// What everybody says in the screening room.
    var notes: [ReviewNote] {
        let kept = usable
        guard !kept.isEmpty else {
            return [ReviewNote(prints.isEmpty ? "Nothing was printed. It was a lovely rehearsal." : "You changed the scene after you shot it. Nothing in the can belongs to the scene you ended with.", isGood: false)]
        }
        var out: [ReviewNote] = lesson.aims.map { aim in
            isMet(aim) ? ReviewNote(Phrase(aim.text), isGood: true) : ReviewNote("\(aim.text): not yet. \(aim.why)", isGood: false)
        }
        let have = Set(kept.map(\.angle)), missing = lesson.needs.filter { !have.contains($0) }
        out.append(missing.isEmpty ? ReviewNote("The editor has every angle the scene needs.", isGood: true) : ReviewNote("The editor is missing: \(missing.map { name($0).asLater }.joined(separator: say(", "))).", isGood: false))
        for angle in lesson.avoids where have.contains(angle) { out.append(ReviewNote("\(name(angle)) is in the can, and now somebody will use it.", isGood: false)) }
        let lost = prints.values.count { !isMatching($0) }
        if lost > 0 { out.append(ReviewNote(lost == 1 ? "One print was played another way, and cannot be cut with the rest." : "\(lost) prints were played another way, and cannot be cut with the rest.", isGood: false)) }
        for take in kept { if let fault = take.fault { out.append(ReviewNote("\(fault.note), and you printed it: \(name(take.angle).asLater), take \(take.number).", isGood: false)) } }
        let average = kept.map(\.quality).reduce(0, +) / Double(kept.count)
        out.append(ReviewNote(average >= 0.85 ? "You caught them at their best." : "You caught them on the wrong take. Some start at their best, and some have to find it.", isGood: average >= 0.85))
        if badCuts > 0 { out.append(ReviewNote(badCuts == 1 ? "You stopped a good take." : "You stopped \(badCuts) good takes.", isGood: false)) }
        for answer in answers where !answer.isWise { out.append(ReviewNote(Phrase(answer.result), isGood: false)) }
        return out + Review.help(helps)
    }
}

/// The scene the editor makes of the day's prints.
public extension ShootingDay {
    /// Fills a scene with the prints that match, and cuts it. `shoot` stands a camera and records an angle.
    func assemble(_ work: inout SceneWork, shoot: (AutoCrew.Angle) -> Shot) {
        work.shots = usable.map { take in
            var shot = shoot(take.angle)
            shot.name = say("\(name(take.angle)), take \(take.number)")
            shot.isPlayers = true
            return shot
        }
        work.cuts = AutoCrew.edit(work)
    }
}

/// Chance that comes out the same for the same seed.
struct Dice: Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    /// 0 up to 1.
    mutating func next() -> Double {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(UInt64(1) << 53)
    }
}

private extension String {
    /// The same words in the middle of a sentence.
    var asLater: String { prefix(1).lowercased() + dropFirst() }
}
