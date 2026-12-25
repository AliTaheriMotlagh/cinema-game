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

    @Test("No two steps are the same, and the same step always is", arguments: Foley.Surface.allCases)
    func steps(surface: Foley.Surface) {
        #expect(Foley.footstep(surface, seed: 1) == Foley.footstep(surface, seed: 1))
        #expect(Foley.footstep(surface, seed: 1) != Foley.footstep(surface, seed: 2))
    }

    @Test("Every place has a room tone, quieter than speech", arguments: ["office", "living", "alley", "desert", "stage"])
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

@Suite("Voices") struct VoiceTests {
    @Test("A line is recorded once, with its words in order, and nobody else has to wait for it", .timeLimit(.minutes(2)))
    @MainActor func line() async throws {
        let booth = VoiceBooth(patience: 100), request = VoiceRequest(id: 0, text: "Leave the light on.", isFemale: true, part: 0)
        // The picture is drawn by the main actor. While the voices wake up, it has to keep running.
        let picture = Task { @MainActor in
            var last = ContinuousClock.now, longest = Duration.zero
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(10))
                longest = max(longest, .now - last)
                last = .now
            }
            return longest
        }
        let recording = try #require(await booth.record(request), "This Mac has no voice")
        picture.cancel()
        #expect(await picture.value < .seconds(2))
        #expect(recording.audio.duration > 0.6 && recording.audio.duration < 4)
        #expect(zip(recording.words, recording.words.dropFirst()).allSatisfy { $0.start <= $1.start })
        #expect(await booth.record(request)?.audio.duration == recording.audio.duration)
    }
}
