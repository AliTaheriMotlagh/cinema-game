import StageEngine
import StudioCore
import Testing

/// The words about the equipment and its geometry live in two places. Here they meet.
@Suite("The equipment room")
struct EquipmentTests {
    private func present(_ item: String, _ model: String) -> [String] { EquipmentModel.find(item, model)?.parts.map(\.id) ?? [] }

    @Test func `Everything on the shelves has words, and every word has something on the shelves`() {
        #expect(Equipment.all.count > 40)
        #expect(Set(Equipment.all.map(\.id)).count == Equipment.all.count)
        #expect(Set(Equipment.all.map(\.id)) == Set(EquipmentModel.shelves.map(\.item)))
        for shelf in EquipmentModel.shelves {
            guard let item = Equipment.named(shelf.item) else { Issue.record("No words for \(shelf.item)"); continue }
            #expect(item.models.map(\.id) == shelf.models, "\(shelf.item)")
        }
    }

    @Test func `Every part and every handle has a name, in every model`() throws {
        for item in Equipment.all {
            var seen: Set<String> = [], handles: Set<String> = []
            for model in item.models {
                let made = try #require(EquipmentModel.find(item.id, model.id), "\(item.id)/\(model.id)")
                let ids = made.parts.map(\.id), named = item.parts(of: model.id, present: Set(ids)).map(\.id)
                #expect(Set(ids) == Set(named), "\(item.id)/\(model.id)")
                #expect(Set(ids).count == ids.count, "\(item.id)/\(model.id)")
                seen.formUnion(ids)
                handles.formUnion(made.actions.map(\.id))
                #expect(!model.call.isEmpty && !model.spec.isEmpty)
            }
            #expect(handles == Set(item.actions.map(\.id)), "\(item.id)")
            #expect(!item.jobs.isEmpty && item.jobs.allSatisfy { id in Role.all.contains { $0.id == id } }, "\(item.id): \(item.jobs)")
        }
    }

    @Test func `Every model can be put together, and what comes too early says why`() throws {
        for item in Equipment.all {
            for model in item.models {
                var work = Assembly(item, model: model.id, present: Set(present(item.id, model.id)))
                #expect(!work.parts.isEmpty)
                // Whoever starts with the last part of the book is told what has to come first.
                if let early = work.parts.last, work.ready.allSatisfy({ $0.id != early.id }) {
                    guard case .needs = work.add(early.id) else { Issue.record("\(item.id)/\(model.id): \(early.id) went on alone"); continue }
                    #expect(work.mistakes == 1 && work.done.isEmpty)
                }
                var steps = 0
                while !work.isDone, steps < 40 {
                    let next = try #require(work.ready.first, "\(item.id)/\(model.id) stops at \(work.done)")
                    #expect(work.add(next.id) == .fits)
                    steps += 1
                }
                #expect(work.isDone, "\(item.id)/\(model.id)")
            }
        }
    }

    @Test func `Clean work scores full marks, and guessing does not pass`() throws {
        let camera = try #require(Equipment.named("camera"))
        var clean = Assembly(camera, model: "s35", present: Set(present("camera", "s35"))), clumsy = clean
        while let next = clean.ready.first { _ = clean.add(next.id) }
        #expect(clean.score(seconds: 40) == 100)
        #expect(clean.score(seconds: 4000) == 85)
        for _ in 0 ..< 5 { _ = clumsy.add("matte") }
        while let next = clumsy.ready.first { _ = clumsy.add(next.id) }
        #expect(clumsy.score(seconds: 40) < Scoring.pass)
    }

    @Test(arguments: RentalGame.allCases) func `Every round has one right answer among four`(game: RentalGame) throws {
        for seed in 0 ..< 60 {
            let rounds = game.rounds(seed: seed, parts: present)
            #expect(rounds.count == 6)
            #expect(rounds == game.rounds(seed: seed, parts: present), "The same seed has to draw the same rounds")
            #expect(Set(rounds.map(\.item)).count == rounds.count)
            for round in rounds {
                #expect(round.options.count == 4 && Set(round.options).count == 4)
                #expect(round.right.item == round.item && round.right.model == round.model && round.right.part == round.part)
                let item = try #require(Equipment.named(round.item))
                if game == .truck {
                    // The names on the pictures have to differ, or there would be two right answers.
                    #expect(Set(round.options.map { Equipment.named($0.item)!.model($0.model).name }).count == 4)
                } else {
                    let names = item.parts(of: round.model, present: Set(present(round.item, round.model)))
                    #expect(Set(round.options.map { option in names.first { $0.id == option.part }?.name }).count == 4)
                }
            }
        }
        #expect(game.rounds(seed: 1, parts: present) != game.rounds(seed: 2, parts: present))
    }

    @Test func `A quick right answer is worth more than a slow one, and a wrong one is worth nothing`() {
        #expect(RentalGame.score(Array(repeating: (true, 0.8), count: 6), of: 6) == 100)
        #expect(RentalGame.score(Array(repeating: (true, 0), count: 6), of: 6) == 78)
        #expect(RentalGame.score(Array(repeating: (false, 1), count: 6), of: 6) == 0)
        // Two wrong ones out of six are too many, four right ones in a hurry are just enough.
        #expect(RentalGame.score([(true, 0), (true, 0), (true, 0), (true, 0), (false, 0), (false, 0)], of: 6) < Scoring.pass)
        #expect(RentalGame.score([(true, 0.7), (true, 0.7), (true, 0.7), (true, 0.7), (false, 0), (false, 0)], of: 6) >= Scoring.pass)
        #expect(RentalGame.truck.seconds(wins: 0) > RentalGame.truck.seconds(wins: 4))
        #expect(RentalGame.name.seconds(wins: 90) >= 9)
    }
}
