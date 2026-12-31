import FilmScience
import Foundation
import SoundLab
import StageBench
import StageModel
import StudioCore
import Testing
import Wording

@Suite("Scoring") struct ScoringTests {
    @Test("Each tap counts once and stray taps cost")
    func hits() {
        let (hits, stray) = Scoring.hits(taps: [1.0, 1.05, 5], moments: [1, 2], tolerance: 0.2)
        #expect(hits[0].error == 0 && hits[1].error == nil && stray == 2)
        #expect(Scoring.cues(taps: [1, 2], moments: [1, 2], tolerance: 0.2) == 100)
        #expect(Scoring.cues(taps: [1.19, 2.19], moments: [1, 2], tolerance: 0.2) < 60)
    }

    @Test("Stars follow the score")
    func stars() { #expect([0, 59, 60, 78, 92, 100].map(Scoring.stars) == [0, 0, 1, 2, 3, 3]) }

    @Test("Being close is worth more than being far")
    func closeness() {
        let goal = Goal("Stop", .tStop, 2 ... 2.8)
        func check(_ t: Double) -> Goal.Result { goal.check(StageReading(state: StageState(set: "x", camera: CameraState(exposure: ExposureSettings(tStop: t))), people: [:])) }
        #expect(check(2.4).isMet && check(3.2).closeness > check(5.6).closeness)
    }
}

@Suite("Film project") struct FilmProjectTests {
    static func work() -> SceneWork {
        var w = SceneWork(scene: "reel1", state: StageState(set: "office"))
        w.performance = Performance(duration: 10, tracks: [:])
        w.shots = ["one", "two", "three"].map { Shot(id: $0, name: $0, angle: nil, take: CameraTake(locked: CameraState(), duration: 10), isPlayers: true) }
        return w
    }

    @Test("Cutting keeps the edit in order, without repeats")
    func cutting() {
        var w = Self.work()
        w.cut(to: "one", at: 5)
        #expect(w.cuts.map(\.time) == [0.4])
        w.cut(to: "two", at: 4)
        w.cut(to: "three", at: 7)
        w.cut(to: "one", at: 2)
        #expect(w.cuts.map(\.shot) == ["one", "two", "three"])
        #expect(w.cut(at: 4.5)?.shot == "two")
        w.moveCut(1, to: 99)
        #expect(w.cuts[1].time < w.cuts[2].time)
        w.removeCut(0)
        #expect(w.cuts[0].shot == "two" && w.cuts[0].time == 0.4)
        w.removeShot("two")
        #expect(w.cuts.map(\.shot) == ["three"])
        w.cut(to: "missing", at: 3)
        #expect(w.cuts.count == 1)
    }

    /// Films from before the voices spoke Persian stay English. New ones speak the language they were begun in.
    @Test("A film is acted in one language, and in another only from the beginning")
    func tongues() throws {
        let bench = try StageBench()
        func film(_ story: String = "reel") -> FilmProject { FilmProject(story: .named(story)) { try? bench.content.manifest($0) } }
        var persian = Wording.$rehearsed.withValue(.persian) { film() }, english = film()
        #expect(persian.tongue == .persian && english.tongue == .english)
        let line = try #require(persian.scenes.lazy.flatMap(\.script.beats).compactMap { if case let .line(text) = $0.kind { text } else { nil } }.first)
        #expect(persian.scenes[0].spoken(line).unicodeScalars.contains { (0x600 ... 0x6FF).contains($0.value) } && english.scenes[0].spoken(line) == line)
        // A real film speaks its own language, whoever begins with it.
        #expect(Wording.$rehearsed.withValue(.persian) { film("murder") }.tongue == .english && film("subject").tongue == .persian)
        // Whoever plays in the language of the actors needs no words under the picture.
        #expect(persian.showsSubtitles && !english.showsSubtitles)
        #expect(!Wording.$rehearsed.withValue(.persian) { persian.showsSubtitles })
        persian.scenes[0].performance = Performance(duration: 5, tracks: [:])
        persian.speak(.persian)
        #expect(persian.scenes[0].performance != nil)
        persian.speak(.english)
        #expect(persian.scenes[0].performance == nil && persian.tongue == .english)
        // A film on the shelf from before.
        english.scenes[0].tongue = nil
        #expect(english.tongue == .english && english.scenes[0].spoken(line) == line)
    }

    @Test("Exposure correction lands on target within the limits of the camera", arguments: [-6.0, -3, -1, 0.05, 1, 2.5, 5, 8])
    func expose(off: Double) {
        let e = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 2)
        let after = off + e.stops(to: AutoCrew.expose(e, faceStops: off))
        #expect(abs(after + 0.1) < (off < -5 ? 1.2 : 0.4), "\(off) became \(after)")
    }
}

