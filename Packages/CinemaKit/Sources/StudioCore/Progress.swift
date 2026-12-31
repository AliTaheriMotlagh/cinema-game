import Foundation
import Wording

/// Everything the player has done, kept in one small file.
public struct Progress: Codable, Hashable, Sendable {
    public struct Record: Codable, Hashable, Sendable {
        public var best: Int
        public var attempts: Int
    }

    public var version = 1
    public var name = ""
    public var records: [String: Record] = [:]
    public var hasSeenWelcome = false
    /// The language the player picked. Until then the device decides.
    public var language: Language?
    /// The player likes the first screen quiet.
    public var isMuted: Bool?
    /// Whose body the player has on the set.
    public var body: String?
    /// They have walked and looked round on a set with their own hands, and nobody has to show them any more.
    public var walks: Bool?
    /// The famous films that the player has seen.
    public var seen: Set<String>?

    public init() {}

    public func hasSeen(_ film: Classic) -> Bool { seen?.contains(film.id) == true }
    public mutating func see(_ film: Classic, _ hasSeen: Bool) { if hasSeen { seen = (seen ?? []).union([film.id]) } else { seen?.remove(film.id) } }

    public func best(_ lesson: String) -> Int { records[lesson]?.best ?? 0 }
    public func attempts(_ lesson: String) -> Int { records[lesson]?.attempts ?? 0 }
    public func stars(_ lesson: String) -> Int { Scoring.stars(best(lesson)) }
    public func isPassed(_ lesson: String) -> Bool { best(lesson) >= Scoring.pass }

    /// Saves a result and returns true when it is a new best.
    @discardableResult
    public mutating func record(_ lesson: String, score: Int) -> Bool {
        let before = records[lesson]
        records[lesson] = Record(best: max(before?.best ?? 0, score), attempts: (before?.attempts ?? 0) + 1)
        return score > (before?.best ?? 0)
    }

    /// A role is earned, and its credit is yours, once every lesson in it is passed.
    public func hasEarned(_ role: String) -> Bool {
        let lessons = Lesson.lessons(for: role)
        return !lessons.isEmpty && lessons.allSatisfy { isPassed($0.id) }
    }

    public var earned: Set<String> { Set(Role.all.map(\.id).filter(hasEarned)) }

    public func share(of role: String) -> Double {
        let lessons = Lesson.lessons(for: role)
        return lessons.isEmpty ? 0 : Double(lessons.count { isPassed($0.id) }) / Double(lessons.count)
    }

    public var totalStars: Int { Curriculum.all.map { stars($0.id) }.reduce(0, +) }

    /// The next lesson to take, in career order. Nil when everything is passed.
    public var next: Lesson? { Curriculum.path.first { !isPassed($0.id) } }

    /// The next day on the job: first in the jobs the player has begun to learn, then in career order. When every day is done, the one that went worst.
    public var nextShift: Shift {
        let days = Curriculum.path.map(\.role).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.compactMap(Shift.named)
        return days.first { !isPassed($0.id) && share(of: $0.role) > 0 } ?? days.first { !isPassed($0.id) } ?? days.min { best($0.id) < best($1.id) }!
    }
}

public extension Curriculum {
    /// A good order to learn in: see first, then light, then tell, then finish.
    static let path: [Lesson] = {
        let order = ["operator", "focus", "dp", "gaffer", "grip", "actor", "director", "story", "writer", "clapper", "sound", "foley", "editor", "archive", "colorist", "designer", "props", "costume", "makeup", "casting", "script", "locations", "ad", "producer", "sfx", "vfx", "stunts", "composer", "sounddesign", "dit", "marketing"]
        return order.flatMap { role in all.filter { $0.role == role } }
    }()
}

/// Reads and writes the player's files. A damaged file is set aside, never overwritten.
public struct Vault: Sendable {
    public let folder: URL
    /// Name under which a copy of the progress is kept in the user defaults, for systems that may empty the folder.
    public let copyName: String?

    public init(folder: URL, copyName: String? = nil) {
        self.folder = folder
        self.copyName = copyName
    }

    public static func standard() -> Vault {
        #if os(tvOS)
        // An Apple TV app has no folder of its own that is never emptied. The career is small enough to keep twice.
        let place = FileManager.SearchPathDirectory.cachesDirectory, copyName: String? = "progress"
        #else
        let place = FileManager.SearchPathDirectory.applicationSupportDirectory, copyName: String? = nil
        #endif
        let base = FileManager.default.urls(for: place, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return Vault(folder: base.appending(path: "RollCredits", directoryHint: .isDirectory), copyName: copyName)
    }

    private var progressFile: URL { folder.appending(path: "progress.json") }
    private var films: URL { folder.appending(path: "Films", directoryHint: .isDirectory) }

    public func loadProgress() -> Progress {
        if let kept = load(Progress.self, from: progressFile) { return kept }
        guard let copyName, let copy = UserDefaults.standard.data(forKey: copyName) else { return Progress() }
        return (try? JSONDecoder().decode(Progress.self, from: copy)) ?? Progress()
    }

    public func save(_ progress: Progress) throws {
        if let copyName { try UserDefaults.standard.set(JSONEncoder().encode(progress), forKey: copyName) }
        try write(progress, to: progressFile)
    }

    public func loadFilms() -> [FilmProject] {
        let files = (try? FileManager.default.contentsOfDirectory(at: films, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { load(FilmProject.self, from: $0) }.sorted { $0.created > $1.created }
    }

    public func save(_ film: FilmProject) throws { try write(film, to: films.appending(path: "\(film.id.uuidString).json")) }
    public func delete(_ film: FilmProject) throws { try FileManager.default.removeItem(at: films.appending(path: "\(film.id.uuidString).json")) }

    /// A small thing of its own beside the films, such as the place where the player was when they left.
    public func keep(_ value: some Encodable, as name: String) throws { try write(value, to: folder.appending(path: "\(name).json")) }

    /// Takes a small thing out for good. Whatever goes wrong with it afterwards goes wrong only once.
    public func take<T: Decodable>(_ type: T.Type, named name: String) -> T? {
        let url = folder.appending(path: "\(name).json")
        defer { try? FileManager.default.removeItem(at: url) }
        return (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func write(_ value: some Encodable, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }

    private func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        if let value = try? JSONDecoder().decode(type, from: data) { return value }
        let aside = url.deletingPathExtension().appendingPathExtension("damaged-\(Int(Date().timeIntervalSince1970))")
        try? FileManager.default.moveItem(at: url, to: aside)
        return nil
    }
}
