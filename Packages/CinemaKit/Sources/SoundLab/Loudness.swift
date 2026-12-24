import Foundation

/// Programme loudness as broadcasters measure it (ITU-R BS.1770-4): K weighting, 400 ms blocks, two gates.
public enum Loudness {
    /// Integrated loudness in LUFS. Silence reads −100.
    public static func integrated(_ audio: Audio) -> Double {
        let blocks = blockEnergies(audio)
        func lufs(_ energy: Double) -> Double { energy <= 1e-12 ? -100 : -0.691 + 10 * log10(energy) }
        let loud = blocks.filter { lufs($0) > -70 }
        guard !loud.isEmpty else { return -100 }
        let relative = lufs(loud.reduce(0, +) / Double(loud.count)) - 10
        let kept = loud.filter { lufs($0) > relative }
        guard !kept.isEmpty else { return -100 }
        return lufs(kept.reduce(0, +) / Double(kept.count))
    }

    /// The two K-weighting stages, with coefficients the standard gives for 48 kHz.
    private static func weighted(_ samples: [Float]) -> [Float] {
        var shelf = Biquad(b: (1.53512485958697, -2.69169618940638, 1.19839281085285), a: (1, -1.69065929318241, 0.73248077421585))
        var high = Biquad(b: (1, -2, 1), a: (1, -1.99004745483398, 0.99007225036621))
        return samples.map { high.process(shelf.process($0)) }
    }

    private static func blockEnergies(_ audio: Audio) -> [Double] {
        let block = Int(0.4 * Audio.rate), hop = block / 4
        guard audio.count >= block else { return [] }
        let l = weighted(audio.left), r = weighted(audio.right)
        var sums: [Double] = []
        var start = 0
        while start + hop <= audio.count {
            var s = 0.0
            for i in start ..< start + hop { s += Double(l[i] * l[i] + r[i] * r[i]) }
            sums.append(s)
            start += hop
        }
        guard sums.count >= 4 else { return [] }
        return (0 ... sums.count - 4).map { first -> Double in
            let four: Double = sums[first ..< first + 4].reduce(0, +)
            return four / Double(block)
        }
    }

    /// Moves a programme to a target loudness, then holds its peaks under a ceiling.
    public static func normalized(_ audio: Audio, to target: Double = -16, ceiling: Double = -1) -> Audio {
        let now = integrated(audio)
        guard now > -80 else { return audio }
        return Limiter(ceiling: ceiling).apply(audio.scaled(Decibel.gain(min(target - now, 30))))
    }
}

/// Look-ahead limiter: turns down just before a peak, recovers slowly after it.
public struct Limiter: Sendable {
    public var ceiling: Double

    public init(ceiling: Double = -1) { self.ceiling = ceiling }

    public func apply(_ audio: Audio) -> Audio {
        let top = Decibel.gain(ceiling), look = Int(0.004 * Audio.rate), release = Float(exp(-1 / (0.12 * Audio.rate)))
        guard audio.peak > top else { return audio }
        let need = (0 ..< audio.count).map { i -> Float in min(1, top / max(abs(audio.left[i]), abs(audio.right[i]), 1e-9)) }
        var out = audio
        // Smallest gain needed inside the look-ahead window, with a queue of candidates.
        var queue: [Int] = [], head = 0, gain: Float = 1
        for i in 0 ..< look - 1 where i < need.count { push(i) }
        func push(_ i: Int) {
            while queue.count > head, need[queue[queue.count - 1]] >= need[i] { queue.removeLast() }
            queue.append(i)
        }
        for i in 0 ..< audio.count {
            if i + look - 1 < need.count { push(i + look - 1) }
            while queue[head] < i { head += 1 }
            let wanted = need[queue[head]]
            gain = wanted < gain ? max(wanted, gain - (gain - wanted) * 0.12) : wanted + (gain - wanted) * release
            let g = min(gain, need[i])
            out.left[i] *= g
            out.right[i] *= g
        }
        return out
    }
}
