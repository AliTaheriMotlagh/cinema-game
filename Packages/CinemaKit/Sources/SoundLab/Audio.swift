import FilmScience
import Foundation

/// Stereo sound in memory, 48 kHz.
public struct Audio: Hashable, Sendable {
    public static let rate = 48000.0

    public var left: [Float]
    public var right: [Float]

    public init(left: [Float], right: [Float]) {
        self.left = left
        self.right = right
    }

    public init(mono: [Float], pan: Double = 0) {
        let angle = (min(max(pan, -1), 1) + 1) * .pi / 4
        let l = Float(cos(angle) * 2.0.squareRoot()), r = Float(sin(angle) * 2.0.squareRoot())
        left = mono.map { $0 * l }
        right = mono.map { $0 * r }
    }

    public init(seconds: Double) {
        let count = max(0, Int(seconds * Self.rate))
        left = [Float](repeating: 0, count: count)
        right = left
    }

    public var count: Int { left.count }
    public var duration: Double { Double(count) / Self.rate }
    public var peak: Float { zip(left, right).reduce(0) { max($0, abs($1.0), abs($1.1)) } }

    /// Adds another sound into this one, starting at `time`. Anything past the end is cut.
    public mutating func add(_ other: Audio, at time: Double, gain: Float = 1) {
        let start = Int(time * Self.rate)
        let from = max(0, -start), to = min(other.count, count - start)
        guard from < to else { return }
        for i in from ..< to {
            left[start + i] += other.left[i] * gain
            right[start + i] += other.right[i] * gain
        }
    }

    public func scaled(_ gain: Float) -> Audio { Audio(left: left.map { $0 * gain }, right: right.map { $0 * gain }) }

    /// Repeats a bed with crossfaded joins until it fills a length.
    public func looped(to seconds: Double, fade: Double = 1) -> Audio {
        guard duration < seconds, duration > fade * 2.5 else { return self }
        var out = Audio(seconds: seconds)
        let overlap = Int(fade * Self.rate)
        var piece = self
        for i in 0 ..< overlap {
            let up = Float(sin(Double(i) / Double(overlap) * .pi / 2)), j = count - 1 - i
            piece.left[i] *= up
            piece.right[i] *= up
            piece.left[j] *= up
            piece.right[j] *= up
        }
        var time = 0.0
        while time < seconds {
            out.add(piece, at: time)
            time += duration - fade
        }
        return out
    }
}

public enum Decibel {
    public static func gain(_ db: Double) -> Float { db <= -60 ? 0 : Float(pow(10, db / 20)) }
    public static func level(_ gain: Double) -> Double { gain <= 1e-5 ? -100 : 20 * log10(gain) }
}

/// Repeatable random numbers, so the same scene always sounds the same.
struct Dice {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }

    mutating func next() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state >> 40) / Float(1 << 24)
    }

    mutating func noise() -> Float { next() * 2 - 1 }
    mutating func pick(_ range: ClosedRange<Float>) -> Float { range.lowerBound + next() * (range.upperBound - range.lowerBound) }
}

/// Two-pole filter (Robert Bristow-Johnson's cookbook forms).
package struct Biquad {
    private var b0: Float, b1: Float, b2: Float, a1: Float, a2: Float
    private var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    init(b: (Double, Double, Double), a: (Double, Double, Double)) {
        b0 = Float(b.0 / a.0)
        b1 = Float(b.1 / a.0)
        b2 = Float(b.2 / a.0)
        a1 = Float(a.1 / a.0)
        a2 = Float(a.2 / a.0)
    }

    package static func lowPass(_ frequency: Double, q: Double = 0.707) -> Biquad {
        let w = 2 * .pi * min(frequency, 22000) / Audio.rate, alpha = sin(w) / (2 * q), c = cos(w)
        return Biquad(b: ((1 - c) / 2, 1 - c, (1 - c) / 2), a: (1 + alpha, -2 * c, 1 - alpha))
    }

    package static func highPass(_ frequency: Double, q: Double = 0.707) -> Biquad {
        let w = 2 * .pi * frequency / Audio.rate, alpha = sin(w) / (2 * q), c = cos(w)
        return Biquad(b: ((1 + c) / 2, -(1 + c), (1 + c) / 2), a: (1 + alpha, -2 * c, 1 - alpha))
    }

    package static func bandPass(_ frequency: Double, q: Double) -> Biquad {
        let w = 2 * .pi * min(frequency, 22000) / Audio.rate, alpha = sin(w) / (2 * q), c = cos(w)
        return Biquad(b: (alpha, 0, -alpha), a: (1 + alpha, -2 * c, 1 - alpha))
    }

    package mutating func process(_ x: Float) -> Float {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
        return y
    }

    package mutating func process(_ samples: inout [Float]) { for i in samples.indices { samples[i] = process(samples[i]) } }
}

/// A room round a sound: eight delay lines feeding each other through a Hadamard mix.
public struct Room: Hashable, Sendable {
    public var seconds: Double
    public var size: Double
    /// Low values are soft furnished rooms.
    public var brightness: Double
    public var wet: Double

    public init(seconds: Double, size: Double, brightness: Double, wet: Double) {
        self.seconds = seconds
        self.size = size
        self.brightness = brightness
        self.wet = wet
    }

