import FilmScience
import Foundation
import StageModel
import StudioCore
import Testing

@Suite("Reviews") struct ReviewTests {
    static func result(_ closeness: Double) -> Goal.Result { Goal.Result(isMet: closeness >= 1, closeness: closeness, reading: "x") }

    @Test("Help costs points but never fails finished work", arguments: [(100, 0, 100), (100, 2, 84), (64, 3, 60), (59, 1, 51), (4, 1, 0), (90, -2, 90)])
    func helped(score: Int, helps: Int, expected: Int) { #expect(Scoring.helped(score, helps: helps) == expected) }

    @Test("A take is worth what it held on average, and the notes talk about its worst moment")
    func take() {
        let good = [Self.result(1), Self.result(1)], poor = [Self.result(1), Self.result(0.2)]
        #expect(Scoring.take([]) == 0)
        #expect(Scoring.take([good, good]) == 100)
        let mixed = Scoring.take([good, poor])
        #expect(mixed < 100 && mixed > Scoring.take([poor, poor]))
        #expect(Scoring.worst([good, poor, good]).map(\.closeness) == [1, 0.2])
        #expect(Scoring.worst([]).isEmpty)
    }

    @Test("Guessing is worth less each time", arguments: [([1, 1], 100), ([2, 2], 50), ([1, 3], 60), ([4], 0), ([Int](), 0)])
    func spot(tries: [Int], expected: Int) { #expect(Scoring.spot(tries: tries) == expected) }

    @Test("Early and late are told apart")
    func cues() {
        let moments = [1.0, 2, 3]
        #expect(Review.cues(taps: moments, moments: moments, tolerance: 0.3).allSatisfy { $0.isGood })
        let early = Review.cues(taps: moments.map { $0 - 0.2 }, moments: moments, tolerance: 0.3), late = Review.cues(taps: moments.map { $0 + 0.2 }, moments: moments, tolerance: 0.3)
        #expect(early.contains { $0.text.contains("early") && !$0.isGood } && late.contains { $0.text.contains("late") && !$0.isGood })
        #expect(Review.cues(taps: [1, 1.5, 2, 3], moments: moments, tolerance: 0.3).contains { $0.text.contains("1 extra tap.") })
        #expect(Review.cues(taps: [], moments: moments, tolerance: 0.3) .map(\.text) == ["0 of 3 landed."])
    }

    @Test("A lost stretch is named by where it happened", arguments: [FollowLesson.Control.focus([]), .pan("a", x: 0.5), .boom, .dolly("a")])
    func follow(control: FollowLesson.Control) {
        #expect(Review.follow(control, samples: Array(repeating: 1, count: 60), helps: 0).allSatisfy { $0.isGood })
        let end = Review.follow(control, samples: Array(repeating: 1, count: 80) + Array(repeating: 0, count: 20), helps: 1)
        #expect(end.contains { $0.text.contains("near the end") } && end.contains { $0.text.contains("once") })
        #expect(!Review.follow(control, samples: [], helps: 0).isEmpty)
    }

    @Test("Every measured quality has something to say, both ways")
    func remarks() {
        for lesson in Curriculum.all {
            guard case let .stage(stage) = lesson.activity else { continue }
            for goal in stage.goals { #expect(goal.metric.praise.count > 10 && goal.metric.warning.count > 10 && goal.metric.praise != goal.metric.warning) }
        }
    }

    @Test("Board notes name each demand and every extra check")
    func board() {
        for lesson in Curriculum.all {
            guard case let .board(board) = lesson.activity else { continue }
            let solved = Review.board(board, board.solution, checks: 1, helps: 0)
            #expect(solved.count == board.demands.count + 1 && solved.allSatisfy { $0.isGood }, "\(lesson.id)")
            #expect(Review.board(board, board.solution, checks: 3, helps: 0).contains { $0.text.contains("3 times") })
        }
    }

    @Test("Meters print the way meters do", arguments: [(-23.4, "LUFS", "-23 LUFS"), (4.25, "dB", "4.2 dB"), (0.5, "", "50%"), (38, "%", "38%"), (6, "°", "6°")])
    func format(value: Double, unit: String, expected: String) { #expect(MixLesson.format(value, unit: unit) == expected) }
}

@Suite("Watching an answer being built") struct MixingTests {
    static func pair() -> (Setup, Setup) {
        var a = StageState(set: "office", camera: CameraState(focalLength: 25)), b = a
        a.camera.yaw = 3
        b.camera.yaw = -3
        b.camera.focalLength = 100
        b.camera.position = SIMD3(1, 2, 3)
        b.paint = ["walls": RGB(0.2, 0.4, 0.6)]
        return (Setup(state: a), Setup(state: b, grade: Grade(look: "noir", lookStrength: 1)))
    }

    @Test("It starts at one setup and ends exactly at the other")
    func ends() {
        let (a, b) = Self.pair()
        #expect(a.mixed(with: b, 0) == a && a.mixed(with: b, 1) == b && a.mixed(with: b, -1) == a && a.mixed(with: b, 9) == b)
    }

    @Test("Angles take the short way, glass moves in stops")
    func middle() {
        let (a, b) = Self.pair(), m = a.mixed(with: b, 0.5)
        #expect(abs(abs(m.state.camera.yaw) - .pi) < 0.01)
        #expect(abs(m.state.camera.focalLength - 50) < 0.01)
        #expect(abs((m.state.paint["walls"]?.x ?? 0) - 0.6) < 0.01)
    }
}

@Suite("Keeping something right") struct FollowTests {
    @Test("Every second of a take counts, even when the pictures stutter or stop")
    func sampling() {
        let lesson = FollowLesson(scene: "reel1", prompt: "", control: .pan("a", x: 0.5), camera: { camera, _ in camera })
        var session = FollowSession(lesson: lesson, performance: .waiting([], isFemale: { _ in true }, duration: 10), base: CameraState(focalLength: 50), people: [:])
        session.play(time: 0, x: 0, people: [:])
        session.play(time: 0.001, x: 0, people: [:])
        #expect(session.samples.count == 1)
        session.play(time: 2, x: 0, people: [:])
        #expect(session.samples.count == 61)
        session.play(time: 1, x: 0, people: [:], keeps: false)
        #expect(session.samples.count == 61)
        session.close()
        #expect(session.samples.count == 300)
        session.close()
        #expect(session.samples.count == 300)
    }

    @Test("A take that begins in the middle of a scene counts from there")
    func opening() {
        var track = ActorTrack(start: .zero, facing: 0, posture: .stand, isFemale: true)
        track.lines = [2, 6].map { .init(time: $0, duration: 1, text: "Go.", visemes: [], index: 0) }
        let play = Performance(duration: 10, tracks: ["a": track]), lesson = FollowLesson(scene: "ring1", prompt: "", control: .pan("a", x: 0.5), opens: 1, camera: { camera, _ in camera })
        var session = FollowSession(lesson: lesson, performance: play, base: CameraState(focalLength: 50), people: [:])
        #expect(abs(session.span.lowerBound - 5.3) < 1e-6 && session.span.upperBound == 10)
        session.play(time: 5.3, x: 0, people: [:])
        #expect(session.samples.count == 1)
        session.close()
        #expect((140 ... 141).contains(session.samples.count))
    }
}

@Suite("Changing your mind in production") struct ProductionTests {
    @Test("New blocking throws away everything that was shot")
    func restage() {
        var w = FilmProjectTests.work()
        w.cut(to: "one", at: 0)
        w.trim(from: 2, to: 6)
        w.restage()
        #expect(w.shots.isEmpty && w.cuts.isEmpty && w.performance == nil && w.start == 0.4 && w.end == nil)
    }

    @Test("Trimming keeps the picture that was on screen, and the edit stays inside")
    func trim() {
        var w = FilmProjectTests.work()
        w.cut(to: "one", at: 0)
        w.cut(to: "two", at: 3)
        w.cut(to: "three", at: 8)
        w.trim(from: 4, to: 7)
        #expect(w.range == 4 ... 7 && w.cuts == [Cut(time: 4, shot: "two")])
        w.trim(from: -5, to: 50)
        #expect(w.range == 0 ... 10)
        w.trim(from: 9.9, to: 1)
        #expect(w.length >= 0.49 && w.cuts.count == 1)
    }

    @Test("A new take of an angle replaces the player's old one and keeps its cuts")
    func takes() {
        var w = FilmProjectTests.work()
        let first = w.add(CameraTake(locked: CameraState(), duration: 10), angle: .closeA)
        w.cut(to: first, at: 2)
        let second = w.add(CameraTake(locked: CameraState(focalLength: 85), duration: 10), angle: .closeA)
        #expect(first == second && w.shots.count == 4 && w.cuts.last?.shot == second)
        #expect(w.add(CameraTake(locked: CameraState(), duration: 10), angle: nil) != w.add(CameraTake(locked: CameraState(), duration: 10), angle: nil))
        #expect(w.hasPlayersShots)
    }

    @Test("The stop is one decision for the whole scene")
    func stop() {
        var w = FilmProjectTests.work()
        w.shots[0].faceStops = 1
        w.expose(ExposureSettings(tStop: 5.6), whiteBalance: 4000)
        #expect(w.shots.allSatisfy { $0.take.base.exposure.tStop == 5.6 && $0.take.base.whiteBalance == 4000 && $0.faceStops == nil } && w.state.camera.exposure.tStop == 5.6)
    }

    @Test("Jobs can be taken and handed back")
    func jobs() {
        var film = FilmProject(story: .named("reel")) { _ in nil }
        #expect(film.nextJob == .casting)
        film.finish(.casting)
        film.recast("a", as: "sam")
        film.grade.saturation = 0.2
        film.finish(.colour)
        #expect(film.nextJob == .design && film.isPlayers(.colour))
        film.leaveToCrew(.colour)
        film.leaveToCrew(.casting)
        #expect(film.done.isEmpty && film.grade.saturation == 1 && film.cast == ScriptScene.defaultCast[Story.named("reel").scenes[0].id])
        for job in FilmProject.Job.allCases { film.finish(job) }
        #expect(film.nextJob == nil)
    }

    @Test("The poster frame stays inside the picture")
    func poster() {
        var film = FilmProject(story: .named("reel")) { _ in nil }
        film.scenes = [FilmProjectTests.work()]
        film.scenes[0].cut(to: "one", at: 0)
        #expect(film.posterMoment > FilmProject.titleLength)
        film.posterTime = 9999
        guard case .scene = film.moment(at: film.posterMoment - 0.01) else { Issue.record("The poster shows no picture"); return }
    }
}
