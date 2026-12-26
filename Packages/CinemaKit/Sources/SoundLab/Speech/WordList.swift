import Accelerate
import Foundation

/// How the words of English are said: a list of 125 000 of them, rules for what is built out of those, and a small network
/// for names and words that nobody has written down yet.
///
/// The list goes back to CMUdict. The rules are those of dizione by Muhammed Nazeem, in a shorter form. See THIRD_PARTY.md.
struct WordList: Sendable {
    struct Tables: Decodable, Sendable {
        struct Homograph: Decodable, Sendable { var senses: [Sense], model: Model }
        struct Sense: Decodable, Sendable { var id: String, role: String, phones: String }
        struct Shared: Decodable, Sendable { var bias: Double, weights: [String: Double] }
        struct Rule: Decodable, Sendable { var word: String, sense: String, when: [Condition] }
        struct Condition: Decodable, Sendable { var what: String, words: Set<String> }

        /// One list of weights for a word that is a noun or a verb, one for each meaning for all others.
        struct Model: Decodable, Sendable {
            var isNounOrVerb: Bool, bias: [Double], weights: [[String: Double]]
            private enum Keys: String, CodingKey { case kind, bias, weights }

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: Keys.self)
                isNounOrVerb = try c.decode(String.self, forKey: .kind) == "noun-verb"
                bias = try isNounOrVerb ? [c.decode(Double.self, forKey: .bias)] : c.decode([Double].self, forKey: .bias)
                weights = try isNounOrVerb ? [c.decode([String: Double].self, forKey: .weights)] : c.decode([[String: Double]].self, forKey: .weights)
            }
        }

        var functions: [String: [String]], phrases: [String: [String]], letters: [String: String]
        var endings: [[String]], beginnings: [[String]], british: [[String]]
        var classes: [String: [String]], homographs: [String: Homograph], shared: Shared, plurals: Set<String>, rules: [Rule], sure: Set<String>
    }

    let tables: Tables
    private let list: [UInt8]
    private let guesser: Guesser

    init(words: URL, letters: URL) throws {
        let data = try Data(contentsOf: words)
        guard data.count > 16, data.prefix(8) == Data("RCWORDS1".utf8) else { throw Weights.Problem.notAVoice(words.lastPathComponent) }
        func number(_ at: Int) -> Int { data[at ..< at + 4].enumerated().reduce(0) { $0 | Int($1.element) << ($1.offset * 8) } }
        let first = number(8), second = number(12)
        guard data.count >= 16 + first + second else { throw Weights.Problem.notAVoice(words.lastPathComponent) }
        func unpacked(_ range: Range<Int>) throws -> Data { try (data.subdata(in: range) as NSData).decompressed(using: .zlib) as Data }
        tables = try JSONDecoder().decode(Tables.self, from: unpacked(16 ..< 16 + first))
        list = try [UInt8](unpacked(16 + first ..< 16 + first + second))
        guesser = try Guesser(letters)
    }

    // MARK: Looking up

    private static let phones = Array(Sound.table(0)[Sound.marks.count...])

    /// One letter for each sound, with ~ or } in front of the strongest and the second strongest.
    static func sounds(_ text: some Sequence<UInt8>) -> [Sound] {
        var out: [Sound] = [], stress = 0
        for byte in text {
            switch byte {
            case UInt8(ascii: "~"): stress = 1
            case UInt8(ascii: "}"): stress = 2
            default: out.append(Sound(phones[Int(byte) - 33], stress: stress)); stress = 0
            }
        }
        return out
    }

    static func sounds(_ text: String) -> [Sound] { sounds(text.utf8) }

    /// How a word of the list is said. The list is sorted, so halving it seventeen times finds everything.
    func known(_ word: String) -> [Sound]? {
        let wanted = Array(word.utf8), end = UInt8(ascii: "\n"), tab = UInt8(ascii: "\t")
        return list.withUnsafeBufferPointer { list in
            var low = 0, high = list.count
            while low < high {
                var start = (low + high) / 2
                while start > low, list[start - 1] != end { start -= 1 }
                var i = 0
                while i < wanted.count, start + i < list.count, list[start + i] == wanted[i] { i += 1 }
                let here = list[start + i]
                if i == wanted.count, here == tab {
                    let from = start + i + 1
                    var to = from
                    while list[to] != end { to += 1 }
                    return Self.sounds(list[from ..< to])
                }
                if i == wanted.count || here != tab && here > wanted[i] {
                    high = start
                } else {
                    var next = start + i
                    while list[next] != end { next += 1 }
                    low = next + 1
                }
            }
            return nil
        }
    }

    /// Any word at all.
    func sounds(of word: String) -> [Sound] {
        if let known = known(word) ?? derived(word) { return Self.settled(known) }
        if word.hasSuffix("'s"), word.count > 3 { return Self.plural(guess(String(word.dropLast(2)))) }
        return guess(word)
    }

    /// Letter by letter, the last of them strongest.
    func spelled(_ word: String) -> [Sound] {
        let names = word.lowercased().compactMap { tables.letters[String($0)].map(Self.sounds) }
        return names.enumerated().flatMap { i, name in name.map { Sound($0.symbol, stress: $0.stress > 0 && i < names.count - 1 ? 2 : $0.stress) } }
    }

    private func guess(_ word: String) -> [Sound] {
        let plain = word.folding(options: .diacriticInsensitive, locale: nil).filter { $0.isLetter || $0 == "'" }
        let sounds = Self.sounds(arpabet: guesser(plain))
        return sounds.contains(where: \.isVowel) ? Self.promoted(sounds) : spelled(plain)
    }

    // MARK: Building words out of words

    private static let split = ["ɑːɹ": "ɑː", "ɔːɹ": "ɔː", "oːɹ": "oː", "ɪɹ": "ɪ", "ɛɹ": "ɛ"]
    private static let dark: Set = ["ɚ", "ɜː", "aɪɚ", "ʊɹ"], hissing: Set = ["s", "z", "ʃ", "ʒ", "tʃ", "dʒ"], quiet: Set = ["p", "t", "k", "f", "θ", "ʔ"]
    private static let consonants = Set("bcdfghjklmnpqrstvwxz")

    private static func plain(_ symbols: String...) -> [Sound] { symbols.map { Sound($0) } }

    /// A stem and an ending, with what English does at the seam between them.
    private static func join(_ stem: [Sound], _ ending: [Sound]) -> [Sound] {
        guard let last = stem.last, let first = ending.first else { return stem + ending }
        var stem = stem
        let end = stem.count - 1
        if first.isVowel {
            if let open = split[last.symbol] {
                stem[end].symbol = open
                stem.append(Sound("ɹ"))
            } else if dark.contains(last.symbol) {
                stem.append(Sound("ɹ"))
            } else if last.symbol == "t", end > 0, stem[end - 1].isVowel || stem[end - 1].symbol == "ɹ", first.stress == 0, !(first.symbol == "ə" && ending.count > 1 && ending[1].symbol == "n") {
                stem[end] = Sound("ɾ")
            } else if last.symbol == "i" {
                stem[end].symbol = first.symbol == "ɪ" ? "i" : "ɪ"
            }
        } else if last.symbol == "i", ["n", "l", "f", "m"].contains(first.symbol) {
            stem[end].symbol = "ɪ"
        } else if last.symbol == "n", ["k", "ɡ"].contains(first.symbol) {
            stem[end] = Sound("ŋ")
        }
        return stem + ending
    }

    static func plural(_ stem: [Sound]) -> [Sound] {
        guard let last = stem.last?.symbol else { return stem }
        return join(stem, hissing.contains(last) ? plain("ᵻ", "z") : quiet.contains(last) ? plain("s") : plain("z"))
    }

    private static func past(_ stem: [Sound]) -> [Sound] {
        guard let last = stem.last?.symbol else { return stem }
        return join(stem, ["t", "d", "ɾ"].contains(last) ? plain("ᵻ", "d") : quiet.contains(last) || ["s", "ʃ", "tʃ"].contains(last) ? plain("t") : plain("d"))
    }

    private static func adverb(_ stem: [Sound]) -> [Sound] { join(stem, ["əl", "l"].contains(stem.last?.symbol) ? plain("i") : plain("l", "i")) }

    /// How the stem may have been written before an ending that begins with a vowel: stopp-ed, lov-ed, stormi-er.
    private static func stems(_ body: String) -> [String] {
        var out = [body]
        let letters = Array(body)
        guard let last = letters.last else { return out }
        if letters.count > 2, last == letters[letters.count - 2], consonants.contains(last) { out.append(String(body.dropLast())) }
        if consonants.contains(last) || last == "u" {
            let isShort = letters.count > 1 && !"hjqwxy".contains(last) && "aeiou".contains(letters[letters.count - 2]) && (letters.count == 2 || !"aeiou".contains(letters[letters.count - 3]))
            out.insert(body + "e", at: isShort ? 0 : out.count)
        }
        if last == "i", letters.count > 2 { out.append(body.dropLast() + "y") }
        return out
    }

    /// A word that is not in the list, out of one or two that are.
    private func derived(_ word: String, depth: Int = 0) -> [Sound]? {
        func stem(_ spelling: String) -> [Sound]? { spelling.count < 2 ? nil : known(spelling) ?? (depth < 2 ? derived(spelling, depth: depth + 1) : nil) }
        func first(_ spellings: [String], _ build: ([Sound]) -> [Sound]?) -> [Sound]? {
            for spelling in spellings { if let found = stem(spelling) { return build(found) } }
            return nil
        }
        func cut(_ count: Int, _ tail: String = "") -> String { word.dropLast(count) + tail }
        let n = word.count
        if word.hasSuffix("'s") { return first([cut(2)], Self.plural) }
        if word.hasSuffix("s'") { return first([cut(1)]) { $0 } }
        if word.hasSuffix("ies"), n > 4, let found = first([cut(3, "y")], Self.plural) { return found }
        if word.hasSuffix("ves"), n > 4, let found = first([cut(3, "f"), cut(3, "fe")], { $0.last?.symbol == "f" ? $0.dropLast() + Self.plain("v", "z") : nil }) { return found }
        if word.hasSuffix("es"), n > 3, "sxzh".contains(cut(2).last!), let found = first([cut(2)], Self.plural) { return found }
        if word.hasSuffix("s"), n > 3, !["ss", "us", "is"].contains(where: word.hasSuffix), let found = first([cut(1)], Self.plural) { return found }
        if word.hasSuffix("ied"), n > 4, let found = first([cut(3, "y")], Self.past) { return found }
        if word.hasSuffix("ed"), n > 3, let found = first(Self.stems(cut(2)), Self.past) { return found }
        if word.hasSuffix("ing"), n > 4, let found = first(Self.stems(cut(3)), { Self.join($0, Self.plain("ɪ", "ŋ")) }) { return found }
        if word.hasSuffix("ily"), n > 4, let found = first([cut(3, "y")], Self.adverb) { return found }
        if word.hasSuffix("ly"), n > 3, let found = first(word.hasSuffix("bly") || word.hasSuffix("ply") ? [cut(2), cut(2, "le"), cut(1, "e")] : [cut(2)], Self.adverb) { return found }
        for ending in tables.endings where word.hasSuffix(ending[0]) && n - ending[0].count > 2 {
            let body = cut(ending[0].count), sounds = Self.sounds(ending[1])
            if ending[0] == "y", !Self.consonants.contains(body.last!) { continue }
            let spellings = sounds[0].isVowel ? Self.stems(body) : body.hasSuffix("i") ? [body.dropLast() + "y", body] : [body]
            if let found = first(spellings, { Self.join($0, sounds) }) { return found }
        }
        for beginning in tables.beginnings where word.hasPrefix(beginning[0]) && n - beginning[0].count > 2 {
            guard let found = stem(String(word.dropFirst(beginning[0].count))) else { continue }
            return Self.join(Self.sounds(beginning[found.first(where: \.isVowel)?.stress == 1 ? 1 : 2]), found)
        }
        for pair in tables.british where word.contains(pair[0]) {
            if let place = word.range(of: pair[0]), let found = stem(word.replacingCharacters(in: place, with: pair[1])) { return found }
        }
        guard depth == 0, n >= 8 else { return nil }
        // Two ordinary words of four letters or more, cut as near to the middle as it goes: sandbag, lampshade.
        var best: (score: Int, sounds: [Sound])?
        for at in 4 ... n - 4 {
            guard min(at, n - at) > best?.score ?? 0, let left = ordinary(String(word.prefix(at))), let right = ordinary(String(word.dropFirst(at))) else { continue }
            best = (min(at, n - at), Self.join(left, right.map { Sound($0.symbol, stress: $0.stress == 1 ? 2 : $0.stress) }))
        }
        return best?.sounds
    }

    /// The list is full of surnames. What also comes with an ending is an ordinary word.
    private func ordinary(_ word: String) -> [Sound]? { ["s", "es", "ed", "ing"].contains { known(word + $0) != nil } ? known(word) : nil }

    // MARK: Stress

    /// Every word that is said alone has one syllable that is strongest.
    static func promoted(_ sounds: [Sound]) -> [Sound] {
        guard !sounds.contains(where: { $0.stress == 1 }), let at = sounds.lastIndex(where: { $0.stress == 2 }) ?? sounds.firstIndex(where: \.isVowel) else { return sounds }
        var out = sounds
        out[at].stress = 1
        return out
    }

    /// One strongest syllable, and none of the second strength right beside it.
    private static func settled(_ sounds: [Sound]) -> [Sound] {
        var out = sounds
        let vowels = out.indices.filter { out[$0].isVowel }
        for k in vowels.filter({ out[$0].stress == 1 }).dropLast() { out[k].stress = 2 }
        for (i, k) in vowels.enumerated() where out[k].stress == 2 {
            if [i - 1, i + 1].contains(where: { vowels.indices.contains($0) && out[vowels[$0]].stress == 1 }) { out[k].stress = 0 }
        }
        return out
    }

    // MARK: From the letters of CMUdict to sounds

    private static let single = [
        "B": "b", "CH": "tʃ", "D": "d", "DH": "ð", "F": "f", "G": "ɡ", "HH": "h", "JH": "dʒ", "K": "k", "L": "l", "M": "m", "N": "n", "NG": "ŋ", "P": "p", "R": "ɹ", "S": "s", "SH": "ʃ",
        "T": "t", "TH": "θ", "V": "v", "W": "w", "Y": "j", "Z": "z", "ZH": "ʒ", "AA": "ɑː", "AE": "æ", "AH": "ʌ", "AO": "ɔː", "AW": "aʊ", "AY": "aɪ", "EH": "ɛ", "ER": "ɜː", "EY": "eɪ",
        "IH": "ɪ", "IY": "iː", "OW": "oʊ", "OY": "ɔɪ", "UH": "ʊ", "UW": "uː",
    ]
    private static let coloured = ["AA": ("ɑː", "ɑːɹ"), "AO": ("ɔː", "ɔːɹ"), "IH": ("ɪ", "ɪɹ"), "IY": ("ɪ", "ɪɹ"), "EH": ("ɛ", "ɛɹ"), "UH": ("ʊɹ", "ʊɹ"), "UW": ("ʊɹ", "ʊɹ"), "AY": ("aɪɚ", "aɪɚ")]

    private static func sounds(arpabet symbols: [String]) -> [Sound] {
        var out: [Sound] = [], i = 0
        func name(_ k: Int) -> String? { symbols.indices.contains(k) ? symbols[k].trimmingCharacters(in: .decimalDigits) : nil }
        func isVowel(_ k: Int) -> Bool { symbols.indices.contains(k) && symbols[k].last!.isNumber }
        while i < symbols.count {
            let stress = symbols[i].last!.wholeNumberValue ?? 0, here = name(i)!
            if here == "R", !isVowel(i - 1), !isVowel(i + 1) {
                // An r with no vowel beside it is a syllable of its own.
                out.append(Sound("ɚ"))
            } else if here == "ER" {
                out.append(Sound(stress > 0 ? "ɜː" : "ɚ", stress: stress))
                if name(i + 1) == "R" { i += 1 }
                if isVowel(i + 1) { out.append(Sound("ɹ")) }
            } else if name(i + 1) == "R", let (open, closed) = coloured[here] {
                out.append(Sound(isVowel(i + 2) ? open : closed, stress: stress))
                if isVowel(i + 2) { out.append(Sound("ɹ")) }
                i += 1
            } else if here == "AH", stress == 0 {
                if name(i + 1) == "L", i > 0, !isVowel(i + 2) { out.append(Sound("əl")); i += 1 } else { out.append(Sound(i == 0 ? "ɐ" : "ə")) }
            } else if here == "IY", stress == 0 {
                out.append(Sound("i"))
            } else {
                out.append(Sound(single[here] ?? "ə", stress: stress))
            }
            i += 1
        }
        for k in out.indices.dropFirst().dropLast() where out[k].symbol == "t" && (out[k - 1].isVowel || out[k - 1].symbol == "ɹ") && out[k + 1].isVowel && out[k + 1].stress == 0 && out[k + 1].symbol != "n̩" { out[k].symbol = "ɾ" }
        for k in out.indices.dropLast() where out[k].symbol == "n" && ["k", "ɡ"].contains(out[k + 1].symbol) { out[k].symbol = "ŋ" }
        return settled(out)
    }
}

