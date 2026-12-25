import FilmScience
import Foundation
import StageModel
import StudioCore
import Testing
import simd

@Suite("Point of view") struct PointOfViewTests {
    static func reading(camera x: Float, _ y: Float, _ z: Float) -> StageReading {
        var camera = CameraState(focalLength: 35)
        camera.position = SIMD3(x, y, z)
        camera.aim(at: SIMD3(0, 1.68, 0))
        return StageReading(state: StageState(set: "office", camera: camera), people: ["a": Landmarks(standing: 1.8, at: .zero, facing: SIMD3(0, 0, 1)), "b": Landmarks(standing: 1.8, at: SIMD3(0, 0, 2), facing: SIMD3(0, 0, -1))])
    }

    @Test("Standing beside somebody’s eyes is seeing with them")
    func eyeline() throws {
        let beside = Self.reading(camera: 0.3, 1.68, 1.9), across = Self.reading(camera: 3, 1.68, 1)
        let near = try #require(Metric.offEyeline("a", "b").value(beside)), far = try #require(Metric.offEyeline("a", "b").value(across))
        #expect(near < 12 && far > 60)
        #expect(Metric.offScreen("b").value(beside) == 1 && Metric.inFrame("a").value(beside) == 1)
    }

    @Test("Whoever is in the picture cannot be off screen, and nobody at all is")
    func offScreen() {
        let wide = Self.reading(camera: 0.4, 1.68, 5)
        #expect(Metric.offScreen("b").value(wide) == 0 && Metric.inFrame("b").value(wide) == 1)
        #expect(Metric.offScreen("nobody").value(wide) == 1)
    }

    @Test("Our own gear counts as soon as a corner of it is in the picture")
    func gear() {
        var reading = Self.reading(camera: 0, 1.68, 5)
        #expect(Metric.gearInShot.value(reading) == 0)
        let face = SIMD3<Float>(0, 1.68, 0)
        reading.state.grip = [GripPiece(id: "low", kind: .bounce, position: SIMD3(0, 0.1, 3), target: face), GripPiece(id: "behind", kind: .flag, position: SIMD3(0, 1.68, 7), target: face)]
        #expect(reading.gearInShot.isEmpty)
        reading.state.grip.append(GripPiece(id: "corner", kind: .flag, position: SIMD3(1.4, 1.68, 2), target: face))
        reading.state.lights = [FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(0.2, 2, 1), target: face)]
        #expect(reading.gearInShot == ["corner", "key"])
    }
}

@Suite("Moments in a scene") struct MomentTests {
    static let actors = [ActorState(id: "a", cast: "mara", position: .zero, facing: 0), ActorState(id: "b", cast: "sam", position: SIMD3(0, 0, 1.5), facing: .pi)]
    static let play = PerformanceBuilder(actors: actors, isFemale: [:], recordings: [0: .init(duration: 2), 1: .init(duration: 1), 3: .init(duration: 1.5)]).build([
        SceneCue("a", .speak("One.")), SceneCue("b", .speak("Two.")), SceneCue("b", .pause(1)), SceneCue("a", .speak("Three.")),
    ])

    private func times(_ moments: CueLesson.Moments) -> [Double] {
        moments.times(in: Self.play) { _ in [] }
    }

    @Test("A silence is a gap that somebody could fill")
    func silences() {
        let lines = Self.play.lines.map(\.line)
        #expect(lines.count == 3 && Self.play.silences.count == 2)
        #expect(abs(Self.play.silences[0].lowerBound - (lines[1].time + 1)) < 0.001 && abs(Self.play.silences[0].upperBound - lines[2].time) < 0.001)
        #expect(Self.play.silences[1].upperBound == Self.play.duration)
        // The first ends just before the next word. The last ends the scene a breath after it.
        let ends = times(.silences(lead: 0.2))
        #expect(ends.count == 2 && abs(ends[0] - (lines[2].time - 0.2)) < 0.001 && abs(ends[1] - (lines[2].time + 1.5 + 0.6)) < 0.001)
    }

    @Test("Words land on whoever did not say them")
    func hearing() {
        let lines = Self.play.lines.map(\.line)
        #expect(times(.hearing("a", lag: 0.1)).map { ($0 * 1000).rounded() } == [((lines[1].time + 1.1) * 1000).rounded()])
        #expect(times(.hearing("b", lag: 0)).count == 2)
    }
}

