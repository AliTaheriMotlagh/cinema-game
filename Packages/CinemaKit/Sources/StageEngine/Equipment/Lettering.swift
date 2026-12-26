import CoreGraphics
import CoreText
import Foundation
import simd

/// Words as flat shapes, for whatever carries words in the world: a slate, the back of a chair, a door. The letters are cut
/// into thin slices from top to bottom, so they stay sharp however near the lens comes.
struct Lettering: Sendable {
    /// What it is written with.
    enum Hand: Sendable { case marker, print }

    /// A slice: its foot and its top, and the left and right edge at both. In heights of a capital letter.
    struct Slice: Sendable { var y: SIMD2<Float>, left: SIMD2<Float>, right: SIMD2<Float> }

    private(set) var slices: [Slice] = []
    private(set) var width: Float = 0

    private typealias Edge = (from: SIMD2<Double>, to: SIMD2<Double>)

    init(_ text: String, _ hand: Hand) {
        let size: CGFloat = 100
        let isPersian = Self.isFromRight(text)
        let pen = isPersian ? hand == .marker ? "GeezaPro-Bold" : "GeezaPro" : hand == .marker ? "MarkerFelt-Thin" : "AvenirNextCondensed-DemiBold"
        let font = CTFontCreateWithName(pen as CFString, size, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        // Letters without capitals are as high as their tallest strokes.
        let edges = Self.edges(of: line), capital = isPersian ? Double(size) * 0.6 : Double(max(CTFontGetCapHeight(font), 1))
        width = Float(CTLineGetTypographicBounds(line, nil, nil, nil) / capital)
        slices = Self.slices(edges, step: capital / 60).map { slice in
            Slice(y: slice.y / Float(capital), left: slice.left / Float(capital), right: slice.right / Float(capital))
        }
    }

    /// Persian figures and letters, as the first of them says.
    static func isFromRight(_ word: String) -> Bool { word.unicodeScalars.contains { (0x0590 ... 0x08FF).contains($0.value) } }

    /// The outlines of all letters as short straight lines.
    private static func edges(of line: CTLine) -> [Edge] {
        var out: [Edge] = []
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return out }
        for run in runs {
            let count = CTRunGetGlyphCount(run), attributes = CTRunGetAttributes(run) as NSDictionary
            guard count > 0, let any = attributes[kCTFontAttributeName as String] else { continue }
            // Letters that the pen does not have come from another font, and every run says which.
            let font = any as! CTFont // swiftlint:disable:this force_cast
            var glyphs = [CGGlyph](repeating: 0, count: count), places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &places)
            for i in 0 ..< count {
                var shift = CGAffineTransform(translationX: places[i].x, y: places[i].y)
                if let path = CTFontCreatePathForGlyph(font, glyphs[i], &shift) { add(path, to: &out) }
            }
        }
        return out
    }

    private static func add(_ path: CGPath, to out: inout [Edge]) {
        var edges: [Edge] = [], here = SIMD2<Double>.zero, start = SIMD2<Double>.zero
        func point(_ p: CGPoint) -> SIMD2<Double> { SIMD2(Double(p.x), Double(p.y)) }
        func go(_ to: SIMD2<Double>) {
            if to.y != here.y { edges.append((here, to)) }
            here = to
        }
        path.applyWithBlock { pointer in
            let element = pointer.pointee, p = element.points
            switch element.type {
            case .moveToPoint:
                here = point(p[0])
                start = here
            case .addLineToPoint: go(point(p[0]))
            case .addQuadCurveToPoint:
                let a = here, b = point(p[0]), c = point(p[1])
                for i in 1 ... 6 {
                    let t = Double(i) / 6, s = 1 - t
                    go(a * (s * s) + b * (2 * s * t) + c * (t * t))
                }
            case .addCurveToPoint:
                let a = here, b = point(p[0]), c = point(p[1]), d = point(p[2])
                for i in 1 ... 8 {
                    let t = Double(i) / 8, s = 1 - t
                    let near = a * (s * s * s) + b * (3 * s * s * t)
                    let far = c * (3 * s * t * t) + d * (t * t * t)
                    go(near + far)
                }
            case .closeSubpath: go(start)
            @unknown default: break
            }
        }
        out += edges
    }

    private static func slices(_ edges: [Edge], step: Double) -> [Slice] {
        guard let low = edges.map({ min($0.from.y, $0.to.y) }).min(), let high = edges.map({ max($0.from.y, $0.to.y) }).max(), high > low else { return [] }
        let rows = max(1, Int(((high - low) / step).rounded(.up)))
        // Every row knows the edges that cross it.
        var crossing = [[Int]](repeating: [], count: rows)
        for (i, edge) in edges.enumerated() {
            let a = Int(max(0, (min(edge.from.y, edge.to.y) - low) / step)), b = Int(min(Double(rows - 1), (max(edge.from.y, edge.to.y) - low) / step))
            if a <= b { for row in a ... b { crossing[row].append(i) } }
        }
        func x(_ edge: Edge, at y: Double) -> Double {
            let share = min(1, max(0, (y - edge.from.y) / (edge.to.y - edge.from.y)))
            return edge.from.x + (edge.to.x - edge.from.x) * share
        }
        var out: [Slice] = []
        for row in 0 ..< rows {
            let foot = low + Double(row) * step, top = min(high, foot + step), middle = (foot + top) / 2
            let cuts = crossing[row].map { edges[$0] }.filter { min($0.from.y, $0.to.y) <= middle && max($0.from.y, $0.to.y) > middle }
                .map { (edge: $0, x: x($0, at: middle), way: $0.to.y > $0.from.y ? 1 : -1) }.sorted { $0.x < $1.x }
            var winding = 0, begin: Edge?
            for cut in cuts {
                if winding == 0 { begin = cut.edge }
                winding += cut.way
                guard winding == 0, let left = begin else { continue }
                let l = SIMD2(Float(x(left, at: foot)), Float(x(left, at: top))), r = SIMD2(Float(x(cut.edge, at: foot)), Float(x(cut.edge, at: top)))
                out.append(Slice(y: SIMD2(Float(foot), Float(top)), left: l, right: simd_max(l, r)))
            }
        }
        return out
    }
}

extension Sculpt {
    /// Writes a line on something that looks along +Z. `place` is its left end at the foot of the letters when `along` is 0, its
    /// middle at a half and its right end at 1. What is too long for `wide` is written smaller.
    mutating func write(_ finish: Finish, _ text: String, at place: SIMD3<Float>, tall: Float, wide: Float = .infinity, along: Float = 0, _ hand: Lettering.Hand = .print) {
        guard !text.isEmpty else { return }
        let words = Lettering(text, hand)
        guard words.width > 0 else { return }
        let size = min(tall, wide / words.width), left = place.x - words.width * size * along, n = SIMD3<Float>(0, 0, 1)
        // Written smaller, it still sits in the middle of its line.
        let foot = place.y + (tall - size) / 2
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        for slice in words.slices {
            let first = UInt32(corners.count), y = slice.y * size
            corners.append((SIMD3(left + slice.left.x * size, foot + y.x, place.z), n))
            corners.append((SIMD3(left + slice.right.x * size, foot + y.x, place.z), n))
            corners.append((SIMD3(left + slice.right.y * size, foot + y.y, place.z), n))
            corners.append((SIMD3(left + slice.left.y * size, foot + y.y, place.z), n))
            faces += [first, first + 1, first + 2, first, first + 2, first + 3]
        }
        lay(finish, corners, faces)
    }
}
