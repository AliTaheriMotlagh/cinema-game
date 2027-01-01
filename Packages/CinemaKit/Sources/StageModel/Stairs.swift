import Foundation
import simd

/// A piece of floor that is higher than the rest: a step, or the landing above it. Seen from above, from one corner to the other.
public struct Tread: Codable, Hashable, Sendable {
    public var low: SIMD2<Float>
    public var high: SIMD2<Float>
    public var height: Float

    public init(low: SIMD2<Float>, high: SIMD2<Float>, height: Float) { (self.low, self.high, self.height) = (low, high, height) }

    /// Between which shares of a straight way one is on it. Nil for a way that goes past.
    func span(from a: SIMD2<Float>, to b: SIMD2<Float>) -> ClosedRange<Float>? {
        var first: Float = 0, last: Float = 1
        for k in 0 ... 1 {
            let way = b[k] - a[k]
            if abs(way) < 1e-6 {
                if a[k] < low[k] || a[k] > high[k] { return nil }
            } else {
                let s = (low[k] - a[k]) / way, t = (high[k] - a[k]) / way
                (first, last) = (max(first, min(s, t)), min(last, max(s, t)))
            }
        }
        return first < last ? first ... last : nil
    }
}

public extension [Tread] {
    /// How high the floor is.
    public func height(at p: SIMD2<Float>) -> Float {
        reduce(0) { $1.low.x <= p.x && p.x <= $1.high.x && $1.low.y <= p.y && p.y <= $1.high.y ? Swift.max($0, $1.height) : $0 }
    }

    /// The same without its edges: the mean height of so many metres of a way. Over the depth of a step that is the straight slope on which a
    /// body goes up, while its feet go from step to step.
    public func slope(at p: SIMD2<Float>, along way: SIMD2<Float>, over width: Float) -> Float {
        guard width > 0.005, simd_length(way) > 1e-4 else { return height(at: p) }
        let half = simd_normalize(way) * width / 2, a = p - half, b = p + half
        let under = compactMap { one in one.span(from: a, to: b).map { (span: $0, height: one.height) } }
        let edges = ([0, 1] + under.flatMap { [$0.span.lowerBound, $0.span.upperBound] }).sorted()
        return zip(edges, edges.dropFirst()).reduce(0) { sum, part in
            let middle = (part.0 + part.1) / 2
            return sum + (part.1 - part.0) * under.reduce(0) { $1.span.contains(middle) ? Swift.max($0, $1.height) : $0 }
        }
    }
}

/// How somebody takes stairs: one foot on every step, and no faster than that allows.
public struct Climb: Codable, Hashable, Sendable {
    /// Metres along the way to the first edge and to the last one, and from edge to edge.
    public var first: Double
    public var last: Double
    public var run: Double

    /// How much longer a metre of stairs takes than a metre of floor.
    private static let toil = 1.9
    /// How many steps are behind somebody at the first edge, so that nobody begins before the beginning.
    private static let begun = 20.0

    /// Nil when the way stays level.
    public init?(from a: SIMD3<Float>, to b: SIMD3<Float>, over treads: [Tread]) {
        let start = SIMD2(a.x, a.z), way = SIMD2(b.x, b.z) - start, long = simd_length(way), count = Int(long / 0.01)
        guard count > 1 else { return nil }
        var edges: [Double] = [], height = treads.height(at: start)
        for i in 1 ... count {
            let share = Float(i) / Float(count), now = treads.height(at: start + way * share)
            if abs(now - height) > 0.02 { edges.append((Double(i) - 0.5) / Double(count) * Double(long)) }
            height = now
        }
        guard let first = edges.first, let last = edges.last else { return nil }
        (self.first, self.last, run) = (first, last, edges.count > 1 ? (last - first) / Double(edges.count - 1) : 0.3)
    }

    /// What a way costs, in metres of level floor.
    public func effort(_ distance: Double) -> Double { distance + (Self.toil - 1) * (min(max(distance, first), last) - first) }

