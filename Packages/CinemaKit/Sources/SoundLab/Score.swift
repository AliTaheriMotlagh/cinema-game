import Foundation

/// Film music from a few plain choices. The same settings always give the same piece.
public struct ScoreSettings: Codable, Hashable, Sendable {
    /// Beats a minute.
    public var tempo: Double
    /// 0 major, 1 minor.
    public var minor: Double
    /// 0 at rest, 1 unbearable: adds seconds, tritones, a pulse and a low drone.
    public var tension: Double
    /// 0 a note now and then, 1 constant movement.
    public var density: Double
    public var seed: UInt64

    public init(tempo: Double = 70, minor: Double = 0.8, tension: Double = 0.35, density: Double = 0.35, seed: UInt64 = 1) {
        self.tempo = tempo
        self.minor = minor
        self.tension = tension
        self.density = density
        self.seed = seed
    }
}

public struct Note: Hashable, Sendable {
    public enum Voice: String, Hashable, Sendable { case piano, strings, bass, pulse }

    public var voice: Voice
    public var time: Double
    public var length: Double
    /// MIDI note number.
    public var pitch: Int
    public var strength: Float
}

public enum Score {
    /// Writes the notes: a four-bar harmony, a broken-chord piano and a melody that leans on chord tones.
    public static func compose(_ s: ScoreSettings, seconds: Double) -> [Note] {
        var dice = Dice(s.seed &+ 991)
        let beat = 60 / min(max(s.tempo, 40), 180), bar = beat * 4
        let isMinor = s.minor >= 0.5
        let root = 45 + Int(dice.next() * 6)
        let scale = isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]
        let progressions = isMinor ? [[0, 5, 2, 6], [0, 3, 5, 4], [0, 6, 5, 4]] : [[0, 4, 5, 3], [0, 5, 3, 4], [0, 2, 3, 4]]
        let harmony = progressions[Int(dice.next() * 2.999)]
        func degree(_ d: Int, octave: Int = 0) -> Int { root + scale[((d % 7) + 7) % 7] + 12 * (octave + Int((Double(d) / 7).rounded(.down))) }

