import FilmScience
import Foundation
import SoundLab
import StageModel
@testable import StudioCore
import Testing

@Suite("In the cutting room") struct CuttingTests {
    /// Three clips: wide until 5, over a shoulder until 11, close until the end.
    static func scene() -> SceneWork {
        var work = ViewpointTests.scene()
        work.cuts = [Cut(time: 0.4, shot: "master"), Cut(time: 5, shot: "overA"), Cut(time: 11, shot: "closeB")]
        return work
    }

    private func isWhole(_ work: SceneWork) -> Bool {
        let clips = work.clips
        let isJoined = zip(clips, clips.dropFirst()).allSatisfy { abs($0.end - $1.start) < 1e-6 && $0.stage.upperBound <= $1.stage.lowerBound + 1e-6 }
        return isJoined && abs((clips.last?.end ?? 0) - work.length) < 1e-6 && clips.allSatisfy { $0.length > 0.01 && work.shot($0.shot) != nil }
    }

    @Test("A scene that nobody has touched has one clock")
    func untouched() {
        let work = Self.scene()
        #expect(work.clips.map(\.shot) == ["master", "overA", "closeB"] && isWhole(work))
        #expect(work.length == work.range.upperBound - 0.4 && work.seams.isEmpty)
        #expect(abs(work.stageTime(at: 3) - 3.4) < 1e-9 && abs(work.filmTime(of: 3.4) - 3) < 1e-9)
    }

    @Test("A blade changes nothing that anybody can see")
    func split() {
        var work = Self.scene()
        let before = work.length
        let isCut = work.split(at: 7)
        #expect(isCut && work.clips.count == 4 && work.visibleClips.count == 3 && work.length == before && isWhole(work))
        #expect(work.join(before: 2) == .unseen)
        // Too close to an edge there is nothing to cut.
        let kept = work.cuts, refused = [work.split(at: 7.1), work.split(at: 0.5)]
        #expect(refused == [false, false] && work.cuts == kept)
        // One of the halves gets another picture, and the cut can be seen.
        work.show("closeA", in: work.clips[2])
        #expect(work.clips.map(\.shot) == ["master", "overA", "closeA", "closeB"] && work.visibleClips.count == 4)
    }

