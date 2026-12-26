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
    public enum Voice: String, Hashable, CaseIterable, Sendable {
        case piano, strings, bass, pulse
        /// Players who only come in when there is reason to: a line in the violins, a flute, horns, a harp, and drums.
        case line, wind, horn, harp, drum
    }

    public var voice: Voice
    public var time: Double
    public var length: Double
    /// MIDI note number.
    public var pitch: Int
    public var strength: Float
}

public enum Score {
    /// Writes the notes. One short idea is stated, answered, taken higher and brought home over a harmony of four bars;
    /// each setting changes only what it says, so the same tune can be heard slow, bright or frightened.
    public static func compose(_ s: ScoreSettings, seconds: Double) -> [Note] {
        // Separate dice, so that more notes underneath do not change the tune on top.
        var key = Dice(s.seed &+ 991), tune = Dice(s.seed &+ 47), under = Dice(s.seed &+ 313), hand = Dice(s.seed &+ 7)
        let beat = 60 / min(max(s.tempo, 40), 180), bar = beat * 4
        let isMinor = s.minor >= 0.5
        let root = 45 + Int(key.next() * 6)
        let scale = isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]
        let progressions = isMinor ? [[0, 5, 2, 6], [0, 3, 5, 4], [0, 6, 5, 4]] : [[0, 4, 5, 3], [0, 5, 3, 4], [0, 2, 3, 4]]
        let harmony = progressions[Int(key.next() * 2.999)]
        func degree(_ d: Int, octave: Int = 0) -> Int {
            root + scale[((d % 7) + 7) % 7] + 12 * (octave + Int((Double(d) / 7).rounded(.down)))
        }

        // The idea: when its notes fall, and which way it walks.
        let rhythm = [[0, 1.5, 2, 4], [0, 1, 2, 4], [0, 3, 4, 6], [0, 2, 3, 4, 6]][Int(tune.next() * 3.999)]
        let walk = [[0, 1, 2, 1, 0], [0, 2, 1, -1, 0], [2, 1, 0, 1, 2], [0, -1, 1, 3, 2]][Int(tune.next() * 3.999)]

