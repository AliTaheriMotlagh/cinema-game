import Foundation
import Testing
@testable import Wording

/// Both versions of the game are complete, and stay complete.
struct CompletenessTests {
    private static let sentences = SourceReader.sentences(), persian = Wording.dictionary(.persian)

    @Test func `Every sentence in the source has a Persian one`() {
        #expect(Self.sentences.count > 2500)
        let missing = Self.sentences.filter { Self.persian[$0.key] == nil }
        #expect(missing.isEmpty, "\(missing.sorted { $0.value < $1.value }.map { "\($0.value): \($0.key)" }.joined(separator: "\n"))")
    }

    @Test func `The dictionary holds nothing the game no longer says`() {
        let unused = Self.persian.keys.filter { Self.sentences[$0] == nil }.sorted()
        #expect(unused.isEmpty, "\(unused.joined(separator: "\n"))")
    }

    @Test func `Every blank is filled in both languages`() {
        func blanks(_ text: String) -> [String] { text.matches(of: /\{\d+\}/).map { String($0.output) }.sorted() }
        for (english, persian) in Self.persian { #expect(blanks(english) == blanks(persian), "\(english)") }
    }

    /// Letters that look right and are not: Arabic yeh and kaf, a half-space at the end of a word, two spaces, a straight comma.
    @Test func `The Persian is written with Persian letters`() {
        for (english, persian) in Self.persian where persian.unicodeScalars.contains(where: Script.isPersian) {
            #expect(!persian.contains { "يك٤٥٦,;?".contains($0) }, "\(english): \(persian)")
            #expect(!persian.contains("  ") && persian.firstMatch(of: /\u{200C}(\s|$|[،.؟!»])/) == nil, "\(english): \(persian)")
            #expect(persian.firstMatch(of: /(^|[^A-Z0-9.])[0-9]/) == nil || persian.contains(/\{\d+\}/), "Latin figures in \(persian)")
        }
    }

    /// Nothing but names of things that are written in Latin letters on every set in the world.
    @Test func `No English is left standing in the Persian`() {
        let allowed: Set = ["ISO", "ND", "LUFS", "EI", "dBFS", "Photos", "Metal", "DIT", "REC", "STBY", "W", "A", "S", "D", "Q", "E", "B", "k", "T"]
        for persian in Self.persian.values {
            for word in persian.replacing(/\{\d+\}/, with: "").matches(of: /[A-Za-z]+/) { #expect(allowed.contains(String(word.output)), "\(persian)") }
        }
    }
}