@Suite("Lessons that tell") struct TellingTests {
    @Test("Every answer that is a picture has its own")
    func stills() {
        for lesson in Curriculum.all {
            guard case let .spot(spot) = lesson.activity else { continue }
            for round in spot.rounds {
                #expect(round.pictures.count < 3 || round.pictures.count == round.options.count, "\(lesson.id): \(round.question)")
                #expect((round.first == nil) == round.caption.isEmpty)
                #expect(round.first == nil || round.pictures.count >= 3)
            }
        }
    }

    @Test("The right answer is not always in the same place")
    func places() {
        for lesson in Curriculum.all {
            guard case let .spot(spot) = lesson.activity, spot.rounds.count > 2 else { continue }
            #expect(Set(spot.rounds.compactMap { $0.options.firstIndex(where: \.isRight) }).count > 1, "\(lesson.id)")
        }
    }

    @Test("Nobody has to act to be read: small on a stage is large in a close-up")
    func nod() throws {
        guard case let .mix(mix) = try #require(Lesson.named("ac.small")).activity else { return }
        let far = mix.model([8, 32, 6]), near = mix.model([8, 75, 1.8])
        #expect(near[1].value > far[1].value * 5)
    }

    @Test("Suspense is the time between our knowing and theirs")
    func suspense() throws {
        guard case let .mix(mix) = try #require(Lesson.named("wr.secret")).activity else { return }
        #expect(mix.model([1, 6, 8])[1].value == 5)
        // Nobody can be afraid for somebody who already knows.
        #expect(mix.model([7, 3, 8])[1].value == 0)
    }
}

@Suite("Whose film is it") struct ViewpointTests {
    /// Two people, five lines and a long silence, covered from every angle.
    static func scene() -> SceneWork {
        var work = SceneWork(scene: "reel1", state: StageState(set: "office", actors: [ActorState(id: "a", cast: "walter", position: .zero, facing: 0), ActorState(id: "b", cast: "ines", position: SIMD3(0, 0, 2), facing: .pi)]))
        let cues = [SceneCue("b", .speak("One.")), SceneCue("a", .speak("Two.")), SceneCue("a", .pause(1.5)), SceneCue("b", .speak("Three.")), SceneCue("a", .speak("Four.")), SceneCue("b", .speak("Five."))]
        work.performance = PerformanceBuilder(actors: work.state.actors, isFemale: [:], recordings: [0: .init(duration: 3.4), 1: .init(duration: 3.4), 3: .init(duration: 3.4), 4: .init(duration: 3.4), 5: .init(duration: 3.4)]).build(cues)
        work.shots = AutoCrew.Angle.allCases.map { angle in
            var camera = CameraState()
            camera.focalLength = angle == .closeA ? 75 : 40
            return Shot(id: angle.rawValue, name: angle.name, angle: angle, take: CameraTake(locked: camera, duration: 24), isPlayers: false)
        }
        return work
    }

    private func told(_ cuts: [(Double, AutoCrew.Angle)], through eyes: String) -> Double {
        var work = Self.scene()
        work.viewpoint = eyes
        work.cuts = cuts.map { Cut(time: $0.0, shot: $0.1.rawValue) }
        return Critics.judgeTelling(work).score
    }

    @Test("The company cuts a scene from the side of the one it belongs to", arguments: ["a", "b"])
    func company(eyes: String) {
        var work = Self.scene()
        work.viewpoint = eyes
        work.cuts = AutoCrew.edit(work)
        #expect(Critics.judgeTelling(work).score > 0.85)
        work.viewpoint = eyes == "a" ? "b" : "a"
        let other = Critics.judgeTelling(work).score
        work.viewpoint = eyes
        #expect(Critics.judgeTelling(work).score > other)
    }

    @Test("Staying on the wrong face, coming close too early and cutting into a silence all cost")
    func faults() {
        let silence = Self.scene().performance?.silences.first
        guard let silence else { Issue.record("There is no silence"); return }
        let good: [(Double, AutoCrew.Angle)] = [(0.4, .master), (4.4, .overA), (silence.upperBound - 0.3, .overB), (13.2, .closeA)]
        let best = told(good, through: "a")
        #expect(best > 0.85)
        #expect(told([(0.4, .master), (4.4, .overB), (13.2, .closeB)], through: "a") < best - 0.2)
        #expect(told([(0.4, .closeA), (4.4, .overB), (13.2, .closeA)], through: "a") < best)
        #expect(told([(0.4, .master), (4.4, .overA), (silence.lowerBound + 0.6, .overB), (13.2, .closeA)], through: "a") < best - 0.1)
        #expect(told([(0.4, .master)], through: "a") < 0.7)
    }

