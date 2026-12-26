import Accelerate
import Foundation

/// How a throat is built, against the one in the recordings.
public struct Build: Codable, Hashable, Sendable {
    /// How long it is. A man's is about a sixth longer than a woman's, a child's a fifth shorter.
    public var length = 1.0
    /// Semitones up or down.
    public var pitch = 0.0
    /// Decibels for each octave above 500 Hz. A trained voice carries, a tired one does not.
    public var edge = 0.0
    /// Decibels of breath on top of what is there.
    public var breath = 0.0
    /// How unevenly the cords swing, 0 to 1. Age, smoke, or a night without sleep.
    public var grain = 0.0

    public init(length: Double = 1, pitch: Double = 0, edge: Double = 0, breath: Double = 0, grain: Double = 0) {
        (self.length, self.pitch, self.edge, self.breath, self.grain) = (length, pitch, edge, breath, grain)
    }
}

/// Makes the sound: a pulse for every swing of the vocal cords, and the noise of the breath, each through a filter that
/// changes all the time as the throat and the mouth do.
package struct Throat: Sendable {
    let config: SpeechConfig
    /// A voice that was taught at 24 kHz sings at 48 when this is 2: an s then has the air above it that it lacks.
    private let scale: Int
    /// For the shapes of the mouth, and for the sound that goes through it.
    private let cordShape: Fourier, airShape: Fourier, cords: Fourier, air: Fourier
    private let causal: [Float], anti: [Float], hiss: [Float]

    /// Samples a second that come out.
    package var rate: Int { config.sampleRate * scale }

    package init(_ config: SpeechConfig, scale: Int = 1) {
        self.config = config
        self.scale = scale
        (cordShape, airShape) = (Fourier(config.synthFft), Fourier(config.noiseFft))
        (cords, air) = scale == 1 ? (cordShape, airShape) : (Fourier(config.synthFft * scale), Fourier(config.noiseFft * scale))
        // Numbers far down the list count for less. The first is the loudness and counts double.
        func weights(_ count: Int, from first: Int) -> [Float] { (first ..< first + count).map { $0 == 0 ? 2 : 1 / (1 + Float($0) / 4) } }
        (causal, anti, hiss) = (weights(config.cepCausal, from: 0), weights(config.cepAnti, from: 1), weights(config.noiseCep, from: 0))
    }

    /// - Parameter noise: a fixed breath, for tests. Otherwise the seed makes one.
    package func sing(_ score: SpeechNetwork.Score, _ build: Build, seed: UInt64, isWhispered: Bool = false, noise given: [Float]? = nil) -> [Float] {
        let frames = score.pitch.count, count = frames * config.hop * scale
        guard frames > 0 else { return [] }
        // Whoever whispers says the same with the same mouth, but the cords stand open: only air goes through.
        let pulses = isWhispered ? Self.breath(count, seed: seed &+ 7, strength: 0.6) : pulses(score.pitch, grain: Float(build.grain)), breath = given ?? Self.breath(count, seed: seed, strength: Float(scale).squareRoot())
        let h = score.harmonic, n = score.noise, front = config.cepCausal, back = config.cepAnti, split = front + back
        let slow = config.hop / config.synthHop, quick = config.hop / config.noiseHop

        var out = filtered(pulses, cords, shape: cordShape, hop: config.synthHop * scale, steps: slow * frames, build, edge: 1, breath: nil, score.isVoiced) { sub, list in
            let here = sub / slow, next = min((sub + 1) / slow, frames - 1), size = cordShape.size
            for i in 0 ..< front { list[i] = 0.5 * (h[here, i] + h[next, i]) * causal[i] }
            for i in 0 ..< back { list[size - 1 - i] = 0.5 * (h[here, front + i] + h[next, front + i]) * anti[i] }
            list[0] += h[here, split + sub % slow]
        }
        let hush = filtered(breath, air, shape: airShape, hop: config.noiseHop * scale, steps: quick * frames, build, edge: 0.5, breath: Float(build.breath), score.isVoiced) { sub, list in
            let here = sub / quick
            for i in 0 ..< config.noiseCep { list[i] = n[here, i] * hiss[i] }
            list[0] += n[here, config.noiseCep + sub % quick]
        }
        vDSP_vadd(out, 1, hush, 1, &out, 1, vDSP_Length(count))
        return out
    }

    // MARK: The cords

    /// Every harmonic up to a limit, all equally strong, in one closed form: sin((K+½)θ) / 2sin(θ/2) − ½. The topmost
    /// fades in and out, so nothing clicks while the pitch glides.
    private func pulses(_ pitch: [Float], grain: Float) -> [Float] {
        let hop = config.hop * scale, count = pitch.count * hop, rate = Double(self.rate), top = config.harmonicLimit * Double(config.sampleRate), knots = pitch.map { log(Double(max($0, 1))) }
        var out = [Float](repeating: 0, count: count)
        var turn = 0.0
        for i in 0 ..< count {
            let k = i / hop, share = Double(i % hop) / Double(hop), hertz = exp(knots[k] * (1 - share) + knots[min(k + 1, knots.count - 1)] * share)
            turn += hertz / rate
            let angle = 2 * .pi * (turn - turn.rounded(.down)), many = max(top / hertz, 1), whole = many.rounded(.down), low = 2 * sin(angle / 2)
            let core = abs(low) < 1e-7 ? whole : sin((whole + 0.5) * angle) / low - 0.5
            // As strong at any rate: twice the samples for a swing carry twice the energy.
            var value = (core + (many - whole) * cos((whole + 1) * angle)) * (2 / many).squareRoot()
            // Every second swing is weaker: that is what a rough voice is.
            if grain > 0 { value *= 1 + Double(grain) * 0.6 * cos(.pi * turn.truncatingRemainder(dividingBy: 2)) }
            out[i] = Float(value)
        }
        return out
    }

    /// Breath spreads over all frequencies there are. With twice as many of them, each needs as much as before.
    private static func breath(_ count: Int, seed: UInt64, strength: Float) -> [Float] {
        var state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x632B_E59B_D9B4_E019
        func next() -> Float {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = (state ^ (state >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Float((z ^ (z >> 31)) >> 40) / Float(1 << 24)
        }
        // Two even numbers make two that crowd round zero (Box and Muller).
        let half = (count + 1) / 2
        var n = Int32(half), far = (0 ..< half).map { _ in max(next(), 1e-7) }, round = (0 ..< half).map { _ in next() * 2 * .pi }, sine = round, cosine = round, minus: Float = -2
        vvlogf(&far, far, &n)
        vDSP_vsmul(far, 1, &minus, &far, 1, vDSP_Length(half))
        vvsqrtf(&far, far, &n)
        var strength = strength
        vDSP_vsmul(far, 1, &strength, &far, 1, vDSP_Length(half))
        vvsincosf(&sine, &cosine, &round, &n)
        return Array((0 ..< half).flatMap { [far[$0] * sine[$0], far[$0] * cosine[$0]] }.prefix(count))
    }

    // MARK: The mouth

    /// Sends a sound through a filter that is new every few milliseconds. `fill` writes the filter's cepstrum: the shape of
    /// its loudness over the frequencies, as a list of waves.
    private func filtered(_ source: [Float], _ fourier: Fourier, shape: Fourier, hop: Int, steps: Int, _ build: Build, edge share: Float, breath: Float?, _ isVoiced: [Bool], _ fill: (Int, inout [Float]) -> Void) -> [Float] {
        let size = fourier.size, bins = size / 2 + 1, half = size / 2, laps = steps + 3, rate = Float(self.rate), known = shape.size / 2 + 1
        var out = [Float](repeating: 0, count: (laps - 1) * hop + size), weight = out
        var list = [Float](repeating: 0, count: shape.size), piece = [Float](repeating: 0, count: size), loud = [Float](repeating: 0, count: bins), phase = loud, re = loud, im = loud, sine = loud, cosine = loud
        let window = (0 ..< size).map { 0.5 - 0.5 * cos(2 * Float.pi * Float($0) / Float(size)) }, window2 = window.map { $0 * $0 }
        var n = Int32(bins)
        // A longer throat moves everything down. Consonants are made further forward and move less.
        let stretch = breath == nil ? Float(build.length) : Float(build.length).squareRoot()
        var colour = [Float](repeating: 0, count: bins), airy = colour
        for k in 0 ..< bins {
            let hertz = Float(k) * rate / Float(size)
            colour[k] = Float(build.edge) * share / 8.686 * log2(max(hertz, 500) / 500)
            airy[k] = colour[k] + (breath ?? 0) / 8.686 * min(max((hertz - 700) / 1500, 0), 1)
        }
        for lap in 0 ..< laps {
            let step = min(lap, steps - 1)
            for i in list.indices { list[i] = 0 }
            fill(step, &list)
            shape.forward(list, &loud, &phase)
            if stretch != 1 { Self.stretch(&loud, by: stretch, known); Self.stretch(&phase, by: stretch, known) }
            if known < bins {
                // Above what it was taught, the sound goes on where it stood, and falls by three quarters with every octave.
                let edge = known - 1, from = edge * 7 / 8, level = loud[from ..< edge].reduce(0, +) / Float(edge - from)
                for k in edge ..< bins { loud[k] = level - 1.4 * log2(Float(k) / Float(edge)); phase[k] = 0 }
            }
            // Breath is only added where the cords swing: an s is loud enough.
            vDSP_vadd(loud, 1, breath != nil && isVoiced[step * isVoiced.count / steps] ? airy : colour, 1, &loud, 1, vDSP_Length(bins))
            var low: Float = -14, high: Float = 6
            vDSP_vclip(loud, 1, &low, &high, &loud, 1, vDSP_Length(bins))
            vvexpf(&loud, loud, &n)
            vvsincosf(&sine, &cosine, phase, &n)
            let start = lap * hop - half
            for i in 0 ..< size { let at = start + i; piece[i] = at >= 0 && at < source.count ? source[at] * window[i] : 0 }
            fourier.forward(piece, &re, &im)
            for k in 0 ..< bins {
                let (a, b) = (re[k], im[k])
                re[k] = loud[k] * (a * cosine[k] - b * sine[k])
                im[k] = loud[k] * (a * sine[k] + b * cosine[k])
            }
            fourier.backward(re, im, &piece)
            out.withUnsafeMutableBufferPointer { o in vDSP_vma(piece, 1, window, 1, o.baseAddress! + lap * hop, 1, o.baseAddress! + lap * hop, 1, vDSP_Length(size)) }
            weight.withUnsafeMutableBufferPointer { w in vDSP_vadd(window2, 1, w.baseAddress! + lap * hop, 1, w.baseAddress! + lap * hop, 1, vDSP_Length(size)) }
        }
        return (0 ..< source.count).map { out[half + $0] / max(weight[half + $0], 1e-8) }
    }

    /// Reads a curve further up, so that everything on it comes further down. Above its end it goes on level.
    private static func stretch(_ curve: inout [Float], by factor: Float, _ count: Int) {
        let old = curve, top = count - 1
        for k in 0 ..< count {
            let at = min(Float(k) * factor, Float(top)), low = min(Int(at), top - 1), share = at - Float(low)
            curve[k] = old[low] * (1 - share) + old[low + 1] * share
        }
    }
}

/// From a piece of sound to its frequencies and back.
final class Fourier: @unchecked Sendable {
    let size: Int
    private let setup: FFTSetup
    private let order: vDSP_Length

    init(_ size: Int) {
        self.size = size
        order = vDSP_Length(size.trailingZeroBitCount)
        setup = vDSP_create_fftsetup(order, FFTRadix(kFFTRadix2))!
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    /// `re` and `im` have one more place than half the size.
    func forward(_ x: [Float], _ re: inout [Float], _ im: inout [Float]) {
        let half = size / 2
        var scale: Float = 0.5
        re.withUnsafeMutableBufferPointer { r in im.withUnsafeMutableBufferPointer { i in
            var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
            x.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half)) }
            vDSP_fft_zrip(setup, &split, 1, order, FFTDirection(kFFTDirection_Forward))
            vDSP_vsmul(r.baseAddress!, 1, &scale, r.baseAddress!, 1, vDSP_Length(half))
            vDSP_vsmul(i.baseAddress!, 1, &scale, i.baseAddress!, 1, vDSP_Length(half))
            // The highest frequency is kept where the lowest would have its turn, which is always nothing.
            (r[half], i[half], i[0]) = (i[0], 0, 0)
        } }
    }

    func backward(_ re: [Float], _ im: [Float], _ x: inout [Float]) {
        let half = size / 2
        var r = re, i = im, scale = 1 / Float(size)
        i[0] = re[half]
        r.withUnsafeMutableBufferPointer { r in i.withUnsafeMutableBufferPointer { i in
            var split = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
            vDSP_fft_zrip(setup, &split, 1, order, FFTDirection(kFFTDirection_Inverse))
            x.withUnsafeMutableBytes { vDSP_ztoc(&split, 1, $0.bindMemory(to: DSPComplex.self).baseAddress!, 2, vDSP_Length(half)) }
        } }
        vDSP_vsmul(x, 1, &scale, &x, 1, vDSP_Length(size))
    }
}
