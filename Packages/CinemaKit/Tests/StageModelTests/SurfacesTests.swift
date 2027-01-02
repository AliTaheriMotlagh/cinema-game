import simd
import StageModel
import Testing

/// Where a small thing can lie on a set. A thing that hangs in the air, or in a wall, would be seen by everybody.
struct SurfacesTests {
    static let sets = ["office", "living", "alley", "desert", "stage", "cafe", "interview", "ward", "yard", "school", "roof", "bureau", "parlour", "cinema", "vault", "castle", "tower", "florist", "premiere"]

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
        if ["office", "living", "cafe", "school", "bureau", "parlour", "cinema", "vault", "castle"].contains(id) { #expect(places.count > 8, "\(id) has only \(places.count) places") }
    }

    /// The studio is built round the item "floor". A stage that stands on half of it hides the rest from nobody's eyes, and the walls of the hall would go right through the room.
    @Test(arguments: sets)
    func `The floor of a room lies under everybody who stands in it`(_ id: String) throws {
        let m = try LocationTests.store(id).manifest, floors = m.instances.filter { $0.item == "floor" }
        guard !m.isExterior else { return }
        var low = SIMD2<Float>(repeating: .infinity), high = -low
        for part in floors {
            let mesh = m.meshes[part.mesh], t = part.transform
            for x in [mesh.low.x, mesh.high.x] { for z in [mesh.low.z, mesh.high.z] { for y in [mesh.low.y, mesh.high.y] {
                let at = SIMD2(t[0] * x + t[4] * y + t[8] * z + t[12], t[2] * x + t[6] * y + t[10] * z + t[14])
                (low, high) = (simd_min(low, at), simd_max(high, at))
            } } }
        }
        for mark in m.marks { #expect(mark.position.x > low.x && mark.position.x < high.x && mark.position.z > low.y && mark.position.z < high.y, "\(id): there is no floor under \(mark.id)") }
    }

    @Test func `No two things in the store have the same name`() {
        #expect(Set(Prop.all.map(\.id)).count == Prop.all.count)
    }

    @Test func `A lens sees a place in the open, and none behind a wall`() throws {
        let set = try LocationTests.store("office"), surfaces = Surfaces(set, round: .zero), place = try #require(surfaces.places(radius: 0.08).first)
        #expect(surfaces.sees(place + SIMD3(0, 0.05, 0), from: place + SIMD3(0, 1, 0)))
        #expect(!surfaces.sees(place - SIMD3(0, 0.15, 0), from: place + SIMD3(0, 1, 0)), "It looks through a table")
    }
}
