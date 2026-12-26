import Foundation

/// Knows how written English is said, word by word and as a sentence: which words are strong, which only slip through, and
/// what happens where two of them meet. After dizione by Muhammed Nazeem, in a shorter form.
package final class EnglishReader: Sendable {
    /// One word of the text, in small letters, as it will be said.
    private struct Word {
        var text: String, raw: String, place: Int
        /// The second half of a word with a hyphen.
        var isJoined = false
        var isSpelled = false
    }

    private enum Token {
        case word(Word), mark(String)
        var raw: String { switch self { case let .word(word): word.raw; case let .mark(mark): mark } }
    }

    private struct Unit {
        var words: [Word], sounds: [Sound]
        /// How it bears stress: "u" never, "uf" at the end of a clause, "ur" when nothing strong follows, "c" as written …
        var kind = "c"
        var final: [Sound]?
        var isJoined: Bool { words[0].isJoined }
        var isEmphatic = false
    }

    private let list: WordList
    private let classes: [String: String]
    private let phraseLength = 2

    package init(words: URL, letters: URL) throws {
        list = try WordList(words: words, letters: letters)
        classes = list.tables.classes.reduce(into: [:]) { out, group in for word in group.value { out[word] = group.key } }
    }

    /// One word by itself, as it stands in a line of another language.
    func sounds(of word: String) -> [Sound] {
        let small = word.lowercased()
        return Self.spelled.contains(word) || word.count == 1 ? list.spelled(small) : list.sounds(of: small)
    }

    /// - Parameter strong: words, counted from the first, that somebody leans on.
    package func read(_ line: String, strong: Set<Int> = []) -> Reading {
        var reading = Reading()
        let tokens = tokens(line, &reading.words), written = tokens.map(\.raw)
        var clause: [(word: Word, at: Int)] = []
        func say() {
            var units = units(clause, written, strong)
            stress(&units)
            meet(&units)
            for unit in units { reading.add(unit.sounds, joined: unit.isJoined) }
            clause = []
        }
        for (i, token) in tokens.enumerated() {
            switch token {
            case let .word(word): clause.append((word, i))
            case let .mark(mark):
                say()
                reading.add(mark: mark)
            }
        }
        say()
        reading.close()
        return reading
    }

    // MARK: Words

    private func units(_ clause: [(word: Word, at: Int)], _ written: [String], _ strong: Set<Int>) -> [Unit] {
        var out: [Unit] = [], i = 0
        while i < clause.count {
            let (word, at) = clause[i], isStrong = strong.contains(word.place)
            func placed(_ sounds: [Sound], _ place: Int) -> [Sound] { sounds.map { Sound($0.symbol, stress: $0.stress, word: place) } }
            func unit(_ sounds: [Sound], _ kind: String = "c", _ final: [Sound]? = nil) -> Unit { Unit(words: [word], sounds: placed(sounds, word.place), kind: kind, final: final.map { placed($0, word.place) }) }
            if word.isSpelled {
                out.append(unit(list.spelled(word.text), "p"))
            } else if !isStrong, i + 1 < clause.count, case let next = clause[i + 1].word, !next.isJoined, !next.isSpelled, !strong.contains(next.place), let phrase = list.tables.phrases[word.text + " " + next.text] {
                let parts = phrase[1].split(separator: " ").map { WordList.sounds(String($0)) }
                if parts.count > 1 {
                    out.append(unit(parts[0], phrase[0]))
                    out.append(Unit(words: [next], sounds: placed(parts[1], next.place), kind: phrase[0]))
                } else {
                    // Two words said as one: "of the". The second has as many sounds as it has alone.
                    let tail = list.tables.functions[next.text].map { WordList.sounds($0[1]).count } ?? 2
                    func share(_ sounds: [Sound]) -> [Sound] { sounds.enumerated().map { Sound($1.symbol, stress: $1.stress, word: $0 < max(1, sounds.count - tail) ? word.place : next.place) } }
                    out.append(Unit(words: [word, next], sounds: share(parts[0]), kind: phrase[0], final: phrase.count > 2 ? share(WordList.sounds(phrase[2])) : nil))
                }
                i += 1
            } else if let sounds = homograph(word, written, at) {
                out.append(unit(sounds))
            } else if let form = list.tables.functions[word.text] {
                out.append(unit(WordList.sounds(form[1]), form[0], form.count > 2 ? WordList.sounds(form[2]) : nil))
            } else {
                out.append(unit(list.sounds(of: word.text)))
            }
            if isStrong { out[out.count - 1].isEmphatic = true }
            i += 1
        }
        return out
    }

    // MARK: The sentence

    /// Goes through a clause from its end. Small words lose their stress, unless they close it.
    private func stress(_ units: inout [Unit]) {
        var strongFollows = false
        for i in units.indices.reversed() {
            let unit = units[i], isLast = i == units.count - 1
            let weak = unit.sounds.map { Sound($0.symbol, word: $0.word) }, promoted = unit.final ?? WordList.promoted(unit.sounds)
            switch unit.isEmphatic ? "strong" : unit.kind {
            case "strong": units[i].sounds = WordList.promoted(promoted)
            case "u": units[i].sounds = weak
            case "uf": units[i].sounds = isLast ? promoted : weak
            case "ur": units[i].sounds = strongFollows ? weak : promoted
            case "s": if !strongFollows { units[i].sounds = promoted }
            case "si": if !strongFollows { units[i].sounds = promoted } else if i > 0 { units[i].sounds = weak }
            case "pf": if isLast { units[i].sounds = promoted }
            default: break
            }
            strongFollows = strongFollows || units[i].sounds.contains { $0.stress == 1 }
        }
        // A clause is never without any stress.
        if !units.contains(where: { $0.sounds.contains { $0.stress > 0 } }), let last = units.lastIndex(where: { $0.sounds.contains(where: \.isVowel) }) { units[last].sounds = WordList.promoted(units[last].sounds) }
    }

    private static let split = ["ɑːɹ": "ɑː", "ɔːɹ": "ɔː", "oːɹ": "oː", "ɪɹ": "ɪ", "ɛɹ": "ɛ", "ʊɹ": "ʊ"]

    /// The end of a word leans towards a vowel that comes next: the r of "for all", the t of "it is".
    private func meet(_ units: inout [Unit]) {
        for i in units.indices.dropLast() {
            guard let last = units[i].sounds.last, let next = units[i + 1].sounds.first, next.isVowel else { continue }
            let end = units[i].sounds.count - 1, word = units[i].words.last!.text
            if word == "the", last.symbol == "ə" { units[i].sounds[end].symbol = "ɪ"
            } else if word == "to", last.symbol == "ə" { units[i].sounds[end].symbol = "ʊ"
            } else if ["and", "or", "if"].contains(units[i + 1].words[0].text) { continue
            } else if let open = Self.split[last.symbol] {
                units[i].sounds[end].symbol = open
                units[i].sounds.append(Sound("ɹ", word: last.word))
            } else if ["ɚ", "ɜː", "aɪɚ"].contains(last.symbol) { units[i].sounds.append(Sound("ɹ", word: last.word))
            } else if last.symbol == "t", ["it", "at"].contains(word), end > 0, units[i].sounds[end - 1].isVowel { units[i].sounds[end].symbol = "ɾ" }
        }
    }

    // MARK: Written alike, said differently

    /// "They live here" and "a live show": the neighbours tell which one is meant.
    private func homograph(_ word: Word, _ written: [String], _ at: Int) -> [Sound]? {
        let words = list.tables.homographs
        guard !list.tables.sure.contains(word.text) else { return nil }
        if let entry = words[word.text] { return WordList.sounds(choose(word.text, entry, written, at, word.isJoined).phones) }
        let base = String(word.text.dropLast())
        guard word.text.hasSuffix("s"), list.tables.plurals.contains(base), let entry = words[base] else { return nil }
        // "Separates" can only be the verb.
        if entry.senses.first(where: { $0.role == "n" })?.id == "adj", let verb = entry.senses.first(where: { $0.role == "v" }) { return WordList.plural(WordList.sounds(verb.phones)) }
        return WordList.plural(WordList.sounds(choose(base, entry, written, at, word.isJoined).phones))
    }

    private func choose(_ word: String, _ entry: WordList.Tables.Homograph, _ written: [String], _ at: Int, _ isJoined: Bool) -> WordList.Tables.Sense {
        let ends: Set = [".", "?", "!"]
        let start = written[..<at].lastIndex { ends.contains($0) }.map { $0 + 1 } ?? 0, end = written[at...].firstIndex { ends.contains($0) } ?? written.count - 1
        let tokens = Array(written[start ... end]), here = at - start
        for rule in list.tables.rules where rule.word == word {
            if rule.when.allSatisfy({ holds($0, tokens, here, isJoined) }), let sense = entry.senses.first(where: { $0.id == rule.sense }) { return sense }
        }
        let names = features(tokens, here), model = entry.model
        func sum(_ weights: [String: Double], _ names: [String]) -> Double { names.reduce(0) { $0 + (weights[$1] ?? 0) } }
        if model.isNounOrVerb {
            let shared = list.tables.shared
            let verb = shared.bias + sum(shared.weights, names.filter { $0.hasPrefix("t") || $0 == "first" || $0 == "cap" }) + model.bias[0] + sum(model.weights[0], names)
            return entry.senses.first { ($0.role == "v") == (verb > 0) } ?? entry.senses[0]
        }
        let scores = zip(model.bias, model.weights).map { $0 + sum($1, names) }
        return entry.senses[scores.indices.max { scores[$0] < scores[$1] } ?? 0]
    }

    /// Roughly what part of speech a neighbour is.
    private func tag(_ token: String) -> String {
        guard token != "<s>", token != "</s>", let first = token.first else { return token }
        guard first.isLetter else { return first.isNumber ? "NUM" : "PUNCT" }
        let small = token.lowercased()
        if let known = classes[small] { return known }
        for (ending, name) in [("'s", "POS"), ("ly", "LY"), ("ing", "ING"), ("ed", "ED")] where small.hasSuffix(ending) && small.count > ending.count + 1 { return name }
        if small.hasSuffix("s"), !small.hasSuffix("ss"), small.count > 3 { return "S" }
        return first.isUppercase ? "CAP" : "W"
    }

    private func features(_ tokens: [String], _ at: Int) -> [String] {
        func near(_ by: Int) -> String { tokens.indices.contains(at + by) ? tokens[at + by] : by < 0 ? "<s>" : "</s>" }
        let (p2, p1, n1, n2) = (near(-2), near(-1), near(1), near(2)), (a, b, c, d) = (tag(p2), tag(p1), tag(n1), tag(n2))
        var out = ["tp1=" + b, "tp2=" + a, "tn1=" + c, "tn2=" + d, "tp2p1=\(a)+\(b)", "tp1n1=\(b)+\(c)", "tn1n2=\(c)+\(d)"]
        if at == 0 { out.append("first") } else if tokens[at].first?.isUppercase == true { out.append("cap") }
        out += ["p1=" + p1.lowercased(), "p2=" + p2.lowercased(), "n1=" + n1.lowercased(), "n2=" + n2.lowercased()]
        let around = Set(tokens[max(0, at - 6) ..< min(tokens.count, at + 7)].filter { $0.first?.isLetter == true }.map { $0.lowercased() }).subtracting([tokens[at].lowercased()])
        return out + around.map { "w=" + $0 }
    }

    /// The nearest word before this one that is not of a kind that only stands in between.
    private func left(_ tokens: [String], _ at: Int, past skipped: Set<String>) -> String {
        for token in tokens[max(0, at - 5) ..< at].reversed() where !skipped.contains(tag(token)) {
            let small = token.lowercased()
            return small.hasSuffix("'ll") ? "will" : small.hasSuffix("'ve") ? "have" : small
        }
        return "<s>"
    }

    private func holds(_ condition: WordList.Tables.Condition, _ tokens: [String], _ at: Int, _ isJoined: Bool) -> Bool {
        switch condition.what {
        case "first": at == 0
        case "joined": isJoined && at > 0 && condition.words.contains(tokens[at - 1].lowercased())
        case "aux": condition.words.contains(left(tokens, at, past: ["ADV", "NEG", "LY", "SUBJ", "OBJ", "DET", "POSS"]))
        case "before": condition.words.contains(left(tokens, at, past: ["ADV", "NEG", "LY"]))
        case "next": condition.words.contains(at + 1 < tokens.count ? tokens[at + 1].lowercased() : "</s>")
        default: tokens[max(0, at - 6) ..< min(tokens.count, at + 7)].contains { condition.words.contains($0.lowercased()) }
        }
    }

    // MARK: From the page to words

    private static let short = [
        "mr": "mister", "mrs": "missus", "ms": "miz", "dr": "doctor", "prof": "professor", "st": "saint", "vs": "versus", "etc": "et cetera", "int": "interior", "ext": "exterior", "sc": "scene", "approx": "approximately",
    ]
    private static let spelled: Set = [
        "ND", "HMI", "LED", "TV", "DIT", "AD", "DP", "DOP", "CU", "ECU", "MCU", "MS", "WS", "OTS", "POV", "VO", "OS", "OC", "ADR", "VFX", "SFX", "CGI", "HD", "SD", "UV", "IR", "USB", "RGB", "LUFS", "EI", "FX", "PA", "UPM", "EDL", "XML", "PDF", "UK", "USA", "OK", "AC", "DC", "DI", "ID",
    ]
    private static let units = [
        "mm": "millimetre", "cm": "centimetre", "m": "metre", "km": "kilometre", "kg": "kilo", "g": "gram", "s": "second", "ms": "millisecond", "h": "hour", "min": "minute", "hz": "hertz", "khz": "kilohertz", "w": "watt", "kw": "kilowatt", "k": "kelvin",
        "db": "decibel", "fps": "frame per second", "v": "volt", "a": "amp", "gb": "gigabyte", "tb": "terabyte", "mb": "megabyte", "lm": "lumen", "lx": "lux", "fc": "foot candle", "%": "percent", "°": "degree", "€": "euro", "$": "dollar", "£": "pound",
    ]

    private func tokens(_ line: String, _ places: inout [Range<String.Index>]) -> [Token] {
        var out: [Token] = [], i = line.startIndex, isJoined = false
        func peek(_ k: String.Index) -> Character? { k < line.endIndex ? line[k] : nil }
        func after(_ k: String.Index) -> String.Index { line.index(after: k) }
        func add(_ words: [String], raw: String, _ range: Range<String.Index>, spelled: Bool = false) {
            places.append(range)
            for (n, word) in words.enumerated() where !word.isEmpty { out.append(.word(Word(text: word, raw: raw, place: places.count - 1, isJoined: isJoined && n == 0, isSpelled: spelled))) }
            isJoined = false
        }
        while i < line.endIndex {
            let here = line[i]
            if here.isWhitespace {
                i = after(i)
                isJoined = false
            } else if here.isASCII, here.isNumber {
                // 24, 1,200, 2.8, 5:30, 3rd, 50 mm, 1/50.
                var end = i, digits = ""
                // A comma or a space may part the thousands, with three figures behind it.
                func parts(_ c: Character, _ k: String.Index) -> Bool { let next = line[after(k)...].prefix(4); return ", \u{A0}\u{202F}\u{2009}".contains(c) && (1 ... 3).contains(digits.count) && next.prefix(3).count == 3 && next.prefix(3).allSatisfy { $0.isASCII && $0.isNumber } && next.dropFirst(3).first?.isNumber != true }
                while let c = peek(end), c.isASCII && c.isNumber || parts(c, end) { if c.isNumber { digits.append(c) }; end = after(end) }
                var words = EnglishNumbers.words(digits)
                if let c = peek(end), c == "." || c == ":" || c == "/", let next = peek(after(end)), next.isASCII, next.isNumber {
                    var stop = after(end), rest = ""
                    while let d = peek(stop), d.isASCII, d.isNumber { rest.append(d); stop = after(stop) }
                    end = stop
                    switch c {
                    case ".": words += ["point"] + rest.flatMap { EnglishNumbers.words(String($0)) }
                    case ":" where rest.count == 1: words += ["to"] + EnglishNumbers.words(rest)
                    case ":": words += Int(rest) == 0 ? (Int(digits) ?? 99 < 13 ? ["o'clock"] : ["hours"]) : rest.hasPrefix("0") ? ["oh"] + EnglishNumbers.words(rest) : EnglishNumbers.words(rest)
                    default: words += digits == "1" ? EnglishNumbers.ordinal(rest) : ["over"] + EnglishNumbers.words(rest)
                    }
                    digits = "\(digits).\(rest)"
                }
                // What is measured: straight behind the number, or after one space.
                var mark = peek(end) == " " ? after(end) : end, name = ""
                let from = mark
                while let c = peek(mark), c.isLetter || "%°€$£".contains(c) { name.append(c); mark = after(mark); if "%°€$£".contains(c) { break } }
                let small = name.lowercased(), isClose = from == end
                if isClose, ["st", "nd", "rd", "th"].contains(small), name == small {
                    words = EnglishNumbers.ordinal(digits)
                    end = mark
                } else if isClose, small == "s", digits.count == 4 || digits.count == 2 {
                    words[words.count - 1] = EnglishNumbers.several(words.last!)
                    end = mark
                } else if let unit = Self.units[small], isClose || ["mm", "cm", "km", "kg", "hz", "khz", "kw", "db", "fps", "ms", "gb", "tb", "lm", "lx", "%", "°", "€", "$", "£"].contains(small) || (name == "K" && digits.count > 3) || (name == "W" || name == "V" || name == "A" || name == "m") {
                    var parts = unit.split(separator: " ").map(String.init)
                    if digits != "1", !["percent", "hertz", "kilohertz", "kelvin", "lux"].contains(unit) { parts[0] = parts[0] == "foot" ? "foot" : parts[0] + "s"; if unit == "foot candle" { parts[1] = "candles" } }
                    // A sensor is said to have "four K", and a lamp to burn at "fifty-six hundred kelvin".
                    words += small == "k" && digits.count < 3 ? ["kay"] : parts
                    end = mark
                }
                add(words, raw: String(line[i ..< end]), i ..< end)
                i = end
            } else if here.isLetter || ("'’".contains(here) && peek(after(i))?.isLetter == true && !isJoined && (i == line.startIndex || !line[line.index(before: i)].isLetter) && ["tis", "twas", "em", "cause", "til"].contains(line[after(i)...].prefix { $0.isLetter }.lowercased())) {
                var end = after(i)
                while let c = peek(end), c.isLetter || ("'’".contains(c) && peek(after(end))?.isLetter == true) { end = after(end) }
                let raw = line[i ..< end].replacingOccurrences(of: "’", with: "'"), small = raw.folding(options: .diacriticInsensitive, locale: nil).lowercased()
                let isCapital = raw.count > 1 && raw.allSatisfy { !$0.isLetter || $0.isUppercase }
                let isAlone = raw.count == 1 && !["a", "i", "o"].contains(small)
                if small == "f", peek(end) == "/", peek(after(end))?.isNumber == true {
                    // f/2.8: the stop of a lens.
                    add(["f"], raw: raw, i ..< end, spelled: true)
                    i = after(end)
                } else if let full = Self.short[small], peek(end) == "." || ["mr", "mrs", "ms", "dr"].contains(small) && raw.first!.isUppercase && !isCapital {
                    add(full.split(separator: " ").map(String.init), raw: raw, i ..< end)
                    i = peek(end) == "." ? after(end) : end
                } else if isCapital, Self.spelled.contains(raw) || list.known(small) == nil && list.tables.functions[small] == nil && raw.count < 5 && !raw.contains("'") {
                    add([small], raw: raw, i ..< end, spelled: true)
                    i = end
                } else {
                    add([small], raw: raw, i ..< end, spelled: isAlone)
                    i = end
                }
            } else {
                if here == "-", i > line.startIndex, line[line.index(before: i)].isLetter || line[line.index(before: i)].isNumber, let next = peek(after(i)), next.isLetter || next.isNumber {
                    isJoined = line[line.index(before: i)].isLetter && next.isLetter
                } else if here == ".", peek(after(i)) == "." {
                    // Three dots are one mark.
                    while peek(after(i)) == "." { i = after(i) }
                    out.append(.mark("…"))
                } else if here == "-", peek(after(i)) == " " || peek(after(i)) == "-" {
                    out.append(.mark("—"))
                } else if let mark = Marks.known[here] {
                    out.append(.mark(mark))
                } else if "−-".contains(here), peek(after(i))?.isNumber == true {
                    add(["minus"], raw: String(here), i ..< after(i))
                } else if let word = ["&": "and", "+": "plus", "=": "equals", "×": "by", "%": "percent", "#": "number", "@": "at"][here] {
                    add([word], raw: String(here), i ..< after(i))
                }
                i = after(i)
            }
        }
        return out
    }
}

