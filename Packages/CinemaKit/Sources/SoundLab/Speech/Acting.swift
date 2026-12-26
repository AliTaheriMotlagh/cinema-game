import Foundation

/// What an actor does with a line, sound by sound, on top of what the voice would do by itself.
package struct Acting: Sendable {
    /// How long each sound takes, 1 for as long as it comes naturally.
    package var lengths: [Float] = []
    /// Pauses in seconds, by the place of the mark or the gap where they are held.
    package var holds: [Int: Double] = [:]
    /// Semitones for each sound.
    package var lifts: [Float] = []
    /// Decibels for each sound.
    package var forces: [Float] = []
    /// How far the melody swings, 1 for as far as it does naturally.
    package var range: Float = 1
    /// Semitones for the whole line, by the build of the throat: the mouth does not know about it.
    package var shift: Float = 0
    package var isWhispered = false
    /// Semitones that the voice shakes when somebody is close to tears.
    package var tremble: Float = 0
    /// Semitones that it wanders by itself. Nobody holds a note like an organ.
    package var wander: Float = 0.12
    package var seed: UInt64 = 0

    package init() {}

    func length(_ i: Int) -> Float { lengths.indices.contains(i) ? lengths[i] : 1 }

    /// Changes the plan of the network, and says how high the cords swing in every frame, as the logarithm of the pitch.
    func bend(_ plan: inout Grid, owner: [Int], config: SpeechConfig) -> [Float] {
        let frames = plan.rows, semitone = Float(log(2.0) / 12)
        if range != 1 {
            let voiced = (0 ..< frames).filter { plan[$0, 1] > 0 }, mean = voiced.reduce(Float(0)) { $0 + plan[$1, 0] } / Float(max(voiced.count, 1))
            for row in 0 ..< frames { plan[row, 0] = mean + (plan[row, 0] - mean) * range }
        }
        if !lifts.isEmpty { for (row, lift) in Self.soft(owner.map { lifts[$0] }, over: Int(config.pace * 0.07)).enumerated() { plan[row, 0] += lift * semitone } }
        if !forces.isEmpty { for (row, force) in Self.soft(owner.map { forces[$0] }, over: Int(config.pace * 0.05)).enumerated() { plan[row, 2] += force / 8.686 / Float(config.energyScale) } }
        if isWhispered { for row in 0 ..< frames { plan[row, 1] = -1 } }
        var state = seed &+ 77, drift: Float = 0
        return (0 ..< frames).map { row in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            drift = drift * 0.94 + (Float(state >> 40) / Float(1 << 24) - 0.5) * 1.2
            let shake = tremble * sin(2 * .pi * 5.6 * Float(row) / Float(config.pace))
            return plan[row, 0] + (shift + drift * wander + shake) * semitone
        }
    }

    /// No voice jumps from one sound to the next.
    private static func soft(_ values: [Float], over width: Int) -> [Float] {
        guard width > 0 else { return values }
        var out = values, sum: Float = 0
        for i in -width ..< values.count {
            if i + width < values.count { sum += values[i + width] }
            if i - width - 1 >= 0 { sum -= values[i - width - 1] }
            if i >= 0 { out[i] = sum / Float(min(i + width, values.count - 1) - max(i - width, 0) + 1) }
        }
        return out
    }
}