        var notes: [Note] = []
        var time = 0.0, index = 0, melody = 7
        while time < seconds - 0.5 {
            let chord = harmony[index % 4], tones = [chord, chord + 2, chord + 4], isLast = time + bar * 1.5 > seconds
            let length = min(isLast ? bar * 1.6 : bar, seconds - time)
            // Strings hold the chord; tension adds a second above the root that will not settle.
            for (i, t) in tones.enumerated() { notes.append(Note(voice: .strings, time: time, length: length * 1.04, pitch: degree(t, octave: 1), strength: 0.3 - Float(i) * 0.03)) }
            if s.tension > 0.45, index % 2 == 1 || s.tension > 0.75 {
                notes.append(Note(voice: .strings, time: time + beat, length: length - beat, pitch: degree(chord, octave: 2) + 1, strength: Float(s.tension) * 0.2))
            }
            notes.append(Note(voice: .bass, time: time, length: length, pitch: degree(chord, octave: -1), strength: 0.5))
            if s.tension > 0.3, !isLast {
                for k in 0 ..< 8 { notes.append(Note(voice: .pulse, time: time + Double(k) * beat / 2, length: beat * 0.35, pitch: degree(0, octave: -1), strength: Float(s.tension) * (k.isMultiple(of: 2) ? 0.34 : 0.2))) }
            }
            // Broken chord underneath, as busy as density asks.
            let steps = s.density > 0.7 ? 8 : s.density > 0.35 ? 4 : 2
            for k in 0 ..< steps where !isLast && dice.next() < Float(0.45 + s.density * 0.55) {
                let t = time + Double(k) * bar / Double(steps)
                notes.append(Note(voice: .piano, time: t + Double(dice.next()) * 0.012, length: beat * 2.2, pitch: degree(tones[k % 3], octave: 1 + (k / 3) % 2), strength: dice.pick(0.2 ... 0.32)))
            }
            // Melody on top: mostly steps, landing on chord tones on strong beats.
            if index % 4 != 3 || isLast {
                let count = isLast ? 1 : s.density > 0.6 ? 3 : 2
                for k in 0 ..< count where dice.next() < Float(0.55 + s.density * 0.4) || isLast {
                    melody += Int(dice.pick(-2.4 ... 2.4).rounded())
                    melody = min(max(melody, 5), 13)
                    if k == 0 { melody = tones.map { $0 + 7 }.min { abs($0 - melody) < abs($1 - melody) } ?? melody }
                    notes.append(Note(voice: .piano, time: time + Double(k) * beat * 1.5 + Double(dice.next()) * 0.015, length: beat * 3, pitch: degree(isLast ? 7 : melody, octave: 1), strength: dice.pick(0.42 ... 0.6)))
                }
            }
            time += bar
            index += 1
            if isLast { break }
        }
        return notes.filter { $0.time < seconds }
    }

    public static func frequency(_ pitch: Int) -> Double { 440 * pow(2, Double(pitch - 69) / 12) }

    public static func render(_ s: ScoreSettings, seconds: Double) -> Audio {
        var dry = Audio(seconds: seconds)
        for note in compose(s, seconds: seconds) {
            let pan = note.voice == .piano ? Double(note.pitch - 62) / 40 : note.voice == .strings ? Double(note.pitch % 5) / 5 - 0.4 : 0
            dry.add(Audio(mono: play(note), pan: pan), at: note.time)
        }
        var out = Room.hall.apply(dry)
        // Fade the last second and a half so a cue never stops dead.
        let fade = min(out.count, Int(1.5 * Audio.rate))
        for i in 0 ..< fade {
            let g = Float(i) / Float(fade), j = out.count - 1 - i
            out.left[j] *= g
            out.right[j] *= g
        }
        let peak = out.peak
        return peak > 0.01 ? out.scaled(0.5 / peak) : out
    }

    static func play(_ note: Note) -> [Float] {
        let f = frequency(note.pitch), rate = Audio.rate
        switch note.voice {
        case .piano:
            // Felt piano: stretched partials that die faster the higher they are, and a soft hammer.
            let seconds = min(note.length + 1.2, 5), n = Int(seconds * rate)
            var out = [Float](repeating: 0, count: n)
            let partials = min(7, Int(9000 / f))
            for p in 1 ... max(1, partials) {
                let k = Double(p), fp = f * k * (1 + 0.00035 * k * k).squareRoot(), level = pow(k, -1.55) * exp(-k * (0.55 - Double(note.strength) * 0.4))
                let decay = 2.4 / (1 + 0.55 * k) * pow(220 / f, 0.35)
                add(&out, frequency: fp, gain: Float(level) * note.strength, decay: decay, attack: 0.004)
            }
            var dice = Dice(UInt64(note.pitch)), felt = Biquad.lowPass(700)
            for i in 0 ..< min(n, 1400) { out[i] += felt.process(dice.noise()) * note.strength * 0.1 * Float(exp(-Double(i) / 260)) }
            let release = min(n, Int(0.5 * rate))
            for i in 0 ..< release { out[n - 1 - i] *= Float(i) / Float(release) }
            return out
        case .strings:
            let n = Int((note.length + 0.8) * rate), attack = min(1.1, note.length * 0.4)
            var out = [Float](repeating: 0, count: n)
            // Five players, never quite together.
            for player in 0 ..< 5 {
                let detune = pow(2, (Double(player) - 2) * 5.5 / 1200), wobble = 4.6 + Double(player) * 0.23
                var phase = Double(player) * 0.37
                for i in 0 ..< n {
                    let t = Double(i) / rate
                    phase += f * detune * (1 + 0.0028 * sin(2 * .pi * wobble * t + Double(player))) / rate
                    phase -= phase.rounded(.down)
                    out[i] += Float(phase * 2 - 1)
                }
            }
            var filter = Biquad.lowPass(min(f * 3.4, 2600), q: 0.6), second = Biquad.lowPass(min(f * 5, 3400))
            for i in 0 ..< n {
                let t = Double(i) / rate, rise = min(1, t / attack), fall = min(1, max(0, (note.length + 0.8 - t) / 0.8))
                out[i] = second.process(filter.process(out[i])) * Float(rise * rise * (3 - 2 * rise) * fall) * note.strength * 0.1
            }
            return out
        case .bass:
            let n = Int((note.length + 0.4) * rate)
            var out = [Float](repeating: 0, count: n)
            for (k, g) in [(1.0, 0.6), (2.0, 0.22), (3.0, 0.07)] { add(&out, frequency: f * k, gain: Float(g) * note.strength * 0.55, decay: 5 / k, attack: 0.18) }
            let release = min(n, Int(0.4 * rate))
            for i in 0 ..< release { out[n - 1 - i] *= Float(i) / Float(release) }
            return out
        case .pulse:
            let n = Int(0.3 * rate)
            var out = [Float](repeating: 0, count: n)
            add(&out, frequency: f, gain: note.strength * 0.8, decay: 0.09, attack: 0.006)
            add(&out, frequency: f * 2.01, gain: note.strength * 0.2, decay: 0.04, attack: 0.003)
            return out
        }
    }

    /// A decaying sine from a rotating pair of numbers, which costs four multiplies a sample.
    private static func add(_ out: inout [Float], frequency: Double, gain: Float, decay: Double, attack: Double) {
        let w = 2 * .pi * frequency / Audio.rate, fade = exp(-1 / (decay * Audio.rate))
        let c = cos(w) * fade, s = sin(w) * fade
        var x = 1.0, y = 0.0
        let ramp = max(1, Int(attack * Audio.rate))
        for i in out.indices {
            let nx = x * c - y * s
            y = x * s + y * c
            x = nx
            out[i] += Float(y) * gain * (i < ramp ? Float(i) / Float(ramp) : 1)
        }
    }
}
