import FilmScience
import Foundation

/// Sounds made by hand: steps, cloth, clicks and gusts, built from filtered noise and short resonances.
public enum Foley {
    public enum Surface: String, Codable, CaseIterable, Sendable {
        case wood, concrete, wet, sand

        public static func of(set: String) -> Surface {
            switch set.setFamily {
            case "alley": .wet
            case "desert": .sand
            case "stage", "cafe", "interview", "ward", "yard", "vault", "castle", "tower", "florist", "premiere": .concrete
            case "roof": .wet
            default: .wood
            }
        }
    }

    private static func burst(_ seconds: Double, attack: Double, decay: Double, seed: UInt64, filter: Biquad, gain: Float) -> [Float] {
        var dice = Dice(seed), f = filter
        return (0 ..< Int(seconds * Audio.rate)).map { i in
            let t = Double(i) / Audio.rate
            return f.process(dice.noise()) * Float(min(1, t / attack) * exp(-t / decay)) * gain
        }
    }

    private static func ring(_ seconds: Double, _ partials: [(frequency: Double, decay: Double, gain: Double)]) -> [Float] {
        (0 ..< Int(seconds * Audio.rate)).map { i in
            let t = Double(i) / Audio.rate
            var level = 0.0
            for p in partials { level += sin(2 * .pi * p.frequency * t) * exp(-t / p.decay) * p.gain }
            return Float(level * min(1, t / 0.0006))
        }
    }

    static func sum(_ parts: [(sound: [Float], at: Double)]) -> [Float] {
        var out = [Float](repeating: 0, count: parts.map { Int($0.at * Audio.rate) + $0.sound.count }.max() ?? 0)
        for p in parts {
            let start = Int(p.at * Audio.rate)
            for i in p.sound.indices { out[start + i] += p.sound[i] }
        }
        return out
    }

    /// Heel, then sole. Every seed is a slightly different step.
    public static func footstep(_ surface: Surface, seed: UInt64) -> Audio {
        var dice = Dice(seed &+ 77)
        let pitch = Double(dice.pick(0.9 ... 1.12)), hard = dice.pick(0.8 ... 1.1), roll = Double(dice.pick(0.07 ... 0.11))
        var parts: [(sound: [Float], at: Double)]
        switch surface {
        case .wood:
            parts = [(ring(0.22, [(96 * pitch, 0.05, 0.5), (182 * pitch, 0.035, 0.3), (410 * pitch, 0.016, 0.16)]), 0),
                     (burst(0.06, attack: 0.0006, decay: 0.009, seed: seed, filter: .bandPass(1700 * pitch, q: 0.8), gain: 0.8 * hard), 0),
                     (burst(0.09, attack: 0.004, decay: 0.02, seed: seed &+ 1, filter: .bandPass(900 * pitch, q: 0.7), gain: 0.32), roll)]
        case .concrete, .wet:
            parts = [(ring(0.12, [(120 * pitch, 0.02, 0.3), (240 * pitch, 0.014, 0.2)]), 0),
                     (burst(0.06, attack: 0.0004, decay: 0.007, seed: seed, filter: .bandPass(2600 * pitch, q: 0.7), gain: 0.9 * hard), 0),
                     (burst(0.12, attack: 0.006, decay: 0.028, seed: seed &+ 1, filter: .bandPass(3200 * pitch, q: 0.6), gain: 0.22), roll)]
            if surface == .wet {
                parts.append((burst(0.28, attack: 0.008, decay: 0.05, seed: seed &+ 2, filter: .bandPass(4300 * pitch, q: 0.9), gain: 0.4), 0.012))
                parts.append((ring(0.09, [(1250 * pitch, 0.012, 0.06), (1900 * pitch, 0.009, 0.05)]), 0.05 + roll * 0.4))
            }
        case .sand:
            parts = [(ring(0.1, [(78 * pitch, 0.03, 0.28)]), 0), (burst(0.3, attack: 0.018, decay: 0.055, seed: seed, filter: .bandPass(2300 * pitch, q: 0.5), gain: 0.5 * hard), 0),
                     (burst(0.26, attack: 0.03, decay: 0.05, seed: seed &+ 1, filter: .bandPass(3400 * pitch, q: 0.5), gain: 0.3), roll)]
        }
        return Audio(mono: sum(parts).map { $0 * 0.42 })
    }

    /// Two sticks of a slate meeting.
    public static func clap(seed: UInt64 = 1) -> Audio {
        Room.stage.apply(Audio(mono: sum([
            (ring(0.16, [(760, 0.016, 0.5), (1430, 0.011, 0.4), (2210, 0.008, 0.25)]), 0),
            (burst(0.05, attack: 0.0003, decay: 0.005, seed: seed, filter: .bandPass(3100, q: 0.6), gain: 1.4), 0),
        ]).map { $0 * 0.6 }), tail: 0.8)
    }

