import Foundation

/// Whose voice it is. Nobody was recorded for the game: these are invented voices, changed in the throat until each belongs
/// to somebody else.
public struct Timbre: Codable, Hashable, Sendable {
    /// Which of the voices in the file, and how much of each.
    public var english: [String: Float]
    public var persian: [String: Float]
    public var englishBuild: Build
    public var persianBuild: Build
    /// How fast somebody speaks, and how far the melody swings, 1 for as the voice does by itself.
    public var pace = 1.0
    public var range = 1.0

    public init(english: [String: Float], _ englishBuild: Build = Build(), persian: [String: Float], _ persianBuild: Build = Build(), pace: Double = 1, range: Double = 1) {
        (self.english, self.englishBuild, self.persian, self.persianBuild, self.pace, self.range) = (english, englishBuild, persian, persianBuild, pace, range)
    }
}

/// How a line is said, on top of who says it.
public struct Delivery: Codable, Hashable, Sendable {
    public var pace = 1.0
    /// Semitones up or down.
    public var pitch = 0.0
    /// How far the melody swings: 0 is a machine, 2 is a children's programme.
    public var range = 1.0
    /// Decibels. Force changes the colour of a voice as well as its loudness.
    public var force = 0.0
    /// Decibels of breath, and decibels an octave of edge.
    public var breath = 0.0
    public var edge = 0.0
    /// How rough the voice is, and how much it shakes, in semitones.
    public var grain = 0.0
    public var tremble = 0.0
    public var isWhispered = false
    /// 0 to 1. A smile shortens the mouth, and everybody hears it.
    public var smile = 0.0
    /// How long strong vowels are held, and how long the pauses are, 1 for as long as they come.
    public var drawl = 1.0
    public var rests = 1.0
    /// The words somebody leans on, counted from the first.
    public var strong: Set<Int> = []
    /// Another seed is another take.
    public var seed: UInt64 = 0

    public init(
        pace: Double = 1, pitch: Double = 0, range: Double = 1, force: Double = 0, breath: Double = 0, edge: Double = 0, grain: Double = 0, tremble: Double = 0, isWhispered: Bool = false, smile: Double = 0,
        drawl: Double = 1, rests: Double = 1, strong: Set<Int> = [], seed: UInt64 = 0
    ) {
        (self.pace, self.pitch, self.range, self.force, self.breath, self.edge, self.grain, self.tremble) = (pace, pitch, range, force, breath, edge, grain, tremble)
        (self.isWhispered, self.smile, self.drawl, self.rests, self.strong, self.seed) = (isWhispered, smile, drawl, rests, strong, seed)
    }
}

/// A line as somebody said it.
public struct Utterance: Sendable {
    public var samples: [Float] = []
    public var rate: Double
    /// Each written word: where it stands in the line, and when it is heard.
    public var words: [(range: Range<String.Index>, start: Double, end: Double)] = []
    /// Each sound: the form it gives the mouth, and when.
    public var sounds: [(sound: Sound, start: Double, end: Double)] = []
    /// Hz, or 0 where nothing is voiced, and decibels, `pace` times a second.
    public var pitch: [Float] = []
    public var strength: [Float] = []
    public var pace: Double
    public var duration: Double { Double(samples.count) / rate }
}

/// Says anything in English or Persian, on the device and without a connection. The same voices everywhere: they need no
/// system voice, and no system changes them.
public final class Speaker: Sendable {
    private struct Voice: Sendable {
        var network: SpeechNetwork, throat: Throat

        init(_ file: URL) throws {
            network = try SpeechNetwork(file)
            throat = Throat(network.config, scale: Int(Audio.rate) / network.config.sampleRate)
        }
    }

    /// Something that is loaded when it is needed for the first time.
    private final class Lazy<Value: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private let make: @Sendable () -> Value?
        private var made: Value??

        init(_ make: @escaping @Sendable () -> Value?) { self.make = make }

