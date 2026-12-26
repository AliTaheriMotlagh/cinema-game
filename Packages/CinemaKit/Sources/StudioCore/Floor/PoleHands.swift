import Foundation
import simd
import StageModel

/// Two arms and a pole over the head. The far end is slow to start and slow to stop, and after a while everything trembles.
public struct PoleHands: Sendable {
    /// How far the microphone can be from the hands, over the floor.
    public static let longest: Float = 3.9
    /// Seconds until the arms have had enough.
    static let patience: Float = 95

    public private(set) var isUp = false
    public private(set) var tip = SIMD3<Float>.zero
    /// 1 for fresh arms, 0 for arms that have to come down.
    public private(set) var strength: Float = 1
    /// How far out it is over the floor.
    private(set) var reach: Float = 2
    /// How hard the hands pull at it, in metres a second squared. A lot of that can be heard.
    private(set) var pull: Float = 0
    private var velocity = SIMD3<Float>.zero
    private var clock: Float = 0

    mutating func lift(from place: SIMD3<Float>) {
        guard !isUp else { return }
        isUp = true
        (tip, velocity) = (place, .zero)
    }

    mutating func lower() { isUp = false }

    /// The arms come down between two takes and are fresh again after half a minute.
    mutating func rest(_ dt: Float) {
        strength = min(1, strength + dt / 26)
        pull = 0
    }

    /// One moment with the arms up. `wanted` is where the eyes want the microphone.
    mutating func hold(_ dt: Float, at wanted: SIMD3<Float>, reach: Float) {
        self.reach = reach
        clock += dt
        strength = max(0, strength - dt / Self.patience)
        // Tired arms sink a little, and they tremble.
        let weak: Float = max(0, 0.55 - strength) / 0.55
        let shake: Float = weak * 0.06
        let sway = SIMD3<Float>(sin(clock * 7.3), sin(clock * 5.1) * 0.7 - 1.6, sin(clock * 6.1 + 1)) * shake
        let gap: SIMD3<Float> = wanted + sway - tip
        let force: SIMD3<Float> = gap * 34 - velocity * 10.4
        velocity += force * dt
        tip += velocity * dt
        // Slow drifting is quiet. Only a jerk goes through the pole.
        pull = simd_length(force)
    }
}

/// Two straight things in a room, and how near they come to each other.
enum Rods {
    static func gap(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>) -> Float {
        let u = b - a, v = d - c, w = a - c
        let uu = simd_dot(u, u), uv = simd_dot(u, v), vv = simd_dot(v, v), uw = simd_dot(u, w), vw = simd_dot(v, w)
        let whole: Float = uu * vv - uv * uv
        var s: Float = 0, t: Float = 0
        if whole > 1e-6 { s = min(1, max(0, (uv * vw - vv * uw) / whole)) }
        t = vv > 1e-6 ? min(1, max(0, (uv * s + vw) / vv)) : 0
        if uu > 1e-6 { s = min(1, max(0, (uv * t - uw) / uu)) }
        return simd_distance(a + u * s, c + v * t)
    }
}
