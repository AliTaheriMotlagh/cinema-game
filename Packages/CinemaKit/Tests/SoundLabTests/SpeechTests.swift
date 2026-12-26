import Foundation
import SoundLab
import Testing

@Suite("Voices") struct SpeechTests {
    static let folder = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content/voices").standardizedFileURL

    /// What the original engine makes of two short lines, with the same weights and the same breath.
    private struct Original: Decodable {
        struct Mark: Decodable {
            var symbol: String, stress: Int
            init(from decoder: Decoder) throws { var c = try decoder.unkeyedContainer(); symbol = try c.decode(String.self); stress = try c.decode(Int.self) }
        }

        var sounds: [Mark], voice: Int, lengths: [Int], pitch: [Float], voiced: [Int], strength: [Float], level: [Float], middle: [Float]
    }

    @Test("Both voices speak as they were taught, to the last digit that can be heard", arguments: ["fa", "en"])
    func original(language: String) throws {
        let listing = try JSONDecoder().decode([String: Original].self, from: Data(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "speech.json")))
        let original = try #require(listing[language]), network = try SpeechNetwork(Self.folder.appending(path: language + ".voice")), hop = network.config.hop
        var acting = Acting()
        acting.wander = 0
        let score = network.score(original.sounds.map { Sound($0.symbol, stress: $0.stress) }, voice: [original.voice: 1], acting: acting)
        #expect(score.lengths == original.lengths)
        #expect(zip(score.pitch, original.pitch).allSatisfy { abs($0 / $1 - 1) < 0.002 })
        #expect(score.isVoiced == original.voiced.map { $0 == 1 })
        #expect(zip(score.strength, original.strength).allSatisfy { abs($0 - $1) < 0.01 })
        let breath = (0 ..< score.pitch.count * hop).map { Float(sin((0.5 * Double($0) * Double($0)).truncatingRemainder(dividingBy: 2 * .pi))) }
        let wave = Throat(network.config).sing(score, Build(), seed: 0, noise: breath), middle = wave.count / 2
        let far = zip(wave[middle ..< middle + 240], original.middle).map { abs($0 - $1) }.max() ?? 1
        #expect(far < 0.004, "\(far) away from the original")
        for (k, level) in original.level.enumerated() {
            let mine = (wave[k * hop ..< (k + 1) * hop].reduce(0) { $0 + $1 * $1 } / Float(hop)).squareRoot()
            #expect(abs(mine - level) < 0.004, "\(mine) for \(level) at \(k)")
        }
    }

    private static let speaker = Speaker(folder: folder)
    private static let lines = ["en": "Close the door. Nobody may hear what I tell you now.", "fa": "در را ببند. هیچ\u{200C}کس نباید بشنود که حالا چه می\u{200C}گویم."]

    /// How strong a band of frequencies is, on average over a whole recording.
    private func band(_ samples: [Float], rate: Double, _ hertz: ClosedRange<Double>) -> Double {
        var low = Biquad.highPass(hertz.lowerBound), high = Biquad.lowPass(hertz.upperBound), samples = samples
        if rate != Audio.rate { low = .highPass(hertz.lowerBound * Audio.rate / rate); high = .lowPass(hertz.upperBound * Audio.rate / rate) }
        low.process(&samples)
        high.process(&samples)
        return Double(samples.reduce(0) { $0 + $1 * $1 }) / Double(samples.count)
    }

    @Test("At studio quality a voice stays itself, and an s gets the air above it")
    func fine() throws {
        let network = try SpeechNetwork(Self.folder.appending(path: "fa.voice")), reading = try #require(Self.speaker.reading(of: "سلام، صدا."))
        let score = network.score(reading.sounds, voice: [0: 1], acting: Acting())
        let plain = Throat(network.config).sing(score, Build(), seed: 3), fine = Throat(network.config, scale: 2).sing(score, Build(), seed: 3)
        #expect(fine.count == plain.count * 2)
        for hertz in [200.0 ... 1000, 1000 ... 4000, 4000 ... 9000] {
            let change = 10 * log10(band(fine, rate: 48000, hertz) / band(plain, rate: 24000, hertz))
            #expect(abs(change) < 1.2, "\(hertz): \(change) dB")
        }
        let air = 10 * log10(band(fine, rate: 48000, 13000 ... 20000) / band(fine, rate: 48000, 6000 ... 10000))
        #expect((-30 ... -3).contains(air), "\(air) dB")
    }

    @Test("Every word of a line is heard, one after another, and nothing is louder than the tape takes", arguments: ["en", "fa"])
    func words(language: String) throws {
        let line = try #require(Self.lines[language])
        for name in Timbre.all.keys.sorted() {
            let said = try #require(Self.speaker.say(line, as: .named(name)))
            #expect(said.rate == 48000)
            #expect((1.6 ... 6).contains(said.duration), "\(name) takes \(said.duration) seconds")
            #expect(said.words.count == line.split(separator: " ").count)
            for (word, next) in zip(said.words, said.words.dropFirst()) { #expect(word.start < word.end && word.end <= next.start + 0.001, "\(name): \(line[word.range])") }
            #expect(!said.samples.contains { !$0.isFinite })
            #expect((0.02 ... 2.5).contains(said.samples.map(abs).max() ?? 0), "\(name) \(said.samples.map(abs).max() ?? 0)")
        }
    }

    /// The middle of the melody, in semitones above 100 Hz.
    private func height(_ said: Utterance) -> Double {
        let voiced = said.pitch.filter { $0 > 0 }.sorted()
        return 12 * log2(Double(voiced[voiced.count / 2]) / 100)
    }

    @Test("Men speak lower than women, and no two actors have the same voice", arguments: ["en", "fa"])
    func cast(language: String) throws {
        let line = try #require(Self.lines[language])
        let heights = try Dictionary(uniqueKeysWithValues: ["mara", "ines", "ruth", "theo", "sam", "julian", "otis", "walter"].map { try ($0, height(#require(Self.speaker.say(line, as: .named($0))))) })
        let women = ["mara", "ines", "ruth"].compactMap { heights[$0] }, men = ["theo", "sam", "julian", "otis", "walter"].compactMap { heights[$0] }
        #expect(try #require(men.max()) + 1 < #require(women.min()), "\(heights)")
        #expect(Set(Timbre.all.values).count == Timbre.all.count)
    }

    @Test("A feeling is heard: fear is high, grief is slow and low, a whisper has no voice", arguments: ["en", "fa"])
    func feelings(language: String) throws {
        let line = try #require(Self.lines[language])
        func say(_ feeling: String) throws -> Utterance { try #require(Self.speaker.say(line, as: .named("theo"), .feeling(feeling))) }
        let (plain, afraid, sad, angry, whisper) = try (say("neutral"), say("afraid"), say("sad"), say("angry"), say("whisper"))
        #expect(height(afraid) > height(plain) + 2)
        #expect(height(sad) < height(plain) - 0.8)
        #expect(sad.duration > plain.duration * 1.15)
        #expect(angry.duration < plain.duration)
        #expect(!whisper.pitch.contains { $0 > 0 })
        func strength(_ said: Utterance) -> Float { said.strength.reduce(0, +) / Float(said.strength.count) }
        #expect(strength(angry) > strength(plain) + 3 && strength(sad) < strength(plain) - 3)
    }

    @Test("A word that somebody leans on is higher, longer and louder than the same word without")
    func emphasis() throws {
        let line = "I never said she stole the money."
        let plain = try #require(Self.speaker.say(line, as: .named("mara")))
        for word in [0, 1, 3, 4, 6] {
            let strong = try #require(Self.speaker.say(line, as: .named("mara"), Delivery(strong: [word])))
            func top(_ said: Utterance) -> Double {
                let part = said.pitch[Int(said.words[word].start * said.pace) ..< min(said.pitch.count, Int(said.words[word].end * said.pace) + 1)]
                return 12 * log2(Double(max(part.max() ?? 1, 1)) / 100)
            }
            #expect(top(strong) > top(plain) + 1.2, "\(line[plain.words[word].range]): \(top(plain)) to \(top(strong))")
            #expect(strong.words[word].end - strong.words[word].start > (plain.words[word].end - plain.words[word].start) * 1.08)
        }
    }

    @Test("Text is read as people read it", arguments: [
        ("I read it yesterday. Read it to me.", "ɹ ˈɛ d", "ɹ ˈiː d"), ("24 frames", "t w ˈɛ n t i <sp> f ˈoːɹ <sp> f ɹ ˈeɪ m z", "<eos>"), ("INT. KITCHEN", "ɪ n t ˈiə ɹ ɪ ɚ", "k ˈɪ tʃ ə n"), ("f/2.8", "ˈɛ f <sp> t ˈuː <sp> p ˈɔɪ n t <sp> ˈeɪ t", "<bos>"),
        ("10 000 K", "t ˈɛ n <sp> θ ˈaʊ z ə n d <sp> k ˈɛ l v ɪ n", "<eos>"), ("a ratio of 5:1", "f ˈaɪ v <sp> t ə <sp> w", "<eos>"), ("−23 LUFS", "m ˈaɪ n ə s", "ˈɛ s"),
    ])
    func english(text: String, first: String, second: String) throws {
        let said = try #require(Self.speaker.reading(of: text)).spelled
        #expect(said.contains(first) && said.contains(second), "\(said)")
    }

    @Test("A sound that English writes with two letters is one sound, and two sounds stay two", arguments: [
        ("اگه بشه می\u{200C}گم", "b ˈe ʃ e"), ("اسهال", "e s h ˈɑ l"), ("دروغه، بذار بگم", "d o r ˈu q e"), ("ژاکت قشنگیه", "ʒ ɑ k ˈe t ˌe <sp> q a ʃ ˈa n ɡ i j e"),
    ])
    func pairs(text: String, wanted: String) throws {
        let said = try #require(Self.speaker.reading(of: text)).spelled
        #expect(said.contains(wanted), "\(said)")
    }

    @Test("A Persian word is strong where people make it strong", arguments: [
        // Nouns at their end, and what leans on them is weak.
        ("صورتش", "s u r ˈa t a ʃ"), ("دسته", "d a s t ˈe"), ("بدنش", "b a d ˈa n a ʃ"), ("خوبیه", "x ˈu b i j e"), ("قبلیه", "q a b l ˈi j e"), ("چراغ\u{200C}هایش", "tʃ e r ɑ q h ˈɑ j a ʃ"), ("پالتوت", "p ɑ l t ˈo t"), ("همه\u{200C}شون", "h a m ˈa ʃ u n"),
        // Verbs early, but not what is made of them.
        ("نمی\u{200C}خوام", "n ˈe m i x ɑ m"), ("بذار", "b ˈe z ɑ r"), ("نکن", "n ˈa k o n"), ("نشون", "n e ʃ ˈu n"), ("گرفتمش", "ɡ e r ˈe f t a m"), ("بودنش", "b u d ˈa n a ʃ"), ("نوشته", "n e v e ʃ t ˈe"),
        ("برمی\u{200C}گردم", "b ˈa r m i"), ("برنمی\u{200C}گردم", "b a r n ˈe m i"), ("بردار", "b ˈa r d ɑ r"), ("برداشت سوم", "b a r d ˈɑ ʃ t"),
        // And the small words that begin strongly.
        ("ولی خیلی", "v ˈa l i <sp> x ˈe j l i"), ("حتما", "h ˈa t m a n"),
    ])
    func stress(text: String, wanted: String) throws {
        let said = try #require(Self.speaker.reading(of: text)).spelled
        #expect(said.contains(wanted), "\(said)")
    }

    @Test("A word changes its sound before another: his way and the face are written the same", arguments: [("پس کی روش رو پوشونده؟", "<sp> r ˈu ʃ <sp>"), ("این روش بهتر است", "r a v ˈe ʃ")])
    func neighbours(text: String, wanted: String) throws {
        let said = try #require(Self.speaker.reading(of: text)).spelled
        #expect(said.contains(wanted), "\(said)")
    }

    @Test("Persian numbers, signs and foreign names are said in Persian", arguments: [
        ("با ۲۴ فریم در ثانیه", "b ˈi s t <sp> ˈo <sp> tʃ ˈɑ r <sp> f e r ˈe j m"), ("گفر و گفرهای دیگر", "ɡ a f ˈe r"), ("دیافراگم ۲٫۸", "d ˈo <sp> m o m a j j ˈe z <sp> h ˈa ʃ t"), ("این فریم\u{200C}ها", "f e r e j m h ˈɑ"), ("صدای تو", "s e d ˈɑ j ˌe <sp> t ˈo"), ("ساعت ۵:۳۰", "p ˈa n dʒ <sp> ˈo <sp> s ˈi <sp> d a q i q ˈe"), ("نام او Mara است", "m ɑ r ˈe"),
    ])
    func persian(text: String, wanted: String) throws {
        let said = try #require(Self.speaker.reading(of: text)).spelled
        #expect(said.contains(wanted), "\(said)")
    }

    @Test("Nothing to say is no recording, and a page without a full stop is still read to its end")
    func odd() throws {
        #expect(Self.speaker.say("… — !", as: .named("theo")) == nil)
        let long = (1 ... 60).map { "and then room \($0)" }.joined(separator: " "), said = try #require(Self.speaker.say(long, as: .named("sam")))
        #expect(try #require(said.words.last).end > said.duration - 0.6)
        #expect(said.duration > 60)
    }
}