    /// The bell of a studio. One long ring: nobody moves. Two short ones: everybody may breathe again.
    public static func bell(isLong: Bool) -> Audio {
        let rings: [ClosedRange<Double>] = isLong ? [0 ... 1.7] : [0 ... 0.36, 0.62 ... 0.98]
        let count = Int(((rings.last?.upperBound ?? 0) + 1) * Audio.rate)
        var dice = Dice(9), blows = [Float](repeating: 0, count: count), out = blows
        for ring in rings {
            var t = ring.lowerBound
            while t < ring.upperBound {
                blows[Int(t * Audio.rate)] = dice.pick(0.75 ... 1.05)
                t += 0.046 + Double(dice.pick(-0.003 ... 0.003))
            }
        }
        // A steel bowl under a small hammer: a few tones that have nothing to do with each other.
        let tones: [(frequency: Double, decay: Double, gain: Double)] = [(890, 0.42, 0.35), (1810, 0.4, 0.8), (2960, 0.28, 0.6), (4370, 0.16, 0.4), (5930, 0.1, 0.25)]
        for tone in tones {
            let w: Double = 2 * .pi * tone.frequency / Audio.rate, r: Double = exp(-1 / (tone.decay * Audio.rate))
            let a = Float(2 * r * cos(w)), b = Float(r * r), g = Float(tone.gain * sin(w))
            var y1: Float = 0, y2: Float = 0
            for i in 0 ..< count {
                let y = blows[i] * g + a * y1 - b * y2
                (y2, y1) = (y1, y)
                out[i] += y
            }
        }
        return Room.hall.apply(Audio(mono: out.map { $0 * 0.16 }), tail: 0.8)
    }

    /// Tape comes off its roll in many small steps.
    public static func tape(seed: UInt64 = 1) -> Audio {
        var dice = Dice(seed &+ 31), parts: [(sound: [Float], at: Double)] = [], t = 0.0
        while t < 0.55 {
            parts.append((burst(0.03, attack: 0.0006, decay: 0.006, seed: UInt64(dice.next() * 9999), filter: .bandPass(1900 + t * 2600, q: 0.7), gain: dice.pick(0.35 ... 0.8)), t))
            t += Double(dice.pick(0.008 ... 0.024))
        }
        return Audio(mono: sum(parts).map { $0 * 0.6 })
    }

    /// A puff on a powdered cheek.
    public static func powder(seed: UInt64 = 1) -> Audio {
        Audio(mono: sum((0 ..< 3).map { i in (burst(0.12, attack: 0.012, decay: 0.022, seed: seed &+ UInt64(i), filter: .bandPass(1500, q: 0.4), gain: 0.35), Double(i) * 0.15) }))
    }

    /// Something heavy goes up, or down again on a studio floor.
    public static func load(isUp: Bool, seed: UInt64 = 1) -> Audio {
        let cloth = burst(0.22, attack: 0.03, decay: 0.06, seed: seed, filter: .bandPass(700, q: 0.5), gain: 0.3)
        guard !isUp else { return Audio(mono: sum([(cloth, 0), (ring(0.06, [(1450, 0.01, 0.12), (2300, 0.007, 0.08)]), 0.05)])) }
        return Audio(mono: sum([(ring(0.3, [(68, 0.06, 0.6), (131, 0.035, 0.3)]), 0), (burst(0.05, attack: 0.0006, decay: 0.01, seed: seed, filter: .bandPass(1300, q: 0.6), gain: 0.6), 0), (cloth, 0.02)]))
    }

    /// Somebody builds the next set: a few blows on a nail in timber, the last one the hardest.
    public static func hammer(seed: UInt64 = 1) -> Audio {
        var dice = Dice(seed &+ 53), parts: [(sound: [Float], at: Double)] = [], t = 0.0
        let blows = 3 + Int(dice.next() * 3)
        for i in 0 ..< blows {
            let force = Double(dice.pick(0.55 ... 0.8)) + (i == blows - 1 ? 0.25 : 0), nail = 2300 + 160 * Double(i)
            parts.append((ring(0.16, [(210, 0.03, 0.5 * force), (430, 0.018, 0.3 * force), (nail, 0.012, 0.16 * force)]), t))
            parts.append((burst(0.03, attack: 0.0004, decay: 0.005, seed: seed &+ UInt64(i), filter: .bandPass(1900, q: 0.6), gain: Float(force) * 0.7), t))
            t += 0.36 + Double(dice.pick(-0.03 ... 0.05))
        }
        return Room.hall.apply(Audio(mono: sum(parts).map { $0 * 0.6 }), tail: 1)
    }

    /// A lamp on its stand hits the floor: the pole, the housing, and then all the glass.
    public static func crash(seed: UInt64 = 1) -> Audio {
        var dice = Dice(seed &+ 71)
        var parts: [(sound: [Float], at: Double)] = [
            (ring(0.5, [(96, 0.07, 0.9), (173, 0.05, 0.5)]), 0),
            (ring(1.1, [(412, 0.24, 0.34), (1130, 0.2, 0.2), (2270, 0.13, 0.12)]), 0.004),
            (burst(0.12, attack: 0.0005, decay: 0.03, seed: seed, filter: .bandPass(1400, q: 0.5), gain: 0.9), 0),
            (burst(0.5, attack: 0.001, decay: 0.12, seed: seed &+ 1, filter: .highPass(3600), gain: 0.5), 0.03),
            (ring(0.6, [(388, 0.12, 0.2), (960, 0.09, 0.12)]), 0.31),
        ]
        for i in 0 ..< 14 {
            // Splinters jump, and each of them has a note of its own.
            let at = 0.06 + Double(i) * 0.045 + Double(dice.pick(0 ... 0.04)), note = Double(dice.pick(3200 ... 7800)), force = 0.2 * exp(-Double(i) * 0.16)
            parts.append((ring(0.12, [(note, 0.022, force), (note * 1.47, 0.014, force * 0.5)]), at))
        }
        return Room.hall.apply(Audio(mono: sum(parts).map { $0 * 0.55 }), tail: 1.4)
    }

