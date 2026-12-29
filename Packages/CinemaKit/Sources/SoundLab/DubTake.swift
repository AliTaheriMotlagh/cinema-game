import Foundation

/// A line that somebody spoke while the picture ran: cut out of what the microphone heard, cleaned, and with its place kept.
public struct DubTake: Sendable {
    public var audio: Audio
    /// Seconds between the moment at which the actor begins and the moment at which the voice did. Negative is too early.
    public var late: Double

    /// - Parameters:
    ///   - cue: Where in the samples the actor begins to speak, in seconds.
    ///   - line: How long the actor speaks.
    /// - Returns: Nil when nobody was heard.
    public init?(_ samples: [Float], rate: Double, cue: Double, line: Double) {
        let from = max(0, Int((cue - 0.7) * rate)), to = min(samples.count, Int((cue + line + 2) * rate)), step = max(1, Int(rate / 100))
        guard to - from > step * 20 else { return nil }
        // How loud it is, a hundred times a second.
        let level: [Float] = stride(from: from, to: to - step, by: step).map { start in
            (samples[start ..< start + step].reduce(Float(0)) { $0 + $1 * $1 } / Float(step)).squareRoot()
        }
        let sorted = level.sorted(), floor = sorted[sorted.count / 10], top = sorted[sorted.count * 98 / 100]
        guard top > 0.004, top > floor * 2.5 else { return nil }
        let bar = min(max(floor * 3, top * 0.08), top * 0.5)
        // A click is over at once. A voice goes on.
        func speaks(_ i: Int) -> Bool { level[i] > bar && level[max(0, i - 3) ... min(level.count - 1, i + 3)].count { $0 > bar } >= 4 }
        guard let first = level.indices.first(where: speaks), let last = level.indices.last(where: speaks), last - first > 8 else { return nil }
        let start = max(0, from + first * step - Int(rate * VoiceBooth.run.before)), end = min(samples.count, from + (last + 1) * step + Int(rate * VoiceBooth.run.after))
        var cut = Array(samples[start ..< end])
        let fade = min(Int(rate * 0.012), cut.count / 2)
        for i in 0 ..< fade {
            let g = Float(i) / Float(fade)
            cut[i] *= g
            cut[cut.count - 1 - i] *= g
        }
        var out = VoiceBooth.resampled(cut, from: rate)
        var rumble = Biquad.highPass(75)
        rumble.process(&out)
        audio = VoiceBooth.levelled(out)
        late = Double(start) / rate - cue
    }
}

public extension VoiceBooth.Recording {
    /// A recording that needs nothing any more.
    init(finished samples: [Float]) { self.init(audio: Audio(mono: samples)) }
}

public extension Audio {
    /// The three beeps before a line in a dubbing room. The fourth is not heard, and there the actor speaks.
    static let beep: Audio = {
        let count = Int(0.07 * rate)
        return Audio(mono: (0 ..< count).map { i in
            let edge = min(Float(i), Float(count - i)) / Float(0.006 * rate)
            return Float(sin(Double(i) / rate * 1000 * 2 * .pi)) * 0.16 * min(edge, 1)
        })
    }()
}
