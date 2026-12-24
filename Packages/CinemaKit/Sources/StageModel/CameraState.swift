import FilmScience
import Foundation
import simd

/// The character of a set of lenses. Focal length and stop decide geometry; the family decides the look.
public enum LensFamily: String, Codable, CaseIterable, Sendable {
    case modern, vintage, anamorphic

    public var name: String {
        switch self {
        case .modern: "Modern spherical"
        case .vintage: "Vintage spherical"
        case .anamorphic: "Anamorphic 2×"
        }
    }

    public var note: String {
        switch self {
        case .modern: "Clean and contrasty. Round bokeh, few flares."
        case .vintage: "Softer contrast, warm ghosts, bubbly bokeh that thins towards the edges."
        case .anamorphic: "Squeezes a wide picture onto the sensor. Oval bokeh, blue streaks, bent edges."
        }
    }

    public var squeeze: Double { self == .anamorphic ? 2 : 1 }
    public var widestStop: Double {
        switch self {
        case .modern: 1.4
        case .vintage: 2
        case .anamorphic: 2
        }
    }

    public var closestFocus: Double {
        switch self {
        case .modern: 0.35
        case .vintage: 0.6
        case .anamorphic: 0.9
        }
    }

    public var focalLengths: [Double] {
        switch self {
        case .modern: Optics.primes
        case .vintage: [18, 25, 32, 40, 50, 75, 100]
        case .anamorphic: [32, 40, 50, 65, 75, 100, 135]
        }
    }

    public var irisBlades: Double {
        switch self {
        case .modern: 11
        case .vintage: 7
        case .anamorphic: 0
        }
    }

    public var distortion: Double {
        switch self {
        case .modern: 0.004
        case .vintage: 0.018
        case .anamorphic: 0.045
        }
    }

    public var flare: Double {
        switch self {
        case .modern: 0.25
        case .vintage: 1.4
        case .anamorphic: 0.7
        }
    }

    public var streak: Double { self == .anamorphic ? 1 : 0 }
    public var veil: Double { self == .vintage ? 0.05 : 0.018 }
    public var aberration: Double { self == .modern ? 0.0004 : 0.0022 }
    public var edgeBrightness: Double { self == .vintage ? 0.9 : 0.15 }
}

/// What carries the camera. Each one moves in its own way.
public enum CameraSupport: String, Codable, CaseIterable, Sendable {
    case sticks, dolly, handheld, stabiliser, crane, drone

    public var name: String {
        switch self {
        case .sticks: "Sticks"
        case .dolly: "Dolly"
        case .handheld: "Handheld"
        case .stabiliser: "Stabiliser"
        case .crane: "Crane"
        case .drone: "Drone"
        }
    }

    public var note: String {
        switch self {
        case .sticks: "A tripod with a fluid head. Pans and tilts only."
        case .dolly: "Rolls on track or a smooth floor. Weighty, even moves."
        case .handheld: "On the operator's shoulder. Alive, a little restless."
        case .stabiliser: "A body-worn arm or gimbal. Floats after people through doorways."
        case .crane: "An arm that lifts the camera from floor to rooftop."
        case .drone: "Flies. Best for scale, worst for dialogue sound."
        }
    }

    public var heightRange: ClosedRange<Float> {
        switch self {
        case .sticks: 0.35...2.1
        case .dolly: 0.4...2.3
        case .handheld: 0.3...1.9
        case .stabiliser: 0.3...2.1
        case .crane: 0.3...6
        case .drone: 1.5...40
        }
    }

    public var canTravel: Bool { self != .sticks }

    /// Metres per second.
    public var topSpeed: Float {
        switch self {
        case .sticks: 0
        case .dolly: 1.6
        case .handheld: 2.2
        case .stabiliser: 3
        case .crane: 1.8
        case .drone: 9
        }
    }

    /// Seconds the rig takes to settle after a push: mass you can feel.
    public var inertia: Float {
        switch self {
        case .sticks: 0.12
        case .dolly: 0.45
        case .handheld: 0.14
        case .stabiliser: 0.32
        case .crane: 0.6
        case .drone: 0.7
        }
    }

    /// Body movement added to the operator's input: position in metres and yaw, pitch, roll in radians.
    public func sway(at time: Double, seed: Double = 0) -> (offset: SIMD3<Float>, turn: SIMD3<Float>) {
        let (reach, twist): (Double, Double) = switch self {
        case .handheld: (0.011, 0.0085)
        case .stabiliser: (0.006, 0.0014)
        case .drone: (0.02, 0.0022)
        case .crane: (0.002, 0.0006)
        case .sticks, .dolly: (0, 0)
        }
        guard reach > 0 else { return (.zero, .zero) }
        func wave(_ k: Double) -> Double {
            let t = time + seed * 7.13
            return 0.55 * sin(t * (0.9 + 0.13 * k) + k * 2.4) + 0.3 * sin(t * (2.1 + 0.21 * k) + k * 5.1)
                + 0.15 * sin(t * (5.3 + 0.37 * k) + k * 1.7)
        }
        return (
            SIMD3(Float(wave(1) * reach), Float(wave(2) * reach * 0.8), Float(wave(3) * reach)),
            SIMD3(Float(wave(4) * twist), Float(wave(5) * twist * 0.8), Float(wave(6) * twist * 0.45))
        )
    }
}