    /// A small telephone: four quick tones up and down, twice. It is a tune of our own.
    public static func mobile() -> Audio {
        let tones: [Double] = [1568, 1976, 1760, 2349]
        var parts: [(sound: [Float], at: Double)] = []
        for i in 0 ..< 8 {
            let note: Double = tones[i % 4], at = Double(i) * 0.13 + (i > 3 ? 0.28 : 0)
            parts.append((ring(0.24, [(note, 0.07, 0.34), (note * 2.01, 0.03, 0.1)]), at))
        }
        return Audio(mono: sum(parts))
    }

    /// A few bars out of a small loudspeaker: a bass that walks, and a tune over it. It is a tune of our own.
    public static func tune() -> Audio {
        let tune: [Double] = [523, 659, 784, 659, 880, 784, 659, 587], bass: [Double] = [262, 330, 349, 392]
        var parts: [(sound: [Float], at: Double)] = []
        for (i, note) in tune.enumerated() {
            let at = Double(i) * 0.38 + (i.isMultiple(of: 2) ? 0 : 0.05)
            parts.append((ring(0.5, [(note, 0.16, 0.16), (note * 2, 0.09, 0.07), (note * 3.01, 0.05, 0.03)]), at))
        }
        for (i, note) in bass.enumerated() { parts.append((ring(0.6, [(note, 0.2, 0.16), (note * 2, 0.08, 0.05)]), Double(i) * 0.76)) }
        return Audio(mono: sum(parts))
    }

    /// An editor's cut: a soft mechanical tick.
    public static func cut() -> Audio {
        Audio(mono: sum([(ring(0.07, [(1900, 0.006, 0.3), (3100, 0.004, 0.2)]), 0), (burst(0.03, attack: 0.0004, decay: 0.004, seed: 5, filter: .highPass(2500), gain: 0.35), 0.028)]))
    }

    /// A stills camera: the mirror goes up, and comes down again.
    public static func shutter() -> Audio {
        Audio(mono: sum([
            (ring(0.05, [(620, 0.008, 0.35), (1480, 0.005, 0.25)]), 0), (burst(0.04, attack: 0.0004, decay: 0.006, seed: 8, filter: .bandPass(2700, q: 0.7), gain: 0.9), 0),
            (ring(0.06, [(480, 0.01, 0.3), (1190, 0.006, 0.2)]), 0.085), (burst(0.05, attack: 0.0005, decay: 0.009, seed: 9, filter: .bandPass(1900, q: 0.7), gain: 0.7), 0.085),
        ]).map { $0 * 0.7 })
    }

    /// Wind machine: a gust that swells and dies.
    public static func gust(seconds: Double = 2.4, seed: UInt64 = 3) -> Audio {
        let n = Int(seconds * Audio.rate)
        var dice = Dice(seed), l1: Float = 0, l2: Float = 0, r1: Float = 0
        var out = Audio(seconds: seconds)
        for i in 0 ..< n {
            let t = Double(i) / Double(n), swell = Float(pow(sin(t * .pi), 1.5)), k = 0.012 + 0.06 * swell
            l1 += (dice.noise() - l1) * k
            l2 += (l1 - l2) * k * 2
            r1 += (dice.noise() - r1) * k
            out.left[i] = (l2 * 0.7 + l1 * 0.6) * swell * 1.6
            out.right[i] = (l2 * 0.7 + r1 * 0.6) * swell * 1.6
        }
        return out
    }

    /// A propeller aeroplane on its way somewhere else, over the best line of the scene.
    public static func plane(seconds: Double = 4.5, seed: UInt64 = 5) -> Audio {
        let n = Int(seconds * Audio.rate)
        var dice = Dice(seed), low: Float = 0, air: Float = 0, phase = 0.0
        var out = Audio(seconds: seconds)
        for i in 0 ..< n {
            let t = Double(i) / Double(n), swell = Float(pow(sin(t * .pi), 1.3))
            // It drops in pitch as it passes.
            phase += (118 - 26 * (0.5 + 0.5 * tanh((t - 0.5) * 5))) / Audio.rate
            var hum: Double = 0
            for k in 1 ... 7 { hum += sin(phase * Double(k) * 2 * .pi + Double(k * k)) / Double(k) }
            let beat = 0.75 + 0.25 * sin(phase * 0.031 * 2 * .pi * 3)
            low += (dice.noise() - low) * 0.03
            air += (low - air) * 0.2
            let x = (Float(hum * beat) * 0.16 + air * 1.1) * swell * 0.55, side = Float(0.5 + 0.35 * tanh((t - 0.5) * 4))
            out.left[i] = x * (1.1 - side)
            out.right[i] = x * (0.1 + side)
        }
        return out
    }

