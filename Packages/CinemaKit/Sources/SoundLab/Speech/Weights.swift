import Accelerate
import Foundation

/// Rows of numbers: one row for each sound, or for each hundredth of a second.
struct Grid: Sendable {
    let columns: Int
    var values: [Float]
    var rows: Int { values.count / columns }

    init(rows: Int, columns: Int) {
        self.columns = columns
        values = [Float](repeating: 0, count: rows * columns)
    }

    init(columns: Int, values: [Float]) {
        self.columns = columns
        self.values = values
    }

    subscript(row: Int, column: Int) -> Float {
        get { values[row * columns + column] }
        set { values[row * columns + column] = newValue }
    }

    func row(_ i: Int) -> ArraySlice<Float> { values[i * columns ..< (i + 1) * columns] }

    /// Rows and columns change places.
    var turned: Grid {
        var out = Grid(rows: columns, columns: rows)
        vDSP_mtrans(values, 1, &out.values, 1, vDSP_Length(columns), vDSP_Length(rows))
        return out
    }

    /// Every row of this one, through a matrix with as many rows as this one has columns.
    func times(_ matrix: Grid) -> Grid {
        var out = Grid(rows: rows, columns: matrix.columns)
        vDSP_mmul(values, 1, matrix.values, 1, &out.values, 1, vDSP_Length(rows), vDSP_Length(matrix.columns), vDSP_Length(columns))
        return out
    }

    mutating func add(_ other: Grid) { vDSP_vadd(values, 1, other.values, 1, &values, 1, vDSP_Length(values.count)) }

    /// The same few numbers on top of every row.
    mutating func addToEveryRow(_ row: [Float]) {
        let n = rows, c = columns
        values.withUnsafeMutableBufferPointer { v in for i in 0 ..< n { let at = v.baseAddress! + i * c; vDSP_vadd(at, 1, row, 1, at, 1, vDSP_Length(c)) } }
    }
}

/// The numbers of a small network, as Tools/Voices/pack.py packed them: matrices in bytes with a scale for each row, and
/// the rest in halves.
struct Weights {
    enum Problem: Error { case notAVoice(String), missing(String) }

    private struct List: Decodable {
        struct Entry: Decodable { var name: String, shape: [Int], kind: String, at: Int }
        var tensors: [Entry]
    }

    private struct Head<Config: Decodable>: Decodable { var config: Config }

    private let head: Data
    private let numbers: Data
    private let list: [String: List.Entry]

    init(_ file: URL) throws {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        guard data.count > 12, data.prefix(8) == Data("RCVOICE1".utf8) else { throw Problem.notAVoice(file.lastPathComponent) }
        let length = data[8 ..< 12].enumerated().reduce(0) { $0 | Int($1.element) << ($1.offset * 8) }
        guard data.count >= 12 + length else { throw Problem.notAVoice(file.lastPathComponent) }
        head = data.subdata(in: 12 ..< 12 + length)
        numbers = data[(12 + length)...]
        list = try Dictionary(uniqueKeysWithValues: JSONDecoder().decode(List.self, from: head).tensors.map { ($0.name, $0) })
    }

    func config<Config: Decodable>(_: Config.Type) throws -> Config {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(Head<Config>.self, from: head).config
    }

    func shape(_ name: String) -> [Int]? { list[name]?.shape }

    /// A tensor with its first dimension as rows, and everything else behind it in one row.
    func grid(_ name: String) throws -> Grid {
        guard let entry = list[name], let rows = entry.shape.first else { throw Problem.missing(name) }
        let count = entry.shape.reduce(1, *), isRow = entry.shape.count == 1, high = isRow ? 1 : rows, wide = count / max(high, 1)
        let size = entry.kind == "half" ? count * 2 : high * 4 + count, from = numbers.startIndex + entry.at
        guard from + size <= numbers.endIndex else { throw Problem.missing(name) }
        var out = Grid(rows: high, columns: wide)
        numbers[from ..< from + size].withUnsafeBytes { bytes in
            let start = bytes.baseAddress!
            if entry.kind == "half" {
                out.values.withUnsafeMutableBytes { to in
                    var source = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: start), height: 1, width: vImagePixelCount(count), rowBytes: count * 2)
                    var target = vImage_Buffer(data: to.baseAddress!, height: 1, width: vImagePixelCount(count), rowBytes: count * 4)
                    vImageConvert_Planar16FtoPlanarF(&source, &target, 0)
                }
            } else {
                let bytes = (start + high * 4).assumingMemoryBound(to: Int8.self)
                out.values.withUnsafeMutableBufferPointer { to in
                    vDSP_vflt8(bytes, 1, to.baseAddress!, 1, vDSP_Length(count))
                    for i in 0 ..< high {
                        var scale = start.loadUnaligned(fromByteOffset: i * 4, as: Float.self)
                        let row = to.baseAddress! + i * wide
                        vDSP_vsmul(row, 1, &scale, row, 1, vDSP_Length(wide))
                    }
                }
            }
        }
        return out
    }

    func row(_ name: String) throws -> [Float] { try grid(name).values }
}

