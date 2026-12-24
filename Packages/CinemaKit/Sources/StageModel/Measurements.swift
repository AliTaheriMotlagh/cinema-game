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
}
