import Foundation

/// Recorded instruments: a few notes of each, stretched a little to reach the notes in between.
public struct Orchestra: Sendable {
    /// One recorded note.
    struct Zone: Sendable {
        var pitch: Double
        /// How hard it was played, 0 to 1.
        var strength: Float
        /// Evens the takes out, so that the same strength is equally loud from anybody.
        var gain: Float
        var samples: [Int16]
        var rate: Double
        /// Where the note speaks, and the stretch a held note goes round in.
        var start: Double
        var loop: ClosedRange<Double>?
    }

    struct Section: Sendable {
        var zones: [Zone]
        var release: Double
    }

    /// The list of recordings, as `Content/sounds/orchestra.json` keeps it.
    package struct Listing: Decodable {
        package struct Zone: Decodable {
            package var file: String
            package var pitch: Double
            package var strength: Float
            package var gain: Float
            package var start: Double
            package var loop: [Double]?
        }

        package var release: Double
        package var zones: [Zone]
    }

    var sections: [String: Section] = [:]

    /// Opens every recording in a listing. Nil when one is missing, because half an orchestra is worse than none.
    public init?(listing: Data, read: (String) -> Recording?) {
        guard let parts = try? JSONDecoder().decode([String: Listing].self, from: listing), !parts.isEmpty else { return nil }
        for (name, part) in parts {
            var zones: [Zone] = []
            for zone in part.zones {
                guard let sound = read(zone.file), !sound.left.isEmpty else { return nil }
                let samples = sound.left.map { Int16(min(max($0, -1), 1) * 32767) }
                zones.append(Zone(pitch: zone.pitch, strength: zone.strength, gain: zone.gain, samples: samples, rate: sound.rate, start: zone.start, loop: zone.loop.flatMap { $0.count == 2 && $0[0] < $0[1] ? $0[0] ... $0[1] : nil }))
            }
            guard !zones.isEmpty else { return nil }
            sections[name] = Section(zones: zones, release: part.release)
        }
    }

    /// One note. `attack` softens the start for a section that creeps in; `detune` is in cents.
    package func play(_ name: String, pitch: Double, strength: Float, seconds: Double, attack: Double = 0, release: Double? = nil, detune: Double = 0, skip: Double = 0) -> [Float] {
        guard let section = sections[name] else { return [] }
        // The nearest pitch wins; between two of the same, the one played about as hard.
        let zone = section.zones.min { a, b in
            func distance(_ z: Zone) -> Double { abs(z.pitch - pitch) + Double(abs(z.strength - min(1, strength * 1.3))) * 1.5 }
            return distance(a) < distance(b)
        }!
        let step = pow(2, (pitch - zone.pitch + detune / 100) / 12) * zone.rate / Audio.rate
        let tail = release ?? section.release, count = Int((seconds + tail) * Audio.rate), last = Double(zone.samples.count - 3)
        let loop = zone.loop.map { ($0.lowerBound * zone.rate, min($0.upperBound * zone.rate, last)) }
        // A soft note is a duller note, not only a quieter one.
        var felt = Biquad.lowPass(min(18000, 1800 + Double(strength) * 15000), q: 0.6)
        let level = zone.gain * strength
        var out: [Float] = [], place = (zone.start + skip) * zone.rate
        out.reserveCapacity(count)
        zone.samples.withUnsafeBufferPointer { samples in
            func read(_ p: Double) -> Float {
                // Four-point Hermite, so a stretched note keeps its top.
                let i = Int(p), f = Float(p - Double(i))
                guard i >= 1, i + 2 < samples.count else { return i >= 0 && i < samples.count ? Float(samples[i]) : 0 }
                let a = Float(samples[i - 1]), b = Float(samples[i]), c = Float(samples[i + 1]), d = Float(samples[i + 2])
                let k1 = (c - a) * 0.5, k2 = a - 2.5 * b + 2 * c - 0.5 * d, k3 = (d - a) * 0.5 + (b - c) * 1.5
                return ((k3 * f + k2) * f + k1) * f + b
            }
            for i in 0 ..< count {
                if let loop, place >= loop.1 { place -= loop.1 - loop.0 }
                if place >= last { break }
                var x = read(place)
                // The end of the loop melts into what comes before its beginning, so the join is not heard.
                if let loop {
                    let blend = min(0.15 * zone.rate, (loop.1 - loop.0) * 0.4, loop.0), left = loop.1 - place
                    if left < blend {
                        let u = Float(left / blend)
                        x = x * u.squareRoot() + read(place - (loop.1 - loop.0)) * (1 - u).squareRoot()
                    }
                }
                let t = Double(i) / Audio.rate
                var g = attack > 0 ? min(1, t / attack) : min(1, t / 0.002)
                g = g * g * (3 - 2 * g)
                if t > seconds { let u = max(0, 1 - (t - seconds) / tail); g *= u * u }
                out.append(felt.process(x / 32767) * Float(g) * level)
                place += step
            }
        }
        return out
    }
}