/// One layer: every number that goes in has a say in every number that comes out.
struct Linear: Sendable {
    private let weight: Grid
    private let bias: [Float]?

    init(_ weights: Weights, _ name: String) throws { try self.init(weights, weight: name + ".weight", bias: name + ".bias") }

    init(_ weights: Weights, weight: String, bias: String) throws {
        self.weight = try weights.grid(weight).turned
        self.bias = weights.shape(bias) == nil ? nil : try weights.row(bias)
    }

    func callAsFunction(_ x: Grid) -> Grid {
        var out = x.times(weight)
        if let bias { out.addToEveryRow(bias) }
        return out
    }
}

/// Brings every row to the same middle and the same spread before it goes on.
struct RowNorm: Sendable {
    private let weight: [Float]
    private let bias: [Float]

    init(_ weights: Weights, _ name: String) throws { (weight, bias) = try (weights.row(name + ".weight"), weights.row(name + ".bias")) }

    func callAsFunction(_ x: Grid) -> Grid {
        var out = x
        let c = x.columns, n = x.rows
        out.values.withUnsafeMutableBufferPointer { v in
            for i in 0 ..< n {
                let row = v.baseAddress! + i * c
                var mean: Float = 0, square: Float = 0
                vDSP_meanv(row, 1, &mean, vDSP_Length(c))
                var down = -mean
                vDSP_vsadd(row, 1, &down, row, 1, vDSP_Length(c))
                vDSP_measqv(row, 1, &square, vDSP_Length(c))
                var scale = 1 / (square + 1e-5).squareRoot()
                vDSP_vsmul(row, 1, &scale, row, 1, vDSP_Length(c))
                vDSP_vma(row, 1, weight, 1, bias, 1, row, 1, vDSP_Length(c))
            }
        }
        return out
    }
}

/// A filter along the rows, three or seven of them at a time, with a say for every column.
struct Along: Sendable {
    private let layer: Grid
    private let bias: [Float]
    private let kernel: Int

    init(_ weights: Weights, _ name: String) throws {
        let shape = weights.shape(name + ".weight") ?? [], flat = try weights.grid(name + ".weight")
        guard shape.count == 3 else { throw Weights.Problem.missing(name) }
        kernel = shape[2]
        // From out × in × kernel to (kernel × in) × out, so that rows laid end to end can go through it at once.
        var turned = Grid(rows: kernel * shape[1], columns: shape[0])
        for o in 0 ..< shape[0] { for i in 0 ..< shape[1] { for k in 0 ..< kernel { turned[k * shape[1] + i, o] = flat[o, i * kernel + k] } } }
        layer = turned
        bias = try weights.row(name + ".bias")
    }

    func callAsFunction(_ x: Grid) -> Grid {
        let c = x.columns, n = x.rows, reach = kernel / 2
        var laid = Grid(rows: n, columns: c * kernel)
        for i in 0 ..< n {
            for k in 0 ..< kernel where (0 ..< n).contains(i + k - reach) {
                laid.values.replaceSubrange((i * kernel + k) * c ..< (i * kernel + k + 1) * c, with: x.row(i + k - reach))
            }
        }
        var out = laid.times(layer)
        out.addToEveryRow(bias)
        return out
    }
}

enum Curve {
    /// x·Φ(x). The bell's area comes from five terms (Abramowitz and Stegun 7.1.26), good to seven digits.
    static func gelu(_ v: inout [Float]) {
        var n = Int32(v.count), half: Float = -0.5
        var bell = [Float](repeating: 0, count: v.count)
        vDSP_vsq(v, 1, &bell, 1, vDSP_Length(v.count))
        vDSP_vsmul(bell, 1, &half, &bell, 1, vDSP_Length(v.count))
        vvexpf(&bell, bell, &n)
        v.withUnsafeMutableBufferPointer { v in
            bell.withUnsafeBufferPointer { bell in
                for i in 0 ..< v.count {
                    let x = v[i], size = abs(x), t = 1 / (1 + 0.3275911 * 0.70710678 * size)
                    let tail = t * (0.254829592 + t * (-0.284496736 + t * (1.421413741 + t * (-1.453152027 + t * 1.061405429)))) * bell[i]
                    v[i] = 0.5 * (x + size * (1 - tail))
                }
            }
        }
    }

    /// Every row becomes shares that add up to one.
    static func shares(_ v: inout [Float], columns: Int) {
        let rows = v.count / columns
        v.withUnsafeMutableBufferPointer { v in
            for i in 0 ..< rows {
                let row = v.baseAddress! + i * columns
                var top: Float = 0
                vDSP_maxv(row, 1, &top, vDSP_Length(columns))
                var down = -top
                vDSP_vsadd(row, 1, &down, row, 1, vDSP_Length(columns))
            }
            var n = Int32(v.count)
            vvexpf(v.baseAddress!, v.baseAddress!, &n)
            for i in 0 ..< rows {
                let row = v.baseAddress! + i * columns
                var sum: Float = 0
                vDSP_sve(row, 1, &sum, vDSP_Length(columns))
                vDSP_vsdiv(row, 1, &sum, row, 1, vDSP_Length(columns))
            }
        }
    }
}