    /// One voice in a crowd that is glad: a long “ah” or “ee” that goes up and comes down again.
    static func shout(_ note: Double, seconds: Double, isOpen: Bool, seed: UInt64) -> [Float] {
        var dice = Dice(seed), phase = 0.0
        var throat = (Biquad.bandPass(isOpen ? 780 : 360, q: 3.2), Biquad.bandPass(isOpen ? 1250 : 2250, q: 5), Biquad.bandPass(2900, q: 5))
        return (0 ..< Int(seconds * Audio.rate)).map { i in
            let t = Double(i) / Audio.rate, way = t / seconds
            let up: Double = 0.24 * sin(Double.pi * pow(way, 0.7)), tremble: Double = 0.012 * sin(2 * Double.pi * 5.7 * t + note)
            phase += note * (0.86 + up + tremble) / Audio.rate
            // Breath and folds together: nobody shouts like a flute.
            let source = Float(2 * (phase - phase.rounded(.down)) - 1) * 0.6 + dice.noise() * 0.22
            let voice = throat.0.process(source) * 1.0 + throat.1.process(source) * 0.7 + throat.2.process(source) * 0.25
            return voice * Float(min(1, t / 0.07) * min(1, (seconds - t) / 0.3))
        }
    }

    /// Many people behind a rope who have waited for this: voices, hands, and somebody who can whistle.
    public static func cheer(seconds: Double = 6.5, seed: UInt64 = 1) -> Audio {
        var dice = Dice(seed &+ 91), out = Audio(seconds: seconds + 0.6)
        for _ in 0 ..< 34 {
            let isHigh = dice.next() > 0.42, note = Double(isHigh ? dice.pick(300 ... 560) : dice.pick(150 ... 290)), long = Double(dice.pick(0.7 ... 2.1))
            let begin = pow(Double(dice.next()), 1.6) * max(0.1, seconds - long - 0.6)
            out.add(Audio(mono: shout(note, seconds: long, isOpen: dice.next() > 0.3, seed: UInt64(dice.next() * 99999)), pan: Double(dice.pick(-0.95 ... 0.95))), at: begin, gain: dice.pick(0.05 ... 0.17))
        }
        for _ in 0 ..< 26 {
            // Nobody claps quite like the one beside them.
            let pace = Double(dice.pick(0.19 ... 0.31)), pitch = Double(dice.pick(900 ... 2100)), loud = dice.pick(0.05 ... 0.16), side = Double(dice.pick(-0.95 ... 0.95))
            let hands = Audio(mono: burst(0.05, attack: 0.0006, decay: 0.008, seed: UInt64(dice.next() * 99999), filter: .bandPass(pitch, q: 0.9), gain: 1), pan: side)
            var t = Double(dice.pick(0 ... 0.9)), end = seconds * Double(dice.pick(0.6 ... 1))
            end = max(end, t + 1)
            while t < end {
                out.add(hands, at: t, gain: loud * dice.pick(0.7 ... 1.1) * Float(min(1, (end - t) / 1.2)))
                t += pace * Double(dice.pick(0.93 ... 1.07))
            }
        }
        for at in [0.9, 3.1] where seconds > 4 {
            var phase = 0.0
            let whistle = (0 ..< Int(0.55 * Audio.rate)).map { i -> Float in
                let t = Double(i) / Audio.rate
                let up: Double = sin(Double.pi * min(1, t / 0.42)), edge: Double = min(1, t / 0.03) * min(1, (0.55 - t) / 0.12)
                phase += (1750 + 900 * up) / Audio.rate
                return Float(sin(2 * Double.pi * phase) * edge * 0.03)
            }
            out.add(Audio(mono: whistle, pan: at > 2 ? 0.6 : -0.5), at: at, gain: 1)
        }
        // It swells, and it dies down.
        let n = out.left.count
        for i in 0 ..< n {
            let t = Double(i) / Audio.rate, level = Float(min(1, t / 0.35) * min(1, (seconds + 0.6 - t) / 2.2))
            out.left[i] *= level
            out.right[i] *= level
        }
        return Room(seconds: 0.9, size: 1.7, brightness: 0.5, wet: 0.16).apply(out)
    }

    /// The breath before a line.
    public static func breath() -> Audio {
        Audio(mono: burst(0.4, attack: 0.14, decay: 0.09, seed: 21, filter: .bandPass(1700, q: 0.5), gain: 0.25))
    }

    /// Dolly wheels on track.
    public static func track() -> Audio {
        Audio(mono: sum([(burst(0.7, attack: 0.2, decay: 0.2, seed: 4, filter: .bandPass(240, q: 0.8), gain: 0.9), 0), (ring(0.2, [(330, 0.03, 0.05)]), 0.3)]))
    }

    /// Water leaving the way of a shoe.
    static func splash(seed: UInt64) -> Audio {
        Audio(mono: burst(0.28, attack: 0.008, decay: 0.05, seed: seed, filter: .bandPass(4300, q: 0.9), gain: 0.16))
    }

