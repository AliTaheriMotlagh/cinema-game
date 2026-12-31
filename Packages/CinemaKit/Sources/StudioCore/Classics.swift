import Foundation
import Wording

/// A film that everybody who makes films should have seen. The game says who made it and what one can learn from it, and leaves
/// the rest to the cinema. Its lines are spoken here only when nobody has to be asked for them (`FilmSource`).
public struct Classic: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    /// The year in which it was first shown.
    public let year: Int
    public let director: String
    /// Why people still talk about it, in our own words.
    public let fame: String

    init(_ id: String, _ title: String, _ year: Int, _ director: String, _ fame: String) { (self.id, self.title, self.year, self.director, self.fame) = (id, title, year, director, fame) }

    public static let all = iranian + world
    public var isIranian: Bool { Self.iranianIDs.contains(id) }

    private static let iranianIDs = Set(iranian.map(\.id))
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func named(_ id: String) -> Classic? { byID[id] }

    /// Director and year, as they stand under a title.
    public var credit: String { "\(director.said) · \(numeral(year))" }

    /// Everything in the game that learns from this film, in the order of the crew.
    public var places: [Homage.Place] { Homage.places[id] ?? [] }
    /// The departments that have something to learn from it.
    public var departments: Set<Department> { Set(places.compactMap(\.department)) }

    /// Whether a word that somebody looks for is in the title, the name of the director or the year, in either language.
    public func matches(_ search: String) -> Bool {
        let wanted = Self.plain(search)
        guard !wanted.isEmpty else { return true }
        let words = [title, director].flatMap { word in Language.allCases.map { word.said(in: $0) } } + [String(year)]
        return words.contains { Self.plain($0).contains(wanted) }
    }

    /// Letters that look different and mean the same: accents, half spaces, a keyboard that writes Arabic letters, and the
    /// figures of either script.
    private static func plain(_ text: String) -> String {
        let figures = String(text.map { letter in letter.wholeNumberValue.flatMap { $0 < 10 ? Character(String($0)) : nil } ?? letter })
        return figures.replacing("\u{200C}", with: " ").replacing("ي", with: "ی").replacing("ك", with: "ک").replacing("ۀ", with: "ه ی").folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension Classic {
    /// One film for every day, in an order that nobody can guess. After five months it begins again.
    static func ofTheDay(_ day: Date = Date(), in calendar: Calendar = .current) -> Classic {
        let days = calendar.dateComponents([.day], from: Date(timeIntervalSinceReferenceDate: 0), to: day).day ?? 0
        return all[((days * stride) % all.count + all.count) % all.count]
    }

    /// Far enough from one evening to the next that neighbours on the shelf do not follow each other, and without a common factor, so that every film gets its turn.
    private static let stride: Int = {
        func common(_ a: Int, _ b: Int) -> Int { b == 0 ? a : common(b, a % b) }
        return (58...).first { common($0, all.count) == 1 } ?? 1
    }()
}

/// What one place in the game has learnt from a film.
public struct Homage: Hashable, Sendable {
    /// Where in the game a film can turn up.
    public enum Place: Hashable, Sendable {
        case lesson(String), scene(String), day(String), call(String), floor(String), rule(String), dubbing

        /// Whose work it is about.
        public var department: Department? {
            switch self {
            case let .lesson(id): Lesson.named(id).map { Role.named($0.role).department }
            case let .day(role): Role.named(role).department
            case .scene, .call, .rule: .direction
            case let .floor(work): FloorTask.named(work).map { Role.named($0.role).department }
            case .dubbing: .sound
            }
        }
    }

    public let film: Classic
    /// What the film does there, and how it was made.
    public let how: String
    /// What to look for the next time one sees it. Empty where there is nothing to add.
    public let watch: String

    init(_ film: String, _ how: String, watch: String = "") {
        guard let named = Classic.named(film) else { preconditionFailure(film) }
        (self.film, self.how, self.watch) = (named, how, watch)
    }

    public static func of(_ place: Place) -> Homage? {
        switch place {
        case let .lesson(id): lessons[id]
        case let .scene(id): scenes[id]
        case let .day(role): days[role]
        case let .call(job): calls[job]
        case let .floor(work): floor[work]
        case let .rule(rule): rules[rule]
        case .dubbing: dubbing["voices"]
        }
    }

    /// Where each film turns up.
    static let places: [String: [Place]] = {
        var out: [String: [Place]] = [:]
        func add(_ film: Classic?, _ place: Place) { if let film { out[film.id, default: []].append(place) } }
        for page in Story.all.flatMap(\.scenes) { add(scenes[page.id]?.film, .scene(page.id)) }
        for lesson in Curriculum.all { add(lessons[lesson.id]?.film, .lesson(lesson.id)) }
        for role in Role.all { add(days[role.id]?.film, .day(role.id)) }
        for job in FilmProject.Job.allCases { add(calls[job.rawValue]?.film, .call(job.rawValue)) }
        for task in FloorTask.all { add(floor[task.id]?.film, .floor(task.id)) }
        add(dubbing["voices"]?.film, .dubbing)
        for rule in Rule.allCases { add(rules[rule.rawValue]?.film, .rule(rule.rawValue)) }
        return out
    }()
}

public extension Story {
    /// The famous film whose scene this one has learnt from.
    var homage: Homage? { scenes.first.flatMap { Homage.of(.scene($0.id)) } }

    /// The rule that its teacher kept, for whoever wants to shoot it the same way. A real scene tells it itself: where the film hardly ever
    /// cuts, that is the rule.
    var theirRule: Rule? {
        if source != nil { return scenes.allSatisfy { ($0.original?.cuts.count).map { $0 <= 4 } ?? false } ? .threeCuts : nil }
        return switch id {
        case "salt": .apart
        case "inventory", "calls": .still
        case "sides": .threeCuts
        case "window": .noMusic
        default: nil
        }
    }
}
