import Foundation

/// The four faders of a film mix, in dB, and how far music ducks under a voice.
public struct MixSettings: Codable, Hashable, Sendable {
    public var voices: Double
    public var room: Double
    public var foley: Double
    public var music: Double
    public var duck: Double

    public init(voices: Double = 0, room: Double = 0, foley: Double = 0, music: Double = -9, duck: Double = 6) {
        self.voices = voices
        self.room = room
        self.foley = foley
        self.music = music
        self.duck = duck
    }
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
        /// How far the voices stand above the music, in dB. Nil when there is no music or no voice.
        public var voiceOverMusic: Double? { voices > -80 && music > -80 ? voices - music : nil }
    }

    /// Mixes to a finished programme at film-for-phone loudness, and says how the balance came out.
    public func mix(_ s: MixSettings, target: Double = -16) -> (audio: Audio, report: Report) {
        let voices = stem(.voices).scaled(Decibel.gain(s.voices)), room = stem(.room).scaled(Decibel.gain(s.room)), foley = stem(.foley).scaled(Decibel.gain(s.foley))
        var music = stem(.music).scaled(Decibel.gain(s.music))
        // Side chain: a slow envelope of the voices turns the music down.
        let floor = Decibel.gain(-s.duck)
        var envelope: Float = 0
        var under = Audio(left: [], right: [])
        let rise = Float(1 - exp(-1 / (0.05 * Audio.rate))), fall = Float(1 - exp(-1 / (0.6 * Audio.rate)))
        for i in 0 ..< music.count {
            let level = min(1, max(abs(voices.left[i]), abs(voices.right[i])) * 14)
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
        if under.duration < 1 { under = music }
        var out = voices
        for part in [room, foley, music] { out.add(part, at: 0) }
        let finished = Loudness.normalized(out, to: target)
        return (finished, Report(loudness: Loudness.integrated(finished), voices: Loudness.integrated(voices), music: Loudness.integrated(under), peak: Decibel.level(Double(finished.peak))))
    }
}