        var value: Value? {
            lock.withLock {
                if let made { return made }
                let new = make()
                made = .some(new)
                return new
            }
        }
    }

    private let english: Lazy<Voice>, persian: Lazy<Voice>
    private let englishReader: Lazy<EnglishReader>, persianReader: Lazy<PersianReader>
    let models = Models()

    /// - Parameter folder: Content/voices.
    public init(folder: URL) {
        english = Lazy { try? Voice(folder.appending(path: "en.voice")) }
        persian = Lazy { try? Voice(folder.appending(path: "fa.voice")) }
        let readsEnglish = Lazy { try? EnglishReader(words: folder.appending(path: "en.words"), letters: folder.appending(path: "en.letters")) }
        englishReader = readsEnglish
        persianReader = Lazy { try? PersianReader(folder.appending(path: "fa.reader"), words: folder.appending(path: "fa.words"), nouns: folder.appending(path: "fa.nouns")) { readsEnglish.value?.sounds(of: $0) ?? [] } }
    }

    /// The language a line is written in, by its letters.
    public static func language(of text: String) -> String { text.unicodeScalars.contains { (0x600 ... 0x6FF).contains($0.value) } ? "fa" : "en" }

    package func reading(of text: String, strong: Set<Int> = []) -> Reading? {
        Self.language(of: text) == "fa" ? persianReader.value?.read(text, strong: strong) : englishReader.value?.read(text, strong: strong)
    }

    /// Says a line, or returns nil when there is nothing to say in it.
    public func say(_ text: String, as timbre: Timbre, _ way: Delivery = Delivery()) -> Utterance? {
        guard let reading = reading(of: text, strong: way.strong), !reading.isEmpty else { return nil }
        let isPersian = Self.language(of: text) == "fa", names = isPersian ? timbre.persian : timbre.english
        // The third English voice lives in the Persian file.
        let isGuest = !isPersian && !names.keys.contains { english.value?.network.config.speakers.contains($0) == true }
        guard let voice = isPersian || isGuest ? persian.value : english.value else { return nil }
        let config = voice.network.config, frame = Double(config.hop) / Double(config.sampleRate)
        let mix = names.reduce(into: [Int: Float]()) { out, share in if let i = config.speakers.firstIndex(of: share.key) { out[i] = share.value } }

        var build = isPersian ? timbre.persianBuild : timbre.englishBuild
        build.edge += way.edge
        build.breath += way.breath
        build.grain = min(1, build.grain + way.grain)
        build.length *= 1 - 0.04 * way.smile
        // Without the cords there is little left down low.
        if way.isWhispered { build.edge += 2.5 }
        var out = Utterance(rate: Double(voice.throat.rate), pace: 1 / frame), heard = [Int: (Double, Double)]()
        for (n, breath) in reading.breaths(limit: 170).enumerated() {
            let acting = acting(breath, timbre, build, way, seed: way.seed &+ UInt64(n) &* 131, config)
            let score = voice.network.score(breath, voice: mix.isEmpty ? [0: 1] : mix, acting: acting)
            let samples = voice.throat.sing(score, build, seed: way.seed &+ UInt64(n), isWhispered: way.isWhispered)
            var time = out.duration
            for (sound, length) in zip(breath, score.lengths) {
                let end = time + Double(length) * frame
                out.sounds.append((sound, time, end))
                if let word = sound.word { heard[word] = (heard[word]?.0 ?? time, end) }
                time = end
            }
            out.pitch += zip(score.pitch, score.isVoiced).map { $1 && !way.isWhispered ? $0 : 0 }
            out.strength += score.strength.map { $0 * Float(config.energyScale) * 8.686 }
            out.samples += samples
        }
        // A word that slipped through between two others is heard where the one before it ends.
        var last = 0.0
        for (i, range) in reading.words.enumerated() {
            let (start, end) = heard[i] ?? (last, last)
            out.words.append((range, start, end))
            last = end
        }
        return out.samples.isEmpty ? nil : out
    }

    /// Turns the manner of a line into what happens to each of its sounds.
    private func acting(_ sounds: [Sound], _ timbre: Timbre, _ build: Build, _ way: Delivery, seed: UInt64, _ config: SpeechConfig) -> Acting {
        var acting = Acting()
        let pace = Float(timbre.pace * way.pace), leans = sounds.contains { $0.word.map(way.strong.contains) == true }
        var isAfter = false
        for sound in sounds {
            let isStrong = sound.word.map(way.strong.contains) == true
            var length = 1 / pace, lift = Float(way.pitch), force = Float(way.force)
            if sound.isPhone {
                if sound.isVowel, sound.stress == 1 { length *= Float(way.drawl) }
                if isStrong {
                    length *= sound.isVowel && sound.stress == 1 ? 1.32 : 1.1
                    lift += sound.stress == 1 ? 3.4 : 1
                    force += sound.stress == 1 ? 3.5 : 2
                } else if leans {
                    // What comes after the word that matters is said under one's breath.
                    lift -= isAfter ? 1.6 : 0.4
                    force -= isAfter ? 2 : 0.5
                }
            } else {
                length = Float(way.rests) / pace.squareRoot()
            }
            if isStrong { isAfter = true }
            acting.lengths.append(length)
            acting.lifts.append(lift)
            acting.forces.append(force)
        }
        acting.range = Float(timbre.range * way.range)
        acting.shift = Float(build.pitch)
        acting.tremble = Float(way.tremble)
        acting.seed = seed
        return acting
    }
}
