import Foundation

/// Reads Persian aloud: turns numbers and signs into words, finds the vowels that nobody writes, and puts the stress where
/// a Persian word has it (see PersianStress), with a lighter one on the small e that ties two words together.
package final class PersianReader: Sendable {
    private let spelling: PersianSpelling
    /// Words that the network says wrongly, with what it should have said. "روش+رو" is the first word before the second.
    private let taught: [String: String]
    private let stress: PersianStress
    /// How a word in Latin letters is said, in the sounds of English.
    private let foreign: @Sendable (String) -> [Sound]

    /// - Parameters:
    ///   - words: What to say instead of what the network says.
    ///   - nouns: Words that are strong at their end, and to which endings can lean.
    package init(_ file: URL, words: URL? = nil, nouns: URL? = nil, foreign: @escaping @Sendable (String) -> [Sound] = { _ in [] }) throws {
        func lines(_ url: URL?) -> [Substring] { url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }?.split(separator: "\n") ?? [] }
        spelling = try PersianSpelling(file)
        self.foreign = foreign
        stress = PersianStress(whole: Set(lines(nouns).map(String.init)))
        taught = lines(words).reduce(into: [:]) { out, line in let pair = line.split(separator: " "); if pair.count == 2 { out[String(pair[0])] = String(pair[1]) } }
    }

    private enum Token { case word(String, Int), mark(String) }

    /// - Parameter strong: words, counted from the first, that somebody leans on.
    package func read(_ line: String, strong: Set<Int> = []) -> Reading {
        var reading = Reading(), clause: [(text: String, place: Int)] = []
        func say() {
            // The network reads a clause at a time. A very long one is cut where a new thought begins.
            while !clause.isEmpty {
                var count = 0, length = 0
                while count < clause.count, length + clause[count].text.count < 90 || count == 0 { length += clause[count].text.count + 1; count += 1 }
                if count < clause.count, let cut = clause[count / 2 ..< count].lastIndex(where: { ["که", "و", "تا", "اما", "ولی", "چون", "یا", "اگر"].contains($0.text) }), cut > 0 { count = cut }
                add(Array(clause[..<count]), to: &reading, strong)
                clause.removeFirst(count)
            }
        }
        for token in tokens(line, &reading.words) {
            switch token {
            case let .word(word, place): clause.append((word, place))
            case let .mark(mark):
                say()
                reading.add(mark: mark)
            }
        }
        say()
        reading.close()
        return reading
    }

    private func add(_ clause: [(text: String, place: Int)], to reading: inout Reading, _ strong: Set<Int>) {
        // Latin words are not for the network. They are said by themselves, with a Persian tongue.
        var from = 0
        while from < clause.count {
            if clause[from].text.first?.isASCII == true {
                reading.add(Self.persian(foreign(clause[from].text)).map { Sound($0.symbol, stress: $0.stress, word: clause[from].place) })
                from += 1
                continue
            }
            let to = clause[from...].firstIndex { $0.text.first?.isASCII == true } ?? clause.count, part = clause[from ..< to]
            let said = spelling.sounds(part.map(\.text).joined(separator: " ")).split(separator: " ")
            for (i, word) in said.enumerated() {
                // One word for each that is written. Should the network see it otherwise, they share the line evenly.
                let written = part[part.startIndex + min(part.count - 1, said.count == part.count ? i : i * part.count / said.count)], place = written.place
                let whole = Self.whole(String(word), said.count == part.count ? written.text : part.map(\.text).joined())
                let isKnown = said.count == part.count, next = part.index(part.startIndex, offsetBy: i + 1, limitedBy: part.endIndex).flatMap { part.indices.contains($0) ? part[$0].text : nil }
                let word = isKnown ? corrected(whole, written.text, before: next) : whole
                reading.add(sounds(word, isKnown ? written.text : "", isStrong: strong.contains(place)).map { Sound($0.symbol, stress: $0.stress, word: place) })
            }
            from = to
        }
    }

    private static let endings = [
        "ها": "hA", "های": "hA-ye", "هایی": "hAyi", "هایش": "hAyaS", "هایم": "hAyam", "هایت": "hAyat", "هایمان": "hAyemAn", "هایتان": "hAyetAn", "هایشان": "hAyeSAn", "ای": "?i", "اش": "aS", "ام": "am", "اند": "and", "ایم": "?im", "هام": "hAm", "هات": "hAt", "هاش": "hAS", "هامون": "hAmun", "هاتون": "hAtun", "هاشون": "hASun",
    ]

    /// The small e at the end of a word is an a before anything that leans on it: "xunaS" is her house, "hamaSun" all of them.
    private static let opened = [("ه\u{200C}ست", "est", "ast"), ("ه\u{200C}ش", "eS", "aS"), ("ه\u{200C}ت", "et", "at"), ("ه\u{200C}م", "em", "am"), ("ه\u{200C}ان", "e?an", "an"), ("ه\u{200C}ان", "ean", "an"), ("ه\u{200C}مون", "emun", "amun"), ("ه\u{200C}تون", "etun", "atun"), ("ه\u{200C}شون", "eSun", "aSun")]

    /// A taught word, with the endings of its own and the e that the network heard behind it.
    private func corrected(_ said: String, _ written: String, before next: String?) -> String {
        if let whole = next.flatMap({ taught[written + "+" + $0] }) ?? taught[written] {
            // With a bar at its end the word stands by itself, whatever the network heard behind it.
            if whole.hasSuffix("|") { return String(whole.dropLast()) }
            guard !whole.contains("-"), said.hasSuffix("-e") || said.hasSuffix("-ye") else { return whole }
            return whole + ("aAeoiu".contains(whole.last!) ? "-ye" : "-e")
        }
        // Half a space clings to the letter before it, so it is looked for among the scalars.
        let scalars = written.unicodeScalars
        if let half = scalars.lastIndex(of: "\u{200C}"), let head = taught[String(scalars[..<half])], let ending = Self.endings[String(scalars[scalars.index(after: half)...])] { return head + ending }
        guard let (_, closed, open) = Self.opened.first(where: { written.hasSuffix($0.0) && said.hasSuffix($0.1) }) else { return said }
        return said.dropLast(closed.count) + open
    }

    /// Sounds that take two letters in English, how the network writes them, and the Persian letters that stand for them.
    private static let pairs: [(two: String, one: Character, letters: Set<Unicode.Scalar>)] = [
        ("sh", "S", ["ش"]), ("zh", "Z", ["ژ"]), ("ch", "C", ["چ"]), ("kh", "x", ["خ"]), ("gh", "q", ["غ", "ق"]),
    ]

    /// Now and then the network slips into the English spelling: "beshe" for "beSe". Whether an s and an h are one sound or two
    /// is on the page: they are one as long as there is a letter for it that nobody has said yet.
    static func whole(_ said: String, _ written: String) -> String {
        var said = said
        for pair in pairs {
            var missing = written.unicodeScalars.count { pair.letters.contains($0) } - said.count { $0 == pair.one }
            while missing > 0, let place = said.range(of: pair.two) {
                said.replaceSubrange(place, with: String(pair.one))
                missing -= 1
            }
        }
        // Nor does a y follow the last vowel where none is written.
        if (said.hasSuffix("ey") && written.hasSuffix("ه")) || (said.hasSuffix("iy") && written.hasSuffix("ی")) { said.removeLast() }
        return said
    }

    // MARK: Sounds

    private static let letters: [Character: String] = [
        "a": "a", "A": "ɑ", "e": "e", "o": "o", "i": "i", "u": "u", "p": "p", "b": "b", "t": "t", "d": "d", "k": "k", "g": "ɡ", "q": "q", "?": "ʔ", "f": "f", "v": "v", "s": "s", "z": "z",
        "S": "ʃ", "Z": "ʒ", ";": "ʒ", "x": "x", "h": "h", "C": "tʃ", "j": "dʒ", "m": "m", "n": "n", "l": "l", "r": "r", "y": "j",
    ]

    /// "sedA-ye": the word, and the e behind it that belongs to what follows.
    private func sounds(_ word: String, _ written: String, isStrong: Bool) -> [Sound] {
        let tie = ["-ye", "-e"].first { word.hasSuffix($0) && word.count > $0.count } ?? ""
        var stem = Array(word.dropLast(tie.count).filter { $0 != "-" })
        // The catch in the throat before a vowel is heard only inside a word.
        if stem.count > 1, stem[0] == "?", "aAeoiu".contains(stem[1]) { stem.removeFirst() }
        var out = stem.compactMap { Self.letters[$0].map { Sound($0) } }
        let vowels = out.indices.filter { out[$0].isVowel }
        if !vowels.isEmpty { out[vowels[max(0, vowels.count - 1 - stress.following(String(stem), written))]].stress = 1 }
        return out + tie.dropFirst().compactMap { Self.letters[$0].map { Sound($0) } }.map { Sound($0.symbol, stress: $0.isVowel && !isStrong ? 2 : 0) }
    }

    private static let near: [String: [String]] = [
        "æ": ["a"], "ɑː": ["ɑ"], "ʌ": ["a"], "ə": ["e"], "ɐ": ["a"], "ᵻ": ["e"], "ɪ": ["i"], "iː": ["i"], "ɛ": ["e"], "ɔ": ["o"], "ɔː": ["o"], "ʊ": ["u"], "uː": ["u"], "ɜː": ["e", "r"], "ɚ": ["e", "r"],
        "eɪ": ["e", "j"], "aɪ": ["ɑ", "j"], "ɔɪ": ["o", "j"], "oʊ": ["o"], "aʊ": ["ɑ", "o"], "iə": ["i", "a"], "oː": ["o"], "ɑːɹ": ["ɑ", "r"], "ɔːɹ": ["o", "r"], "oːɹ": ["o", "r"], "ɪɹ": ["i", "r"],
        "ɛɹ": ["e", "r"], "ʊɹ": ["u", "r"], "aɪɚ": ["ɑ", "j", "e", "r"], "aɪə": ["ɑ", "j", "e"], "əl": ["e", "l"], "n̩": ["e", "n"], "ɹ": ["r"], "ð": ["d"], "θ": ["t"], "w": ["v"], "ŋ": ["n", "ɡ"], "ɾ": ["t"], "ʔ": ["t"],
    ]

    /// English sounds, the way they are said in Tehran.
    static func persian(_ sounds: [Sound]) -> [Sound] {
        var out = sounds.flatMap { sound in (near[sound.symbol] ?? [sound.symbol]).map { Sound($0) } }
        // No Persian word begins with two consonants: "eskript", "felim".
        if out.count > 1, !out[0].isVowel, !out[1].isVowel { out.insert(Sound("e"), at: out[0].symbol == "s" ? 0 : 1) }
        if let last = out.lastIndex(where: \.isVowel) { out[last].stress = 1 }
        return out
    }

    // MARK: From the page to words

    private static let folded: [Character: Character] = ["ي": "ی", "ى": "ی", "ك": "ک", "ة": "ه", "ۀ": "ه", "أ": "ا", "إ": "ا", "ٱ": "ا"]
    private static let dropped: Set<Unicode.Scalar> = ["\u{640}", "\u{200B}", "\u{200D}", "\u{FEFF}", "\u{64B}", "\u{64C}", "\u{64D}", "\u{652}", "\u{653}", "\u{654}", "\u{655}", "\u{670}"]
    private static let signs: [Character: String] = ["٪": "درصد", "%": "درصد", "&": "و", "+": "به\u{200C}علاوه\u{200C}ی", "×": "در", "°": "درجه", "=": "مساوی", "#": "شماره\u{200C}ی", "$": "دلار", "€": "یورو"]
    private static let units = ["mm": "میلی\u{200C}متر", "cm": "سانتی\u{200C}متر", "m": "متر", "km": "کیلومتر", "kg": "کیلوگرم", "k": "کلوین", "w": "وات", "kw": "کیلووات", "hz": "هرتز", "khz": "کیلوهرتز", "db": "دسی\u{200C}بل", "fps": "فریم در ثانیه", "v": "ولت", "a": "آمپر"]

    private func tokens(_ line: String, _ places: inout [Range<String.Index>]) -> [Token] {
        var out: [Token] = [], i = line.startIndex
        func peek(_ k: String.Index) -> Character? { k < line.endIndex ? line[k] : nil }
        func after(_ k: String.Index) -> String.Index { line.index(after: k) }
        func add(_ words: String, _ range: Range<String.Index>) {
            places.append(range)
            for word in words.split(separator: " ") { out.append(.word(String(word), places.count - 1)) }
        }
        while i < line.endIndex {
            let here = line[i]
            if here.wholeNumberValue != nil {
                func digits(_ from: String.Index) -> (String, String.Index) {
                    var text = "", k = from
                    while let c = peek(k), let n = c.wholeNumberValue ?? ("٬,".contains(c) && peek(after(k))?.wholeNumberValue != nil && !text.isEmpty ? -1 : nil), n < 10 { if n >= 0 { text += String(n) }; k = after(k) }
                    return (text, k)
                }
                var (whole, end) = digits(i)
                var words = PersianNumbers.words(whole)
                if let c = peek(end), "٫.:/".contains(c), peek(after(end))?.wholeNumberValue != nil {
                    let (rest, stop) = digits(after(end))
                    switch c {
                    case ":": words += Int(rest) == 0 ? "" : " و " + PersianNumbers.words(rest) + " دقیقه"
                    case "/": words += " " + PersianNumbers.words(rest) + (rest.count > 1 || whole == "1" ? "م" : "")
                    default: words += " ممیز " + PersianNumbers.words(rest)
                    }
                    end = stop
                }
                // A unit in Latin letters is said in Persian. One in Persian letters is the next word anyway.
                var mark = peek(end) == " " ? after(end) : end, name = ""
                while let c = peek(mark), c.isASCII, c.isLetter { name.append(c); mark = after(mark) }
                if let unit = Self.units[name.lowercased()] { words += " " + unit; end = mark }
                add(words, i ..< end)
                i = end
            } else if here.isLetter {
                let isLatin = here.isASCII
                var end = i, text = ""
                while let c = peek(end), c.isLetter && c.isASCII == isLatin || c == "\u{200C}" || c.unicodeScalars.allSatisfy({ $0.properties.isDiacritic || $0.properties.generalCategory == .nonspacingMark }) || isLatin && "'’".contains(c) {
                    let plain = String(String.UnicodeScalarView(c.unicodeScalars.filter { !Self.dropped.contains($0) }))
                    text += plain.count == 1 ? String(Self.folded[plain.first!] ?? plain.first!) : plain
                    end = after(end)
                }
                add(text.trimmingCharacters(in: ["\u{200C}"]), i ..< end)
                i = end == i ? after(i) : end
            } else {
                if here == ".", peek(after(i)) == "." {
                    while peek(after(i)) == "." { i = after(i) }
                    out.append(.mark("…"))
                } else if here == "-", peek(after(i)) == " " || peek(after(i)) == "-" {
                    out.append(.mark("—"))
                } else if let mark = Marks.known[here] {
                    out.append(.mark(mark))
                } else if let word = Self.signs[here] {
                    add(word, i ..< after(i))
                }
                i = after(i)
            }
        }
        return out
    }
}