        var notes: [Note] = [], time = 0.0, index = 0
        var held = [degree(0, octave: 1), degree(2, octave: 1), degree(4, octave: 1)]
        func add(_ voice: Note.Voice, _ t: Double, _ length: Double, _ pitch: Int, _ strength: Float) {
            guard (24 ... 96).contains(pitch), length > 0.02 else { return }
            notes.append(Note(voice: voice, time: max(0, t), length: length, pitch: pitch, strength: strength))
        }
        let bars = max(1, Int((seconds / bar).rounded(.up)))
        while time < seconds - 0.5 {
            let chord = harmony[index % 4], tones = [chord, chord + 2, chord + 4], isLast = time + bar * 1.5 > seconds
            let length = min(isLast ? bar * 1.6 : bar, seconds - time)
            // The shape of the whole: it opens quietly, is fullest two thirds of the way, and lets go.
            let through = Double(index) / Double(max(bars - 1, 1)), arc = Float(sin(min(1, pow(through, 0.8)) * .pi))
            let isRepeat = index >= 4 && !isLast, phrase = index / 4

            // Strings hold the chord, each player moving as little as possible to reach the next one.
            held = held.map { from in
                tones.flatMap { t in (0 ... 2).map { degree(t, octave: $0) } }.filter { abs($0 - from) <= 7 }.min { abs($0 - from) < abs($1 - from) } ?? from
            }
            if Set(held).count < 3 { held = tones.map { degree($0, octave: 1) } }
            for (i, pitch) in held.enumerated() { add(.strings, time, length * 1.04, pitch, (0.24 + 0.12 * arc) - Float(i) * 0.02) }
            if s.tension > 0.45, index % 2 == 1 || s.tension > 0.75 {
                // A second above the root that will not settle.
                add(.strings, time + beat, length - beat, degree(chord, octave: 2) + 1, Float(s.tension) * 0.2)
            }
            add(.bass, time, length, degree(chord, octave: -1), 0.42 + 0.14 * arc)
            if s.tension > 0.3, !isLast {
                for k in 0 ..< 8 { add(.pulse, time + Double(k) * beat / 2, beat * 0.35, degree(0, octave: -1), Float(s.tension) * (k.isMultiple(of: 2) ? 0.34 : 0.2)) }
                if s.tension > 0.6 { add(.drum, time, bar, degree(0, octave: -1), Float(s.tension) * (0.25 + 0.2 * arc)) }
            }
            // Broken chord underneath, as busy as density asks.
            let steps = s.density > 0.7 ? 8 : s.density > 0.35 ? 4 : 2
            for k in 0 ..< steps {
                let wants = under.next(), push = hand.next(), weight = under.pick(0.18 ... 0.27)
                guard !isLast, wants < Float(0.45 + s.density * 0.55) else { continue }
                let pitch = degree(tones[k % 3], octave: 1 + (k / 3) % 2)
                add(.piano, time + Double(k) * bar / Double(steps) + Double(push) * 0.012, beat * 2.2, pitch, weight + 0.05 * arc)
                if isRepeat, s.density > 0.5, k.isMultiple(of: 2) { add(.harp, time + Double(k) * bar / Double(steps), beat * 2, pitch + 12, 0.16 + 0.1 * arc) }
            }
            // The idea on top. Bars 1 and 3 say it, bar 2 answers a step away, bar 4 breathes.
            let place = index % 4
            if isLast {
                add(.piano, time, beat * 4, degree(7, octave: 1), 0.42)
                if s.density > 0.2 { add(.line, time, length, degree(7, octave: 1), 0.2) }
            } else if place != 3 || s.density > 0.8 {
                let lift = phrase % 2 == 1 && place == 2 ? 2 : 0, top = tones.map { $0 + 7 }.min { abs($0 - 8 - lift) < abs($1 - 8 - lift) }!
                let share = 0.5 + s.density * 0.6
                for (k, at) in rhythm.enumerated() where at < 4 {
                    let chance = tune.next(), late = hand.next(), weight = tune.pick(0.40 ... 0.55)
                    guard k == 0 || Double(chance) < share else { continue }
                    let step = place == 1 ? -walk[k] : walk[k], to = (k + 1 < rhythm.count ? min(rhythm[k + 1], 4) : 4) - at
                    let pitch = degree(min(max(top + step + lift, 4), 14), octave: 1)
                    add(.piano, time + at * beat + Double(late) * 0.015, beat * max(to, 1) * 1.4, pitch, weight + 0.08 * arc)
                    // The second time round it is not alone.
                    if isRepeat { add(phrase % 2 == 1 ? .line : .wind, time + at * beat, beat * to, phrase % 2 == 1 ? pitch : min(pitch + 12, 93), 0.2 + 0.18 * arc) }
                }
            }
            if isRepeat, arc > 0.75 { for t in tones.prefix(2) { add(.horn, time, length, degree(t), 0.14 + 0.16 * arc) } }
            time += bar
            index += 1
            if isLast { break }
        }
        return notes.filter { $0.time < seconds }
    }

    public static func frequency(_ pitch: Int) -> Double { 440 * pow(2, Double(pitch - 69) / 12) }

    /// Plays a piece of the settings' own making. With an orchestra real players do it; without one, synthesised ones.
    public static func render(_ s: ScoreSettings, seconds: Double, orchestra: Orchestra? = nil) -> Audio { render(compose(s, seconds: seconds), seconds: seconds, orchestra: orchestra) }

    public static func render(_ notes: [Note], seconds: Double, orchestra: Orchestra? = nil) -> Audio {
        // Those who sit further back are heard more through the room.
        var near = Audio(seconds: seconds), far = near
        for (i, note) in notes.enumerated() {
            if let orchestra { orchestra.play(note, seed: UInt64(i), near: &near, far: &far) } else {
                let pan = note.voice == .piano ? Double(note.pitch - 62) / 40 : note.voice == .strings ? Double(note.pitch % 5) / 5 - 0.4 : 0
                near.add(Audio(mono: play(note), pan: pan), at: note.time)
            }
        }
        var out: Audio
        if orchestra == nil { out = Room.hall.apply(near) } else {
            out = Room(seconds: 1.9, size: 1.7, brightness: 0.55, wet: 0.2).apply(near)
            out.add(Room(seconds: 2.4, size: 2.1, brightness: 0.45, wet: 0.42).apply(far), at: 0)
            out = mastered(out)
        }
        // Fade the last second and a half so a cue never stops dead.
        let fade = min(out.count, Int(1.5 * Audio.rate))
        for i in 0 ..< fade {
            let g = Float(i) / Float(fade), j = out.count - 1 - i
            out.left[j] *= g
            out.right[j] *= g
        }
        // Players are asked for a loudness, so that a mixing desk finds every piece where it left the last one.
        if orchestra != nil { return Loudness.normalized(out, to: -19.5, ceiling: -6) }
        let peak = out.peak
        return peak > 0.01 ? out.scaled(0.5 / peak) : out
    }

    /// The last pass: rumble out, a little air in, and the loudest moments held by a slow hand so the quiet ones can come up.
    private static func mastered(_ audio: Audio) -> Audio {
        var out = audio
        var low = (Biquad.highPass(32), Biquad.highPass(32)), air = (Biquad.highPass(7000, q: 0.5), Biquad.highPass(7000, q: 0.5))
        let loud = max(audio.peak, 1e-4), knee = loud * 0.35
        var envelope: Float = 0
        let rise = Float(1 - exp(-1 / (0.02 * Audio.rate))), fall = Float(1 - exp(-1 / (0.35 * Audio.rate)))
        for i in 0 ..< out.count {
            var l = low.0.process(out.left[i]), r = low.1.process(out.right[i])
            l += air.0.process(l) * 0.25
            r += air.1.process(r) * 0.25
            let level = max(abs(l), abs(r))
            envelope += (level - envelope) * (level > envelope ? rise : fall)
            // Above the knee every two decibels become one.
            let g = envelope > knee ? (knee / envelope).squareRoot() : 1
            out.left[i] = l * g
            out.right[i] = r * g
        }
        return out
    }

    static func play(_ note: Note) -> [Float] {
        let f = frequency(note.pitch), rate = Audio.rate
        switch note.voice {
        case .piano, .harp:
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
        case .strings, .line, .wind, .horn:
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
        case .pulse, .drum:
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

// MARK: The game's own tune

public extension Score {
    static let themeLength = 52.0

    /// "Roll Credits": a waltz for an empty cinema. Piano alone, then the house fills up.
    static let theme: [Note] = {
        let beat = 60.0 / 92, bar = beat * 3
        var notes: [Note] = []
        func add(_ voice: Note.Voice, _ barIndex: Int, _ at: Double, _ length: Double, _ pitch: Int, _ strength: Float) {
            notes.append(Note(voice: voice, time: 0.2 + Double(barIndex) * bar + at * beat, length: length * beat, pitch: pitch, strength: strength))
        }
        // D minor, B flat, F, C; G minor, D minor, A, A.
        let chords: [(bass: Int, tones: [Int])] = [(38, [57, 62, 65]), (34, [58, 62, 65]), (41, [57, 60, 65]), (36, [55, 60, 64]), (31, [58, 62, 67]), (38, [57, 62, 65]), (33, [57, 61, 64]), (33, [55, 61, 64])]
        // Two bars to a line: pitch, beat, length.
        let melody: [[(Int, Double, Double)]] = [
            [(69, 0, 2), (65, 2, 1)], [(70, 0, 2), (69, 2, 1)], [(72, 0, 2), (69, 2, 1)], [(67, 0, 3)],
            [(70, 0, 1), (69, 1, 1), (67, 2, 1)], [(69, 0, 2), (65, 2, 1)], [(64, 0, 2), (67, 2, 1)], [(73, 0, 2.6)],
        ]
        let rise: [[(Int, Double, Double)]] = [
            [(74, 0, 2), (69, 2, 1)], [(74, 0, 1), (72, 1, 1), (70, 2, 1)], [(77, 0, 2), (72, 2, 1)], [(76, 0, 2), (72, 2, 1)],
            [(74, 0, 1), (75, 1, 1), (74, 2, 1)], [(77, 0, 2), (74, 2, 1)], [(76, 0, 1), (74, 1, 1), (73, 2, 1)], [(76, 0, 1.6), (69, 2, 1)],
        ]
        for i in 0 ..< 24 {
            let chord = chords[i % 8], round = i / 8, swell: Float = round == 0 ? 0 : round == 1 ? 0.6 : 1
            // Left hand: low on one, two soft ones after it.
            add(.piano, i, 0, 2.8, chord.bass + 12, 0.3 + 0.08 * swell)
            for k in 1 ... 2 { for t in chord.tones.prefix(2) { add(.piano, i, Double(k) + 0.01 * Double(t % 3), 0.9, t, 0.15 + 0.04 * swell) } }
            for (p, at, length) in round == 1 ? rise[i % 8] : melody[i % 8] {
                add(.piano, i, at, length * 1.2, p, 0.44 + 0.08 * swell)
                if round == 1 { add(.wind, i, at, length, p, 0.24) }
                if round == 2 { add(.line, i, at, length * 1.02, p, 0.4); add(.line, i, at, length * 1.02, p + 12, 0.24) }
            }
            if round > 0 {
                add(.bass, i, 0, 3, chord.bass, 0.3 + 0.12 * swell)
                for t in chord.tones { add(.strings, i, 0, 3.06, t, 0.16 + 0.12 * swell) }
            }
            if round == 2 {
                for (k, t) in (chord.tones + [chord.tones[0] + 12, chord.tones[1] + 12, chord.tones[2] + 12]).enumerated() { add(.harp, i, Double(k) * 0.5, 1.4, t, 0.22) }
                for t in chord.tones.prefix(2) { add(.horn, i, 0, 3, t - 12, 0.2) }
            }
        }
        // The door closes on D.
        for t in [38, 50, 57, 62, 65] { add(t < 45 ? .bass : .strings, 24, 0, 6, t, 0.26) }
        add(.piano, 24, 0, 6, 62, 0.34)
        add(.piano, 24, 0.5, 5, 69, 0.28)
        add(.piano, 24, 1, 5, 74, 0.26)
        return notes
    }()
}

// MARK: The end of a job

public extension Score {
    /// Two bars when a job on the set is over: the tune of the game comes home, or it stays in the air for the next take.
    static func close(isGood: Bool) -> [Note] {
        func note(_ voice: Note.Voice, _ time: Double, _ length: Double, _ pitch: Int, _ strength: Float) -> Note { Note(voice: voice, time: time, length: length, pitch: pitch, strength: strength) }
        guard isGood else {
            return [note(.piano, 0.05, 1.4, 57, 0.32), note(.piano, 0.55, 1.4, 61, 0.28), note(.piano, 1.05, 2.4, 64, 0.26), note(.strings, 0.9, 2.4, 45, 0.18), note(.strings, 0.9, 2.4, 57, 0.16)]
        }
        // D major, where the waltz never got to.
        var notes = [note(.bass, 0.95, 3, 38, 0.36), note(.horn, 0.95, 2.8, 50, 0.24), note(.line, 0.95, 3, 78, 0.34), note(.piano, 0.05, 0.6, 69, 0.44), note(.piano, 0.35, 0.6, 73, 0.44), note(.piano, 0.65, 0.6, 76, 0.46), note(.piano, 0.95, 3, 78, 0.5)]
        for pitch in [50, 57, 62, 66] { notes.append(note(.strings, 0.95, 3, pitch, 0.28)) }
        for (i, pitch) in [62, 66, 69, 74, 78, 81].enumerated() { notes.append(note(.harp, 0.95 + Double(i) * 0.09, 1.8, pitch, 0.24)) }
        return notes
    }
}
