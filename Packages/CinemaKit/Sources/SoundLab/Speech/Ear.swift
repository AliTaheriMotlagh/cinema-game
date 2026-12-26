import Accelerate
import Foundation

/// What an ear takes in from a voice, a hundred times a second: how high it is, how loud, and what kind of sound.
public struct Listening: Sendable {
    /// Moments a second.
    public static let pace = 100.0

    /// Hz, and 0 where the vocal cords do not swing.
    public internal(set) var pitch: [Float] = []
    /// Decibels below the loudest a recording can be.
    public internal(set) var level: [Float] = []
    /// How cleanly the cords swing, 0 to 1. Breath makes it less.
    public internal(set) var clearness: [Float] = []
    /// How much more there is between 2 and 5 kHz than between 300 Hz and 1 kHz, in decibels. Force makes it more.
    public internal(set) var edge: [Float] = []
    /// The stretches in which somebody speaks, in moments.
    public internal(set) var speech: [Range<Int>] = []
    /// What the room does when nobody speaks, in decibels.
    public internal(set) var floor: Float = -90
    /// The kind of sound in every moment, freed of whose mouth it comes from.
    var shape = Grid(rows: 0, columns: Ear.size)

    package init() {}

    public var count: Int { level.count }
    public var isEmpty: Bool { speech.isEmpty }
    /// From the first sound to the last.
    public var span: Range<Int> { (speech.first?.lowerBound ?? 0) ..< (speech.last?.upperBound ?? 0) }
    /// The same take from its end to its beginning.
    var backwards: Listening {
        var out = self
        (out.pitch, out.level) = (pitch.reversed(), level.reversed())
        out.speech = speech.reversed().map { count - $0.upperBound ..< count - $0.lowerBound }
        for t in 0 ..< count { for k in 0 ..< shape.columns { out.shape[t, k] = shape[count - 1 - t, k] * (k < shape.columns / 2 ? 1 : -1) } }
        return out
    }

    public func isSpeech(_ i: Int) -> Bool { speech.contains { $0.contains(i) } }
}

/// Listens. Everything stays in the memory of the device: nothing is written down but numbers.
public enum Ear {
    static let size = 24
    private static let rate = 16000.0, hop = 160, window = 640, bands = 26, kinds = 12
    private static let wide = Fourier(2048), narrow = Fourier(1024)

    public static func listen(to audio: Audio) -> Listening { listen(to: zip(audio.left, audio.right).map { ($0 + $1) / 2 }, rate: Audio.rate) }

    public static func listen(to samples: [Float], rate from: Double) -> Listening {
        let x = thinned(samples, from: from), frames = x.count / hop
        guard frames > 4 else { return Listening() }
        // A moment is the middle of its window, so the sound begins half a window before its first sample.
        let padded = [Float](repeating: 0, count: window / 2) + x + [Float](repeating: 0, count: window)
        var out = Listening()
        (out.level, out.edge) = ([Float](repeating: -120, count: frames), [Float](repeating: 0, count: frames))
        var logs = Grid(rows: frames, columns: bands)
        measure(padded, frames, &out, &logs)
        out.floor = percentile(out.level, 0.1)
        let top = percentile(out.level, 0.97), gate = max(out.floor + 7, top - 32, -62)
        out.speech = top < -55 || top - out.floor < 9 ? [] : stretches(out.level, above: gate)
        (out.pitch, out.clearness) = melody(padded, frames, out, loud: gate)
        out.shape = kinds(of: logs, in: out)
        return out
    }

    // MARK: Samples

    /// To 16 kHz, without what would fold back, and without the rumble of a hand on the microphone.
    static func thinned(_ samples: [Float], from rate: Double) -> [Float] {
        guard samples.count > 16 else { return [] }
        let step = rate / Self.rate, half = max(1, Int((step * 8).rounded())), cut = min(1, 1 / step) * 0.94
        let filter: [Float] = (-half ... half).map { i in
            let t = Double(i) * cut, turn = Double.pi * Double(i) / Double(half + 1), near = 0.5 + 0.5 * cos(turn)
            let wave: Double = t == 0 ? 1 : sin(Double.pi * t) / (Double.pi * t)
            return Float(wave * cut * near)
        }
        var smooth = [Float](repeating: 0, count: samples.count)
        let padded = [Float](repeating: 0, count: half) + samples + [Float](repeating: 0, count: half)
        vDSP_conv(padded, 1, filter, 1, &smooth, 1, vDSP_Length(samples.count), vDSP_Length(filter.count))
        var out = [Float](repeating: 0, count: Int(Double(samples.count - 1) / step)), slow: Float = 0
        for i in out.indices {
            let at = Double(i) * step, k = Int(at), share = Float(at - Double(k)), here: Float = smooth[k], next: Float = smooth[min(k + 1, smooth.count - 1)], value: Float = here + (next - here) * share
            slow += (value - slow) * 0.02
            out[i] = value - slow
        }
        return out
    }