    /// Stand-ins for the recorded effects.
    static func made(_ effect: SoundKit.Effect) -> Audio {
        switch effect {
        case .telephone:
            let bell = ring(1.6, [(1330, 0.5, 0.22), (1660, 0.45, 0.2), (2710, 0.2, 0.08)])
            return Audio(mono: sum((0 ..< 14).map { (bell.map { $0 * 0.16 }, Double($0) * 0.05) }))
        case .thunder: return Audio(mono: burst(3, attack: 0.03, decay: 0.8, seed: 61, filter: .lowPass(180), gain: 2))
        case .shutter: return shutter()
        case .plane: return plane()
        case .fire: return Audio(mono: burst(2, attack: 0.3, decay: 0.9, seed: 62, filter: .bandPass(900, q: 0.4), gain: 0.3))
        case .applause: return Audio(mono: burst(2.6, attack: 0.3, decay: 0.9, seed: 63, filter: .bandPass(1900, q: 0.4), gain: 0.4))
        case .radio: return Audio(mono: burst(0.25, attack: 0.01, decay: 0.2, seed: 64, filter: .bandPass(2100, q: 0.8), gain: 0.2))
        case .page1, .page2, .page3, .page4, .page5, .letter, .splice: return Audio(mono: burst(0.3, attack: 0.05, decay: 0.07, seed: 65, filter: .bandPass(3400, q: 0.5), gain: 0.25))
        case .generator, .fridge: return Audio(mono: ring(2, [(50, 1.2, 0.2), (100, 1.2, 0.1)]))
        case .stamp, .door, .powercut, .creak: return thump()
        case .tick, .switch, .register: return cut()
        }
    }

    public static func thump() -> Audio { Audio(mono: ring(0.5, [(52, 0.12, 0.76), (88, 0.07, 0.33)])) }

    public static func named(_ name: String, surface: Surface = .wood, seed: UInt64 = 1) -> Audio {
        switch name {
        case "clap": clap(seed: seed)
        case "cut", "hold": cut()
        case "shutter": shutter()
        case "gust": gust(seed: seed)
        case "plane": plane(seed: seed)
        case "breath": breath()
        case "howl": Ambience.howl(seed: seed + 6)
        case "cheer": cheer(seed: seed)
        case "track": track()
        case "step": footstep(surface, seed: seed)
        default: thump()
        }
    }
}

