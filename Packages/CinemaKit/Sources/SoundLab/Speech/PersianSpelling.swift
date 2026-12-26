import Accelerate
import Foundation

/// Knows how written Persian is said: the short vowels that nobody writes down, and the small e that ties two words together.
///
/// A network that reads the letters of a whole clause and then writes its sounds, one after another. It is
/// persian-g2p-tiny by Mehdi Allahyari, computed here with Accelerate.
final class PersianSpelling: Sendable {
    private struct Attention: Sendable {
        var ask: Linear, key: Linear, value: Linear, answer: Linear

        init(_ weights: Weights, _ name: String) throws {
            (ask, key, value, answer) = try (Linear(weights, name + ".q"), Linear(weights, name + ".k"), Linear(weights, name + ".v"), Linear(weights, name + ".o"))
        }
    }

    /// Two doors: one lets through what the other finds.
    private struct Gate: Sendable {
        var norm: [Float], door: Linear, load: Linear, out: Linear

        init(_ weights: Weights, _ name: String) throws {
            norm = try weights.row(name + ".layer_norm.weight")
            (door, load, out) = try (Linear(weights, name + ".DenseReluDense.wi_0"), Linear(weights, name + ".DenseReluDense.wi_1"), Linear(weights, name + ".DenseReluDense.wo"))
        }

        func callAsFunction(_ x: Grid) -> Grid {
            let even = PersianSpelling.even(x, norm)
            var open = door(even)
            // Half of x·(1 + tanh(√(2/π)·(x + 0.044715·x³))).
            var curve = open.values.map { 0.7978845608 * ($0 + 0.044715 * $0 * $0 * $0) }, n = Int32(curve.count)
            vvtanhf(&curve, curve, &n)
            let load = load(even).values
            for i in open.values.indices { open.values[i] *= 0.5 * (1 + curve[i]) * load[i] }
            return out(open)
        }
    }

    private struct Layer: Sendable {
        var norm: [Float], own: Attention
        var crossNorm: [Float] = [], cross: Attention?
        var gate: Gate
    }

    private static let heads = 6, wide = 64
    private let letters: Grid, out: Linear
    private let reading: [Layer], writing: [Layer]
    private let readingEnd: [Float], writingEnd: [Float]
    private let readingPlace: Grid, writingPlace: Grid

    init(_ file: URL) throws {
        let weights = try Weights(file), count = 2
        letters = try weights.grid("shared.weight")
        out = try Linear(weights, "lm_head")
        reading = try (0 ..< count).map { let at = "encoder.block.\($0).layer"; return try Layer(norm: weights.row(at + ".0.layer_norm.weight"), own: Attention(weights, at + ".0.SelfAttention"), gate: Gate(weights, at + ".1")) }
        writing = try (0 ..< count).map {
            let at = "decoder.block.\($0).layer"
            return try Layer(norm: weights.row(at + ".0.layer_norm.weight"), own: Attention(weights, at + ".0.SelfAttention"), crossNorm: weights.row(at + ".1.layer_norm.weight"), cross: Attention(weights, at + ".1.EncDecAttention"), gate: Gate(weights, at + ".2"))
        }
        (readingEnd, writingEnd) = try (weights.row("encoder.final_layer_norm.weight"), weights.row("decoder.final_layer_norm.weight"))
        readingPlace = try weights.grid("encoder.block.0.layer.0.SelfAttention.relative_attention_bias.weight")
        writingPlace = try weights.grid("decoder.block.0.layer.0.SelfAttention.relative_attention_bias.weight")
    }