enum EnglishNumbers {
    private static let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"]
    private static let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]

    /// 24 → twenty four. Years and other numbers between 1100 and 1999 go by hundreds: nineteen forty.
    static func words(_ digits: String) -> [String] {
        guard digits.count < 13, let n = Int(digits), digits.count == 1 || digits.first != "0" else { return digits.compactMap { $0.wholeNumberValue.map { ones[$0] } } }
        if digits.count == 4, (1100 ... 1999).contains(n) { return below1000(n / 100) + (n % 100 == 0 ? ["hundred"] : n % 100 < 10 ? ["oh", ones[n % 100]] : below1000(n % 100)) }
        guard n > 0 else { return ["zero"] }
        var out: [String] = [], rest = n
        for (size, name) in [(1_000_000_000, "billion"), (1_000_000, "million"), (1000, "thousand")] where rest >= size {
            out += below1000(rest / size) + [name]
            rest %= size
        }
        if rest > 0 { out += (out.isEmpty || rest >= 100 ? [] : ["and"]) + below1000(rest) }
        return out
    }

    private static func below1000(_ n: Int) -> [String] {
        if n < 20 { return [ones[n]] }
        if n < 100 { return [tens[n / 10]] + (n % 10 == 0 ? [] : [ones[n % 10]]) }
        return [ones[n / 100], "hundred"] + (n % 100 == 0 ? [] : ["and"] + below1000(n % 100))
    }

    static func ordinal(_ digits: String) -> [String] {
        var out = words(digits)
        let odd = ["one": "first", "two": "second", "three": "third", "five": "fifth", "eight": "eighth", "nine": "ninth", "twelve": "twelfth"]
        let last = out.removeLast()
        out.append(odd[last] ?? (last.hasSuffix("y") ? last.dropLast() + "ieth" : last + "th"))
        return out
    }

    static func several(_ word: String) -> String { word.hasSuffix("y") ? word.dropLast() + "ies" : word + "s" }
}