/// The sound of a place when nobody speaks. Never silence.
public enum Ambience {
    /// `isBare` leaves out the air and the wind, where a recording has them already.
    public static func bed(set: String, isNight: Bool, seconds: Double = 24, isBare: Bool = false) -> Audio {
        let n = Int(seconds * Audio.rate)
        var out = Audio(seconds: seconds)
        func pour(_ filterL: Biquad, _ filterR: Biquad, gain: Float, seed: UInt64, swing: Double = 0, period: Double = 9) {
            guard !isBare else { return }
            var l = filterL, r = filterR, dice = Dice(seed)
            for i in 0 ..< n {
                let t = Double(i) / Audio.rate
                let g = swing == 0 ? gain : gain * Float(1 + swing * (sin(2 * .pi * t / period) * 0.6 + sin(2 * .pi * t / period * 2.37 + 1) * 0.4))
                out.left[i] += l.process(dice.noise()) * g
                out.right[i] += r.process(dice.noise()) * g
            }
        }
        func hum(_ frequency: Double, gain: Double) {
            for i in 0 ..< n {
                let t = Double(i) / Audio.rate, s = Float((sin(2 * .pi * frequency * t) + 0.4 * sin(4 * .pi * frequency * t) + 0.15 * sin(6 * .pi * frequency * t)) * gain)
                out.left[i] += s
                out.right[i] += s
            }
        }
        func sprinkle(every: Double, seed: UInt64, _ make: (inout Dice) -> (Audio, Float)) {
            var dice = Dice(seed), t = Double(dice.next()) * every
            while t < seconds - 1 {
                let (sound, gain) = make(&dice)
                out.add(sound, at: t, gain: gain)
                t += every * Double(dice.pick(0.4 ... 1.8))
            }
        }
        func rain(_ gain: Float) {
            pour(.bandPass(3800, q: 0.35), .bandPass(4100, q: 0.35), gain: 0.05 * gain, seed: 41, swing: 0.15, period: 13)
            pour(.lowPass(420), .lowPass(400), gain: 0.05 * gain, seed: 42)
            sprinkle(every: 0.09, seed: 43) { dice in (drop(dice.pick(900 ... 2600), seed: UInt64(dice.next() * 9999)), dice.pick(0.02 ... 0.09) * gain) }
        }
        switch set {
        case "office":
            pour(.lowPass(170), .lowPass(160), gain: 0.05, seed: 1)
            hum(50, gain: 0.0024)
            rain(0.55)
            sprinkle(every: 9, seed: 5) { dice in (car(seconds: 4.5, seed: UInt64(dice.next() * 999)), dice.pick(0.12 ... 0.26)) }
        case "living", "bureau", "parlour":
            pour(.lowPass(260), .lowPass(240), gain: 0.032, seed: 11)
            for i in stride(from: 0.0, to: seconds - 0.2, by: 1) { out.add(tick(Int(i).isMultiple(of: 2)), at: i, gain: 0.07) }
            sprinkle(every: 2.8, seed: 14) { dice in (bird(seed: UInt64(dice.next() * 9999)), dice.pick(0.014 ... 0.04)) }
        case "alley":
            pour(.lowPass(140), .lowPass(150), gain: 0.09, seed: 21, swing: 0.2, period: 17)
            pour(.bandPass(620, q: 0.5), .bandPass(560, q: 0.5), gain: 0.009, seed: 22)
            hum(100, gain: 0.0022)
            sprinkle(every: 0.9, seed: 23) { dice in (drop(dice.pick(700 ... 1900), seed: UInt64(dice.next() * 9999)), dice.pick(0.08 ... 0.25)) }
            sprinkle(every: 11, seed: 24) { dice in (car(seconds: 5, seed: UInt64(dice.next() * 999)), dice.pick(0.18 ... 0.34)) }
            out = Room(seconds: 1.6, size: 1.6, brightness: 0.4, wet: 0.2).apply(out)
        case "desert":
            pour(.bandPass(330, q: 0.5), .bandPass(300, q: 0.5), gain: 0.05, seed: 31, swing: 0.65, period: 8.3)
            pour(.bandPass(1250, q: 1.4), .bandPass(1120, q: 1.4), gain: 0.011, seed: 32, swing: 0.9, period: 5.9)
            if isNight { sprinkle(every: 0.7, seed: 33) { dice in (cricket(seed: UInt64(dice.next() * 99)), dice.pick(0.012 ... 0.03)) } }
        case "cafe":
            pour(.lowPass(230), .lowPass(210), gain: 0.035, seed: 61)
            hum(100, gain: 0.0011)
            if isNight, !isBare { rain(0.4) }
            sprinkle(every: isNight ? 5.5 : 3.2, seed: 62) { dice in (cup(dice.pick(2100 ... 3600)), dice.pick(0.03 ... 0.09)) }
            sprinkle(every: 12, seed: 63) { dice in (car(seconds: 4.5, seed: UInt64(dice.next() * 999)), dice.pick(0.08 ... 0.18)) }
        case "interview":
            // No window: a lamp, a clock, and a building round it that never sleeps.
            pour(.lowPass(120), .lowPass(110), gain: 0.06, seed: 71)
            hum(100, gain: 0.0026)
            for i in stride(from: 0.0, to: seconds - 0.2, by: 1) { out.add(tick(Int(i).isMultiple(of: 2)), at: i, gain: 0.045) }
        case "ward":
            pour(.lowPass(180), .lowPass(170), gain: 0.05, seed: 81, swing: 0.1, period: 15)
            hum(100, gain: 0.0018)
            for i in stride(from: 0.4, to: seconds - 0.3, by: 1.35) { out.add(beep(), at: i, gain: 0.008) }
            out = Room(seconds: 1.4, size: 1.3, brightness: 0.5, wet: 0.25).apply(out)
        case "cinema":
            pour(.lowPass(190), .lowPass(180), gain: 0.032, seed: 121)
            // Behind a small window somebody turns a film through a machine, eighteen pictures in a second.
            for i in stride(from: 0.0, to: seconds - 0.2, by: 1.0 / 18) { out.add(tick(Int(i * 18 + 0.5).isMultiple(of: 2)), at: i, gain: 0.006) }
            // And in the dark everybody eats seeds.
            sprinkle(every: 1.5, seed: 122) { dice in (tick(dice.next() > 0.5), dice.pick(0.012 ... 0.045)) }
        case "vault":
            pour(.lowPass(140), .lowPass(150), gain: 0.07, seed: 131, swing: 0.3, period: 17)
            // There is a lake down here. Water falls into it from the vault, now near and now far away.
            sprinkle(every: 2.1, seed: 132) { dice in (drop(dice.pick(700 ... 1500), seed: UInt64(dice.next() * 9999)), dice.pick(0.012 ... 0.06)) }
            out = Room(seconds: 2.6, size: 1.8, brightness: 0.45, wet: 0.35).apply(out)
        case "castle":
            // The wind is at the tall window, and it finds every crack.
            pour(.lowPass(130), .lowPass(140), gain: 0.075, seed: 141, swing: 0.45, period: 19)
            pour(.bandPass(640, q: 5), .bandPass(590, q: 5), gain: 0.02, seed: 142, swing: 0.95, period: 7.9)
            // And in the hills round it somebody makes music. Only at night, of course.
            if isNight { sprinkle(every: 6.5, seed: 143) { dice in (howl(seed: UInt64(dice.next() * 9999)), dice.pick(0.02 ... 0.055)) } }
            out = Room(seconds: 2.8, size: 1.9, brightness: 0.35, wet: 0.3).apply(out)
        case "tower":
            // The storm moves away over the hills. In here the machines have been switched off, and their copper still hums and ticks.
            rain(0.30)
            pour(.lowPass(120), .lowPass(130), gain: 0.07, seed: 161, swing: 0.5, period: 15)
            hum(60, gain: 0.0030)
            sprinkle(every: 3.6, seed: 162) { dice in (spark(seed: UInt64(dice.next() * 9999)), dice.pick(0.012 ... 0.04)) }
            sprinkle(every: 13, seed: 163) { dice in (Foley.made(.thunder), dice.pick(0.05 ... 0.12)) }
            out = Room(seconds: 1.9, size: 1.6, brightness: 0.45, wet: 0.25).apply(out)
        case "premiere":
            // A few hundred people on a warm night in April, and motors behind them. Everybody talks, and nobody can be understood.
            pour(.lowPass(170), .lowPass(160), gain: 0.06, seed: 171, swing: 0.25, period: 15)
            pour(.bandPass(480, q: 0.8), .bandPass(540, q: 0.8), gain: 0.028, seed: 172, swing: 0.5, period: 4.3)
            pour(.bandPass(1150, q: 0.9), .bandPass(1040, q: 0.9), gain: 0.012, seed: 173, swing: 0.6, period: 2.9)
            sprinkle(every: 0.55, seed: 174) { dice in
                let note = Double(dice.next() > 0.5 ? dice.pick(190 ... 330) : dice.pick(105 ... 170)), long = Double(dice.pick(0.16 ... 0.5)), seed = UInt64(dice.next() * 9999)
                return (Audio(mono: Foley.shout(note, seconds: long, isOpen: seed.isMultiple(of: 2), seed: seed), pan: Double(seed % 180) / 100 - 0.9), dice.pick(0.012 ... 0.035))
            }
            sprinkle(every: 7, seed: 175) { dice in (car(seconds: 4.5, seed: UInt64(dice.next() * 999)), dice.pick(0.05 ... 0.12)) }
            sprinkle(every: 4.5, seed: 176) { dice in (Foley.shutter(), dice.pick(0.02 ... 0.05)) }
        case "florist":
            // A street of 1931 by day: motors that one hears one by one, sparrows, and the town behind them.
            pour(.lowPass(170), .lowPass(160), gain: 0.065, seed: 151, swing: 0.3, period: 13)
            pour(.bandPass(700, q: 0.5), .bandPass(640, q: 0.5), gain: 0.011, seed: 152, swing: 0.4, period: 7.1)
            sprinkle(every: 5.5, seed: 153) { dice in (car(seconds: 5, seed: UInt64(dice.next() * 999)), dice.pick(0.07 ... 0.18)) }
            if !isNight { sprinkle(every: 1.9, seed: 154) { dice in (bird(seed: UInt64(dice.next() * 9999)), dice.pick(0.012 ... 0.035)) } }
        case "yard":
            pour(.bandPass(420, q: 0.5), .bandPass(380, q: 0.5), gain: 0.022, seed: 91, swing: 0.5, period: 9.1)
            pour(.lowPass(150), .lowPass(140), gain: 0.035, seed: 92)
            sprinkle(every: 1.3, seed: 93) { dice in (drop(dice.pick(800 ... 1700), seed: UInt64(dice.next() * 9999)), dice.pick(0.02 ... 0.07)) }
            if !isNight { sprinkle(every: 2.2, seed: 94) { dice in (bird(seed: UInt64(dice.next() * 9999)), dice.pick(0.02 ... 0.05)) } }
        case "school":
            pour(.lowPass(210), .lowPass(200), gain: 0.03, seed: 101)
            // Old radiators knock.
            sprinkle(every: 6, seed: 102) { dice in (cup(dice.pick(420 ... 700)), dice.pick(0.03 ... 0.07)) }
            if isNight { sprinkle(every: 13, seed: 103) { dice in (car(seconds: 4.5, seed: UInt64(dice.next() * 999)), dice.pick(0.06 ... 0.14)) } } else { sprinkle(every: 2.6, seed: 104) { dice in (bird(seed: UInt64(dice.next() * 9999)), dice.pick(0.012 ... 0.035)) } }
        case "roof":
            pour(.lowPass(130), .lowPass(140), gain: 0.1, seed: 111, swing: 0.2, period: 19)
            pour(.bandPass(520, q: 0.5), .bandPass(470, q: 0.5), gain: 0.03, seed: 112, swing: 0.7, period: 7.3)
            hum(100, gain: 0.003)
            sprinkle(every: 7, seed: 113) { dice in (car(seconds: 6, seed: UInt64(dice.next() * 999)), dice.pick(0.05 ... 0.12)) }
        default:
            pour(.lowPass(200), .lowPass(190), gain: 0.04, seed: 51)
            hum(60, gain: 0.0018)
        }
        return out
    }

