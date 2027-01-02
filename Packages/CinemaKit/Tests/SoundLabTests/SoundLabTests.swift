import Foundation
import SoundLab
import Testing

private func tone(_ frequency: Double, gain: Float, seconds: Double = 3) -> Audio {
    let samples = (0 ..< Int(seconds * Audio.rate)).map { Float(sin(2 * .pi * frequency * Double($0) / Audio.rate)) * gain }
    return Audio(left: samples, right: samples)
}

@Suite("Loudness") struct LoudnessTests {
    @Test("A 1 kHz tone at −23 dBFS in both channels reads −23 LUFS (EBU Tech 3341, case 1)")
    func reference() { #expect(abs(Loudness.integrated(tone(1000, gain: Decibel.gain(-23), seconds: 20)) + 23) < 0.15) }

    @Test("Silence does not lower the reading")
    func gate() {
        var long = Audio(seconds: 20)
        long.add(tone(1000, gain: 0.1, seconds: 8), at: 0)
        #expect(abs(Loudness.integrated(long) - Loudness.integrated(tone(1000, gain: 0.1, seconds: 8))) < 0.3)
        #expect(Loudness.integrated(Audio(seconds: 3)) == -100)
    }

    @Test("Normalising hits the target and never clips")
    func normalise() {
        let quiet = Loudness.normalized(tone(440, gain: 0.01), to: -16)
        #expect(abs(Loudness.integrated(quiet) + 16) < 0.3)
        var spiky = tone(440, gain: 0.05)
        spiky.left[30000] = 0.95
        #expect(Loudness.normalized(spiky, to: -14).peak <= Decibel.gain(-1) + 1e-4)
    }
}

@Suite("Foley and rooms") struct FoleyTests {
    @Test("Every sound is audible, finite and does not clip", arguments: ["clap", "cut", "gust", "breath", "track", "step", "thump"])
    func sounds(name: String) {
        let sound = Foley.named(name)
        #expect(sound.peak > 0.02 && sound.peak < 1.2)
        #expect(sound.left.allSatisfy { $0.isFinite })
    }

    @Test("A hammer behind the wall and the bars at the end of a job are audible and do not clip")
    func setSounds() {
        let kit = SoundKit()
        for sound in [Foley.hammer(seed: 1), Foley.hammer(seed: 2), kit.close(isGood: true), kit.close(isGood: false)] {
            #expect(sound.peak > 0.05 && sound.peak <= 1, "\(sound.peak)")
        }
        // The desk brings every piece of music to the same loudness, so it is the notes that tell them apart.
        let good = kit.close(isGood: true), poor = kit.close(isGood: false)
        let gap = abs(Loudness.integrated(good) - Loudness.integrated(poor))
        #expect(good != poor && gap < 6, "\(gap)")
    }

    @Test("No two steps are the same, and the same step always is", arguments: Foley.Surface.allCases)
    func steps(surface: Foley.Surface) {
        #expect(Foley.footstep(surface, seed: 1) == Foley.footstep(surface, seed: 1))
        #expect(Foley.footstep(surface, seed: 1) != Foley.footstep(surface, seed: 2))
    }

    @Test("Every place has a room tone, quieter than speech", arguments: ["office", "living", "alley", "desert", "stage", "cafe", "interview", "ward", "school", "yard", "bureau", "parlour", "cinema", "vault", "castle", "tower", "florist", "premiere", "roof"])
    func beds(set: String) {
        let level = Loudness.integrated(Ambience.bed(set: set, isNight: true, seconds: 6))
        #expect(level > -62 && level < -26, "\(set) reads \(level)")
    }

    @Test("Reverberation dies away")
    func decay() {
        var click = Audio(seconds: 0.05)
        click.left[10] = 1
        click.right[10] = 1
        let out = Room.hall.apply(click, tail: 8)
        let early = out.left[2000 ..< 20000].map(abs).max() ?? 0, late = out.left[300_000...].map(abs).max() ?? 1
        #expect(early > 0.001 && late < early * 0.01)
    }

