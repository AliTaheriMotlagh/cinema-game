import Foundation
import Wording

/// Putting a thing together, part by part, in any order that works on a real table.
public struct Assembly: Hashable, Sendable {
    public enum Answer: Hashable, Sendable {
        case fits
        /// Something else has to be there first.
        case needs(Equipment.Part)
    }

    public let item: Equipment
    public let model: String
    /// In the order of the book. There are others.
    public let parts: [Equipment.Part]
    public private(set) var done: [String] = []
    public private(set) var mistakes = 0
    public private(set) var helps = 0

    /// `present` are the parts that this model is really made of.
    public init(_ item: Equipment, model: String, present: Set<String>) {
        self.item = item
        self.model = model
        parts = item.parts(of: model, present: present)
    }

    /// Where its best score is kept.
    public static func record(_ item: String) -> String { "house.build.\(item)" }

    public var isDone: Bool { done.count == parts.count }
    public var loose: [Equipment.Part] { parts.filter { !done.contains($0.id) } }
    /// Whatever could go on now.
    public var ready: [Equipment.Part] { loose.filter { missing(for: $0) == nil } }

    private func missing(for part: Equipment.Part) -> Equipment.Part? {
        parts.first { part.needs.contains($0.id) && !done.contains($0.id) }
    }

    public mutating func add(_ id: String) -> Answer {
        guard let part = loose.first(where: { $0.id == id }) else { return .fits }
        if let first = missing(for: part) {
            mistakes += 1
            return .needs(first)
        }
        done.append(id)
        return .fits
    }

    /// Points at the next part of the book. It costs a little.
    public mutating func help() -> String? {
        guard let next = ready.first else { return nil }
        helps += 1
        return next.id
    }

    /// What an assistant needs for it on a cold morning.
    private var par: Double { 10 + 6 * Double(parts.count) }

    /// Clean work counts most. Whoever is slower than the assistant loses a few points more.
    public func score(seconds: Double) -> Int {
        let late = min(max(seconds / par - 1, 0), 1)
        return max(0, 100 - mistakes * 9 - helps * 12 - Int((late * 15).rounded()))
    }

    public func notes(seconds: Double) -> [ReviewNote] {
        var notes = [ReviewNote(mistakes == 0 ? "Every part in its turn" : mistakes == 1 ? "One part came too early" : "\(mistakes) times something came too early", isGood: mistakes == 0)]
        if helps > 0 { notes.append(ReviewNote(helps == 1 ? "One hint" : "\(helps) hints", isGood: false)) }
        notes.append(ReviewNote("\(Int(seconds.rounded())) seconds. An assistant takes \(Int(par))", isGood: seconds <= par))
        return notes
    }
}

/// The quick games of the rental house. Every round is drawn from a seed.
public enum RentalGame: String, Codable, CaseIterable, Identifiable, Sendable {
    case truck, missing, name

    public var id: String { "house.\(rawValue)" }

    public var title: String {
        switch self {
        case .truck: "The truck is waiting"
        case .missing: "What is missing?"
        case .name: "What is this called?"
        }
    }

    public var line: String {
        switch self {
        case .truck: "Somebody calls from the set. Load the one thing that helps them, before they hang up."
        case .missing: "It came back from the last film, and one part of it did not. Which one?"
        case .name: "On a set nobody says “that thing there”. Learn the names, and people will throw you the right thing in the dark."
        }
    }

    /// Seconds for one answer. Whoever has won before gets less.
    public func seconds(wins: Int) -> Double { (self == .truck ? 24 : 18) * max(0.5, 1 - 0.08 * Double(wins)) }

    public struct Option: Hashable, Sendable {
        /// What is loaded, or the thing that the part belongs to.
        public let item: String
        public let model: String
        public let part: String?
    }

    public struct Round: Hashable, Sendable {
        /// What stands on the turntable. In the truck nothing does: there are four pictures.
        public let item: String
        public let model: String
        /// The part that glows, or that is not there.
        public let part: String?
        public let options: [Option]
        public let answer: Int

