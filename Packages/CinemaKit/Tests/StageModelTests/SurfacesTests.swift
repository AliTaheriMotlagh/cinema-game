import simd
import StageModel
import Testing

/// Where a small thing can lie on a set. A thing that hangs in the air, or in a wall, would be seen by everybody.
struct SurfacesTests {
    static let sets = ["office", "living", "alley", "desert", "stage", "cafe", "interview", "ward", "yard", "school", "roof", "bureau", "parlour", "cinema", "vault"]

    @Test(arguments: sets)
    func `Whatever is offered as a place carries something, and has air over it`(_ id: String) throws {
        let set = try LocationTests.store(id), surfaces = Surfaces(set, round: .zero)
        let places = surfaces.places(radius: 0.08)
        for place in places {
            let at = SIMD2(place.x, place.z)
            #expect((0.2 ... 1.2).contains(place.y), "\(id): \(place) is out of reach of a hand")
            #expect(surfaces.holds(at, radius: 0.08, height: place.y) && surfaces.height(at: at) == place.y, "\(id): nothing carries a thing at \(place)")
            #expect(!surfaces.holds(at, radius: 0.08, height: place.y + 0.1), "\(id): a thing hangs in the air over \(place)")
        }
        // A desert and a courtyard have little to put things on. A room has.
        if ["office", "living", "cafe", "school", "bureau", "parlour", "cinema", "vault"].contains(id) { #expect(places.count > 8, "\(id) has only \(places.count) places") }
    }

    @Test func `A lens sees a place in the open, and none behind a wall`() throws {
        let set = try LocationTests.store("office"), surfaces = Surfaces(set, round: .zero), place = try #require(surfaces.places(radius: 0.08).first)
        #expect(surfaces.sees(place + SIMD3(0, 0.05, 0), from: place + SIMD3(0, 1, 0)))
        #expect(!surfaces.sees(place - SIMD3(0, 0.15, 0), from: place + SIMD3(0, 1, 0)), "It looks through a table")
    }
}