    @Test("Taking a piece out closes the hole, and the clocks agree on both sides of it")
    func takeOut() throws {
        var work = Self.scene()
        let before = work.length
        work.split(at: 7)
        work.split(at: 9)
        let isOut = work.takeOut(work.clips[2])
        #expect(isOut && work.outs == [7 ... 9] && abs(work.length - (before - 2)) < 1e-6 && isWhole(work))
        // The same shot goes on after the hole: everybody jumps, and it counts as a cut.
        #expect(work.clips.map(\.shot) == ["master", "overA", "overA", "closeB"] && work.join(before: 2) == .jump && work.visibleClips.count == 4)
        for stage in [1.0, 6.9, 9.1, 12, 15] { #expect(abs(work.stageTime(at: work.filmTime(of: stage)) - stage) < 1e-6) }
        #expect(abs(work.filmTime(of: 8) - work.filmTime(of: 7)) < 1e-6 && work.isOut(8) && !work.isOut(7) && !work.isOut(9))
        // Another angle hides the jump.
        work.show("closeA", in: work.clips[2])
        #expect(work.join(before: 2) != .jump && isWhole(work))
        // And what was taken out can come back.
        let seam = try #require(work.seams.first)
        work.bringBack(seam)
        #expect(work.outs == nil && abs(work.length - before) < 1e-6 && isWhole(work))
    }

    @Test("The first and the last clip go by trimming, and holes that touch become one")
    func edges() {
        var work = Self.scene()
        work.takeOut(work.clips[0])
        #expect(work.start == 5 && work.outs == nil && work.clips.first?.shot == "overA")
        work.takeOut(work.clips[1])
        #expect(work.end == 11 && work.clips.map(\.shot) == ["overA"])
        let isGone = work.takeOut(work.clips[0])
        #expect(!isGone, "A scene cannot be thrown away")
        work = Self.scene()
        for time in [6.0, 7, 8] { work.split(at: time) }
        work.takeOut(work.clips[2])
        work.takeOut(work.clips[2])
        #expect(work.outs == [6 ... 8] && isWhole(work))
        // Trimming past a hole forgets it.
        work.trim(from: 9, to: 20)
        #expect(work.outs == nil && work.range.lowerBound == 9 && isWhole(work))
    }

    @Test("The edge between two clips moves, and never through them")
    func roll() {
        var work = Self.scene()
        work.moveEdge(before: 1, to: 6)
        #expect(abs(work.clips[1].stage.lowerBound - 6.4) < 1e-6 && isWhole(work))
        work.moveEdge(before: 1, to: 500)
        #expect(work.clips[1].length >= SceneWork.shortest - 1e-6 && isWhole(work))
        work.moveEdge(before: 1, to: -500)
        #expect(work.clips[0].length >= SceneWork.shortest - 1e-6 && isWhole(work))
        // A hole moves along with its edge, and stays as long as it was.
        work = Self.scene()
        work.split(at: 7)
        work.split(at: 8)
        work.takeOut(work.clips[2])
        let length = work.length
        work.moveEdge(before: 2, to: work.clips[2].start + 0.5)
        #expect(work.outs == [7.5 ... 8.5] && abs(work.length - length) < 1e-6 && isWhole(work))
    }

    @Test("A cut has a name")
    func joins() throws {
        var work = ViewpointTests.scene()
        let lines = try #require(work.performance?.lines), first = lines[0].line, second = lines[1].line
        // Vera speaks first, then Harlan answers.
        #expect(lines[0].actor == "b" && lines[1].actor == "a")
        func join(_ time: Double, _ from: AutoCrew.Angle, _ to: AutoCrew.Angle) -> Join? {
            work.cuts = [Cut(time: 0.4, shot: from.rawValue), Cut(time: time, shot: to.rawValue)]
            return work.join(before: 1)
        }
        #expect(join(second.time, .closeB, .closeA) == .straight)
        #expect(join(second.time + 1, .closeB, .closeA) == .soundFirst(speaker: "a"))
        #expect(join(first.time + 2, .closeB, .closeA) == .pictureFirst(speaker: "b"))
        #expect(join(first.time + first.duration, .closeB, .closeA) == .pause)
        #expect(work.join(before: 0) == nil && work.join(before: 9) == nil)
    }

    @Test("The film runs past a hole without stopping")
    func moments() {
        var film = FilmProject(story: .named("reel")) { _ in nil }
        film.scenes = [Self.scene(), Self.scene()]
        let before = film.length
        film.scenes[0].split(at: 7)
        film.scenes[0].split(at: 9)
        film.scenes[0].takeOut(film.scenes[0].clips[2])
        #expect(abs(film.length - (before - 2)) < 1e-6)
        let from = film.start(ofScene: 0), seam = film.scenes[0].filmTime(of: 7)
        guard case let .scene(_, last, _, isCut) = film.moment(at: from + seam - 0.02), case let .scene(_, next, _, jumps) = film.moment(at: from + seam + 0.01) else { Issue.record("There is no scene"); return }
        #expect(last < 7 && next > 9 && next < 9.1 && !isCut && jumps)
        // The rule about three cuts sees the jump, and does not see the blade.
        film.scenes[1].split(at: 14)
        #expect(film.scenes[1].cuts.count == 4 && film.scenes[1].visibleClips.count == 3)
    }

    @Test("Without a cut the picture before it goes on")
    func joinUp() {
        var work = Self.scene()
        work.joinUp(1)
        #expect(work.clips.map(\.shot) == ["master", "closeB"] && isWhole(work))
        work.split(at: 7)
        work.joinUp(1)
        #expect(work.clips.map(\.shot) == ["master", "closeB"])
        // Where a piece is missing the two sides can never be one, but they can show the same.
        work = Self.scene()
        work.split(at: 7)
        work.takeOut(work.clips[2])
        work.joinUp(0)
        work.joinUp(2)
        #expect(work.clips.map(\.shot) == ["master", "overA", "overA"] && work.seams.count == 1 && isWhole(work))
    }

    @Test("The three parts of the work hold every job once, in order")
    func phases() { #expect(FilmProject.Phase.allCases.flatMap(\.jobs) == FilmProject.Job.allCases) }

    @Test("Films from before the blade open as they were")
    func oldFiles() throws {
        let old = Self.scene(), data = try JSONEncoder().encode(old)
        let words = try #require(String(bytes: data, encoding: .utf8))
        #expect(!words.contains("outs") && !words.contains("isSplit") && !words.contains("\"cue\"") && !words.contains("\"sound\""))
        #expect(try JSONDecoder().decode(SceneWork.self, from: data) == old)
        #expect(try JSONDecoder().decode(MixSettings.self, from: Data(#"{"voices":0,"room":1,"foley":2,"music":-9,"duck":6}"#.utf8)) == MixSettings(room: 1, foley: 2))
    }
}

@Suite("The tracks of a film") struct FilmSoundTests {
    /// A tone, so that it can be found again.
    private func tone(_ seconds: Double, _ pitch: Double = 440, _ size: Float = 0.3) -> Audio { Audio(mono: (0 ..< Int(seconds * Audio.rate)).map { size * Float(sin(2 * .pi * pitch * Double($0) / Audio.rate)) }) }
    private let kit = SoundKit()

    private func sound(_ work: SceneWork, voices: [FilmSound.Voice] = [], music: ScoreSettings? = nil) -> FilmSound {
        FilmSound(scenes: [.init(start: 0, work: work, voices: voices, steps: [(2, 1), (8, 2)])], duration: work.length, pictures: work.length, music: music, mix: MixSettings())
    }

    @Test("A line is cut where the picture is, and what was taken out is not heard")
    func voices() {
        var work = CuttingTests.scene()
        work.split(at: 7)
        work.split(at: 9)
        work.takeOut(work.clips[2])
        // It begins at 6 and lasts four seconds. The two in the middle are gone.
        let track = sound(work, voices: [.init(line: 0, time: 6, audio: tone(4))]).track(.voices, kit: kit), levels = LevelMap(track)
        let from = work.filmTime(of: 6)
        #expect(levels.peak(from: 0, to: from - 0.05) < 0.001)
        #expect(levels.peak(from: from + 0.1, to: from + 1.9) > 0.1)
        #expect(levels.peak(from: from + 2.9, to: from + 3.5) < 0.02)
        #expect(work.parts(of: 4, from: 6).map { $0.source.upperBound - $0.source.lowerBound }.reduce(0, +).rounded() == 2)
        // A line that ends after the last picture ends with it.
        work = CuttingTests.scene()
        let last = work.range.upperBound
        #expect(work.parts(of: 5, from: last - 1).count == 1 && abs(work.parts(of: 5, from: last - 1)[0].source.upperBound - 1) < 1e-6)
    }

    @Test("Noises stay with their moment when the scene gets shorter")
    func noises() {
        var work = CuttingTests.scene()
        work.changeSound { $0.hasSteps = false }
        work.lay(.init(sound: "telephone", time: 10))
        func begins(_ work: SceneWork) -> Double { let levels = LevelMap(sound(work).track(.foley, kit: kit)); return Double(levels.peaks.firstIndex { $0 > 0.01 } ?? -50) / LevelMap.rate }
        let before = begins(work)
        #expect(abs(before - work.filmTime(of: 10)) < 0.1)
        work.split(at: 6)
        work.split(at: 8)
        work.takeOut(work.clips[2])
        #expect(abs(begins(work) - (before - 2)) < 0.1)
        // Steps can be turned off, and then nobody walks.
        work.changeSound { $0.effects = [] }
        #expect(sound(work).track(.foley, kit: kit).peak == 0)
        work.changeSound { $0.hasSteps = true }
        #expect(sound(work).track(.foley, kit: kit).peak > 0 && work.sound == nil, "An untouched scene has nothing written down")
    }

    @Test("The music begins and ends where somebody put it")
    func cue() {
        var work = CuttingTests.scene()
        let piece = ScoreMood.all[0].piece
        #expect(LevelMap(sound(work, music: piece).track(.music, kit: kit)).peak(from: 0, to: work.length) > 0.01)
        work.moveCue(start: 5, end: 12)
        let levels = LevelMap(sound(work, music: piece).track(.music, kit: kit))
        #expect(levels.peak(from: 0, to: work.filmTime(of: 5) - 0.1) < 0.0005 && levels.peak(from: work.filmTime(of: 5), to: work.filmTime(of: 12)) > 0.01 && levels.peak(from: work.filmTime(of: 12) + 0.1, to: work.length) < 0.0005)
        work.cue?.isOff = true
        #expect(sound(work, music: piece).track(.music, kit: kit).peak < 0.0005)
        // It cannot leave its scene, and it cannot vanish.
        work.moveCue(start: -20, end: 900)
        #expect(work.cue?.start == work.range.lowerBound && work.cue?.end == work.range.upperBound)
        work.moveCue(end: 0)
        #expect((work.cue?.end ?? 0) - (work.cue?.start ?? 0) >= 0.999)
        work.moveCue(start: 5, end: 12)
        work.shiftCue(to: 900)
        #expect(work.cue?.end == work.range.upperBound && abs((work.cue?.end ?? 0) - (work.cue?.start ?? 0) - 7) < 1e-6)
    }

    @Test("One scene without music does not silence the others")
    func gate() {
        let one = CuttingTests.scene()
        var two = one
        two.cue = MusicCue(start: 1, end: 2, isOff: true)
        let gap = FilmProject.gapLength, second = one.length + gap, total = second + two.length + gap
        let film = FilmSound(scenes: [.init(start: 0, work: one, voices: [], steps: []), .init(start: second, work: two, voices: [], steps: [])], duration: total, pictures: total, music: ScoreMood.all[2].piece, mix: MixSettings())
        let levels = LevelMap(film.track(.music, kit: kit))
        #expect(levels.peak(from: 0, to: one.length - 2) > 0.01 && levels.peak(from: second, to: second + two.length) < 0.0005)
    }

    @Test("A switch turns a track off, and every fader reaches its own")
    func desk() {
        let stems: [Reel.Stem: Audio] = [.voices: tone(6, 300, 0.2), .room: tone(6, 90, 0.05), .foley: tone(6, 900, 0.1), .music: tone(6, 500, 0.2)]
        let whole = Reel.mix(stems, MixSettings()).report
        for stem in Reel.Stem.allCases {
            var mix = MixSettings()
            mix.mute(stem, true)
            #expect(mix.isMuted(stem) && mix.gain(stem) == 0)
            let report = Reel.mix(stems, mix).report
            switch stem {
            case .voices: #expect(report.voices <= -99)
            case .room: #expect(report.room <= -99)
            case .music: #expect(report.music <= -99 && report.voiceOverMusic == nil)
            case .foley: #expect(report.voices == whole.voices)
            }
            mix.mute(stem, false)
            #expect(mix == MixSettings())
            mix[stem] = -30
            #expect(mix[stem] == -30 && mix != MixSettings())
        }
        // Stepping back is what makes room for the words.
        #expect((Reel.mix(stems, MixSettings(music: 0, duck: 12)).report.voiceOverMusic ?? 0) > (Reel.mix(stems, MixSettings(music: 0, duck: 0)).report.voiceOverMusic ?? 0) + 8)
    }

    @Test("The advice follows the faders")
    func advice() {
        let stems: [Reel.Stem: Audio] = [.voices: tone(6, 300, 0.2), .room: tone(6, 300, 0.02), .foley: tone(1), .music: tone(6, 500, 0.2)]
        func advice(_ mix: MixSettings) -> [String: Bool] { Dictionary(uniqueKeysWithValues: MixAdvice.of(Reel.mix(stems, mix).report).map { ($0.id, $0.isGood) }) }
        #expect(advice(MixSettings(music: -9, duck: 6)) == ["music": true, "room": true])
        #expect(advice(MixSettings(music: 3, duck: 0))["music"] == false)
        #expect(advice(MixSettings(room: 14))["room"] == false)
        #expect(advice(MixSettings(muted: ["room"]))["room"] == false)
    }

    @Test("Every noise of the library can be heard, and every mood is different music")
    func library() {
        for thing in SoundThing.all { #expect(kit.thing(thing.id).peak > 0.005, "\(thing.id) is silent") }
        #expect(Set(SoundThing.all.map(\.id)).count == SoundThing.all.count && Set(ScoreMood.all.map(\.piece)).count == ScoreMood.all.count)
        for mood in ScoreMood.all { #expect(ScoreMood.of(mood.piece) == mood && Score.compose(mood.piece, seconds: 20).count > 3, "\(mood.id) has no notes") }
        #expect(ScoreMood.of(ScoreSettings(tempo: 99)) == nil)
    }

    @Test("A line that was spoken again keeps its place, and a room without a voice is no take")
    func dubbing() {
        // Two seconds of hiss, a voice for one second, and hiss again: the microphone of a laptop.
        let rate = 44100.0
        func heard(from start: Double, loud: Float) -> [Float] {
            var seed: UInt64 = 7
            return (0 ..< Int(5 * rate)).map { i in
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let t = Double(i) / rate, hiss = (Float(seed >> 40) / Float(1 << 24) - 0.5) * 0.004
                return t > start && t < start + 1 ? hiss + Float(sin(t * 2 * .pi * 180)) * loud : hiss
            }
        }
        for late in [-0.4, 0, 0.3] {
            let take = DubTake(heard(from: 2 + late, loud: 0.1), rate: rate, cue: 2, line: 1)
            #expect(abs((take?.late ?? 9) - late) < 0.05 && abs((take?.audio.duration ?? 0) - 1.14) < 0.06, "\(late): \(take?.late ?? 9), \(take?.audio.duration ?? 0)")
            #expect((take?.audio.peak ?? 0) > 0.05)
        }
        #expect(DubTake(heard(from: 2, loud: 0), rate: rate, cue: 2, line: 1) == nil)
        #expect(DubTake([], rate: rate, cue: 2, line: 1) == nil)
        #expect(Audio.beep.duration < 0.1 && Audio.beep.peak > 0.05)
    }

    @Test("A needle rises at once and falls slowly")
    func needle() {
        var audio = Audio(seconds: 2)
        audio.add(tone(0.5, 440, 0.5), at: 0.5)
        let levels = LevelMap(audio)
        #expect(levels.needle(at: 0.3) <= -99 && levels.needle(at: 0.6) > -7 && levels.needle(at: 1.1) < levels.needle(at: 0.95) && levels.needle(at: 1.1) > -40 && levels.needle(at: 1.9) <= -99)
    }
}

@Suite("What a mixing lesson says to do next")
struct NextFaderTests {
    static let lessons: [(id: String, mix: MixLesson)] = Curriculum.all.compactMap { lesson in if case let .mix(mix) = lesson.activity { (lesson.id, mix) } else { nil } }

    @Test("Whoever follows the advice gets everything right", arguments: lessons.map(\.id))
    func leadsThere(id: String) throws {
        let mix = try #require(Self.lessons.first { $0.id == id }?.mix)
        var values = mix.controls.map(\.start), turns = 0
        while let next = mix.next(for: values), turns < 400 {
            turns += 1
            let range = mix.controls[next.control].range, step = (range.upperBound - range.lowerBound) * 0.02
            // A hand that tries both ways and keeps the better one, as far as it makes a difference.
            func after(_ way: Double) -> (values: [Double], distance: Double) {
                var tried = values
                tried[next.control] = min(max(tried[next.control] + way, range.lowerBound), range.upperBound)
                return (tried, mix.model(tried).first { $0.label == next.reading?.label }?.distance ?? 0)
            }
            let down = after(-step), up = after(step), goesUp = up.distance == down.distance ? next.isUp : up.distance < down.distance
            values = goesUp ? up.values : down.values
        }
        #expect(mix.next(for: values) == nil, "\(id) after \(turns) turns: \(mix.model(values).filter { !$0.isMet }.map(\.label))")
    }
}
