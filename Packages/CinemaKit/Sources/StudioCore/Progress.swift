import Foundation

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

    public init() {}

    public func best(_ lesson: String) -> Int { records[lesson]?.best ?? 0 }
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
}

public extension Curriculum {
    /// A good order to learn in: see first, then light, then tell, then finish.
    static let path: [Lesson] = {
        let order = ["operator", "focus", "dp", "gaffer", "grip", "actor", "director", "writer", "clapper", "sound", "foley", "editor", "colorist", "designer", "props", "costume", "makeup", "casting", "script", "locations", "ad", "producer", "sfx", "vfx", "stunts", "composer", "sounddesign", "dit", "marketing"]
        return order.flatMap { role in all.filter { $0.role == role } }
    }()
}

/// Reads and writes the player's files. A damaged file is set aside, never overwritten.
public struct Vault: Sendable {
    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    public static func standard() -> Vault {
        Vault(folder: URL.applicationSupportDirectory.appending(path: "RollCredits", directoryHint: .isDirectory))
    }

    private var progressFile: URL { folder.appending(path: "progress.json") }
    private var films: URL { folder.appending(path: "Films", directoryHint: .isDirectory) }

    public func loadProgress() -> Progress { load(Progress.self, from: progressFile) ?? Progress() }
    public func save(_ progress: Progress) throws { try write(progress, to: progressFile) }

    public func loadFilms() -> [FilmProject] {
        let files = (try? FileManager.default.contentsOfDirectory(at: films, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { load(FilmProject.self, from: $0) }.sorted { $0.created > $1.created }
    }

    public func save(_ film: FilmProject) throws { try write(film, to: films.appending(path: "\(film.id.uuidString).json")) }
    public func delete(_ film: FilmProject) throws { try FileManager.default.removeItem(at: films.appending(path: "\(film.id.uuidString).json")) }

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