/// Delivery shapes, width to height.
public enum FrameAspect: Double, Codable, CaseIterable, Sendable {
    case academy = 1.37, wide = 1.85, television = 1.7778, scope = 2.39

    public var name: String {
        switch self {
        case .academy: "1.37"
        case .television: "1.78"
        case .wide: "1.85"
        case .scope: "2.39"
        }
    }

    public var note: String {
        switch self {
        case .academy: "Academy. Tall, made for faces."
        case .television: "Television and streaming."
        case .wide: "Flat widescreen. Dialogue and comedy."
        case .scope: "Scope. Landscapes, two-shots, negative space."
        }
    }
}

/// Everything set on the camera and where it stands.
public struct CameraState: Codable, Hashable, Sendable {
    public var position: SIMD3<Float>
    /// Radians. Yaw 0 looks down −Z and grows to the left; pitch grows upward; roll tilts the horizon.
    public var yaw: Float
    public var pitch: Float
    public var roll: Float
    public var family: LensFamily
    public var focalLength: Double
    public var sensor: String
    public var exposure: ExposureSettings
    public var focusDistance: Double
    public var whiteBalance: Double
    public var tint: Double
    public var aspect: FrameAspect
    public var support: CameraSupport
    /// Strength of a diffusion filter in front of the lens, 0...1.
    public var diffusion: Double
    /// Shades the front element from stray light.
    public var matteBox: Bool

    public init(
        position: SIMD3<Float> = SIMD3(0, 1.5, 3), yaw: Float = 0, pitch: Float = 0, roll: Float = 0,
        family: LensFamily = .modern, focalLength: Double = 40, sensor: String = SensorFormat.super35.id,
        exposure: ExposureSettings = ExposureSettings(), focusDistance: Double = 3, whiteBalance: Double = 5600,
        tint: Double = 0, aspect: FrameAspect = .scope, support: CameraSupport = .dolly, diffusion: Double = 0,
        matteBox: Bool = true
    ) {
        self.position = position
        self.yaw = yaw
        self.pitch = pitch
        self.roll = roll
        self.family = family
        self.focalLength = focalLength
        self.sensor = sensor
        self.exposure = exposure
        self.focusDistance = focusDistance
        self.whiteBalance = whiteBalance
        self.tint = tint
        self.aspect = aspect
        self.support = support
        self.diffusion = diffusion
        self.matteBox = matteBox
    }

    public var format: SensorFormat { .named(sensor) }

    /// Recorded area in millimetres.
    public var gate: (width: Double, height: Double) { format.gate(aspect: aspect.rawValue, squeeze: family.squeeze) }

    public var horizontalFieldOfView: Double {
        Optics.fieldOfView(focalLength: focalLength, gate: gate.width, squeeze: family.squeeze)
    }

    public var verticalFieldOfView: Double { Optics.fieldOfView(focalLength: focalLength, gate: gate.height) }

    public var forward: SIMD3<Float> {
        SIMD3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
    }

    public var orientation: simd_quatf {
        simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0))
            * simd_quatf(angle: roll, axis: SIMD3(0, 0, 1))
    }

    public mutating func aim(at target: SIMD3<Float>) {
        let d = target - position
        yaw = atan2(-d.x, -d.z)
        pitch = atan2(d.y, (d.x * d.x + d.z * d.z).squareRoot())
    }

    /// Adds the living movement of the operator and rig.
    public func swayed(at time: Double, seed: Double = 0) -> CameraState {
        let sway = support.sway(at: time, seed: seed)
        var c = self
        c.position += orientation.act(sway.offset)
        c.yaw += sway.turn.x
        c.pitch += sway.turn.y
        c.roll += sway.turn.z
        return c
    }

    public var depthOfField: (near: Double, far: Double) {
        Optics.depthOfField(
            focalLength: focalLength, stop: exposure.tStop, focus: focusDistance, acceptableBlur: format.acceptableBlur
        )
    }

    /// Blur of a point at `distance`, as a multiple of what the eye accepts as sharp. Below 1 is in focus.
    public func softness(at distance: Double) -> Double {
        Optics.blurDiameter(
            focalLength: focalLength, stop: exposure.tStop, focus: focusDistance, distance: distance
        )
            / format.acceptableBlur
    }
}

/// Where the recorded frame sits inside a rendered picture, in 0...1 from the top left. The rest is look-around area,
/// which lets an operator see things before they enter the shot.
public struct FrameWindow: Hashable, Sendable {
    public var origin: SIMD2<Float>
    public var size: SIMD2<Float>

