import FilmScience
import Foundation
import simd

/// A light meter held at a point.
public struct MeterRequest: Hashable, Sendable {
    public var id: String
    public var position: SIMD3<Float>
    public var normal: SIMD3<Float>

    public init(id: String, position: SIMD3<Float>, normal: SIMD3<Float>) {
        self.id = id
        self.position = position
        self.normal = normal
    }
}

/// What a meter read, in lux.
public struct MeterResult: Hashable, Sendable {
    public var direct: RGB
    public var bounce: RGB
    public var perLight: [String: Double]

    public init(direct: RGB = .zero, bounce: RGB = .zero, perLight: [String: Double] = [:]) {
        self.direct = direct
        self.bounce = bounce
        self.perLight = perLight
    }

    public var colour: RGB { direct + bounce }
    public var lux: Double { ColorScience.luminance(colour) }
}

/// A small copy of the recorded frame for waveforms, vectorscopes and picture checks.
public struct ScopeImage: Sendable {
    public static let width = 192

    public let height: Int
    /// Log-encoded camera signal, RGBA.
    public let log: [UInt8]
    /// The picture after grading, RGBA.
    public let graded: [UInt8]

    public init(height: Int, log: [UInt8], graded: [UInt8]) {
        self.height = height
        self.log = log
        self.graded = graded
    }

    /// Moves the walk-round exposure part of the way towards a comfortable average. An eye in a dark hall looks at what is
    /// lit, so the brightest tenth of the picture has a say as well. Whoever works in a hall looks at their work: the day outside the door, which
    /// is brighter than `outside` in cd/m², counts a tenth, or a player with the door beside them would work in the dark.
    public func adapted(_ exposure: Float, limit: Float, focus: (low: SIMD2<Double>, high: SIMD2<Double>)? = nil, outside: Float? = nil) -> Float {
        var levels: [(level: Double, weight: Double)] = []
        levels.reserveCapacity(log.count / 16 + 1)
        let day = outside.map { log2(Double($0 * exposure)) } ?? .infinity
        for i in stride(from: 0, to: log.count, by: 16) {
            if let focus {
                let at = SIMD2((Double(i / 4 % Self.width) + 0.5) / Double(Self.width), (Double(i / 4 / Self.width) + 0.5) / Double(max(1, height)))
                guard at.x > focus.low.x, at.y > focus.low.y, at.x < focus.high.x, at.y < focus.high.y else { continue }
            }
            let level = log2(max(ColorScience.logDecode(Double(log[i + 1]) / 255), 0.002))
            levels.append((level, focus == nil && level > day ? 0.1 : 1))
        }
        guard !levels.isEmpty else { return exposure }
        let whole = levels.reduce(0) { $0 + $1.weight }, mean = levels.reduce(0) { $0 + $1.level * $1.weight } / whole
        levels.sort { $0.level < $1.level }
        var left = whole * 0.1
        let bright = levels.last { left -= $0.weight; return left <= 0 }?.level ?? mean
        let stops = min(max(min(log2(0.13) - mean, log2(1.2) - bright), -3), 3)
        return min(max(exposure * Float(pow(2, stops * 0.12)), 1e-6), limit)
    }
}
