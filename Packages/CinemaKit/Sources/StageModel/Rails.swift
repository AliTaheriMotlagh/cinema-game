import simd

/// A dolly on its rails: where they lie, and how far somebody has pushed it.
public struct Rails: Hashable, Sendable {
    /// The middle of the dolly over the floor while it stands on its first mark.
    public var start: SIMD3<Float>
    /// Which way it rolls, in radians as for a body.
    public var facing: Float
    /// Metres from the first mark to the second one.
    public var length: Float
    /// Metres from the first mark, now.
    public var along: Float = 0

    public init(from start: SIMD3<Float>, facing: Float, length: Float) { (self.start, self.facing, self.length) = (start, facing, length) }

    /// How high whoever rides stands over the floor.
    public static let deck: Float = 0.225
    /// The head stands on its column this far before the middle.
    public static let column: Float = 0.3
    /// From the middle back to the bar, and to the feet of whoever pushes.
    public static let bar: Float = 0.67, feet: Float = 1.06
    /// Half of the dolly, with its wheels, and how far it is to the side of it.
    public static let half: Float = 0.6, side: Float = 0.4
    /// It rolls on for a hand's breadth or two behind the second mark. Then there is a wedge.
    public static let spare: Float = 0.3, before: Float = 0.1

    public var ahead: SIMD2<Float> { SIMD2(sin(facing), cos(facing)) }
    /// The middle of the dolly, or a place on it that lies before it or behind it.
    public func place(_ before: Float = 0, at along: Float? = nil) -> SIMD3<Float> {
        let way = ahead * ((along ?? self.along) + before)
        return start + SIMD3(way.x, 0, way.y)
    }

    /// Where the lens is when its head stands on the column at this height over the floor, and looks that way.
    public func lens(at along: Float? = nil, height: Float, _ camera: CameraState) -> SIMD3<Float> {
        place(Self.column, at: along) + SIMD3(0, height, 0) - camera.orientation.act(CameraMount.axis)
    }
}