    static func percentile(_ values: [Float], _ share: Double) -> Float {
        guard !values.isEmpty else { return 0 }
        return values.sorted()[min(values.count - 1, Int(Double(values.count) * share))]
    }

    /// Where it is loud enough for long enough. A breath between two words is not a pause.
    private static func stretches(_ level: [Float], above gate: Float) -> [Range<Int>] {
        var out: [Range<Int>] = [], start: Int?
        for i in 0 ... level.count {
            let isLoud = i < level.count && level[i] > gate
            if isLoud, start == nil { start = i }
            if !isLoud, let from = start {
                if let last = out.last, from - last.upperBound < 9 { out[out.count - 1] = last.lowerBound ..< i } else { out.append(from ..< i) }
                start = nil
            }
        }
        // A knock is not a word.
        return out.filter { $0.count >= 7 }
    }

    // MARK: Colour

    private static let hann: [Float] = (0 ..< window).map { i in
        let turn: Double = 2 * Double.pi * (Double(i) + 0.5) / Double(window)
        return Float(0.5 - 0.5 * cos(turn))
    }

    /// Which frequencies count for which band, the way an ear sorts them: fine at the bottom, coarse at the top.
    private static let filters: [(first: Int, weights: [Float])] = {
        func mel(_ hertz: Double) -> Double { 2595 * log10(1 + hertz / 700) }
        func hertz(_ mel: Double) -> Double { 700 * (pow(10, mel / 2595) - 1) }
        let low: Double = mel(90), high: Double = mel(7400), step: Double = (high - low) / Double(bands + 1), bins = Double(narrow.size) / rate
        let edges: [Double] = (0 ... bands + 1).map { i in hertz(low + step * Double(i)) * bins }
        return (0 ..< bands).map { b in
            let from = Int(edges[b].rounded(.up)), to = Int(edges[b + 2])
            let left: Double = edges[b], top: Double = edges[b + 1], right: Double = edges[b + 2]
            let weights: [Float] = (from ... max(from, to)).map { k in
                let at = Double(k), share: Double = at <= top ? (at - left) / (top - left) : (right - at) / (right - top)
                return Float(max(0, share))
            }
            return (from, weights)
        }
    }()

    private static func measure(_ x: [Float], _ frames: Int, _ out: inout Listening, _ logs: inout Grid) {
        let bins = narrow.size / 2 + 1
        var piece = [Float](repeating: 0, count: narrow.size), re = [Float](repeating: 0, count: bins), im = re, power = re
        func share(_ from: Double, _ to: Double) -> Float {
            let a = Int(from * Double(narrow.size) / rate), b = Int(to * Double(narrow.size) / rate)
            return power[a ..< b].reduce(1e-9, +)
        }
        for t in 0 ..< frames {
            let start = t * hop
            var sum: Float = 0
            x.withUnsafeBufferPointer { p in
                vDSP_measqv(p.baseAddress! + start + window / 4, 1, &sum, vDSP_Length(window / 2))
                vDSP_vmul(p.baseAddress! + start, 1, hann, 1, &piece, 1, vDSP_Length(window))
            }
            out.level[t] = 10 * log10(max(sum, 1e-12))
            narrow.forward(piece, &re, &im)
            for k in 0 ..< bins { power[k] = re[k] * re[k] + im[k] * im[k] }
            for (b, filter) in filters.enumerated() {
                var total: Float = 0
                for (i, weight) in filter.weights.enumerated() where filter.first + i < bins { total += power[filter.first + i] * weight }
                logs[t, b] = log(max(total, 1e-8))
            }
            out.edge[t] = 10 * log10(share(2000, 5000) / share(300, 1000))
        }
    }

    /// The kinds of sound as a short list of waves over the bands, how they change, and nothing of the speaker's own colour.
    private static func kinds(of logs: Grid, in heard: Listening) -> Grid {
        let frames = logs.rows
        var list = Grid(rows: frames, columns: kinds)
        for t in 0 ..< frames {
            let row = Array(logs.row(t))
            for k in 0 ..< kinds {
                var sum: Float = 0
                for b in 0 ..< bands { sum += row[b] * waves[k * bands + b] }
                list[t, k] = sum
            }
        }
        // Whoever has a dark voice has it all the time. What is left when that is taken away are the sounds.
        let span = heard.span.isEmpty ? 0 ..< frames : heard.span
        for k in 0 ..< kinds {
            let column: [Float] = span.map { list[$0, k] }, mean: Float = vDSP.mean(column)
            let square: Float = vDSP.meanSquare(column) - mean * mean
            let spread: Float = max(max(square, 0).squareRoot(), 1e-3)
            for t in 0 ..< frames { list[t, k] = min(max((list[t, k] - mean) / spread, -3), 3) }
        }
        var out = Grid(rows: frames, columns: size)
        for t in 0 ..< frames {
            for k in 0 ..< kinds {
                out[t, k] = list[t, k]
                let ahead: Float = list[min(t + 3, frames - 1), k], back: Float = list[max(t - 3, 0), k]
                out[t, kinds + k] = (ahead - back) * 0.6
            }
        }
        return out
    }