    /// Two pieces of china that touch, or iron when it is low.
    private static func cup(_ frequency: Float) -> Audio {
        let f = Double(frequency)
        let samples = (0 ..< Int(0.35 * Audio.rate)).map { i -> Float in
            let t = Double(i) / Audio.rate, attack: Double = min(1, t / 0.0006)
            let low: Double = sin(2 * .pi * f * t) * exp(-t / 0.05), high: Double = sin(2 * .pi * f * 2.71 * t) * exp(-t / 0.022) * 0.5
            return Float((low + high) * attack)
        }
        return Audio(mono: samples, pan: f.truncatingRemainder(dividingBy: 1.7) - 0.85)
    }

    /// A machine behind a door that counts somebody's heart.
    private static func beep() -> Audio {
        let samples = (0 ..< Int(0.12 * Audio.rate)).map { i -> Float in
            let t = Double(i) / Audio.rate, shape: Double = min(1, t / 0.004) * min(1, (0.12 - t) / 0.01)
            return Float(sin(2 * .pi * 880 * t) * shape)
        }
        return Audio(mono: samples, pan: -0.5)
    }

    /// What is left in a machine finds its way out: a handful of tiny cracks, each quicker than the last.
    private static func spark(seed: UInt64) -> Audio {
        var dice = Dice(seed), out = Audio(seconds: 0.5), t = 0.01, gap = 0.07
        while t < 0.42 {
            let f = Double(dice.pick(2600 ... 6400)), loud = dice.pick(0.35 ... 1)
            let samples = (0 ..< Int(0.012 * Audio.rate)).map { i -> Float in
                let s = Double(i) / Audio.rate
                return (Float(sin(2 * .pi * f * s)) * 0.5 + dice.noise()) * Float(exp(-s / 0.0016)) * loud
            }
            out.add(Audio(mono: samples, pan: Double(seed % 160) / 100 - 0.8), at: t, gain: 1)
            t += gap * Double(dice.pick(0.5 ... 1.5))
            gap *= 0.86
        }
        return out
    }

