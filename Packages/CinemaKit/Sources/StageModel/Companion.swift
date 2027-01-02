import FilmScience
import Foundation
import simd

/// The eye that goes along behind somebody's shoulder. It keeps out of the walls, gives way slowly and comes back slower.
public struct Companion: Sendable {
    /// Radians, as for a camera: yaw 0 looks down −Z, pitch grows upward.
    public var yaw: Float
    public var pitch: Float
    /// Metres behind the shoulder when nothing is in the way.
    public var distance: Float
    /// Metres to the right of the neck, so that the player sees past the head.
    public var side: Float = 0.42
    /// The shorter the lens, the more of the room one sees.
    public var focalLength: Double = 19

    private var pivot: SIMD3<Float>?
    private var reach: Float
    private var aside: Float
    /// Seconds since a hand last turned the eye. It swings in behind a walker only when nobody looks round.
    private var rest: Float = 10
    /// 0 for somebody who walks about, 1 for somebody in a conversation: nearer, and with a longer lens.
    private var closeness: Float = 0

    public init(behind facing: Float, pitch: Float = -0.14, distance: Float = 2.5) {
        yaw = facing + .pi
        self.pitch = pitch
        self.distance = distance
        reach = distance
        aside = 0.42
    }

    /// Which way over the floor a push on the stick goes: up is away from the eye.
    public func way(_ stick: SIMD2<Float>) -> SIMD2<Float> {
        let ahead = SIMD2(-sin(yaw), -cos(yaw)), right = SIMD2(cos(yaw), -sin(yaw))
        return ahead * stick.y + right * stick.x
    }

    /// Radians to the left and up.
    public mutating func turn(_ by: SIMD2<Float>) {
        guard by != .zero else { return }
        yaw += by.x
        pitch = min(max(pitch + by.y, -1.05), 0.6)
        rest = 0
    }

    /// One moment further on. `neck` is where the neck of the walker is, `ceiling` how high the eye may go, and `interest`
    /// somebody they are talking to, who belongs in the picture as well. `isLed` is for eyes that lead something: they only turn by hand.
    /// `lamps` are the balls of air that lamps on their stands take up, with their radius last: no floor plan knows of them.
    public mutating func follow(_ neck: SIMD3<Float>, velocity: SIMD2<Float> = .zero, interest: SIMD3<Float>? = nil, isLed: Bool = false, dt: Float, ground: Ground, ceiling: Float, lamps: [SIMD4<Float>] = []) {
        rest += dt
        let speed = simd_length(velocity)
        closeness += ((interest == nil ? 0 : 1) - closeness) * (1 - exp(-dt * 2))
        if isLed {
            rest = 0
        } else if let interest, rest > 0.9 {
            // Over the shoulder: the one who is spoken to stands right of the head, at the same height.
            let gap = interest - neck, flat = SIMD2(gap.x, gap.z), far = simd_length(flat)
            if far > 0.4 {
                let away = Walker.difference(yaw, atan2(-flat.x, -flat.y) + 0.16), rate: Float = speed > 0.5 ? 1.1 : 2.4
                yaw += away * (1 - exp(-dt * rate))
                pitch += (atan2(gap.y, far) - 0.07 - pitch) * (1 - exp(-dt * 1.6))
            }
        } else if rest > 1.4, speed > 0.5 {
            // Swings in behind whoever walks off to the side, but not when they come towards the eye.
            let off = Walker.difference(yaw, atan2(-velocity.x, -velocity.y)), side = abs(sin(off))
            yaw += (abs(off) < 2.4 ? off : 0) * (1 - exp(-dt * speed * 0.55 * side))
            pitch += (-0.14 - pitch) * (1 - exp(-dt * 0.5))
        }
        let old = pivot ?? neck
        let level = 1 - exp(-dt * 14), lift = 1 - exp(-dt * 6)
        var at = old + (neck - old) * level
        at.y = old.y + (neck.y - old.y) * lift
        // Somebody who jumped to another place takes the eye along at once.
        if simd_distance(old, neck) > 1.6 { at = neck }
        pivot = at

        // Past the shoulder as far as there is room for it.
        let floor = SIMD2(at.x, at.z), right = SIMD2(cos(yaw), -sin(yaw))
        let free = ground.sight(from: floor, to: floor + right * (side + 0.16), margin: 0.1) * (side + 0.16) - 0.16
        aside += (max(0, min(side, free)) - aside) * (1 - exp(-dt * 7))

        let shoulder = floor + right * aside, back = SIMD2(sin(yaw), cos(yaw)) * cos(pitch)
        // A little shorter than the way to the wall. In at once, out again in its own time.
        let distance = distance * (1 - closeness * 0.36)
        var open = ground.sight(from: shoulder, to: shoulder + back * distance, margin: 0.16) * distance
        let start = SIMD3(shoulder.x, at.y + 0.1, shoulder.y), way = SIMD3(back.x, -sin(pitch), back.y)
        for lamp in lamps { if let hit = Self.meets(lamp, from: start, way: way), hit > Self.nearLamp { open = min(open, hit) } }
        // With a wall at one's back the eye comes right up to the head, and never through the wall.
        let nearest = Self.nearest(from: shoulder, back: back, ground: ground), wanted = max(nearest, min(distance, open))
        reach += (wanted - reach) * (1 - exp(-dt * (wanted < reach ? 22 : 2.4)))
        if reach > open { reach = max(nearest, open) }
        top = ceiling
        base = ground.height(at: shoulder + back * reach) + 0.22
    }

