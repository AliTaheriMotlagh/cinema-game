import Foundation

/// A line as it will be said: its sounds one after another, with the marks where a voice may rest.
package struct Reading: Sendable {
    package var sounds: [Sound] = [.start]
    /// Where each written word stands in the line. `Sound.word` counts them.
    package var words: [Range<String.Index>] = []

    /// As text, for tests: the strongest syllable has a mark in front.
    package var spelled: String { sounds.map { ($0.stress == 1 ? "ˈ" : $0.stress == 2 ? "ˌ" : "") + $0.symbol }.joined(separator: " ") }

    var isEmpty: Bool { !sounds.contains(where: \.isPhone) }

    /// Another word. Without a gap it belongs to the one before, like the second half of "close-up".
    mutating func add(_ said: [Sound], joined: Bool = false) {
        guard !said.isEmpty else { return }
        if sounds.last?.isPhone == true, !joined { sounds.append(.gap) }
        sounds += said
    }

    mutating func add(mark: String) {
        if sounds.last?.symbol != mark { sounds.append(Sound(mark)) }
    }

    mutating func close() { sounds.append(.end) }

    /// The line in pieces that a voice says in one breath: whole sentences, as many as fit.
    func breaths(limit: Int) -> [[Sound]] {
        let body = sounds.filter { $0 != .start && $0 != .end }
        var out: [[Sound]] = [], now: [Sound] = [], rest = body[...]
        while !rest.isEmpty {
            // To the end of the sentence, with every quotation mark that belongs to it.
            var end = rest.firstIndex { [".", "?", "!", "…"].contains($0.symbol) }.map { $0 + 1 } ?? rest.endIndex
            while end < rest.endIndex, rest[end].isMark { end += 1 }
            var sentence = Array(rest[..<end])
            rest = rest[end...]
            // Somebody who never stops has to breathe at a comma, or between two words.
            while sentence.count > limit {
                let cut = sentence[..<limit].lastIndex { $0.isMark } ?? sentence[..<limit].lastIndex(of: .gap) ?? limit - 1
                if !now.isEmpty { out.append(now); now = [] }
                out.append(Array(sentence[...cut]))
                sentence.removeFirst(cut + 1)
            }
            if now.count + sentence.count > limit { out.append(now); now = [] }
            now += sentence
        }
        out.append(now)
        return out.filter { $0.contains(where: \.isPhone) }.map { [.start] + $0 + [.end] }
    }
}

/// The marks of a text as the voices know them.
enum Marks {
    static let known: [Character: String] = [
        ",": ",", "،": ",", ".": ".", "?": "?", "؟": "?", "!": "!", ";": ";", "؛": ";", ":": ":", "\"": "\"", "“": "\"", "”": "\"", "„": "\"", "«": "\"", "»": "\"",
        "(": "(", ")": ")", "[": "(", "]": ")", "{": "(", "}": ")", "—": "—", "–": "—", "―": "—", "…": "…",
    ]
}
