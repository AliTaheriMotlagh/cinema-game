import Foundation

/// Reads the sentences of the game out of its own source, so that none can be forgotten in one of the languages.
enum SourceReader {
    static let root = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../..").standardizedFileURL

    /// Every sentence a player can meet, and where it was found first.
    static func sentences() -> [String: String] {
        var found: [String: String] = [:]
        func add(_ key: String, _ place: String) { if !key.isEmpty, found[key] == nil { found[key] = place } }
        for file in swiftFiles() {
            guard let source = try? String(contentsOf: file, encoding: .utf8) else { continue }
            for literal in Lexer(source).literals() where isForPlayers(literal) {
                let place = "\(file.lastPathComponent):\(literal.line)"
                if isHuman(literal.key) || (literal.isSaid && hasLetter(literal.key)) || literal.isUnit { add(literal.key, place) }
                // Words inside a blank are words too: say("\(isMet ? "met" : "not yet")").
                if literal.isSaid { for inner in literal.nested where hasWord(inner) { add(inner, place) } }
            }
        }
        for file in (try? FileManager.default.contentsOfDirectory(at: root.appending(path: "Content/sets"), includingPropertiesForKeys: nil)) ?? [] where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file), let set = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            func names(_ list: String, _ field: String) -> [String] { (set[list] as? [[String: Any]] ?? []).compactMap { $0[field] as? String } }
            for word in [set["name"], set["note"]].compactMap({ $0 as? String }) + names("marks", "label") + names("practicals", "label") + names("instances", "item") + names("materials", "paint") { add(word, file.lastPathComponent) }
        }
        return found
    }

    /// The app, and the packages that write sentences. The rest of the source only talks to whoever builds the game.
    private static func swiftFiles() -> [URL] {
        let folders = ["App", "Packages/CinemaKit/Sources/StudioCore", "Packages/CinemaKit/Sources/StageModel", "Packages/CinemaKit/Sources/FilmScience"]
        // Switches for whoever builds the game, and the names that sets, walls and bodies are made of.
        let silent: Set = ["LaunchPlan.swift", "Tour.swift", "Typeface.swift", "VoiceBooth.swift", "Skeleton.swift", "SetBuilder.swift", "Hall.swift", "Carpentry.swift", "Ground.swift"]
        return folders.flatMap { folder in
            (FileManager.default.enumerator(at: root.appending(path: folder), includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? [])
                .filter { $0.pathExtension == "swift" && !silent.contains($0.lastPathComponent) }
        }.sorted { $0.path < $1.path }
    }

    /// Code in front of a string that is not for players: identifiers, symbols, files, and what the system translates by itself.
    private static let technical = [
        #"accessibilityIdentifier\($"#, #"[sS]ystemImage(Name)?: $"#, #"systemName: $"#, #"[sS]ymbol: $"#, #"forResource: $"#, #"withExtension: $"#, #"LaunchPlan\.log\($"#, #"reason: $"#, #"pick\(.*$"#,
        #"String\(format: .*$"#, #"fatalError\($"#, #"appending\(path: $"#, #"hasPrefix\($"#, #"who\.contains\($"#, #"IntentDescription\($"#, #"LocalizedStringResource = $"#, #"DisplayRepresentation = $"#, #"Parameter\(title: $"#,
        // What a piece of equipment is called on its own label is the same in every language.
        #"known: $"#,
        #"phrases: .*$"#, #"shortTitle: $"#, #"Summary\($"#, #"setName\($"#, #"environment\[$"#, #"struck: \[$"#, #"forInfoDictionaryKey: $"#, #"CTFontCreateWithName\(\(name \?\? $"#,
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    private static func isForPlayers(_ literal: Lexer.Literal) -> Bool {
        // Whatever is said out loud is for players, even when a folder has the same name.
        guard !literal.before.hasSuffix("say(") else { return true }
        guard !names.contains(literal.key) else { return false }
        let all = NSRange(literal.before.startIndex..., in: literal.before)
        return !technical.contains { $0.firstMatch(in: literal.before, range: all) != nil }
    }

    private static let names: Set = ["SIMULATOR_MODEL_IDENTIFIER", "RollCredits", "Films", "THIRD_PARTY"]

    private static func isLetter(_ c: Unicode.Scalar) -> Bool { ("A" ... "Z").contains(c) || ("a" ... "z").contains(c) }
    private static func bare(_ key: String) -> String { key.replacing(/\{\d+\}/, with: "").trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The percent sign, the comma and the question mark have shapes of their own in Persian, so they count as letters.
    private static func hasLetter(_ key: String) -> Bool { key.contains { "%,;?".contains($0) } || key.unicodeScalars.contains(where: isLetter) }
    private static func hasWord(_ key: String) -> Bool { bare(key).firstMatch(of: /[A-Za-z]{2}/) != nil }
    /// A sentence or a name has a space in it, if only behind a number, or begins with a capital. Everything else is an identifier.
    private static func isHuman(_ key: String) -> Bool { hasWord(key) && (key.contains(" ") || bare(key).firstMatch(of: /^[A-Z“(]/) != nil) }
}

/// Finds the string literals of a Swift file, with numbered blanks where something is filled in.
struct Lexer {
    struct Literal {
        let key: String, nested: [String], before: String, line: Int
        var isSaid: Bool { before.hasSuffix("say(") || before.hasSuffix("Text(") || before.firstMatch(of: /(say|Text)\([^()]*\? $/) != nil }
        var isUnit: Bool { before.hasSuffix("unit: ") && !key.isEmpty }
    }

    private let text: [Unicode.Scalar]

    init(_ source: String) { text = Array(source.unicodeScalars) }

    private func starts(_ mark: String, at i: Int) -> Bool { text[i...].starts(with: mark.unicodeScalars) }
    private func index(of mark: String, from i: Int) -> Int { (i ..< text.count).first { starts(mark, at: $0) } ?? text.count }

    func literals() -> [Literal] {
        var found: [Literal] = [], i = 0, line = 1, lineStart = 0
        while i < text.count {
            if text[i] == "\n" { (line, lineStart) = (line + 1, i + 1); i += 1; continue }
            if starts("//", at: i) { i = index(of: "\n", from: i); continue }
            guard text[i] == "\"" else { i += 1; continue }
            let (end, key, nested) = literal(at: i)
            if let key { found.append(Literal(key: key, nested: nested, before: String(String.UnicodeScalarView(text[max(lineStart, i - 90) ..< i])), line: line)) }
            for j in i ..< end where text[j] == "\n" { (line, lineStart) = (line + 1, j + 1) }
            i = end
        }
        return found
    }

    /// One literal: where it ends, its sentence, and the literals inside its blanks. A block of text in three quotes is no sentence.
    private func literal(at start: Int) -> (end: Int, key: String?, nested: [String]) {
        if starts("\"\"\"", at: start) { return (index(of: "\"\"\"", from: start + 3) + 3, nil, []) }
        var out = String.UnicodeScalarView(), nested: [String] = [], blanks = 0, i = start + 1
        while text[i] != "\"" {
            guard text[i] == "\\" else { out.append(text[i]); i += 1; continue }
            switch text[i + 1] {
            case "(":
                var depth = 1; i += 2
                while depth > 0 {
                    if text[i] == "\"" { let inner = literal(at: i); nested += [inner.key].compactMap { $0 } + inner.nested; i = inner.end; continue }
                    depth += text[i] == "(" ? 1 : text[i] == ")" ? -1 : 0
                    i += 1
                }
                out.append(contentsOf: "{\(blanks)}".unicodeScalars); blanks += 1
            case "u":
                let end = index(of: "}", from: i)
                if let c = UInt32(String(String.UnicodeScalarView(text[(i + 3) ..< end])), radix: 16).flatMap(Unicode.Scalar.init) { out.append(c) }
                i = end + 1
            case "n": out.append("\n"); i += 2
            default: out.append(text[i + 1]); i += 2
            }
        }
        return (i + 1, String(out), nested)
    }
}