@Suite("The crew makes a film", .serialized) struct CrewTests {
    @Test("Every story can be finished without the player, and the critics watch it", arguments: Story.all.map(\.id))
    func films(id: String) throws {
        let bench = try StageBench(), film = try bench.film(.named(id))
        #expect(film.isShot)
        for scene in film.scenes {
            // Every angle of the crew, and every place where the camera stood when the film was made.
            #expect(scene.shots.count == AutoCrew.Angle.allCases.count + (scene.script.original?.views.count ?? 0))
            #expect(scene.cuts.count >= 3, "\(scene.scene) has \(scene.cuts.count) cuts")
            #expect(scene.cuts.allSatisfy { scene.shot($0.shot) != nil && scene.range.contains($0.time) })
        }
        // The timeline has no holes: title, every scene, credits, end.
        #expect(film.moment(at: 0) == .title(0) && film.moment(at: film.length + 1) == .end)
        for i in film.scenes.indices {
            guard case let .scene(index, _, _, isCut) = film.moment(at: film.start(ofScene: i) + 0.001) else { Issue.record("Scene \(i) is missing"); continue }
            #expect(index == i && isCut)
        }
        let report = try bench.judge(film)
        #expect(report.score >= 65, "\(id): \(report.crafts.map { "\($0.name) \($0.score)" })")
        #expect(try #require(report.crafts.first { $0.name == "Camera" }?.score) >= 75)
        #expect(report.reviews.count == 3 && report.reviews.allSatisfy { (1 ... 5).contains($0.stars) })
        let saved = try JSONDecoder().decode(FilmProject.self, from: JSONEncoder().encode(film))
        #expect(saved == film)

        // A careless film is marked down.
        var bad = film
        for i in bad.scenes.indices {
            bad.scenes[i].cuts = [Cut(time: bad.scenes[i].range.lowerBound, shot: bad.scenes[i].shots[0].id)]
            for k in bad.scenes[i].shots.indices { bad.scenes[i].shots[k].take.base.focusDistance = 0.5; bad.scenes[i].shots[k].faceStops = -6 }
        }
        bad.grade.saturation = 0
        let careless = try bench.judge(bad)
        #expect(careless.score < report.score - 12)
    }

    @Test("A shot over the shoulder has a shoulder in it", arguments: Story.all.map(\.id))
    func shoulders(id: String) throws {
        let bench = try StageBench(), film = FilmProject(story: .named(id)) { try? bench.content.manifest($0) }
        for work in film.scenes where work.state.actors.count == 2 {
            let manifest = try bench.content.manifest(work.state.set)
            let call = try CrewCall(troupe: Troupe(content: bench.content.folder, cast: work.state.actors.map(\.cast)), manifest: manifest)
            let performance = call.rehearse(work), people = call.people(work.state, performance, at: call.lightingMoment(performance))
            for (angle, back) in [(AutoCrew.Angle.overA, "b"), (.overB, "a")] {
                let camera = AutoCrew.camera(angle, base: work.state.camera, people: people, manifest: manifest)
                let near = try #require(people[back]), place = CameraGeometry(camera).project(near.eyes)?.frame.x
                let fromEdge = place.map { min(abs($0), abs(1 - $0)) } ?? 1
                #expect(fromEdge < 0.2, "\(work.scene) \(angle): \(place ?? .nan)")
            }
        }
    }

    @Test("Recasting throws away what was shot, and credits name whoever did the job")
    func recast() throws {
        let bench = try StageBench()
        var film = try bench.film(.named("inventory"))
        film.recast("a", as: "ruth")
        #expect(film.scenes.allSatisfy { $0.shots.isEmpty && $0.performance == nil && $0.state.actor("a")?.cast == "ruth" })
        film.done = [.editing]
        let credits = film.credits(player: "Ada", earned: ["writer"])
        #expect(credits.count == Role.all.count)
        #expect(credits.first { $0.role.id == "editor" }?.name == "Ada")
        #expect(credits.first { $0.role.id == "writer" }?.name == "Ada")
        #expect(credits.first { $0.role.id == "colorist" }?.name == "The Company")
        #expect(credits.first { $0.role.id == "actor" }?.name.contains("Ruth") == true)
    }

    @Test("The right face for the part scores higher")
    func casting() {
        #expect(Critics.fit(.named("walter"), story: "reel", part: "a") > Critics.fit(.named("sam"), story: "reel", part: "a") + 0.2)
        for story in Story.all { for part in ["a", "b"] { #expect(CastMember.all.contains { Critics.fit($0, story: story.id, part: part) > 0.8 }) } }
    }
}

@Suite("Saving") struct VaultTests {
    let vault = Vault(folder: FileManager.default.temporaryDirectory.appending(path: "RollCreditsTests-\(UUID().uuidString)"))

    @Test("Progress keeps the best score and counts attempts")
    func progress() throws {
        var p = Progress()
        #expect(p.record("dp.nd", score: 70) && !p.record("dp.nd", score: 50))
        #expect(p.best("dp.nd") == 70 && p.records["dp.nd"]?.attempts == 2 && p.isPassed("dp.nd"))
        try vault.save(p)
        #expect(vault.loadProgress() == p)
        try FileManager.default.removeItem(at: vault.folder)
    }

    @Test("A role is earned only when all its lessons are passed")
    func earned() throws {
        var p = Progress()
        let lessons = Lesson.lessons(for: "gaffer")
        for l in lessons.dropLast() { p.record(l.id, score: 90) }
        #expect(!p.hasEarned("gaffer"))
        try p.record(#require(lessons.last?.id), score: 60)
        #expect(p.hasEarned("gaffer") && p.earned == ["gaffer"] && p.next != nil)
    }

    @Test("A damaged file is set aside, not lost")
    func damaged() throws {
        try FileManager.default.createDirectory(at: vault.folder, withIntermediateDirectories: true)
        let file = vault.folder.appending(path: "progress.json")
        try Data("not json".utf8).write(to: file)
        #expect(vault.loadProgress() == Progress())
        let left = try FileManager.default.contentsOfDirectory(atPath: vault.folder.path)
        #expect(left.count == 1 && left[0].contains("damaged"))
        try FileManager.default.removeItem(at: vault.folder)
    }
}