    /// The sounds of one clause in plain letters: "man sedA-ye to hastam". One word for each word that is written.
    func sounds(_ clause: String) -> String {
        let ids = clause.utf8.map { Int($0) + 3 } + [1]
        guard ids.count > 1 else { return "" }
        let read = read(ids)
        let known = writing.map { layer in (keys: layer.cross!.key(read), values: layer.cross!.value(read)) }
        var kept = writing.map { _ in (keys: Grid(columns: Self.heads * Self.wide, values: []), values: Grid(columns: Self.heads * Self.wide, values: [])) }
        var written: [UInt8] = [], next = 0
        for step in 0 ..< min(256, ids.count * 3) {
            var x = Grid(columns: letters.columns, values: Array(letters.row(next)))
            for (i, layer) in writing.enumerated() {
                let even = Self.even(x, layer.norm)
                kept[i].keys.values += layer.own.key(even).values
                kept[i].values.values += layer.own.value(even).values
                x.add(layer.own.answer(Self.attend(layer.own.ask(even), kept[i].keys, kept[i].values) { [writingPlace] _, key, head in writingPlace[Self.bucket(step - key, looksAhead: false), head] }))
                x.add(layer.cross!.answer(Self.attend(layer.cross!.ask(Self.even(x, layer.crossNorm)), known[i].keys, known[i].values, nil)))
                x.add(layer.gate(x))
            }
            let odds = out(Self.even(x, writingEnd)).values
            next = odds.indices.max { odds[$0] < odds[$1] } ?? 1
            if next == 1 { break }
            if (3 ... 258).contains(next) { written.append(UInt8(next - 3)) }
        }
        // It may stop in the middle of a letter. The rest of the word is still good.
        while !written.isEmpty {
            if let word = String(bytes: written, encoding: .utf8) { return word.trimmingCharacters(in: .whitespaces) }
            written.removeLast()
        }
        return ""
    }

    private func read(_ ids: [Int]) -> Grid {
        var x = Grid(columns: letters.columns, values: ids.flatMap { letters.row($0) })
        for layer in reading {
            let even = Self.even(x, layer.norm)
            x.add(layer.own.answer(Self.attend(layer.own.ask(even), layer.own.key(even), layer.own.value(even)) { [readingPlace] query, key, head in readingPlace[Self.bucket(query - key, looksAhead: true), head] }))
            x.add(layer.gate(x))
        }
        return Self.even(x, readingEnd)
    }

    // MARK: Arithmetic

    /// Every row at the same strength.
    private static func even(_ x: Grid, _ weight: [Float]) -> Grid {
        var out = x
        let c = x.columns, n = x.rows
        out.values.withUnsafeMutableBufferPointer { v in
            for i in 0 ..< n {
                let row = v.baseAddress! + i * c
                var square: Float = 0
                vDSP_measqv(row, 1, &square, vDSP_Length(c))
                var scale = 1 / (square + 1e-6).squareRoot()
                vDSP_vsmul(row, 1, &scale, row, 1, vDSP_Length(c))
                vDSP_vmul(row, 1, weight, 1, row, 1, vDSP_Length(c))
            }
        }
        return out
    }

    private static func attend(_ ask: Grid, _ keys: Grid, _ values: Grid, _ place: ((Int, Int, Int) -> Float)?) -> Grid {
        let n = ask.rows, m = keys.rows
        var out = Grid(rows: n, columns: heads * wide)
        func part(_ grid: Grid, _ head: Int) -> Grid {
            var values: [Float] = []
            values.reserveCapacity(grid.rows * wide)
            for row in 0 ..< grid.rows {
                let from = row * grid.columns + head * wide
                values += grid.values[from ..< from + wide]
            }
            return Grid(columns: wide, values: values)
        }
        for head in 0 ..< heads {
            var share = part(ask, head).times(part(keys, head).turned)
            if let place { for i in 0 ..< n { for k in 0 ..< m { share[i, k] += place(i, k, head) } } }
            Curve.shares(&share.values, columns: m)
            let heard = share.times(part(values, head))
            for i in 0 ..< n { let from = i * out.columns + head * wide; out.values.replaceSubrange(from ..< from + wide, with: heard.row(i)) }
        }
        return out
    }

    /// Near letters are told apart exactly, far ones only roughly.
    private static func bucket(_ back: Int, looksAhead: Bool) -> Int {
        let count = looksAhead ? 16 : 32, exact = count / 2, start = looksAhead && back < 0 ? count : 0, distance = looksAhead ? abs(back) : max(back, 0)
        guard distance >= exact else { return start + distance }
        return start + min(count - 1, exact + Int(log(Double(distance) / Double(exact)) / log(128 / Double(exact)) * Double(count - exact)))
    }
}
