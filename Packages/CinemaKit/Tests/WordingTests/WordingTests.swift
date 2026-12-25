import Foundation
import Testing
import Wording

struct WordingTests {
    private func persian<T>(_ body: () throws -> T) rethrows -> T { try Wording.$rehearsed.withValue(.persian, operation: body) }
    private func bare(_ text: String) -> String { text.filter { !"\u{2066}\u{2067}\u{2069}".contains($0) } }

    @Test func `English fills its blanks and hides its notes`() {
        let phrase: Phrase = "Printed: \("wide"), take \(3)."
        #expect(phrase.key == "Printed: {0}, take {1}." && phrase.said == "Printed: wide, take 3.")
        #expect("Roll|the command".said == "Roll")
        #expect(say("\(1.3, digits: 1, isSigned: true) stops") == "+1.3 stops" && say("\(-0.04, digits: 1, isSigned: true)") == "0.0")
        #expect(say("\("a {0} name") and \(2)") == "a {0} name and 2")
    }

    @Test func `Persian has its own numerals`() {
        persian {
            #expect(numeral(2026) == "۲۰۲۶")
            #expect(bare(numeral(-1.5, digits: 1, isSigned: true)) == "-۱٫۵")
            #expect(numerals("07:30").contains("۰۷:۳۰") && "05:30".said.contains("۰۵:۳۰"))
            // The minus sign stays in front of its number, with and without a decimal mark.
            #expect(numeral(-1.5, digits: 1).first == "\u{2066}" && numeral(-3, digits: 0).first == "\u{2066}")
            #expect(quoted("کات") == "«کات»")
        }
    }

    @Test func `Latin words stay in one piece on a Persian line`() {
        #expect(Script.isolatingLatin("با عدسی 35 mm بگیر.") == "با عدسی \u{2066}35 mm\u{2069} بگیر.")
        #expect(Script.isolatingLatin("ساعت ۱۲ شروع کن.") == "ساعت ۱۲ شروع کن.")
        #expect(Script.isolated("T2.8") == "\u{2066}T2.8\u{2069}" && Script.isolated("والتر") == "والتر")
        persian { #expect(Phrase("{0}").key == "{0}" && say("\("35 mm") — \("والتر")").contains("\u{2066}35 mm\u{2069}")) }
    }

    @Test func `A sentence can be put away and said later in another language`() throws {
        let inner: Phrase = "Take \(4)", phrase: Phrase = "\(inner), \("Mara")"
        let back = try JSONDecoder().decode(Phrase.self, from: JSONEncoder().encode(phrase))
        #expect(back == phrase && back.said == "Take 4, Mara")
        // Films from before there were two languages kept plain sentences.
        #expect(try JSONDecoder().decode([Phrase].self, from: Data(#"["Best Sound"]"#.utf8)) == ["Best Sound"])
    }

    @Test func `A word that was forgotten is reported once, and still shown`() {
        final class Notes: @unchecked Sendable { let lock = NSLock(); var all: [String] = [] }
        let notes = Notes(), word = "Nobody ever translated this one"
        Wording.whenMissing { word in notes.lock.withLock { notes.all.append(word) } }
        persian { #expect(word.said == word && word.said == word && "Cut".said != "Cut") }
        #expect(word.said == word)
        #expect(notes.lock.withLock { notes.all.filter { $0 == word } }.count == 1)
    }

    @Test func `The device chooses the first language`() { #expect(Language.allCases.contains(.ofTheDevice)) }
}