    private static func drop(_ frequency: Float, seed: UInt64) -> Audio {
        let f = Double(frequency)
        let samples = (0 ..< Int(0.09 * Audio.rate)).map { i -> Float in
            let t = Double(i) / Audio.rate
            let tone: Double = sin(2 * .pi * f * t * (1 + t * 5)), shape: Double = exp(-t / 0.014) * min(1, t / 0.0008)
            return Float(tone * shape)
        }
        return Audio(mono: samples, pan: Double(seed % 200) / 100 - 1)
    }

    private static func car(seconds: Double, seed: UInt64) -> Audio {
        var dice = Dice(seed), low = Biquad.lowPass(480), body = Biquad.lowPass(150)
        let n = Int(seconds * Audio.rate)
        var out = Audio(seconds: seconds)
        for i in 0 ..< n {
            let t = Double(i) / Double(n), x = dice.noise(), swell = Float(exp(-pow((t - 0.5) / 0.2, 2)))
            let s = (low.process(x) * 0.5 + body.process(x) * 1.6) * swell
            out.left[i] = s * Float(1.2 - t)
            out.right[i] = s * Float(0.2 + t)
        }
        return out
    }

    static func tick(_ isTick: Bool) -> Audio {
        let f = isTick ? 2300.0 : 1850
        let samples = (0 ..< Int(0.05 * Audio.rate)).map { i -> Float in
            let t = Double(i) / Audio.rate, turn: Double = 2 * .pi * f * t
            let tone: Double = sin(turn) + 0.5 * sin(turn * 1.71)
            return Float(tone * exp(-t / 0.004))
        }
        return Room.living.apply(Audio(mono: samples, pan: -0.5), tail: 0.3)
    }

    private static func bird(seed: UInt64) -> Audio {
        var dice = Dice(seed)
        let notes = 2 + Int(dice.next() * 4), base = Double(dice.pick(2700 ... 4300))
        var samples: [Float] = []
        for _ in 0 ..< notes {
            let f = base * Double(dice.pick(0.85 ... 1.25)), bend = Double(dice.pick(-0.25 ... 0.3)), length = Double(dice.pick(0.05 ... 0.12))
            samples += (0 ..< Int(length * Audio.rate)).map { i in
                let t = Double(i) / Audio.rate, u = t / length
                return Float(sin(2 * .pi * f * t * (1 + bend * u)) * pow(sin(u * .pi), 1.3))
            }
            samples += [Float](repeating: 0, count: Int(Double(dice.pick(0.02 ... 0.09)) * Audio.rate))
        }
        return Room(seconds: 0.7, size: 1.5, brightness: 0.6, wet: 0.3).apply(Audio(mono: samples, pan: Double(dice.noise()) * 0.8), tail: 0.5)
    }

    /// A wolf far away. It climbs to its note, stays there as long as the breath lasts, and lets go of it. A second one answers a little higher or lower,
    /// never on the same note: that is how three of them sound like twenty.
    static func howl(seed: UInt64) -> Audio {
        var dice = Dice(seed)
        func one() -> Audio {
            let length = Double(dice.pick(2.0 ... 3.4)), base = Double(dice.pick(340 ... 520)), pan = Double(dice.noise()) * 0.8, rate = Double(dice.pick(4.2 ... 5.6)), fall = Double(dice.pick(0.62 ... 0.8))
            var turn = 0.0, breath = Biquad.bandPass(1100, q: 0.8)
            let samples = (0 ..< Int(length * Audio.rate)).map { i -> Float in
                let t = Double(i) / Audio.rate, u = t / length
                let climb: Double = u < 0.16 ? 0.62 + 0.38 * sin(u / 0.16 * .pi / 2) : 1, sink: Double = u > 0.62 ? 1 - (1 - fall) * pow((u - 0.62) / 0.38, 1.6) : 1
                let f: Double = base * climb * sink * (1 + 0.012 * sin(2 * .pi * rate * t) * min(1, u * 3))
                turn += 2 * .pi * f / Audio.rate
                let tone: Double = sin(turn) + 0.34 * sin(2 * turn) + 0.16 * sin(3 * turn) + 0.05 * sin(4 * turn)
                let shape: Double = min(1, u / 0.12) * pow(min(1, (1 - u) / 0.34), 1.3)
                return Float(tone * shape * 0.6) + breath.process(dice.noise()) * Float(shape * 0.10)
            }
            return Audio(mono: samples, pan: pan)
        }
        var out = one()
        if dice.next() > 0.35 { out.add(one(), at: Double(dice.pick(0.7 ... 1.6)), gain: 0.7) }
        return Room(seconds: 3.2, size: 1.9, brightness: 0.25, wet: 0.55).apply(out, tail: 1.4)
    }

    private static func cricket(seed: UInt64) -> Audio {
        let f = 4100.0 + Double(seed % 7) * 60
        return Audio(mono: (0 ..< Int(0.36 * Audio.rate)).map { i in
            let t = Double(i) / Audio.rate
            return Float(sin(2 * .pi * f * t) * max(0, sin(2 * .pi * 28 * t)) * sin(min(1, t / 0.36) * .pi))
        }, pan: Double(seed % 21) / 10 - 1)
    }
}
