import Foundation

/// Keeps Persian and Latin writing apart on one line. Without this, "35 mm" in the middle of a Persian sentence comes out
/// back to front, and a minus sign jumps to the wrong side of its number.
package enum Script {
    private static let open: Character = "\u{2066}", close: Character = "\u{2069}"

    /// Letters only. Figures and the decimal mark belong to the number, which may still need its minus sign kept in place.
    package static func isPersian(_ c: Unicode.Scalar) -> Bool { (0x0600 ... 0x065F).contains(c.value) || (0x066E ... 0x06EF).contains(c.value) || (0x06FA ... 0x06FF).contains(c.value) || (0xFB50 ... 0xFEFC).contains(c.value) }
    private static func isLatin(_ c: Unicode.Scalar) -> Bool { (0x41 ... 0x5A).contains(c.value) || (0x61 ... 0x7A).contains(c.value) || (0xC0 ... 0x24F).contains(c.value) }

    /// Latin words, signed numbers and readings off equipment go into the line as one piece.
    package static func isolated(_ text: String) -> String {
        let scalars = text.unicodeScalars
        guard !scalars.contains(where: isPersian), scalars.contains(where: { isLatin($0) || "+−-±:/×°".unicodeScalars.contains($0) }), scalars.first != "\u{2066}" else { return text }
        return "\(open)\(text)\(close)"
    }

    /// Finds the Latin in a Persian sentence, spaces and figures between the words included, and isolates each run of it.
    package static func isolatingLatin(_ sentence: String) -> String {
        guard sentence.unicodeScalars.contains(where: isPersian), sentence.unicodeScalars.contains(where: isLatin) else { return sentence }
        let inner = Set(" .,:/×°%+−–-′″&'’0123456789".unicodeScalars), edge = Set(" .,:–-".unicodeScalars)
        var out = String.UnicodeScalarView(), run: [Unicode.Scalar] = []
        func flush() {
            guard run.contains(where: isLatin) else { out.append(contentsOf: run); run = []; return }
            let start = run.firstIndex { !edge.contains($0) } ?? 0, end = (run.lastIndex { !edge.contains($0) } ?? run.count - 1) + 1
            out.append(contentsOf: run[..<start])
            out.append("\u{2066}")
            out.append(contentsOf: run[start ..< end])
            out.append("\u{2069}")
            out.append(contentsOf: run[end...])
            run = []
        }
        for c in sentence.unicodeScalars { if isLatin(c) || inner.contains(c) { run.append(c) } else { flush(); out.append(c) } }
        flush()
        return String(out)
    }

    /// Without the invisible marks, for whoever reads it aloud.
    package static func plain(_ text: String) -> String { String(String.UnicodeScalarView(text.unicodeScalars.filter { !(0x2066 ... 0x2069).contains($0.value) })) }

    package static func persianDigits(_ digits: String) -> String {
        String(String.UnicodeScalarView(digits.unicodeScalars.map { c in
            switch c.value {
            case 0x30 ... 0x39: Unicode.Scalar(c.value - 0x30 + 0x6F0)!
            case 0x2E: "\u{066B}"
            default: c
            }
        }))
    }
}