    public init(origin: SIMD2<Float>, size: SIMD2<Float>) {
        self.origin = origin
        self.size = size
    }

    public static let full = FrameWindow(origin: .zero, size: .one)

    /// The largest frame of a shape that fits a view, centred, leaving `margin` (a share of the view) on every side.
    public static func fitted(aspect: Double, in view: SIMD2<Double>, margin: SIMD2<Double> = .zero) -> FrameWindow {
        guard view.x > 0, view.y > 0 else { return .full }
        let room = view * (1 - 2 * margin)
        let width = min(room.x, room.y * aspect)
        let size = SIMD2(width, width / aspect) / view
        return FrameWindow(origin: SIMD2<Float>((1 - size) / 2), size: SIMD2<Float>(size))
    }
}

/// Matrices for a camera state, and projection of set positions into the recorded frame.
public struct CameraGeometry: Sendable {
    public let view: simd_float4x4
    /// Tangents of half the field of view.
    public let tangent: SIMD2<Float>
    public let nearPlane: Float
    private let frame: simd_float4x4

    public init(_ camera: CameraState, nearPlane: Float = 0.05) {
        view = simd_float4x4(position: camera.position, rotation: camera.orientation).inverse
        tangent = SIMD2(Float(tan(camera.horizontalFieldOfView / 2)), Float(tan(camera.verticalFieldOfView / 2)))
        self.nearPlane = nearPlane
        frame = simd_float4x4.reversedPerspective(tanX: tangent.x, tanY: tangent.y, near: nearPlane) * view
    }

    /// Projection for a picture that also shows the area round the frame. `lens` moves the eye across the front
    /// element, in metres, while everything at `focus` metres stays put: averaging many such pictures gives real
    /// depth of field.
    public func projection(window: FrameWindow, lens: SIMD2<Float> = .zero, focus: Float = 1) -> simd_float4x4 {
        var m = simd_float4x4.reversedPerspective(tanX: tangent.x / window.size.x, tanY: tangent.y / window.size.y, near: nearPlane)
        let centre = window.origin + window.size / 2
        m.columns.2.x = -(2 * centre.x - 1) - lens.x * window.size.x / (tangent.x * focus)
        m.columns.2.y = -(1 - 2 * centre.y) - lens.y * window.size.y / (tangent.y * focus)
        return m
    }

    /// Frame position of a point: (0, 0) top left, (1, 1) bottom right of the recorded frame, and its distance
    /// along the lens axis. Nil behind the camera.
    public func project(_ point: SIMD3<Float>) -> (frame: SIMD2<Double>, depth: Double)? {
        let clip = frame * SIMD4(point, 1)
        guard clip.w > nearPlane else { return nil }
        return (SIMD2(Double(clip.x / clip.w) * 0.5 + 0.5, 0.5 - Double(clip.y / clip.w) * 0.5), Double(clip.w))
    }
}

public extension simd_float4x4 {
    init(translation t: SIMD3<Float>) {
        self.init(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(t, 1)))
    }

    init(scale s: SIMD3<Float>) {
        self.init(diagonal: SIMD4(s, 1))
    }

    init(position: SIMD3<Float>, rotation: simd_quatf) {
        self = simd_float4x4(rotation)
        columns.3 = SIMD4(position, 1)
    }

    /// Infinite far plane with depth 1 at the near plane and 0 at infinity, which keeps precision far away.
    static func reversedPerspective(tanX: Float, tanY: Float, near: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(1 / tanX, 0, 0, 0), SIMD4(0, 1 / tanY, 0, 0), SIMD4(0, 0, 0, -1), SIMD4(0, 0, near, 0)
        ))
    }

    static func perspective(tanX: Float, tanY: Float, near: Float, far: Float) -> simd_float4x4 {
        let z = far / (near - far)
        return simd_float4x4(columns: (
            SIMD4(1 / tanX, 0, 0, 0), SIMD4(0, 1 / tanY, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)
        ))
    }

    static func orthographic(halfWidth: Float, halfHeight: Float, near: Float, far: Float) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(1 / halfWidth, 0, 0, 0), SIMD4(0, 1 / halfHeight, 0, 0), SIMD4(0, 0, 1 / (near - far), 0),
            SIMD4(0, 0, near / (near - far), 1)
        ))
    }

    static func look(from eye: SIMD3<Float>, along forward: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let z = -simd_normalize(forward), x = simd_normalize(simd_cross(up, z)), y = simd_cross(z, x)
        return simd_float4x4(columns: (
            SIMD4(x.x, y.x, z.x, 0), SIMD4(x.y, y.y, z.y, 0), SIMD4(x.z, y.z, z.z, 0),
            SIMD4(-simd_dot(x, eye), -simd_dot(y, eye), -simd_dot(z, eye), 1)
        ))
    }

    var translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }
}
