import FilmScience
import Foundation
import simd

/// A recorded take: the negative of this game. It stores what the operator, focus puller and grip did, not pixels,
/// so a shot can be cut, graded and rendered again at any quality.
public struct CameraTake: Codable, Hashable, Sendable {
    public static let sampleRate = 30.0

    /// Settings that stay fixed through the take, and the starting position.
    public var base: CameraState
    public var duration: Double
    /// Seven values per sample: x, y, z, yaw, pitch, roll, focus distance.
    public private(set) var samples: [Float]
    /// Zooms and iris pulls, stored only when used: focal length and T-stop per sample.
    public private(set) var lensSamples: [Float]

    public init(base: CameraState) {
        self.base = base
        duration = 0
        samples = []
        lensSamples = []
    }

    /// A take from a camera that never moves.
    public init(locked camera: CameraState, duration: Double) {
        self.init(base: camera)
        record(camera)
        self.duration = duration
    }

    public var sampleCount: Int { samples.count / 7 }

    public mutating func record(_ c: CameraState) {
        samples += [c.position.x, c.position.y, c.position.z, c.yaw, c.pitch, c.roll, Float(c.focusDistance)]
        if !lensSamples.isEmpty || c.focalLength != base.focalLength || c.exposure.tStop != base.exposure.tStop {
            if lensSamples.isEmpty {
                lensSamples = Array(repeating: [Float(base.focalLength), Float(base.exposure.tStop)], count: sampleCount - 1)
                    .flatMap(\.self)
            }
            lensSamples += [Float(c.focalLength), Float(c.exposure.tStop)]
        }
        duration = max(duration, Double(sampleCount - 1) / Self.sampleRate)
    }

    public func camera(at time: Double) -> CameraState {
        guard sampleCount > 0 else { return base }
        let x = min(max(time * Self.sampleRate, 0), Double(sampleCount - 1))
        let i = min(Int(x), max(sampleCount - 2, 0)), j = min(i + 1, sampleCount - 1)
        let t = Float(x - Double(i))
        func value(_ k: Int) -> Float {
            let a = samples[i * 7 + k], b = samples[j * 7 + k]
            return a + (b - a) * t
        }
        func angle(_ k: Int) -> Float {
            let a = samples[i * 7 + k]
            var d = samples[j * 7 + k] - a
            if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
            return a + d * t
        }
        var c = base
        c.position = SIMD3(value(0), value(1), value(2))
        (c.yaw, c.pitch, c.roll) = (angle(3), angle(4), angle(5))
        c.focusDistance = Double(value(6))
        if lensSamples.count == sampleCount * 2 {
            c.focalLength = Double(lensSamples[i * 2] + (lensSamples[j * 2] - lensSamples[i * 2]) * t)
            c.exposure.tStop = Double(lensSamples[i * 2 + 1] + (lensSamples[j * 2 + 1] - lensSamples[i * 2 + 1]) * t)
        }
        return c
    }

    public var move: MoveAnalysis {
        let cameras = (0 ..< sampleCount).map { camera(at: Double($0) / Self.sampleRate) }
        return MoveAnalysis(
            positions: cameras.map { SIMD3<Double>($0.position) }, aims: cameras.map { SIMD3<Double>($0.forward) },
            sampleRate: Self.sampleRate
        )
    }
}