        public var right: Option { options[answer] }
    }

    /// Things that can stand in for each other. Where one of them is the answer, the others would be right as well, or half right.
    private static let kin: [Set<String>] = [
        ["fresnel", "daylight", "openface", "spot", "panel", "tube", "softbox", "reflector"], ["flags", "butterfly", "softbox", "reflector", "cstand", "spot", "panel"], ["lens", "mattebox", "camera", "monitor"],
        ["tripod", "dolly", "crane", "stabiliser", "applebox", "sandbag"], ["clamps", "cstand", "flags"], ["shotgun", "lavalier", "recorder", "foley", "walkie"], ["fog", "wind", "rain", "power"],
        ["meter", "chart", "markers", "monitor", "grading"], ["drives", "edit", "console", "grading", "slate", "recorder"], ["makeup", "wardrobe", "mat"],
    ]

    private static func isKin(_ a: String, _ b: String) -> Bool { a == b || kin.contains { $0.contains(a) && $0.contains(b) } }

    /// `parts` says what a model is really made of. Only the workshop knows that.
    public func rounds(_ count: Int = 6, seed: Int, parts: (_ item: String, _ model: String) -> [String]) -> [Round] {
        var dice = Dice(seed: UInt64(truncatingIfNeeded: seed &* 31 &+ rawValue.count)), used: Set<String> = [], found: [Round] = []
        for item in Equipment.all.shuffled(using: &dice) where found.count < count && !used.contains(item.id) {
            guard let model = item.models.randomElement(using: &dice), let round = round(item, model, parts(item.id, model.id), &dice) else { continue }
            used.insert(item.id)
            found.append(round)
        }
        return found
    }

    private func round(_ item: Equipment, _ model: Equipment.Model, _ parts: [String], _ dice: inout Dice) -> Round? {
        let right: Option, wrong: [Option]
        switch self {
        case .truck:
            // Its sisters are the temptation. What is left of the four comes from another corner of the house.
            right = Option(item: item.id, model: model.id, part: nil)
            let sisters = item.models.filter { $0.id != model.id }.shuffled(using: &dice).map { Option(item: item.id, model: $0.id, part: nil) }
            let others = Equipment.all.filter { !Self.isKin($0.id, item.id) }.shuffled(using: &dice).compactMap { other in other.models.randomElement(using: &dice).map { Option(item: other.id, model: $0.id, part: nil) } }
            wrong = Array((sisters + others).prefix(3))
        case .missing, .name:
            let known = item.parts(of: model.id, present: Set(parts))
            // Two parts are no question.
            guard known.count >= 4, let part = known.randomElement(using: &dice) else { return nil }
            right = Option(item: item.id, model: model.id, part: part.id)
            // Two parts with the same name would both be right.
            let others = known.filter { $0.id != part.id && $0.name != part.name }.shuffled(using: &dice)
            wrong = others.prefix(3).map { Option(item: item.id, model: model.id, part: $0.id) }
            guard wrong.count == 3 else { return nil }
        }
        let options = ([right] + wrong).shuffled(using: &dice)
        return Round(item: item.id, model: model.id, part: right.part, options: options, answer: options.firstIndex(of: right)!)
    }

    /// What each answer was worth: nothing, or most of it and a little more for a quick hand. `left` is the share of the clock that was left.
    public static func score(_ answers: [(isRight: Bool, left: Double)], of rounds: Int) -> Int {
        guard rounds > 0 else { return 0 }
        let points = answers.reduce(0.0) { $0 + ($1.isRight ? 78 + 22 * min(max($1.left * 1.6, 0), 1) : 0) }
        return Int((points / Double(rounds)).rounded())
    }
}

public extension Progress {
    /// Things that this player has put together well.
    var known: Int { Equipment.all.count { isPassed(Assembly.record($0.id)) } }
}