    private static let waves: [Float] = {
        let scale: Double = (2 / Double(bands)).squareRoot()
        var out: [Float] = []
        for k in 1 ... kinds {
            for b in 0 ..< bands {
                let turn = Double.pi * Double(k) * (Double(b) + 0.5) / Double(bands)
                out.append(Float(cos(turn) * scale))
            }
        }
        return out
    }()

    // MARK: Melody

    /// What it costs to go from one height to another within a hundredth of a second.
    private static func jump(from: Float, to: Float) -> Float {
        if from == 0, to == 0 { return 0 }
        if from == 0 || to == 0 { return 0.14 }
        return 0.5 * abs(log2(to / from))
    }

    /// How often the sound repeats itself, by its likeness to itself a moment later (Paul Boersma, 1993).
    private static func melody(_ x: [Float], _ frames: Int, _ heard: Listening, loud gate: Float) -> (pitch: [Float], clearness: [Float]) {
        let size = wide.size, bins = size / 2 + 1, low = Int(rate / 500), high = Int(rate / 62)
        var piece = [Float](repeating: 0, count: size), re = [Float](repeating: 0, count: bins), im = re
        let zero = [Float](repeating: 0, count: bins)
        func likeness(_ piece: inout [Float]) {
            wide.forward(piece, &re, &im)
            for k in 0 ..< bins { re[k] = re[k] * re[k] + im[k] * im[k] }
            wide.backward(re, zero, &piece)
        }
        var own = [Float](repeating: 0, count: size)
        for i in 0 ..< window { own[i] = hann[i] }
        likeness(&own)
        let fade = own.prefix(high + 2).map { $0 / own[0] }

        var guesses: [[(hertz: Float, worth: Float)]] = []
        for t in 0 ..< frames {
            var list: [(hertz: Float, worth: Float)] = [(0, 0.42)]
            if heard.level[t] > gate - 4 {
                for i in 0 ..< size { piece[i] = i < window ? x[t * hop + i] : 0 }
                let mean = piece[..<window].reduce(0, +) / Float(window)
                for i in 0 ..< window { piece[i] = (piece[i] - mean) * hann[i] }
                likeness(&piece)
                let all = max(piece[0], 1e-9)
                var before = piece[low - 1] / all / fade[low - 1], now = piece[low] / all / fade[low]
                for lag in low ... high {
                    let after = piece[lag + 1] / all / fade[lag + 1]
                    if now > 0.35, now >= before, now > after {
                        // The top of the hill lies between two samples.
                        let tilt: Float = before - after, bend: Float = before - 2 * now + after, shift: Float = bend < 0 ? tilt / (2 * bend) : 0, height: Float = now - tilt * shift / 4
                        let hertz = Float(rate) / (Float(lag) + shift)
                        // Every second hill is as high as the first. The first one is right.
                        list.append((hertz, min(height, 1) + 0.02 * log2(hertz / 62)))
                    }
                    (before, now) = (now, after)
                }
                list = Array(list.prefix(1)) + list.dropFirst().sorted { $0.worth > $1.worth }.prefix(5)
            }
            guesses.append(list)
        }

        // The likeliest way through all of them: no voice jumps an octave and back within a hundredth of a second.
        var worth = guesses[0].map(\.worth), came: [[Int]] = [guesses[0].map { _ in 0 }]
        for t in 1 ..< frames {
            var next: [Float] = [], from: [Int] = []
            for guess in guesses[t] {
                var best = -Float.infinity, who = 0
                for (j, last) in guesses[t - 1].enumerated() {
                    let cost = jump(from: last.hertz, to: guess.hertz)
                    if worth[j] - cost > best { (best, who) = (worth[j] - cost, j) }
                }
                next.append(best + guess.worth)
                from.append(who)
            }
            worth = next
            came.append(from)
        }
        var pitch = [Float](repeating: 0, count: frames), clearness = pitch, at = worth.indices.max { worth[$0] < worth[$1] } ?? 0
        for t in stride(from: frames - 1, through: 0, by: -1) {
            let guess = guesses[t][at]
            pitch[t] = guess.hertz
            clearness[t] = guess.hertz > 0 ? min(1, guess.worth) : 0
            at = came[t][at]
        }
        return (pitch, clearness)
    }
}