    public static let office = Room(seconds: 0.45, size: 0.5, brightness: 0.45, wet: 0.16)
    public static let living = Room(seconds: 0.5, size: 0.6, brightness: 0.4, wet: 0.15)
    public static let alley = Room(seconds: 1.5, size: 1.5, brightness: 0.55, wet: 0.24)
    public static let desert = Room(seconds: 0.25, size: 1.8, brightness: 0.3, wet: 0.03)
    public static let stage = Room(seconds: 1.0, size: 1.4, brightness: 0.35, wet: 0.14)
    public static let hall = Room(seconds: 2.6, size: 1.9, brightness: 0.5, wet: 0.3)

    public static func of(set: String) -> Room {
        switch set.setFamily {
        case "office": office
        case "living": living
        case "alley": alley
        case "desert": desert
        case "cafe": Room(seconds: 0.55, size: 0.65, brightness: 0.45, wet: 0.16)
        case "interview": Room(seconds: 0.6, size: 0.45, brightness: 0.65, wet: 0.2)
        case "ward": Room(seconds: 1.3, size: 1.2, brightness: 0.6, wet: 0.22)
        case "school": Room(seconds: 0.8, size: 0.8, brightness: 0.5, wet: 0.18)
        case "yard": Room(seconds: 0.7, size: 1.1, brightness: 0.45, wet: 0.12)
        case "bureau": Room(seconds: 0.38, size: 0.4, brightness: 0.35, wet: 0.13)
        case "parlour": Room(seconds: 0.45, size: 0.55, brightness: 0.35, wet: 0.14)
        case "vault": Room(seconds: 1.9, size: 1.5, brightness: 0.42, wet: 0.24)
        case "tower": Room(seconds: 1.7, size: 1.5, brightness: 0.5, wet: 0.2)
        case "castle": Room(seconds: 2.4, size: 1.8, brightness: 0.38, wet: 0.24)
        case "cinema": Room(seconds: 0.95, size: 1.15, brightness: 0.35, wet: 0.17)
        case "premiere": Room(seconds: 0.7, size: 1.7, brightness: 0.5, wet: 0.09)
        case "florist": Room(seconds: 0.5, size: 1.6, brightness: 0.45, wet: 0.07)
        case "roof": Room(seconds: 0.35, size: 1.7, brightness: 0.35, wet: 0.05)
        default: stage
        }
    }

    public func apply(_ dry: Audio, tail: Double = 0) -> Audio {
        var out = dry
        let extra = Int(tail * Audio.rate)
        out.left += [Float](repeating: 0, count: extra)
        out.right += [Float](repeating: 0, count: extra)
        let lengths = [1433, 1601, 1867, 2053, 2251, 2399, 2617, 2797].map { max(64, Int(Double($0) * size)) }
        let gains = lengths.map { Float(pow(10, -3 * Double($0) / Audio.rate / max(seconds, 0.05))) }
        let damping = Float(1 - brightness * 0.9)
        var lines = lengths.map { [Float](repeating: 0, count: $0) }
        var places = [Int](repeating: 0, count: 8), low = [Float](repeating: 0, count: 8), v = [Float](repeating: 0, count: 8)
        let w = Float(wet)
        out.left.withUnsafeMutableBufferPointer { l in
            out.right.withUnsafeMutableBufferPointer { r in
                for n in l.indices {
                    for i in 0 ..< 8 {
                        let x = lines[i][places[i]]
                        low[i] += (x - low[i]) * (1 - damping * 0.75)
                        v[i] = low[i] * gains[i]
                    }
                    let outL = v[0] + v[2] - v[4] + v[6], outR = v[1] - v[3] + v[5] + v[7]
                    // Fast Hadamard, three butterflies.
                    var step = 1
                    while step < 8 {
                        var i = 0
                        while i < 8 {
                            for j in i ..< i + step {
                                let a = v[j], b = v[j + step]
                                v[j] = a + b
                                v[j + step] = a - b
                            }
                            i += step * 2
                        }
                        step *= 2
                    }
                    for i in 0 ..< 8 {
                        lines[i][places[i]] = v[i] * 0.353553 + (i.isMultiple(of: 2) ? l[n] : r[n]) * 0.5
                        places[i] = places[i] + 1 == lengths[i] ? 0 : places[i] + 1
                    }
                    l[n] = l[n] * (1 - w * 0.35) + outL * w
                    r[n] = r[n] * (1 - w * 0.35) + outR * w
                }
            }
        }
        return out
    }
}

public extension Audio {
    /// A part of a sound, with edges too short to be heard as a fade and long enough not to click.
    func part(_ seconds: ClosedRange<Double>, edge: Double = 0.006) -> Audio {
        let from = min(max(Int(seconds.lowerBound * Self.rate), 0), count), to = min(max(Int(seconds.upperBound * Self.rate), from), count)
        var out = Audio(left: Array(left[from ..< to]), right: Array(right[from ..< to]))
        out.fade(in: from > 0 ? edge : 0, out: to < count ? edge : 0)
        return out
    }

    /// Lets a sound come up out of silence and go back into it.
    mutating func fade(in opening: Double, out closing: Double) {
        let first = min(Int(opening * Self.rate), count), last = min(Int(closing * Self.rate), count)
        for i in 0 ..< first {
            let g = Float(i) / Float(first)
            left[i] *= g
            right[i] *= g
        }
        for i in 0 ..< last {
            let g = Float(i) / Float(last), k = count - 1 - i
            left[k] *= g
            right[k] *= g
        }
    }
}