/// Says a word that nobody taught it, from its letters. Two readers go through the word, one from each end, twice.
private struct Guesser: Sendable {
    private struct Config: Decodable { var letters: String, symbols: [String], slots: Int, hidden: Int, layers: Int }
    private struct Way: Sendable { var input: Linear, memory: Linear }

    private let letters: [Character: Int], symbols: [String], hidden: Int
    private let embed: Grid, slot: Grid
    private let layers: [(forward: Way, backward: Way)]
    private let out: Linear

    init(_ file: URL) throws {
        let weights = try Weights(file), config = try weights.config(Config.self)
        letters = Dictionary(uniqueKeysWithValues: config.letters.enumerated().map { ($1, $0 + 1) })
        (symbols, hidden) = (config.symbols, config.hidden)
        (embed, slot) = try (weights.grid("embed__weight"), weights.grid("slot"))
        func way(_ layer: String) throws -> Way {
            try Way(input: Linear(weights, weight: "gru__weight_ih_\(layer)", bias: "gru__bias_ih_\(layer)"), memory: Linear(weights, weight: "gru__weight_hh_\(layer)", bias: "gru__bias_hh_\(layer)"))
        }
        layers = try (0 ..< config.layers).map { try (way("l\($0)"), way("l\($0)_reverse")) }
        out = try Linear(weights, weight: "out__weight", bias: "out__bias")
    }