    @Test("Nobody’s scene is shared fairly")
    func outside() {
        #expect(told([(0.4, .master), (4.4, .overA), (9.5, .overB), (13.2, .closeA)], through: SceneWork.nobody) > told([(0.4, .master), (4.4, .overA), (13.2, .closeA)], through: SceneWork.nobody))
    }

    @Test("A rule reaches the camera team, the editor and the press")
    func rules() {
        var film = FilmProject(story: .named("reel")) { _ in nil }
        film.scenes = [Self.scene()]
        film.scenes[0].cuts = AutoCrew.edit(film.scenes[0])
        let before = film.scenes[0].cuts.count
        #expect(before > 4 && !film.keeps(.threeCuts) && !film.keeps(.oneLens) && film.keeps(.noMusic))
        film.obey(.threeCuts)
        #expect(film.rule == .threeCuts && film.scenes[0].cuts.isEmpty && film.scenes[0].shots.count == 6)
        film.scenes[0].cuts = AutoCrew.edit(film.scenes[0])
        #expect((3 ... 4).contains(film.scenes[0].cuts.count) && film.keeps(.threeCuts))
        // Another lens means other shots. What the player filmed stays.
        film.scenes[0].add(CameraTake(locked: CameraState(), duration: 24), angle: .closeB)
        film.obey(.oneLens)
        #expect(film.scenes[0].shots.count == 1 && film.scenes[0].shots[0].isPlayers)
        film.obey(nil)
        #expect(film.rule == nil)
    }

    @Test("An editor who has cut the film keeps the cut when the rule or the side changes")
    func playersCut() {
        var film = FilmProject(story: .named("reel")) { _ in nil }
        film.scenes = [Self.scene()]
        film.scenes[0].cuts = AutoCrew.edit(film.scenes[0])
        film.finish(.editing)
        let mine = film.scenes[0].cuts
        film.obey(.threeCuts)
        film.tell(0, through: "b")
        #expect(film.scenes[0].cuts == mine && film.scenes[0].eyes == "b" && !film.keeps(.threeCuts))
    }

    @Test("Trimming keeps the opening and never repeats a shot")
    func trimming() {
        let cuts = [(0.4, "wide"), (3.0, "one"), (3.5, "two"), (6.0, "one"), (8.0, "two"), (12.0, "one")].map { Cut(time: $0.0, shot: $0.1) }
        let kept = AutoCrew.trimmed(cuts, to: 3, until: 15)
        #expect(kept.count <= 4 && kept[0] == cuts[0])
        #expect(zip(kept, kept.dropFirst()).allSatisfy { $0.shot != $1.shot })
        #expect(AutoCrew.trimmed(cuts, to: 9, until: 15) == cuts)
    }

    @Test("Films saved before there were rules still open")
    func oldFiles() throws {
        var film = FilmProject(story: .named("salt")) { _ in nil }
        film.scenes = [SceneWork(scene: "salt1", state: StageState(set: "desert"))]
        let data = try JSONEncoder().encode(film), text = try #require(String(bytes: data, encoding: .utf8))
        #expect(!text.contains("viewpoint") && !text.contains("\"rule\""))
        #expect(try JSONDecoder().decode(FilmProject.self, from: data) == film && film.scenes[0].eyes == "a")
    }

    @Test("What the actors are given to do is noticed", arguments: Story.all.flatMap(\.scenes).map(\.id))
    func acting(scene: String) {
        var work = SceneWork(scene: scene, state: StageState(set: "office"))
        let page = Critics.judgeActing(work)
        work.reading = Reading(verbs: Dictionary(uniqueKeysWithValues: work.script.beats.indices.map { ($0, Emotion.sad) }))
        let flat = Critics.judgeActing(work)
        #expect(page.score >= 0.5 && flat.score < 0.4 && !page.note.isEmpty, "\(scene): page \(page), flat \(flat)")
    }

    @Test("A note for one line sends the scene back to rehearsal, and handing the job back takes it away")
    func notes() {
        var film = FilmProject(story: .named("reel")) { _ in nil }
        film.scenes = [SceneWork(scene: "reel1", state: StageState(set: "office"))]
        film.scenes[0].performance = Performance(duration: 10, tracks: [:])
        film.direct(0, 1, .init(verb: .warm))
        #expect(film.scenes[0].reading?[1].verb == .warm && film.scenes[0].performance == nil)
        film.direct(0, 1, .init())
        #expect(film.scenes[0].reading == nil)
        film.direct(0, 4, .init(isCut: true))
        film.leaveToCrew(.direction)
        #expect(film.scenes[0].reading == nil)
    }
}
