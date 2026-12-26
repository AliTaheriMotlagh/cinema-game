import simd

/// How a film camera is held: on its legs, or by somebody who carries it. Whoever draws it and whoever stands behind it go
/// by the same measures. They hold for a camera on 35 mm with a short lens; metres, seen from the front of the lens, with
/// the picture ahead along −Z.
public struct CameraMount: Sendable {
    public let camera: CameraState

    public init(_ camera: CameraState) { self.camera = camera }

    /// The mount of the lens lies this far behind the point that the picture is seen from.
    public static let mount = SIMD3<Float>(0, 0, 0.09)
    /// The axis that a head on legs tilts round.
    public static let axis = SIMD3<Float>(0, -0.179, 0.176)
    /// From that axis down to the top of the legs.
    public static let neck: Float = 0.105
    /// Where the rods of a shoulder rig have their beginning.
    public static let shoulder = SIMD3<Float>(0, -0.357, 0.09)

    public var isCarried: Bool { [.handheld, .stabiliser].contains(camera.support) }

    /// 1 while it lies on a shoulder, 0 when it is held in front of the chest because it looks from lower down.
    public func height(over floor: Float) -> Float { min(1, max(0, (camera.position.y - floor - 1.4) / 0.2)) }

    /// A place on the camera, in the room.
    public func place(_ p: SIMD3<Float>) -> SIMD3<Float> { camera.position + camera.orientation.act(p) }
    public var pivot: SIMD3<Float> { place(Self.axis) }

    /// Where the hands of whoever operates it are: two grips on a shoulder, and on legs the long arm and the body.
    public var grips: (left: SIMD3<Float>, right: SIMD3<Float>) {
        if isCarried { return (place(SIMD3(-0.14, -0.177, -0.055)), place(SIMD3(0.14, -0.177, -0.055))) }
        return (place(SIMD3(-0.085, -0.01, 0.17)), pivot + camera.orientation.act(SIMD3(0.111, -0.15, 0.43)))
    }

    /// Which way the grips run that the hands close round. The left hand only lies on the body while the camera is on legs.
    public var handles: (left: SIMD3<Float>?, right: SIMD3<Float>) {
        if isCarried { return (camera.orientation.act(SIMD3(0.015, 0.12, 0.01)), camera.orientation.act(SIMD3(-0.015, 0.12, 0.01))) }
        return (nil, camera.orientation.act(SIMD3(0.08, -0.11, 0.4)))
    }

    /// What they look at: the finder at their eye, or the small monitor on top.
    public var finder: SIMD3<Float> { place(isCarried ? SIMD3(-0.105, 0.045, -0.4) : SIMD3(-0.1, 0.19, 0.08)) }

    /// Where their feet are, and which way they face.
    public func post(over floor: Float) -> (place: SIMD2<Float>, facing: Float) {
        let ahead = SIMD2(-sin(camera.yaw), -cos(camera.yaw)), right = SIMD2(-ahead.y, ahead.x), lens = SIMD2(camera.position.x, camera.position.z), up = height(over: floor)
        let back: Float = isCarried ? 0.5 - 0.21 * up : 0.72, side: Float = isCarried ? 0.16 * up : 0.12
        return (lens - ahead * back - right * side, atan2(ahead.x, ahead.y))
    }
}