enum PersianNumbers {
    private static let ones = ["صفر", "یک", "دو", "سه", "چهار", "پنج", "شش", "هفت", "هشت", "نه", "ده", "یازده", "دوازده", "سیزده", "چهارده", "پانزده", "شانزده", "هفده", "هجده", "نوزده"]
    private static let tens = ["", "", "بیست", "سی", "چهل", "پنجاه", "شصت", "هفتاد", "هشتاد", "نود"]
    private static let hundreds = ["", "صد", "دویست", "سیصد", "چهارصد", "پانصد", "ششصد", "هفتصد", "هشتصد", "نهصد"]

    static func words(_ digits: String) -> String {
        guard digits.count < 13, let n = Int(digits), digits.count == 1 || digits.first != "0" else { return digits.compactMap { $0.wholeNumberValue.map { ones[$0] } }.joined(separator: " ") }
        guard n > 0 else { return ones[0] }
        var parts: [String] = [], rest = n
        for (size, name) in [(1_000_000_000, "میلیارد"), (1_000_000, "میلیون"), (1000, "هزار")] where rest >= size {
            parts.append(size == 1000 && rest / size == 1 ? name : below1000(rest / size) + " " + name)
            rest %= size
        }
        if rest > 0 { parts.append(below1000(rest)) }
        return parts.joined(separator: " و ")
    }

    private static func below1000(_ n: Int) -> String {
        var parts: [String] = []
        if n >= 100 { parts.append(hundreds[n / 100]) }
        let rest = n % 100
        if rest >= 20 {
            parts.append(tens[rest / 10])
            if rest % 10 > 0 { parts.append(ones[rest % 10]) }
        } else if rest > 0 { parts.append(ones[rest]) }
        return parts.joined(separator: " و ")
    }
}