    /// A lamp that is nearer than this does not push the eye into the head.
    private static let nearLamp: Float = 0.9

    /// Metres along a way until it enters a ball, if it does.
    private static func meets(_ ball: SIMD4<Float>, from start: SIMD3<Float>, way: SIMD3<Float>) -> Float? {
        let gap = SIMD3(ball.x, ball.y, ball.z) - start, along = simd_dot(gap, way), beside = simd_length_squared(gap) - along * along
        guard along > 0, beside < ball.w * ball.w else { return nil }
        return along - (ball.w * ball.w - beside).squareRoot()
    }

    /// Where the eye comes to rest behind somebody who stands there and looks that way.
    public static func place(behind at: SIMD2<Float>, yaw: Float, distance: Float = 2.5, side: Float = 0.42, ground: Ground) -> SIMD2<Float> {
        let right = SIMD2(cos(yaw), -sin(yaw)), back = SIMD2(sin(yaw), cos(yaw))
        let shoulder = at + right * max(0, min(side, ground.sight(from: at, to: at + right * (side + 0.16), margin: 0.1) * (side + 0.16) - 0.16))
        return shoulder + back * max(nearest(from: shoulder, back: back, ground: ground), ground.sight(from: shoulder, to: shoulder + back * distance, margin: 0.16) * distance)
    }

    /// Something slim, like a stand, does not push the eye into the head. A wall does.
    private static func nearest(from shoulder: SIMD2<Float>, back: SIMD2<Float>, ground: Ground) -> Float { ground.sight(from: shoulder, to: shoulder + back * 0.42, margin: 0.05) * 0.42 }

    /// How much somebody at `place` stands between the eye and the body it follows: 0 not at all, 1 right in the middle. Whoever
    /// stands beside that body, before it or behind the eye is in nobody's way.
    public static func hidden(by place: SIMD2<Float>, from eye: SIMD2<Float>, to body: SIMD2<Float>) -> Float {
        let line = body - eye, far = simd_length(line)
        guard far > 0.7 else { return 0 }
        let way = line / far, off = place - eye, along = simd_dot(off, way), beside = abs(off.x * way.y - off.y * way.x)
        guard along > 0 else { return 0 }
        return (1 - simd_smoothstep(0.4, 0.62, beside)) * (1 - simd_smoothstep(far - 0.75, far - 0.5, along))
    }

    private var top: Float = 10
    private var base: Float = 0.2

    /// The picture from there.
    public var camera: CameraState {
        let at = pivot ?? .zero, right = SIMD3(cos(yaw), 0, -sin(yaw))
        var c = CameraState(position: at, yaw: yaw, pitch: pitch, focalLength: focalLength + Double(closeness) * 7, exposure: ExposureSettings(tStop: 8), focusDistance: 4, aspect: .wide, support: .dolly)
        c.position = at + right * aside + SIMD3(0, 0.1, 0) - c.forward * reach
        // Under the ceiling and over the floor. The look still goes past the head.
        c.position.y = min(max(c.position.y, base), top)
        return c
    }

    /// How near the eye is to the back of the head. Very near, the walker is in the way of their own picture.
    public var isClose: Bool { reach < 0.75 }
}
