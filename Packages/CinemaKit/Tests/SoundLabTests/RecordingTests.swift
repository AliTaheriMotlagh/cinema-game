import Foundation
import SoundLab
import Testing
#if canImport(AVFoundation)
import AVFoundation
#endif

@Suite("Recorded sounds") struct RecordingTests {
    static let folder = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content/sounds").standardizedFileURL

    /// An instrument with one recorded note: a plain tone, a bit over two seconds of it.
    private func instrument(_ frequency: Double, pitch: Double) throws -> Orchestra {
        let listing = #"{"violins":{"release":0.2,"zones":[{"file":"a","pitch":\#(pitch),"strength":0.5,"gain":1,"start":0,"loop":[0.5,1.5]}]}}"#
        let tone = (0 ..< 88200).map { Float(sin(2 * .pi * frequency * Double($0) / 44100)) * 0.4 }
        return try #require(Orchestra(listing: Data(listing.utf8)) { _ in Recording(left: tone, right: tone, rate: 44100) })
    }

    @Test("A recorded note is played at the pitch that was asked for, and held as long as it was asked for", arguments: [57.0, 69, 74])
    func pitch(asked: Double) throws {
        let note = try instrument(440, pitch: 69).play("violins", pitch: asked, strength: 0.5, seconds: 5)
        #expect(abs(Double(note.count) / Audio.rate - 5.2) < 0.02)
        // Counted by its zero crossings, across several rounds of the loop.
        let part = note[24000 ..< 216_000], crossings = zip(part, part.dropFirst()).count { $0 < 0 && $1 >= 0 }
        let expected = 440 * pow(2, (asked - 69) / 12)
        #expect(abs(Double(crossings) / 4 / expected - 1) < 0.01, "\(Double(crossings) / 4) Hz for \(expected)")
        // The join of the loop must not dip or jump.
        let levels = stride(from: 24000, to: 216_000, by: 4800).map { start in note[start ..< start + 4800].map(abs).max() ?? 0 }
        #expect((levels.min() ?? 0) > (levels.max() ?? 1) * 0.6)
    }

    @Test("Without recordings every sound is still there")
    func madeByHand() {
        let kit = SoundKit()
        #expect(kit.orchestra == nil)
        for effect in SoundKit.Effect.allCases { #expect(kit.effect(effect).peak > 0.01 && kit.effect(effect).peak < 1.5, "\(effect)") }
        #expect(kit.bed(set: "alley", isNight: true, seconds: 3).peak > 0.0001)
        #expect(kit.footstep(.wood, seed: 3) == Foley.footstep(.wood, seed: 3))
    }

    @Test("A recorded step sounds on every ground, and a wet one splashes", arguments: Foley.Surface.allCases)
    func steps(surface: Foley.Surface) {
        let kit = SoundKit { _ in Recording(left: [Float](repeating: 0.2, count: 6000), right: [Float](repeating: 0.2, count: 6000), rate: Audio.rate) }
        let step = kit.footstep(surface, seed: 4)
        #expect(step.left.count == step.right.count && step.peak > 0.1)
        #expect((step.count > 6000) == (surface == .wet))
    }

    @Test("Half an orchestra is refused")
    func missing() throws {
        let listing = try Data(contentsOf: Self.folder.appending(path: "orchestra.json"))
        #expect(Orchestra(listing: listing) { $0.contains("horn") ? nil : Recording(left: [0, 0.1, 0, 0.1], right: [0, 0.1, 0, 0.1], rate: 44100) } == nil)
        #expect(Orchestra(listing: Data("nonsense".utf8)) { _ in nil } == nil)
    }

    @Test("Every recording the game asks for is in the folder")
    func files() throws {
        let manager = FileManager.default
        for effect in SoundKit.Effect.allCases { #expect(manager.fileExists(atPath: Self.folder.appending(path: "effects/\(effect.rawValue).flac").path), "\(effect)") }
        for surface in ["wood", "concrete", "sand"] { for i in 0 ..< 5 { #expect(manager.fileExists(atPath: Self.folder.appending(path: "effects/step-\(surface)\(i).flac").path)) } }
        for bed in ["office-day", "office-night", "living-day", "living-night", "desert-day", "desert-night", "alley", "stage"] { #expect(manager.fileExists(atPath: Self.folder.appending(path: "beds/\(bed).flac").path), "\(bed)") }
        let parts = try JSONDecoder().decode([String: Orchestra.Listing].self, from: Data(contentsOf: Self.folder.appending(path: "orchestra.json")))
        for name in ["piano", "violins", "violas", "celli", "basses", "celliPizz", "harp", "flute", "clarinet", "horn", "timpani"] {
            let zones = try #require(parts[name], "\(name)").zones
            for zone in zones { #expect(manager.fileExists(atPath: Self.folder.appending(path: zone.file).path), "\(zone.file)") }
            // Nobody has to stretch a note further than a third. A drum has one note, and nobody asks the horn for its top octave.
            for (a, b) in zip(zones.map(\.pitch).sorted(), zones.map(\.pitch).sorted().dropFirst()) { #expect(b - a <= (name == "horn" ? 14 : 8), "\(name) has nothing between \(a) and \(b)") }
        }
    }

    @Test("The game's own tune stays inside what the players can reach, and comes home")
    func theme() {
        #expect(Score.theme.allSatisfy { (24 ... 96).contains($0.pitch) && $0.length > 0 && $0.time + 0.5 < Score.themeLength })
        #expect(Score.theme.filter { $0.voice == .bass }.max { $0.time < $1.time }?.pitch == 38)
    }

    #if canImport(AVFoundation)
    @Test("The recordings open, and the orchestra plays them at the right loudness")
    func played() throws {
        let kit = try SoundKit(listing: Data(contentsOf: Self.folder.appending(path: "orchestra.json"))) { name in
            guard let file = try? AVAudioFile(forReading: Self.folder.appending(path: name)), let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil, let channels = buffer.floatChannelData else { return nil }
            let count = Int(buffer.frameLength), left = Array(UnsafeBufferPointer(start: channels[0], count: count))
            return Recording(left: left, right: file.processingFormat.channelCount > 1 ? Array(UnsafeBufferPointer(start: channels[1], count: count)) : left, rate: file.processingFormat.sampleRate)
        }
        #expect(kit.orchestra != nil)
        let theme = kit.theme()
        #expect(abs(Loudness.integrated(theme) + 19.5) < 1.5 && theme.peak < 0.6)
        for effect in SoundKit.Effect.allCases { #expect(kit.effect(effect).peak > 0.01, "\(effect)") }
        for set in ["office", "living", "alley", "desert", "stage", "cafe", "interview", "ward", "school", "yard", "bureau", "parlour", "cinema", "vault", "castle", "tower", "florist", "premiere", "roof"] {
            let level = Loudness.integrated(kit.bed(set: set, isNight: true))
            #expect(level > -52 && level < -26, "\(set) reads \(level)")
        }
        let steps = (0 ..< 5).map { kit.footstep(.concrete, seed: $0) }
        #expect(Set(steps).count == 5)
    }
    #endif
}
