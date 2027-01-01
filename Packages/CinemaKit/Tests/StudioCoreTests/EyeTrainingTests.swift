import Foundation
import StageBench
import StageModel
import StudioCore
import Testing
import Wording

@Suite("Practice for the eye", .serialized) struct EyeTrainingTests {
    /// A bench of its own. The tests inside the scenes go on at the same moment, and two hands at one bench lock each other up.
    @MainActor private static var bench: StageBench?

    @MainActor private static func open(_ id: String) throws -> (scene: InsideScene, troupe: Troupe) {
        let bench = try bench ?? StageBench(quality: .light)
        Self.bench = bench
        let scene = try bench.inside(id)
        return try (scene, bench.troupe(Array(Set(scene.film.actors.map(\.cast)))))
    }

    @Test("Every scene has questions that somebody can answer", arguments: InsideTests.films)
    @MainActor func questions(_ id: String) throws {
        let (scene, troupe) = try Self.open(id)
        var asked: Set<String> = []
        for seed in UInt64(1) ... 6 {
            let training = EyeTraining(seed: seed)
            for i in 0 ..< EyeTraining.length {
                let one = try #require(training.question(i, in: scene, troupe: troupe), "\(id): nothing to ask in round \(seed), number \(i)")
                #expect(one == training.question(i, in: scene, troupe: troupe), "The same number asks something else")
                #expect(one.ways.count == 4 && Set(one.ways.map(\.id)).count == 4 && one.ways.contains(one.answer) && !one.answer.isFilm && one.ways.allSatisfy { !$0.isFilm })
                #expect(one.version.changed == [one.answer.station] && scene.settled(one.version) == one.version)
                for way in one.ways where way != one.answer { #expect(!EyeTraining.isMixedUp(way, one.answer), "\(id): \(way.id) could be right as well as \(one.answer.id)") }
                let alike = one.ways.filter { $0.station == one.answer.station }.count
                if i < 2 { #expect(alike <= 4) } else if i == 4 { #expect(alike >= 2, "\(id): the last question is no harder than the first") }
                asked.insert(one.answer.id)
            }
        }
        print("PLAY", id, asked.sorted())
        #expect(asked.count >= 8, "\(id) asks the same again and again: \(asked.sorted())")
        #expect(Set(asked.map { $0.split(separator: ".")[0] }).count >= 3)
    }

    @Test("Every round comes from five scenes, and sooner or later from all of them")
    func rounds() {
        // The more scenes there are, the more rounds it takes.
        let rounds = (1 ... UInt64(InsideTests.films.count)).map { EyeTraining(seed: $0).scenes }
        #expect(rounds.allSatisfy { Set($0).count == EyeTraining.length })
        #expect(Set(rounds.joined()).count == InsideTests.films.count && Set(rounds).count > 10)
        #expect(EyeTraining.score(right: 5) == 100 && EyeTraining.score(right: 0) == 0 && EyeTraining.score(right: 3) == 60)
    }
}
