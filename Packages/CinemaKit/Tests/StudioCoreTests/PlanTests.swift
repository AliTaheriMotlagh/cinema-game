import FilmScience
import Foundation
import StageBench
import StageModel
import StudioCore
import Testing

/// The plan is worked out from what really stands on the set, so these tests build one and let the crew film on it.
struct PlanTests {
    private func example(_ change: (inout Story) -> Void = { _ in }) throws -> (film: FilmProject, plan: ProductionPlan) {
        let bench = try StageBench()
        var story = Story.example()
        change(&story)
        for place in story.locations ?? [] { bench.content.add(place) }
        let film = try bench.film(story), calls = try film.scenes.map(bench.call)
        let plan = ProductionPlan(film, manifests: { try? bench.content.manifest($0) }, people: { i, t in film.scenes[i].performance.map { calls[i].people(film.scenes[i].state, $0, at: t) } ?? [:] })
        return (film, plan)
    }

    private func warnings(_ plan: ProductionPlan, _ kind: String) -> [ProductionPlan.Warning] { plan.warnings.filter { $0.id.hasPrefix(kind) } }

    @Test func `A film that was made in the game comes back as days, setups and lamps`() throws {
        let (film, plan) = try example()
        #expect(plan.scenes.count == 2 && plan.scenes[0].light == .day && plan.scenes[1].light == .night && plan.scenes[1].isExterior)
        #expect(plan.setups.count >= 6 && Set(plan.setups.map(\.number)).count == plan.setups.count)
        // The crew has set the camera for the window in the flat, and nobody burns out where the lamps were set.
        #expect(film.scenes[0].state.camera.whiteBalance > 6000 && film.scenes[0].state.camera.exposure.neutralDensity > 0)
        let first = try #require(film.scenes[0].shots.first { $0.angle == .closeA })
        #expect((-1.5 ... 1).contains(first.faceStops ?? 0))
        // Everything that is on the screen is shot once, and nothing is planned that nobody will see.
        #expect(abs(plan.seconds - film.scenes.map { $0.range.upperBound - $0.range.lowerBound }.reduce(0, +)) < 1.5)
        #expect(Set(plan.days.flatMap { $0.slots.map(\.scene) }) == [0, 1])
        for day in plan.days { #expect(day.wrap > day.call && day.wrap - day.call <= 12, "day \(day.number)") }
        #expect(Set(plan.calls.keys) == ["a", "b"] && plan.crew >= 4)
        // Nobody carries a truck of lamps up to the third floor.
        #expect(!plan.lamps.isEmpty && plan.scenes[1].watts > 0 && plan.scenes[0].watts < 1300)
        #expect(plan.scenes.allSatisfy { !$0.heading.isEmpty })
        // The evening sun in the window is worth a word, and nobody stands in the sofa.
        #expect(!warnings(plan, "beam").isEmpty && warnings(plan, "stands").isEmpty)
        #expect(Set(plan.warnings.map(\.id)).count == plan.warnings.count)
    }

    @Test func `What is missing on the shelf is missing in the plan`() throws {
        let (_, rich) = try example()
        let (film, poor) = try example { story in
            var kit = Kit()
            kit.lenses = [24]
            kit.lamps = [:]
            kit.crew = 2
            kit.sensitivity = 200
            kit.hours = 8
            story.kit = kit
        }
        #expect(!warnings(poor, "lens").isEmpty && warnings(rich, "lens").isEmpty)
        #expect(!warnings(poor, "lamps").isEmpty && !warnings(poor, "noise.iso").isEmpty)
        #expect(poor.scenes.map(\.minutes).reduce(0, +) > rich.scenes.map(\.minutes).reduce(0, +))
        #expect(poor.days.count >= rich.days.count)
        var kit = Kit()
        kit.prices = ["food": 10]
        let line = try #require(Budget(poor, kit: kit).lines.first { $0.id == "food" })
        #expect(line.total == Double(line.count) * 10 && Budget(poor, kit: kit).total > line.total)
        #expect(film.isOwn)
    }

    @Test func `Every scene knows who wears what, and what has to be in the room`() throws {
        let (film, plan) = try example(), lists = Breakdown.all(in: film, plan: plan)
        #expect(lists.count == 2 && lists.allSatisfy { $0.people.count == 2 && $0.people.allSatisfy { !$0.clothes.isEmpty } && !$0.objects.isEmpty })
        #expect(lists[0].things.contains { $0.name == "Sofa" && $0.count == 1 } && lists[1].things.isEmpty)
        #expect(Checklist.answered(in: film, plan: plan).isSuperset(of: ["sentence", "change", "draft", "purpose", "proplist", "days"]))
    }
}
