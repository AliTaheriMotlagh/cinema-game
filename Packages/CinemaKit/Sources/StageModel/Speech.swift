import Foundation

/// Mouth shapes, in the order the actors' face shapes are stored.
public enum Viseme: Int, Codable, CaseIterable, Sendable {
    case silence, pp, ff, th, dd, kk, ch, ss, nn, rr, aa, ee, ih, oh, ou
}

/// One mouth shape held from `time` for `length` seconds.
public struct VisemeKey: Codable, Hashable, Sendable {
    public var time: Double
    public var length: Double
    public var shape: Viseme

    public init(time: Double, length: Double, shape: Viseme) {
        self.time = time
        self.length = length
        self.shape = shape
    }
}

/// Works out how a line moves the mouth from its spelling. English spelling is a rough guide to sound, which is
/// enough here: an audience notices closed lips on b, m and p, open jaws on vowels, and timing.
public enum LipSync {
    /// Seconds an actor needs for a line when no recording exists yet.
    public static func estimatedDuration(_ text: String, pace: Double = 1) -> Double {
        var total = 0.15
        for word in words(in: text) {
            total += Double(sounds(in: word.text).reduce(0) { $0 + $1.length }) + 0.035
            total += word.pause
        }
        return total / pace
    }

    /// Mouth shapes for a whole line, stretched to `duration`.
    public static func keys(for text: String, duration: Double) -> [VisemeKey] {
        keys(for: words(in: text), start: 0, duration: duration)
    }

    /// Mouth shapes when a recording says exactly when each word is spoken.
    public static func keys(for text: String, wordTimes: [(range: Range<String.Index>, start: Double, end: Double)]) -> [VisemeKey] {
        wordTimes.flatMap { item in
            keys(for: words(in: String(text[item.range])), start: item.start, duration: max(0.06, item.end - item.start))
        }
    }

    private static func keys(for words: [(text: String, pause: Double)], start: Double, duration: Double) -> [VisemeKey] {
        var keys: [VisemeKey] = []
        var time = 0.0
        for word in words {
            for sound in sounds(in: word.text) {
                keys.append(VisemeKey(time: time, length: sound.length, shape: sound.shape))
                time += sound.length
            }
            let gap = 0.035 + word.pause
            keys.append(VisemeKey(time: time, length: gap, shape: .silence))
            time += gap
        }
        let scale = duration / max(time, 1e-3)
        return keys.map { VisemeKey(time: start + $0.time * scale, length: $0.length * scale, shape: $0.shape) }
    }

    private static func words(in text: String) -> [(text: String, pause: Double)] {
        var result: [(text: String, pause: Double)] = []
        var current = ""
        func finish(pause: Double) {
            if !current.isEmpty {
                result.append((current, pause))
                current = ""
            } else if pause > 0, !result.isEmpty {
                result[result.count - 1].pause = max(result[result.count - 1].pause, pause)
            }
        }
        for character in text.lowercased() {
            switch character {
            case "a" ... "z", "'", "’": current.append(character)
            case ".", "!", "?", "…": finish(pause: 0.34)
            case ",", ";", ":", "—", "–", "-": finish(pause: 0.18)
            default: finish(pause: 0)
            }
        }
        finish(pause: 0)
        return result
    }

    private static let pairs: [String: (Viseme, Double)] = [
        "th": (.th, 0.08), "sh": (.ch, 0.09), "ch": (.ch, 0.09), "ph": (.ff, 0.08), "wh": (.ou, 0.06), "ck": (.kk, 0.06),
        "ng": (.nn, 0.07), "qu": (.kk, 0.07), "oo": (.ou, 0.13), "ou": (.ou, 0.14), "ow": (.oh, 0.14), "ee": (.ih, 0.13),
        "ea": (.ih, 0.13), "ai": (.ee, 0.13), "ay": (.ee, 0.14), "oa": (.oh, 0.13), "oi": (.oh, 0.14), "au": (.oh, 0.13),
        "aw": (.oh, 0.13), "gh": (.silence, 0.01), "kn": (.nn, 0.07), "wr": (.rr, 0.07), "ll": (.nn, 0.07), "ss": (.ss, 0.09),
        "tt": (.dd, 0.05), "ff": (.ff, 0.08), "mm": (.pp, 0.08), "pp": (.pp, 0.06), "er": (.rr, 0.11), "ar": (.aa, 0.14),
        "or": (.oh, 0.14), "ir": (.rr, 0.12), "ur": (.rr, 0.12), "ey": (.ih, 0.11),
    ]

    private static let singles: [Character: (Viseme, Double)] = [
        "a": (.aa, 0.10), "b": (.pp, 0.06), "c": (.kk, 0.06), "d": (.dd, 0.05), "e": (.ee, 0.08), "f": (.ff, 0.08),
        "g": (.kk, 0.06), "h": (.silence, 0.03), "i": (.ih, 0.09), "j": (.ch, 0.08), "k": (.kk, 0.06), "l": (.nn, 0.06),
        "m": (.pp, 0.08), "n": (.nn, 0.06), "o": (.oh, 0.11), "p": (.pp, 0.06), "q": (.kk, 0.06), "r": (.rr, 0.07),
        "s": (.ss, 0.08), "t": (.dd, 0.05), "u": (.ou, 0.09), "v": (.ff, 0.07), "w": (.ou, 0.07), "x": (.ss, 0.09),
        "y": (.ih, 0.08), "z": (.ss, 0.08),
    ]

    private static func sounds(in word: String) -> [(shape: Viseme, length: Double)] {
        let letters = Array(word.filter { $0 != "'" && $0 != "’" })
        var result: [(shape: Viseme, length: Double)] = []
        var i = 0
        while i < letters.count {
            if i + 1 < letters.count, let pair = pairs[String(letters[i ... i + 1])] {
                result.append(pair)
                i += 2
                continue
            }
            // A final e after a consonant is silent: "take", "alone".
            let isSilentE = letters[i] == "e" && i == letters.count - 1 && i > 1 && !"aeiou".contains(letters[i - 1])
            if !isSilentE, let single = singles[letters[i]] { result.append(single) }
            i += 1
        }
        return result
    }

    /// Weight of each mouth shape at a time. Neighbouring shapes melt into each other, as they do in speech.
    public static func weights(_ keys: [VisemeKey], at time: Double, strength: Float = 1) -> [Float] {
        var weights = [Float](repeating: 0, count: Viseme.allCases.count)
        guard let first = keys.first, let last = keys.last, time > first.time - 0.1, time < last.time + last.length + 0.15 else {
            return weights
        }
        // Lips start forming a sound a moment before it is heard.
        let t = time + 0.035
        for key in keys where key.time < t + 0.09 && key.time + key.length > t - 0.09 {
            guard key.shape != .silence else { continue }
            let centre = key.time + key.length / 2, reach = key.length / 2 + 0.05
            let x = Float(max(0, 1 - abs(t - centre) / reach))
            let shaped = x * x * (3 - 2 * x)
            weights[key.shape.rawValue] = max(weights[key.shape.rawValue], shaped * strength)
        }
        let total = weights.reduce(0, +)
        return total > 1 ? weights.map { $0 / total } : weights
    }
}
