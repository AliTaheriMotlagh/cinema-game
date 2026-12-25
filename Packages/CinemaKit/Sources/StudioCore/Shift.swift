import Foundation
import StageModel
import Wording

/// A working day in one job: the calls nobody teaches, with a clock running, and work that breaks in your hands.
///
/// There is seldom one right answer. Every choice moves four things at once, and some of them only show at night.
public struct Shift: Identifiable, Sendable {
    public enum Beat: Sendable {
        case call(Dilemma)
        case work(Work)
    }

    public var role: String
    public var title: String
    /// The scene whose set you stand on all day.
    public var scene: String
    public var beats: [Beat]

    public var id: String { "shift.\(role)" }
    public var calls: [Dilemma] { beats.compactMap { if case let .call(d) = $0 { d } else { nil } } }

    public static func named(_ role: String) -> Shift? { all.first { $0.role == role } }
    public static let all: [Shift] = office + floor + camera + looks + cutting
}

/// Somebody wants something from you, now.
public struct Dilemma: Hashable, Sendable {
    public struct Choice: Hashable, Sendable {
        public var title: String
        /// What everybody sees at once.
        public var after: String
        public var effect: Effect
        /// What only comes out when the day is over.
        public var later: String?
    }

    public var who: String
    public var text: String
    /// What somebody with thirty years in the job would weigh here.
    public var wisdom: String
    public var choices: [Choice]
    /// How it reaches you.
    public enum Channel: Sendable { case telephone, paper, person }

    public var channel: Channel {
        let who = who.lowercased()
        if who.contains("phone") || who.contains("on a screen") || who.contains("investor") || who.contains("agent") { return .telephone }
        return ["e-mail", "letter", "review", "photograph", "caption", "notes", "handwriting", "poster"].contains { who.contains($0) } ? .paper : .person
    }

    /// Enough to read it twice and still feel the clock.
    public var seconds: Double { Double(40 + (text.count + choices.reduce(0) { $0 + $1.title.count }) / 12) }
}

/// The four things a shoot is made of. All of them run out.
public struct Effect: Hashable, Codable, Sendable {
    public var time = 0, money = 0, crew = 0, film = 0

    public init(time: Int = 0, money: Int = 0, crew: Int = 0, film: Int = 0) { (self.time, self.money, self.crew, self.film) = (time, money, crew, film) }

    public var sum: Int { time + money + crew + film }
    public static func + (a: Effect, b: Effect) -> Effect { Effect(time: a.time + b.time, money: a.money + b.money, crew: a.crew + b.crew, film: a.film + b.film) }
    public static func += (a: inout Effect, b: Effect) { a = a + b }

    /// What happens when nobody decides.
    public static let silence = Effect(time: -8, crew: -8, film: -4)
}

/// A job you know, on a day when it goes wrong.
public struct Work: Hashable, Sendable {
    public var lesson: String
    public var text: String
    public var seconds: Double
    /// What has happened to a set that was ready. Other kinds of work begin at the beginning.
    public var mishaps: [Mishap] = []
}

/// The day as it stands: what was decided, what was made, and what that left.
public struct DayBook: Hashable, Sendable {
    public enum Gauge: String, CaseIterable, Sendable {
        case time, money, crew, film

        public var name: String {
            switch self {
            case .time: "Time"
            case .money: "Money"
            case .crew: "Crew|the people, on a gauge"
            case .film: "Film"
            }
        }
    }

    public struct Entry: Hashable, Sendable {
        public var call: Int
        /// Nil when the clock ran out first.
        public var choice: Int?
    }

    public let shift: Shift.ID
    public private(set) var entries: [Entry] = []
    public private(set) var works: [Int] = []
    private var total = Effect()

    public init(_ shift: Shift) { self.shift = shift.id }

    /// The books of a whole film, which has many days.
    init(total: Effect) {
        shift = "film"
        self.total = total
    }

    /// 0 to 100. The day starts with a little less than everybody hoped for.
    public func level(_ gauge: Gauge) -> Int {
        let change = switch gauge {
        case .time: total.time
        case .money: total.money
        case .crew: total.crew
        case .film: total.film
        }
        return min(max(60 + change, 0), 100)
    }

    @discardableResult
    public mutating func answer(_ dilemma: Dilemma, call: Int, choice: Int?) -> Effect {
        let effect = choice.map { dilemma.choices[$0].effect } ?? .silence
        entries.append(Entry(call: call, choice: choice))
        total += effect
        return effect
    }

    /// Good work moves the film forward. Work that took all the time there was costs time.
    @discardableResult
    public mutating func work(score: Int, share: Double) -> Effect {
        let effect = Effect(time: Int((4 - 10 * min(max(share, 0), 1)).rounded()), film: Int((Double(score - 60) / 3.4).rounded()))
        works.append(score)
        total += effect
        return effect
    }

    /// The first thing that ran out completely. Then the day is lost, however good the rest was.
    public var broken: Gauge? { Gauge.allCases.first { level($0) <= 8 } }

    /// Decisions are measured against the best and the worst day anybody could have had, and the work by itself.
    public func score(_ day: Shift) -> Int {
        let calls = day.calls
        guard !calls.isEmpty else { return works.isEmpty ? 0 : works.reduce(0, +) / works.count }
        let best = calls.reduce(0) { $0 + ($1.choices.map(\.effect.sum).max() ?? 0) }
        let worst = calls.reduce(0) { $0 + min($1.choices.map(\.effect.sum).min() ?? 0, Effect.silence.sum) }
        let had = entries.reduce(0) { sum, e in sum + (e.choice.map { calls[e.call].choices[$0].effect.sum } ?? Effect.silence.sum) }
        let decided = Double(had - worst) / Double(max(best - worst, 1)) * 100
        let made = works.isEmpty ? decided : Double(works.reduce(0, +)) / Double(works.count)
        let score = Int((decided * 0.65 + made * 0.35).rounded())
        return min(max(score, 0), broken == nil ? 100 : Scoring.pass - 1)
    }

    /// What comes out after wrap: the choices that waited until now.
    public func echoes(_ day: Shift) -> [ReviewNote] {
        let calls = day.calls
        return entries.compactMap { e in
            guard let c = e.choice, let later = calls[e.call].choices[c].later else { return nil }
            return ReviewNote(Phrase(later), isGood: calls[e.call].choices[c].effect.sum > 0)
        }
    }
}

extension Shift {
    static func call(_ who: String, _ text: String, _ wisdom: String, _ choices: [Dilemma.Choice]) -> Beat { .call(Dilemma(who: who, text: text, wisdom: wisdom, choices: choices)) }
    static func work(_ lesson: String, _ text: String, seconds: Double = 90, after mishaps: [Mishap] = []) -> Beat { .work(Work(lesson: lesson, text: text, seconds: seconds, mishaps: mishaps)) }
}

extension Dilemma.Choice {
    /// The four numbers are time, money, crew and film.
    init(_ title: String, _ after: String, _ time: Int, _ money: Int, _ crew: Int, _ film: Int, later: String? = nil) {
        self.init(title: title, after: after, effect: Effect(time: time, money: money, crew: crew, film: film), later: later)
    }
}
