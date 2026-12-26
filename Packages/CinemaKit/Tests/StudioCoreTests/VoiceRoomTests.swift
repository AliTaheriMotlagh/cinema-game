import Foundation
import SoundLab
import StudioCore
import Testing
import Wording

@Suite("The dubbing room") struct VoiceRoomTests {
    private static let booth = VoiceBooth(folder: URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content/voices").standardizedFileURL)

    private func take(_ text: String, _ voice: String, _ way: Delivery) async throws -> (heard: Heard, words: [(start: Double, end: Double)]) {
        let said = try #require(await Self.booth.record(VoiceRequest(text, as: .named(voice), way)))
        return try (#require(await Self.booth.follow(said.audio.left, rate: Audio.rate, saying: text)), said.words.map { ($0.start, $0.end) })
    }

    @Test(arguments: VoiceGame.allCases) func `Every round can be asked, in both languages, and is drawn alike for the same seed`(game: VoiceGame) {
        for language in Language.allCases {
            Wording.$rehearsed.withValue(language) {
                for seed in 0 ..< 60 {
                    let rounds = game.rounds(seed: seed, in: language)
                    #expect(rounds.count == game.count)
                    #expect(rounds == game.rounds(seed: seed, in: language))
                    for round in rounds {
                        #expect(!round.text.isEmpty && !round.text.contains("*"))
                        #expect(Timbre.all[round.voice] != nil && Delivery.feelings[round.feeling] != nil)
                        if game == .ear || game == .word || game == .lean { #expect(Set(round.options).count == 4 && round.options.indices.contains(round.answer)) }
                        if game == .word || game == .lean {
                            #expect(Set(round.candidates).count == 4, "\(round.text)")
                            #expect(round.word.map(round.candidates.contains) == true)
                        }
                        if game == .play { #expect(round.intent != nil && round.text == rounds[0].text) }
                    }
                    if game == .ear || game == .play { #expect(Set(rounds.map(\.feeling)).count == rounds.count) }
                }
            }
        }
        #expect(game.rounds(seed: 1) != game.rounds(seed: 2))
    }

    @Test(arguments: Language.allCases) func `Whoever leans on the right word is heard, and whoever leans on another one is not`(language: Language) async throws {
        var right = 0, wrong = 0, all = 0
        for round in (0 ..< 6).flatMap({ VoiceGame.lean.rounds(seed: $0, in: language) }) {
            let (heard, words) = try await take(round.text, round.voice, round.delivery)
            #expect(words.count == round.text.split(whereSeparator: \.isWhitespace).count, "the stars count other words than the reader does: \(round.text)")
            all += 1
            if VoiceVerdict.lean(heard, on: round).score >= Scoring.pass { right += 1 }
            let other = try #require(round.candidates.first { $0 != round.word })
            if try await VoiceVerdict.lean(take(round.text, round.voice, Delivery(strong: [other])).heard, on: round).score >= Scoring.pass { wrong += 1 }
        }
        #expect(right >= all * 9 / 10, "\(right) of \(all)")
        #expect(wrong <= all / 10, "\(wrong) of \(all)")
    }

    @Test(arguments: Language.allCases) func `A feeling is told from a plain take, and from another feeling`(language: Language) async throws {
        var worst: [String] = []
        for line in Set((0 ..< 5).map { VoiceGame.play.rounds(seed: $0, in: language)[0].text }) {
            for voice in ["mara", "walter"] {
                let plain = try await take(line, voice, Delivery()).heard.listening.manner
                for intent in Intent.all {
                    let played = try await take(line, voice, .feeling(intent.id).played(1.3)).heard.listening.manner, score = VoiceVerdict.play(played, against: plain, as: intent).score
                    if score < Scoring.pass { worst.append("\(intent.id) \(voice) \(score) \(line)") }
                    #expect(VoiceVerdict.play(plain, against: plain, as: intent).score == 0)
                }
                let sad = try await take(line, voice, .feeling("sad")).heard.listening.manner, joy = try #require(Intent.named("excited"))
                #expect(VoiceVerdict.play(sad, against: plain, as: joy).score < 30)
            }
        }
        #expect(worst.count <= 8, "\(worst.joined(separator: "\n"))")
    }

    @Test(arguments: Language.allCases) func `Whoever keeps the time fits the lips, and whoever hurries does not`(language: Language) async throws {
        for round in VoiceGame.dub.rounds(seed: 3, in: language) {
            let first = try await take(round.text, round.voice, round.delivery).words, other = round.voice == "ruth" ? "theo" : "ruth"
            let same = try await take(round.text, round.voice, round.delivery).heard
            #expect(VoiceVerdict.dub(same, into: first).score >= 80, "\(round.text)")
            var fast = round.delivery
            (fast.pace, fast.rests) = (fast.pace * 1.6, 0.4)
            #expect(try await VoiceVerdict.dub(take(round.text, other, fast).heard, into: first).score < Scoring.pass, "\(round.text)")
        }
    }

    @Test func `Another line is not this line`() async throws {
        let rounds = VoiceGame.dub.rounds(seed: 1, in: .english), said = try #require(await Self.booth.record(VoiceRequest(rounds[1].text, as: .named("theo"))))
        let heard = try #require(await Self.booth.follow(said.audio.left, rate: Audio.rate, saying: rounds[0].text)), own = try #require(await Self.booth.follow(said.audio.left, rate: Audio.rate, saying: rounds[1].text))
        #expect(own.nearness < 0.9 && heard.nearness > own.nearness + 0.1)
        #expect(await Self.booth.follow([Float](repeating: 0, count: 48000), rate: 48000, saying: rounds[0].text) == nil)
    }

    @Test func `A line from the microphone gets lips`() async throws {
        let text = "The lights have gone out again.", said = try #require(await Self.booth.record(VoiceRequest(text, as: .named("ines"))))
        let line = try #require(VoiceBooth.cleaned(said.audio.left, rate: Audio.rate)), dressed = await Self.booth.lips(for: line, saying: text)
        #expect(line.mouth.isEmpty && dressed.mouth.count > 10 && dressed.words.count == 6)
        #expect(zip(dressed.words, said.words).allSatisfy { abs($0.start - $1.start) < 0.15 })
    }

    @Test func `A good ear needs no third time`() {
        #expect(VoiceGame.heard(isRight: true, listenings: 1) == 100 && VoiceGame.heard(isRight: true, listenings: 9) == 70 && VoiceGame.heard(isRight: false, listenings: 1) == 0)
        #expect(VoiceGame.score([100, 50]) == 75 && VoiceGame.score([]) == 0)
    }
}
