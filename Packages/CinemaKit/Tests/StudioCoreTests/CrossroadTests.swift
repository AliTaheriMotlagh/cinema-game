import Foundation
import StageBench
import StageModel
import StudioCore
import Testing

/// What was really decided while the films were made, and what somebody can learn from it.
@Suite("Decisions behind the films") struct CrossroadTests {
    @Test("Every film that plays in the game has one, and no other film")
    func films() {
        #expect(Set(Crossroad.films) == Set(Story.films.compactMap(\.source?.film)))
        #expect(Crossroad.films.map(\.year) == Crossroad.films.map(\.year).sorted())
        #expect(Set(Crossroad.all.map(\.id)).count == Crossroad.all.count)
    }

    @Test("Three ways, the one they took among them, a lesson and a source")
    func ways() throws {
        for one in Crossroad.all {
            #expect(one.ways.count == 3 && Set(one.ways.map(\.title)).count == 3, "\(one.id)")
            #expect(one.theirs.kind == .taken && one.ways.dropFirst().allSatisfy { $0.kind != .taken }, "\(one.id)")
            #expect(Set(one.order) == [0, 1, 2] && one.order == one.order, "\(one.id)")
            #expect(!one.you.isEmpty && !one.lesson.isEmpty && one.ways.allSatisfy { !$0.then.isEmpty })
            let source = try #require(URL(string: one.source))
            #expect(source.scheme == "https" && source.host() != nil)
        }
        // Whoever always presses the same key does not always go their way.
        for place in 0 ..< 3 { #expect(Crossroad.all.count { $0.order[place] == 0 } >= 3) }
    }

    @Test("It fits on a phone")
    func length() {
        for one in Crossroad.all {
            #expect(one.text.count <= 320, "\(one.id): \(one.text.count)")
            for way in one.ways { #expect(way.title.count <= 64 && way.then.count <= 330, "\(one.id): \(way.title.count), \(way.then.count)") }
            #expect(one.lesson.count <= 260, "\(one.id): \(one.lesson.count)")
        }
    }

    @Test("The game knows which of them are decided, and which film comes next")
    func progress() throws {
        var progress = Progress()
        let first = Crossroad.films[0], own = Crossroad.of(first.id)
        #expect(progress.nextCrossroads == first && progress.decided() == 0)
        progress.decide(own[0], way: 2)
        #expect(progress.hasDecided(own[0]) && progress.decided() == 1 && progress.decided(in: first) == 1)
        for one in own { progress.decide(one, way: 0) }
        #expect(progress.nextCrossroads == Crossroad.films[1])
        for one in Crossroad.all { progress.decide(one, way: 1) }
        #expect(progress.decided() == Crossroad.all.count && progress.nextCrossroads == first)
        // It earns no lesson and no credit, and it is still there on the next day.
        #expect(progress.earned.isEmpty)
        #expect(try JSONDecoder().decode(Progress.self, from: JSONEncoder().encode(progress)).decided() == Crossroad.all.count)
    }
}