    @Test("Loops fill their length without a gap")
    func loop() {
        let bed = Ambience.bed(set: "desert", isNight: false, seconds: 6).looped(to: 20)
        #expect(abs(bed.duration - 20) < 0.01)
        for start in stride(from: 1, to: 18, by: 1) {
            let window = bed.left[Int(Double(start) * Audio.rate) ..< Int((Double(start) + 0.5) * Audio.rate)]
            #expect((window.map(abs).max() ?? 0) > 1e-4)
        }
    }
}

@Suite("Score") struct ScoreTests {
    @Test("Settings change the music the way they say")
    func settings() {
        func notes(_ s: ScoreSettings, _ v: Note.Voice) -> Int { Score.compose(s, seconds: 60).count { $0.voice == v } }
        #expect(notes(ScoreSettings(density: 0.95), .piano) > notes(ScoreSettings(density: 0.05), .piano) * 2)
        #expect(notes(ScoreSettings(tension: 0.9), .pulse) > 0 && notes(ScoreSettings(tension: 0.05), .pulse) == 0)
        #expect(notes(ScoreSettings(tempo: 120), .bass) > notes(ScoreSettings(tempo: 60), .bass))
    }

    @Test("The same settings give the same piece; it fits its length and does not clip")
    func render() {
        let s = ScoreSettings(tempo: 66, seed: 5), a = Score.render(s, seconds: 12)
        #expect(a == Score.render(s, seconds: 12))
        #expect(abs(a.duration - 12) < 0.01 && a.peak <= 0.51 && Loudness.integrated(a) > -40)
        #expect(Score.compose(s, seconds: 12).allSatisfy { $0.time < 12 && (24 ... 96).contains($0.pitch) })
    }
}

@Suite("Mixing") struct MixTests {
    @Test("Music ducks under a voice and comes back")
    func ducking() {
        var reel = Reel(duration: 12)
        reel.place(tone(600, gain: 0.2, seconds: 3), on: .voices, at: 4)
        reel.place(tone(200, gain: 0.1, seconds: 12), on: .music, at: 0)
        let tight = reel.mix(MixSettings(music: 0, duck: 18)).report, loose = reel.mix(MixSettings(music: 0, duck: 0)).report
        #expect(tight.voices == loose.voices)
        #expect((tight.voiceOverMusic ?? 0) > (loose.voiceOverMusic ?? 0))
        #expect(abs(tight.loudness + 16) < 1.5 && tight.peak <= -0.9)
    }

    @Test("Only the music under the words counts against them")
    func balance() {
        var reel = Reel(duration: 12)
        reel.place(tone(600, gain: 0.2, seconds: 4), on: .voices, at: 7)
        reel.place(tone(200, gain: 0.02, seconds: 12), on: .music, at: 0)
        let quiet = reel.mix(MixSettings(music: 0, duck: 0)).report
        reel.place(tone(200, gain: 0.5, seconds: 5), on: .music, at: 0)
        let loudTitle = reel.mix(MixSettings(music: 0, duck: 0)).report
        #expect(abs((quiet.voiceOverMusic ?? 0) - (loudTitle.voiceOverMusic ?? 99)) < 0.5)
    }

    @Test("Faders are in decibels")
    func faders() {
        var reel = Reel(duration: 6)
        reel.place(tone(500, gain: 0.1, seconds: 6), on: .voices, at: 0)
        reel.place(tone(500, gain: 0.1, seconds: 6), on: .music, at: 0)
        let r = reel.mix(MixSettings(voices: 0, music: -12, duck: 0)).report
        #expect(abs((r.voiceOverMusic ?? 0) - 12) < 0.2)
    }
}

/// Something that has to happen on the main thread many times a second, like the picture, and like the picture it is called by the
/// clock of that thread. A task that sleeps would first wait for a free thread among all the other tests, and measure their queue.
@MainActor private final class Beat {
    private let timer = DispatchSource.makeTimerSource(queue: .main)
    private var last = ContinuousClock.now, longest = Duration.zero