    public func distance(_ effort: Double) -> Double {
        let over = effort - first, stairs = (last - first) * Self.toil
        return over <= 0 ? effort : over < stairs ? first + over / Self.toil : last + over - stairs
    }

    /// How many steps somebody has taken, when one of them covers so many metres of level floor. It is a whole number at every edge: then a foot
    /// comes down, and it comes down in the middle of the next step.
    public func steps(at distance: Double, length: Double) -> Double {
        let before = (first / length).rounded()
        if distance < first { return Self.begun + (distance - first) * (before > 0 ? before / first : 1 / length) }
        return Self.begun + (min(distance, last) - first) / run + max(0, distance - last) / length
    }

    /// Where somebody is when they have taken so many steps: the other way round.
    private func distance(after steps: Double, length: Double) -> Double {
        let k = steps - Self.begun, before = (first / length).rounded(), stairs = (last - first) / run
        return k < 0 ? first + k * (before > 0 ? first / before : length) : k < stairs ? first + k * run : last + (k - stairs) * length
    }

    /// How much somebody is on the stairs. It is all of it a little before the first edge, because the first foot is on its way up by then.
    func share(at distance: Double) -> Float { Float(min(max((min(distance - first, last - distance) + 0.6) / 0.35, 0), 1)) }

    /// How much of a whole stride the legs make. Steps are shorter than strides.
    func stride(at distance: Double, length: Double) -> Float { 1 + (Float(min(1, run / length)) - 1) * share(at: distance) }

    /// Where a foot is: metres along the way, height, and how far the heel is off the ground. Even steps are those of the left foot.
    /// Both stand side by side before the way begins and after it ends, so none is ever farther back or farther on than that.
    func foot(isLeft: Bool, at gone: Double, of whole: Double, length: Double, floor: (Double) -> Float) -> (gone: Double, height: Float, heel: Float) {
        let steps = steps(at: gone, length: length), own = isLeft ? 0.0 : 1, down = ((steps - own) / 2).rounded(.down) * 2 + own, past = steps - down
        /// A foot comes down half a step ahead of the body, and its middle is a little ahead of the ankle.
        func landing(_ n: Double) -> Double { min(max((distance(after: n, length: length) + distance(after: n + 1, length: length)) / 2 - 0.05, 0), whole) }
        func eased(_ x: Double) -> Double { let x = min(max(x, 0), 1); return x * x * (3 - 2 * x) }
        let here = landing(down), there = landing(down + 2), low = floor(here + 0.05), high = floor(there + 0.05)
        // A foot that stays where it is does not lift its heel.
        let goes = min(1, (there - here) / 0.2), came = min(1, (here - landing(down - 2)) / 0.2)
        // Down below the toes arrive first, and whoever goes up leaves with them last.
        let arrives = high < low || floor(landing(down - 2) + 0.05) > low ? came * 0.055 * (1 - eased(past / 0.35)) : 0
        // Whoever has only just begun to walk still stands on both soles.
        if past < 1 { return (here, low, Float(max(arrives, goes * min(1, gone / 0.2) * 0.075 * eased((past - 0.55) / 0.45)))) }
        let air = past - 1, way = high > low ? eased(air * 1.5) : eased((air - 0.3) / 0.7)
        let lift = goes * 0.05 * sin(.pi * air), heel = goes * (0.075 * (1 - eased(air * 1.6)) + (high < low ? 0.055 * eased((air - 0.5) * 2) : 0))
        return (here + (there - here) * eased(air), low + (high - low) * Float(way) + Float(lift), Float(heel))
    }
}

/// Where both feet of somebody on stairs are, and how much that counts: on level floor they walk as they always do.
public struct Footing: Sendable {
    public struct Foot: Sendable { public var ankle: SIMD3<Float>, heel: Float }

    public var left: Foot
    public var right: Foot
    public var weight: Float
}
