import Foundation
import simd

/// People who belong to a place and have no part: a crowd behind a rope. Each of them is one piece. Nobody stands quite still, so they rock a
/// little on their feet, and whoever waves does it with the whole body.
public enum Onlookers {
    /// What they are called in the list of things on a set.
    public static let crowd = "crowd", waving = "waving crowd"

    /// How restless the things of this name are. Nil for everything that has no feet.
    public static func unrest(of item: String) -> Float? {
        switch item {
        case crowd: 1
        case waving: 2.6
        default: nil
        }
    }

    /// Where one of them is at a time. `seed` makes sure that no two of them move together.
    public static func rock(_ stand: simd_float4x4, seed: Int, unrest: Float, at time: Double) -> simd_float4x4 {
        let n = Double(seed), phase = (n * 2.399).truncatingRemainder(dividingBy: 2 * .pi), pace = 0.85 + 0.3 * (n * 0.618).truncatingRemainder(dividingBy: 1)
        let t = time * pace + phase
        let side = Float(0.011 * sin(t * 0.9) + 0.005 * sin(t * 2.3 + n)) * unrest
        let ahead = Float(0.007 * sin(t * 0.7 + 1.3 * n) + 0.004 * sin(t * 1.9)) * unrest
        let turn = Float(0.030 * sin(t * 0.43 + n) + 0.014 * sin(t * 1.3)) * min(unrest, 1.6)
        // The feet stay where they are, and the body leans and turns over them.
        let lean = simd_quatf(angle: side, axis: [0, 0, 1]) * simd_quatf(angle: ahead, axis: [1, 0, 0]) * simd_quatf(angle: turn, axis: [0, 1, 0])
        return stand * simd_float4x4(lean)
    }
}
