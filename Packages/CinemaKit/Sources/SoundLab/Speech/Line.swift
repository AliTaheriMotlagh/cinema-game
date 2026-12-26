import Foundation

/// What stands between a voice and the ear.
public enum Line: String, CaseIterable, Codable, Hashable, Sendable {
    /// Somebody in the same room.
    case room
    case telephone, radio
    /// The first assistant's loudhailer, across a whole street.
    case loudhailer

    public func carries(_ voice: Audio) -> Audio {
        switch self {
        case .room: return Room(seconds: 0.35, size: 0.5, brightness: 0.4, wet: 0.06).apply(voice, tail: 0.25)
        case .telephone: return Audio(mono: squeezed(voice, from: 320, to: 3300, drive: 1.8, hiss: 0.0009))
        case .radio:
            // Somebody presses the button before they speak, and lets go of it after.
            let gap = Int(0.09 * Audio.rate), tail = Int(0.16 * Audio.rate)
            var samples = [Float](repeating: 0, count: gap) + squeezed(voice, from: 420, to: 2900, drive: 3.4, hiss: 0.004) + [Float](repeating: 0, count: tail)
            var dice = Dice(UInt64(voice.count) &+ 7), band = Biquad.bandPass(1700, q: 0.8)
            for i in samples.indices {
                let isKeyed = i < gap ? Float(i) / Float(gap) : i >= samples.count - tail ? Float(samples.count - i) / Float(tail) : 0
                if isKeyed > 0 { samples[i] += band.process(dice.noise()) * (i < gap ? 0.05 : 0.09) * isKeyed }
            }
            return Audio(mono: samples)
        case .loudhailer: return Room(seconds: 1.3, size: 1.7, brightness: 0.5, wet: 0.2).apply(Audio(mono: squeezed(voice, from: 480, to: 4600, drive: 4.2, hiss: 0.002)), tail: 0.8)
        }
    }

    /// Only the middle of the voice, driven into something that cannot take it, and as loud as it was before.
    private func squeezed(_ voice: Audio, from low: Double, to high: Double, drive: Float, hiss: Float) -> [Float] {
        var samples = zip(voice.left, voice.right).map { ($0 + $1) / 2 }
        let before = strength(samples)
        for var filter in [Biquad.highPass(low), .highPass(low), .lowPass(high)] { filter.process(&samples) }
        let peak = max(samples.reduce(0) { max($0, abs($1)) }, 1e-4)
        var dice = Dice(UInt64(samples.count))
        for i in samples.indices { samples[i] = tanhf(samples[i] / peak * drive) + dice.noise() * hiss * 8 }
        for var filter in [Biquad.lowPass(high), .lowPass(high)] { filter.process(&samples) }
        let gain = before / max(strength(samples), 1e-5)
        return samples.map { $0 * gain }
    }

    private func strength(_ samples: [Float]) -> Float { samples.isEmpty ? 0 : (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot() }
}