    init() {
        timer.schedule(deadline: .now(), repeating: .milliseconds(10))
        timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.strike() } }
        timer.resume()
    }

    private func strike() {
        longest = max(longest, .now - last)
        last = .now
    }

    /// The longest time in which nothing could happen there.
    func stop() -> Duration {
        strike()
        timer.cancel()
        return longest
    }
}

@Suite("Voices") struct VoiceTests {
    @Test("A line is recorded once, with its words in order, and nobody else has to wait for it", .timeLimit(.minutes(2)))
    @MainActor func line() async throws {
        let booth = VoiceBooth(folder: SpeechTests.folder), request = VoiceRequest("Leave the light on.", as: .named("ines"))
        // The picture is drawn on the main thread. While the voices wake up, it has to keep running.
        let picture = Beat()
        let recording = try #require(await booth.record(request))
        #expect(picture.stop() < .seconds(2))
        #expect(recording.audio.duration > 0.6 && recording.audio.duration < 4)
        #expect(zip(recording.words, recording.words.dropFirst()).allSatisfy { $0.start <= $1.start })
        #expect(await booth.record(request)?.audio.duration == recording.audio.duration)
        #expect(!recording.mouth.isEmpty && zip(recording.mouth, recording.mouth.dropFirst()).allSatisfy { $0.end <= $1.start + 1e-6 })
    }

    /// A film that was cut long ago keeps its cuts, whoever speaks in it now.
    @Test("A line fits into the time it has, and its words move with it", arguments: ["Leave the light on. I will be back before it rains.", "چراغ را روشن بگذار. قبل از باران برمی\u{200C}گردم."])
    func fits(text: String) async throws {
        let booth = VoiceBooth(folder: SpeechTests.folder), free = try #require(await booth.record(VoiceRequest(text, as: .named("walter"))))
        for share in [0.8, 1.3] {
            let time = free.audio.duration * share, take = try #require(await booth.record(VoiceRequest(text, as: .named("walter"), lasts: time)))
            #expect(abs(take.audio.duration - time) < 0.08, "\(take.audio.duration) for \(time)")
            #expect(take.words.count == free.words.count && (take.words.last?.end ?? 9) <= take.audio.duration + 1e-6)
        }
    }

    @Test("Whoever shouts is louder than whoever whispers, and both can be understood")
    func force() async throws {
        let booth = VoiceBooth(folder: SpeechTests.folder), text = "Get out of the light."
        let shout = try #require(await booth.record(VoiceRequest(text, as: .named("frank"), .feeling("calling")))), whisper = try #require(await booth.record(VoiceRequest(text, as: .named("frank"), .feeling("whisper"))))
        let gap = Loudness.integrated(shout.audio) - Loudness.integrated(whisper.audio)
        #expect((3 ... 9).contains(gap), "\(gap) dB")
    }

    @Test("A telephone takes the bottom and the top away, and neither it nor a radio changes how loud somebody is", arguments: Line.allCases)
    func lines(line: Line) async throws {
        let booth = VoiceBooth(folder: SpeechTests.folder), voice = try #require(await booth.record(VoiceRequest("Quiet, please. Roll sound.", as: .named("nora")))).audio
        let heard = line.carries(voice)
        #expect(heard.left.allSatisfy(\.isFinite) && heard.peak < 1.2 && heard.duration >= voice.duration - 1e-6)
        #expect(abs(Loudness.integrated(heard) - Loudness.integrated(voice)) < 6)
        guard line == .telephone || line == .radio else { return }
        func share(_ audio: Audio, _ filter: Biquad) -> Float {
            var part = audio.left, filter = filter
            filter.process(&part)
            return part.reduce(0) { $0 + $1 * $1 } / max(audio.left.reduce(0) { $0 + $1 * $1 }, 1e-9)
        }
        #expect(share(heard, .lowPass(150)) < share(voice, .lowPass(150)) * 0.5)
        #expect(share(heard, .highPass(7000)) < 0.02)
    }
}