    func callAsFunction(_ word: String) -> [String] {
        let ids = word.lowercased().trimmingCharacters(in: ["'"]).compactMap { letters[$0] }
        guard !ids.isEmpty else { return [] }
        var x = Grid(columns: embed.columns, values: ids.flatMap { id in (0 ..< slot.rows).flatMap { zip(embed.row(id), slot.row($0)).map(+) } })
        for layer in layers {
            let there = read(x, layer.forward, isBackwards: false), back = read(x, layer.backward, isBackwards: true)
            x = Grid(columns: 2 * hidden, values: (0 ..< x.rows).flatMap { there.row($0) + back.row($0) })
        }
        let odds = out(x)
        var said: [String] = [], before = 0
        for i in 0 ..< odds.rows {
            let row = odds.row(i), best = row.indices.max { row[$0] < row[$1] }! - row.startIndex
            if best != before, best != 0 { said.append(symbols[best - 1]) }
            before = best
        }
        return said
    }

    /// A gated unit: it decides at every letter how much of what it knows it keeps.
    private func read(_ x: Grid, _ way: Way, isBackwards: Bool) -> Grid {
        let input = way.input(x), n = hidden
        var out = Grid(rows: x.rows, columns: n), state = Grid(rows: 1, columns: n)
        for t in isBackwards ? Array((0 ..< x.rows).reversed()) : Array(0 ..< x.rows) {
            let memory = way.memory(state).values, now = Array(input.row(t))
            for i in 0 ..< n {
                let reset = 1 / (1 + exp(-now[i] - memory[i])), keep = 1 / (1 + exp(-now[n + i] - memory[n + i]))
                state.values[i] = (1 - keep) * tanh(now[2 * n + i] + reset * memory[2 * n + i]) + keep * state.values[i]
            }
            out.values.replaceSubrange(t * n ..< (t + 1) * n, with: state.values)
        }
        return out
    }
}
