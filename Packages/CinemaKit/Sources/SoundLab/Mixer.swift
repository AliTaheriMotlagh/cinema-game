import Foundation

/// The four faders of a film mix, in dB, and how far music ducks under a voice.
public struct MixSettings: Codable, Hashable, Sendable {
    public var voices: Double
    public var room: Double
    public var foley: Double
    public var music: Double
    public var duck: Double
    /// Tracks that are switched off, by the names of their stems. Nil in films from before there was a switch.
    public var muted: Set<String>?

    public init(voices: Double = 0, room: Double = 0, foley: Double = 0, music: Double = -9, duck: Double = 6, muted: Set<String>? = nil) {
        self.voices = voices
        self.room = room
        self.foley = foley
        self.music = music
        self.duck = duck
        self.muted = muted
    }

    /// The fader of a track, in dB.
    public subscript(_ stem: Reel.Stem) -> Double {
        get {
            switch stem {
            case .voices: voices
            case .room: room
            case .foley: foley
            case .music: music
            }
        }
        set {
            switch stem {
            case .voices: voices = newValue
            case .room: room = newValue
            case .foley: foley = newValue
            case .music: music = newValue
            }
        }
    }

    public func isMuted(_ stem: Reel.Stem) -> Bool { muted?.contains(stem.rawValue) ?? false }

    public mutating func mute(_ stem: Reel.Stem, _ isOff: Bool) {
        var now = muted ?? []
        if isOff { now.insert(stem.rawValue) } else { now.remove(stem.rawValue) }
        muted = now.isEmpty ? nil : now
    }

    /// What a track is multiplied by on its way into the mix.
    public func gain(_ stem: Reel.Stem) -> Float { isMuted(stem) ? 0 : Decibel.gain(self[stem]) }
}

/// Placed sounds on their way to one soundtrack.
public struct Reel: Sendable {
    public enum Stem: String, CaseIterable, Sendable { case voices, room, foley, music }

    public struct Clip: Sendable {
        public var stem: Stem
        public var time: Double
        public var audio: Audio
        public var gain: Float
    }

    public private(set) var clips: [Clip] = []
    public var duration: Double

    public init(duration: Double) { self.duration = duration }

    public mutating func place(_ audio: Audio, on stem: Stem, at time: Double, gain: Double = 0) {
        clips.append(Clip(stem: stem, time: time, audio: audio, gain: Decibel.gain(gain)))
    }

    public func stem(_ stem: Stem) -> Audio {
        var out = Audio(seconds: duration)
        for clip in clips where clip.stem == stem { out.add(clip.audio, at: clip.time, gain: clip.gain) }
        return out
    }

    public struct Report: Hashable, Sendable {
        public var loudness: Double
        public var voices: Double
        /// The music under the words. Where nobody speaks it may be as loud as it likes.
        public var music: Double
        public var peak: Double
        public var room: Double
        /// What brought the mix to its loudness, in dB. Whoever plays the tracks one by one needs the same.
        public var lift: Double
        /// How far the voices stand above the music, in dB. Nil when there is no music or no voice.
        public var voiceOverMusic: Double? { voices > -80 && music > -80 ? voices - music : nil }
    }

    /// Mixes to a finished programme at film-for-phone loudness, and says how the balance came out.
    public func mix(_ s: MixSettings, target: Double = -16) -> (audio: Audio, report: Report) {
        Self.mix(Dictionary(uniqueKeysWithValues: Stem.allCases.map { ($0, stem($0)) }), s, target: target)
    }

    /// The same from tracks that are finished already.
    public static func mix(_ stems: [Stem: Audio], _ s: MixSettings, target: Double = -16) -> (audio: Audio, report: Report) {
        func track(_ stem: Stem) -> Audio { (stems[stem] ?? Audio(left: [], right: [])).scaled(s.gain(stem)) }
        let voices = track(.voices), room = track(.room), foley = track(.foley)
        let (music, under) = stepBack(track(.music), under: voices, by: s.duck)
        var out = voices
        for part in [room, foley, music] { out.add(part, at: 0) }
        let finished = Loudness.normalized(out, to: target), now = Loudness.integrated(out)
        // Nothing holds the peaks of single tracks, so they stay a little lower where the mix has high ones.
        let lift = now > -80 ? min(target - now, 24, 2 - Decibel.level(Double(out.peak))) : 0
        return (finished, Report(
            loudness: Loudness.integrated(finished), voices: Loudness.integrated(voices), music: Loudness.integrated(under), peak: Decibel.level(Double(finished.peak)), room: Loudness.integrated(room), lift: lift
        ))
    }

    /// Side chain: a slow envelope of the voices turns the music down. Returns the music, and what is left of it under the words.
    public static func stepBack(_ music: Audio, under voices: Audio, by duck: Double) -> (music: Audio, under: Audio) {
        var music = music
        let floor = Decibel.gain(-duck)
        var envelope: Float = 0
        var under = Audio(left: [], right: [])
        let rise = Float(1 - exp(-1 / (0.05 * Audio.rate))), fall = Float(1 - exp(-1 / (0.6 * Audio.rate)))
        for i in 0 ..< music.count {
            let voice = i < voices.count ? max(abs(voices.left[i]), abs(voices.right[i])) : 0
            let level = min(1, voice * 14)
            envelope += (level - envelope) * (level > envelope ? rise : fall)
            let g = 1 - (1 - floor) * envelope
            music.left[i] *= g
            music.right[i] *= g
            if envelope > 0.5 {
                under.left.append(music.left[i])
                under.right.append(music.right[i])
            }
        }
        // Less than a second of speech says nothing about a balance.
        return (music, under.duration < 1 ? music : under)
    }
}

/// How loud a sound is, fifty times a second: for drawing it, and for the needle of a meter.
public struct LevelMap: Hashable, Sendable {
    public static let rate = 50.0
    /// The loudest sample of each fiftieth of a second.
    public private(set) var peaks: [Float]

    public init(_ audio: Audio) {
        let step = Int(Audio.rate / Self.rate)
        peaks = stride(from: 0, to: audio.count, by: step).map { from in
            (from ..< min(from + step, audio.count)).reduce(Float(0)) { max($0, abs(audio.left[$1]), abs(audio.right[$1])) }
        }
    }

    public subscript(_ time: Double) -> Float {
        let i = Int(time * Self.rate)
        return peaks.indices.contains(i) ? peaks[i] : 0
    }

    /// The loudest moment between two times.
    public func peak(from: Double, to: Double) -> Float {
        let low = max(Int(from * Self.rate), 0), high = min(max(Int(to * Self.rate), low + 1), peaks.count)
        return low < high ? peaks[low ..< high].max() ?? 0 : 0
    }

    /// A needle falls more slowly than the sound does, so that an eye can follow it.
    public func needle(at time: Double) -> Double {
        var top = 0.0
        for back in 0 ..< 18 { top = max(top, Double(self[time - Double(back) / Self.rate]) * pow(0.86, Double(back))) }
        return Decibel.level(top)
    }
}