extension Orchestra {
    /// Seats a note with the players who have it, and gives it to them.
    func play(_ note: Note, seed: UInt64, near: inout Audio, far: inout Audio) {
        var dice = Dice(seed &+ 5)
        let pitch = Double(note.pitch), late = Double(dice.next()) * 0.018

        /// A section is many people: two takes a hair apart, one towards each side.
        func section(_ name: String, seat: Double, strength: Float, attack: Double, release: Double = 0.55) {
            for side in [-1.0, 1.0] {
                let sound = play(name, pitch: pitch, strength: strength, seconds: note.length, attack: min(attack, note.length * 0.4), release: release, detune: side * 3.5, skip: side > 0 ? 0.021 : 0)
                far.add(Audio(mono: sound, pan: seat + side * 0.28), at: note.time + late + (side > 0 ? 0.011 : 0), gain: 0.78)
            }
        }
        func solo(_ name: String, seat: Double, strength: Float, isFar: Bool = true, release: Double? = nil, attack: Double = 0) {
            let sound = Audio(mono: play(name, pitch: pitch, strength: strength, seconds: note.length, attack: attack, release: release), pan: seat)
            if isFar { far.add(sound, at: note.time + late) } else { near.add(sound, at: note.time) }
        }
        switch note.voice {
        case .piano: solo("piano", seat: (pitch - 62) / 70, strength: note.strength * 1.5, isFar: false, release: 0.6)
        case .harp: solo("harp", seat: -0.55, strength: note.strength * 1.3)
        case .strings:
            if note.pitch >= 64 { section("violins", seat: -0.35, strength: note.strength, attack: 0.5) } else if note.pitch >= 55 { section("violas", seat: 0.2, strength: note.strength, attack: 0.5) } else { section("celli", seat: 0.4, strength: note.strength, attack: 0.5) }
        case .line: section("violins", seat: -0.35, strength: note.strength * 1.5, attack: 0.09, release: 0.35)
        case .wind: solo(note.pitch >= 67 ? "flute" : "clarinet", seat: note.pitch >= 67 ? -0.1 : 0.12, strength: note.strength * 1.3, release: 0.25, attack: 0.04)
        case .horn: solo("horn", seat: -0.3, strength: note.strength, release: 0.4, attack: 0.12)
        case .bass:
            section("basses", seat: 0.45, strength: note.strength, attack: 0.18)
            far.add(Audio(mono: play("celli", pitch: pitch + 12, strength: note.strength * 0.6, seconds: note.length, attack: 0.2), pan: 0.4), at: note.time + late, gain: 0.5)
        case .pulse: solo("celliPizz", seat: 0.35, strength: note.strength)
        case .drum: solo("timpani", seat: 0.1, strength: note.strength)
        }
    }
}

/// Sound as it came out of a file, at whatever rate it was recorded.
public struct Recording: Sendable {
    public var left: [Float]
    public var right: [Float]
    public var rate: Double

    public init(left: [Float], right: [Float], rate: Double) {
        self.left = left
        self.right = right
        self.rate = rate
    }
}
