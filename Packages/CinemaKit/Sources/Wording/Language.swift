import Foundation

/// The languages the whole game speaks. Both are complete: a test reads the source and finds every sentence in both.
public enum Language: String, CaseIterable, Codable, Hashable, Sendable {
    case english = "en", persian = "fa"

    /// What the language calls itself.
    public var name: String {
        switch self {
        case .english: "English"
        case .persian: "فارسی"
        }
    }

    public var isRightToLeft: Bool { self == .persian }
    public var locale: Locale { Locale(identifier: rawValue) }

    /// The first language of the device that the game speaks.
    public static var ofTheDevice: Language {
        for wish in Locale.preferredLanguages {
            if let language = allCases.first(where: { wish == $0.rawValue || wish.hasPrefix($0.rawValue + "-") || wish.hasPrefix($0.rawValue + "_") }) { return language }
        }
        return .english
    }
}

/// The language spoken now, and the dictionary behind it.
///
/// The English sentence is the key. A word that means two things carries its meaning after a bar, `Roll|the command`,
/// and nobody ever sees what stands behind the bar.
public enum Wording {
    /// Lets one test speak another language than the test beside it.
    @TaskLocal public static var rehearsed: Language?

    private static let lock = NSLock()
    nonisolated(unsafe) private static var current = Language.english

    public static var language: Language {
        get { rehearsed ?? lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }

    /// Persian by English, ready to be shown.
    static let persian: [String: String] = dictionary(.persian).mapValues(Script.isolatingLatin)

    /// The dictionary as it is written in the file.
    public static func dictionary(_ language: Language) -> [String: String] {
        guard language != .english, let url = Bundle.module.url(forResource: language.rawValue, withExtension: "json"), let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }

    static func translation(of key: String) -> String? {
        switch language {
        case .english: nil
        case .persian: persian[key]
        }
    }

    /// Things that are told apart by a letter: "Back A" is a "Back {0}" with a letter on it.
    static func lettered(_ key: String) -> String? {
        guard language != .english, let letter = key.last, letter.isASCII, letter.isUppercase, key.dropLast().last == " " else { return nil }
        return translation(of: key.dropLast() + "{0}")?.replacingOccurrences(of: "{0}", with: Script.isolated(String(letter)))
    }

    /// A time or a number that somebody wrote down as words: "05:30".
    static func figures(_ key: String) -> String? {
        guard language == .persian, key.contains(where: \.isNumber), !key.contains(where: { $0.isLetter || $0 == "{" }) else { return nil }
        return Phrase.Part.number(key).said
    }

    nonisolated(unsafe) private static var listener: (@Sendable (String) -> Void)?
    nonisolated(unsafe) private static var heard: Set<String> = []

    /// Tells once about every English word that turns up in another language. Most of them are names, and the rest is a mistake.
    public static func whenMissing(_ listener: @escaping @Sendable (String) -> Void) { lock.withLock { self.listener = listener } }

    static func missing(_ key: String) -> String {
        if language != .english, key.contains(where: { $0.isASCII && $0.isLetter }) {
            let tell: (@Sendable (String) -> Void)? = lock.withLock { heard.insert(key).inserted ? listener : nil }
            tell?(key)
        }
        return english(key)
    }

    /// The English a key stands for, without the note about its meaning.
    static func english(_ key: String) -> String { key.firstIndex(of: "|").map { String(key[..<$0]) } ?? key }
}

public extension String {
    /// This sentence in the language of the game. Names, and anything else nobody translated, stay as they are.
    var said: String { Wording.translation(of: self) ?? Wording.lettered(self) ?? Wording.figures(self) ?? Wording.missing(self) }

    /// The same in one language, whatever the game speaks, and without the marks that only a screen needs.
    func said(in language: Language) -> String { Script.plain(Wording.$rehearsed.withValue(language) { said }) }
}

/// Words that somebody says or writes, in the quotation marks of the language.
public func quoted(_ words: String) -> String { Wording.language == .persian ? "«\(words)»" : "“\(words)”" }

/// Says a sentence in the language of the game: `say("Take \(number) printed")`.
public func say(_ phrase: Phrase) -> String { phrase.said }

/// A number on its own, in the numerals of the game's language.
public func numeral(_ value: Double, digits: Int, isSigned: Bool = false, unit: String = "") -> String {
    Phrase.Part.number(Phrase.format(value, digits: digits, isSigned: isSigned, unit: unit)).said
}

public func numeral(_ value: Int) -> String { Phrase.Part.number(String(value)).said }
/// Figures that are already written out, like the time of day.
public func numerals(_ figures: String) -> String { Phrase.Part.number(figures).said }
