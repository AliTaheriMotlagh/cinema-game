import Foundation

/// A sentence with blanks in it, kept apart from what fills them, so that it can be said in any language, now or when a
/// saved film is opened again.
public struct Phrase: Hashable, Sendable {
    enum Part: Hashable, Sendable {
        /// Said in the language of the game, when it has a translation.
        case text(String)
        /// Digits, signs and a decimal point.
        case number(String)
        indirect case phrase(Phrase)
    }

    /// The English sentence, with `{0}`, `{1}` and so on for its blanks.
    public let key: String
    let parts: [Part]

    init(key: String, parts: [Part]) {
        self.key = key
        self.parts = parts
    }

    public init(_ sentence: String) { self.init(key: sentence, parts: []) }

    public var said: String {
        guard !parts.isEmpty else { return key.said }
        // One pass, so that a name with a brace in it stays a name.
        var result = "", rest = Substring(key.said)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            result += rest[..<open]
            if let i = Int(rest[rest.index(after: open) ..< close]), parts.indices.contains(i) { result += parts[i].said } else { result += rest[open ... close] }
            rest = rest[rest.index(after: close)...]
        }
        return result + rest
    }

    /// The sentence in English, whatever the game speaks: for names that tests and tools look things up by.
    public var english: String { Wording.$rehearsed.withValue(.english) { said } }

    static func format(_ value: Double, digits: Int, isSigned: Bool, unit: String = "") -> String {
        var text = String(format: isSigned ? "%+.\(digits)f" : "%.\(digits)f", value)
        // Nothing has no sign.
        if !text.contains(where: { "123456789".contains($0) }) { text.removeAll { "+-".contains($0) } }
        return text + unit
    }
}

extension Phrase.Part {
    var said: String {
        switch self {
        case let .phrase(phrase): phrase.said
        case let .text(text): Wording.language.isRightToLeft ? Script.isolated(text.said) : text.said
        case let .number(digits): Wording.language == .persian ? Script.isolated(Script.persianDigits(digits)) : digits
        }
    }
}

extension Phrase: ExpressibleByStringInterpolation {
    public init(stringLiteral value: String) { self.init(value) }
    public init(stringInterpolation words: StringInterpolation) { self.init(key: words.key, parts: words.parts) }

    public struct StringInterpolation: StringInterpolationProtocol {
        var key = "", parts: [Part] = []

        public init(literalCapacity: Int, interpolationCount: Int) {
            key.reserveCapacity(literalCapacity + interpolationCount * 3)
            parts.reserveCapacity(interpolationCount)
        }

        public mutating func appendLiteral(_ literal: String) { key += literal }

        private mutating func append(_ part: Part) {
            key += "{\(parts.count)}"
            parts.append(part)
        }

        public mutating func appendInterpolation(_ text: String) { append(.text(text)) }
        public mutating func appendInterpolation(_ phrase: Phrase) { append(.phrase(phrase)) }
        public mutating func appendInterpolation(_ number: Int) { append(.number(String(number))) }
        /// `unit` stays glued to its number: `\(angle, digits: 0, unit: "°")`.
        public mutating func appendInterpolation(_ number: Double, digits: Int, isSigned: Bool = false, unit: String = "") {
            append(.number(Phrase.format(number, digits: digits, isSigned: isSigned, unit: unit)))
        }
    }
}

extension Phrase: Codable {
    private enum CodingKeys: String, CodingKey { case key, parts }

    /// Films from before there were two languages kept plain sentences.
    public init(from decoder: Decoder) throws {
        if let sentence = try? decoder.singleValueContainer().decode(String.self) {
            self.init(sentence)
        } else {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            try self.init(key: values.decode(String.self, forKey: .key), parts: values.decode([Part].self, forKey: .parts))
        }
    }

    public func encode(to encoder: Encoder) throws {
        if parts.isEmpty {
            var value = encoder.singleValueContainer()
            try value.encode(key)
        } else {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(key, forKey: .key)
            try values.encode(parts, forKey: .parts)
        }
    }
}

extension Phrase.Part: Codable {
    private enum CodingKeys: String, CodingKey { case text, number, phrase }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        if let text = try values.decodeIfPresent(String.self, forKey: .text) {
            self = .text(text)
        } else if let number = try values.decodeIfPresent(String.self, forKey: .number) {
            self = .number(number)
        } else {
            self = try .phrase(values.decode(Phrase.self, forKey: .phrase))
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .text(text): try values.encode(text, forKey: .text)
        case let .number(number): try values.encode(number, forKey: .number)
        case let .phrase(phrase): try values.encode(phrase, forKey: .phrase)
        }
    }
}
