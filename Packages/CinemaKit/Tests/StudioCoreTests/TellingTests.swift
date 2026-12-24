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
