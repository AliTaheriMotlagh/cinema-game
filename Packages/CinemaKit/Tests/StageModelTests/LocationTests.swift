import Foundation
import simd
import StageModel
import Testing

/// Somebody's own room, built to their measurements.
struct LocationTests {
    static let folder = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content/sets").standardized

    static func store(_ set: String) throws -> BuiltSet {
        try BuiltSet(
            manifest: JSONDecoder().decode(SetManifest.self, from: Data(contentsOf: folder.appending(path: "\(set).json"))), data: Data(contentsOf: folder.appending(path: "\(set).bin"), options: .mappedIfSafe)
        )
    }

    /// Everything the prop store has, in one hall.
    static func warehouse() -> Location {
        var hall = Location.room(named: "Everything")
        (hall.width, hall.depth, hall.height, hall.opensUp) = (20, 20, 6, true)
        hall.pieces = Prop.all.enumerated().map { i, prop in .init(id: prop.id, prop: prop.id, x: Float(i % 7) * 2.9 - 8.7, z: Float(i / 7) * 2.9 - 8.7, turn: Float(i)) }
        hall.openings = [.init(isDoor: false, wall: .back, offset: -4, cover: .curtains), .init(isDoor: false, wall: .back, offset: 4, width: 3, cover: .blinds), .init(isDoor: true, wall: .front)]
        return hall
    }

    @Test(arguments: [Location.room(named: "A flat"), .outside(named: "A yard"), warehouse()])
    func `Every set that is built can be drawn`(place: Location) throws {
        let set = try SetBuilder.build(place, store: Self.store), m = set.manifest, stride = MemoryLayout<Carpentry.Vertex>.stride
        #expect(stride == 28)
        #expect(m.id == place.id && m.marks == place.marks)
        for mesh in m.meshes {
            #expect(m.materials.indices.contains(mesh.material))
            #expect(mesh.indexStart + mesh.indexCount <= m.indexCount && mesh.vertexStart < m.vertexCount)
            let from = m.vertexCount * stride + mesh.indexStart * 4
            let last = set.data[from ..< from + mesh.indexCount * 4].withUnsafeBytes { bytes in (0 ..< mesh.indexCount).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) }.max() ?? 0 }
            #expect(mesh.vertexStart + Int(last) < m.vertexCount)
        }
        #expect(m.instances.allSatisfy { m.meshes.indices.contains($0.mesh) && $0.transform.count == 16 })
        let probes = try #require(m.probes), total = Int(probes.count.x * probes.count.y * probes.count.z) * probes.rays
        #expect(probes.surfelOffset % 16 == 0 && probes.surfelOffset >= m.vertexCount * stride + m.indexCount * 4)
        #expect(probes.hitOffset == probes.surfelOffset + probes.surfelCount * 48 && set.data.count == probes.hitOffset + total * 4)
        let hits = set.data[probes.hitOffset...].withUnsafeBytes { bytes in (0 ..< total).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) } }
        #expect(hits.allSatisfy { $0 < UInt32(probes.surfelCount) || $0 >= 0xFFFF_FFFE })
        // In a closed room the light finds a wall in nearly every direction.
        if !place.isOutside { #expect(hits.count { $0 < 0xFFFF_FFFE } > total * 8 / 10) }
    }

    @Test func `Every prop stands on the floor, on its table or on the wall, at its own size`() throws {
        let place = Self.warehouse(), set = try SetBuilder.build(place, store: Self.store)
        for prop in Prop.all {
            var alone = place
            alone.pieces = [.init(prop: prop.id, x: 0, z: 0, turn: 0)]
            alone.tidy()
            let m = try SetBuilder.build(alone, store: Self.store).manifest, name = prop.name.lowercased()
            var low = SIMD3<Float>(repeating: .infinity), high = -low
            for part in m.instances where part.item == name {
                let mesh = m.meshes[part.mesh], t = simd_float4x4(list: part.transform)
                for k in 0 ..< 8 {
                    let p = t * SIMD4(k & 1 == 0 ? mesh.low.x : mesh.high.x, k & 2 == 0 ? mesh.low.y : mesh.high.y, k & 4 == 0 ? mesh.low.z : mesh.high.z, 1)
                    low = simd_min(low, SIMD3(p.x, p.y, p.z))
                    high = simd_max(high, SIMD3(p.x, p.y, p.z))
                }
            }
            let size = high - low, turned = prop.stands == .hanging && abs(alone.pieces[0].x) > 5 ? SIMD3(prop.size.z, prop.size.y, prop.size.x) : prop.size
            #expect(abs(size.x - turned.x) < 0.35 && abs(size.y - turned.y) < 0.25 && abs(size.z - turned.z) < 0.35, "\(prop.id) is \(size), not \(turned)")
            switch prop.stands {
            case .floor, .onTop: #expect(abs(low.y + prop.sunk) < 0.03, "\(prop.id) floats at \(low.y)")
            case .hanging: #expect(low.y > 0.3 && (abs(low.x + place.width / 2) < 0.05 || abs(high.x - place.width / 2) < 0.05 || abs(low.z + place.depth / 2) < 0.05 || abs(high.z - place.depth / 2) < 0.05), "\(prop.id) hangs in the air")
            case .ceiling: #expect(abs(high.y - place.height) < 0.05)
            }
        }
        // Every lamp that came along has a switch of its own.
        #expect(Set(set.manifest.practicals.map(\.id)).count == set.manifest.practicals.count)
        #expect(set.manifest.practicals.count == 2 + Prop.all.count { $0.shelf == .light })
    }

    /// Three sets have a lamp that is just called `lamp` at home.
    @Test func `Every lamp has a switch that turns off its own shade and no other`() throws {
        var place = Location.room(named: "Lamps")
        place.openings = []
        place.pieces = [.init(prop: "table", x: -1, z: 0), .init(prop: "lamp", x: -1, z: 0), .init(prop: "oilLamp", x: 1.5, z: 1), .init(prop: "tinLamp", x: 0, z: -0.8), .init(prop: "tinLamp", x: 1, z: -0.8), .init(prop: "candles", x: 0, z: 1)]
        let m = try SetBuilder.build(place, store: Self.store).manifest, lamps = m.practicals.map(\.id)
        #expect(lamps.count == 5 && Set(lamps).count == 5, "\(lamps)")
        let glowing = m.instances.compactMap { part in m.materials[m.meshes[part.mesh].material].practical.map { (part.item, $0) } }
        #expect(Set(glowing.map(\.1)) == Set(lamps))
        for lamp in lamps { #expect(Set(glowing.filter { $0.1 == lamp }.map(\.0)).count == 1, "\(lamp) switches \(glowing)") }
        // Each hangs or stands where its lamp does.
        let tin = m.practicals.filter { $0.label == "Tin hanging lamp" }.map(\.position.x).sorted()
        #expect(tin.count == 2 && abs(tin[0]) < 0.05 && abs(tin[1] - 1) < 0.05)
        // Many small flames make no highlight that looks like one large lamp.
        #expect(m.practicals.filter { $0.isMany == true }.map(\.label) == ["Candles in bowls"])
    }

    @Test func `A lamp that is carried out of the set takes its light along`() throws {
        for id in ["office", "living", "alley", "desert", "stage", "cafe", "interview", "ward", "school", "yard", "bureau", "parlour", "cinema", "vault", "castle", "tower", "florist", "premiere", "roof"] {
            let set = try Self.store(id).manifest
            var things: [String: Set<String>] = [:]
            for instance in set.instances { if let lamp = set.materials[set.meshes[instance.mesh].material].practical { things[lamp, default: []].insert(instance.item) } }
            #expect(set.practicals(without: []).map(\.id) == set.practicals.map(\.id))
            #expect(set.practicals(without: ["wild wall"]).count == set.practicals.count, "\(id): the camera takes the wall out, and no lamp")
            for (lamp, items) in things {
                let left = set.practicals(without: items).map(\.id)
                #expect(!left.contains(lamp), "\(id): \(lamp) burns on without \(items.sorted())")
                for other in set.practicals where things[other.id].map({ !$0.isSubset(of: items) }) ?? true { #expect(left.contains(other.id), "\(id): \(other.id) went out with \(items.sorted())") }
            }
        }
    }

    @Test func `A place sounds like what stands in it`() {
        func family(_ props: [String], _ ground: Location.Ground, outside: Bool = false) -> String {
            var place = outside ? Location.outside(named: "Place") : .room(named: "Place")
            (place.ground, place.pieces) = (ground, props.map { .init(prop: $0, x: 0, z: 0) })
            return String(place.id.prefix { $0 != "~" })
        }
        #expect(family(["sofa"], .parquet) == "office" && family(["sofa"], .concrete) == "stage" && family(["clock", "counter"], .concrete) == "living")
        #expect(family(["blackboard", "schoolDesk"], .boards) == "school" && family(["counter"], .concrete) == "cafe" && family(["hospitalBed"], .concrete) == "ward")
        // Steps on parquet do not sound like steps on tiles, whatever stands there.
        #expect(family(["counter"], .parquet) == "office")
        #expect(family(["pool"], .asphalt, outside: true) == "yard" && family(["waterTank"], .concrete, outside: true) == "roof")
        #expect(family([], .asphalt, outside: true) == "alley" && family(["pool"], .earth, outside: true) == "desert")
    }

    @Test func `A window is a hole of the size that was measured`() throws {
        var place = Location.room(named: "Flat")
        place.pieces = []
        // As seen from inside: behind the corners the walls run on a little.
        let room = (low: SIMD3(-place.width / 2, 0, -place.depth / 2), high: SIMD3(place.width / 2, place.height, place.depth / 2))
        func area(_ m: SetManifest, _ data: Data) -> Float {
            var sum: Float = 0
            for part in m.instances where part.item == "walls" {
                let mesh = m.meshes[part.mesh]
                func corner(_ i: Int) -> SIMD3<Float> {
                    let k = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: m.vertexCount * 28 + (mesh.indexStart + i) * 4, as: UInt32.self) }, at = (mesh.vertexStart + Int(k)) * 28
                    return data.withUnsafeBytes { SIMD3($0.loadUnaligned(fromByteOffset: at, as: Float.self), $0.loadUnaligned(fromByteOffset: at + 4, as: Float.self), $0.loadUnaligned(fromByteOffset: at + 8, as: Float.self)) }
                }
                for face in 0 ..< mesh.indexCount / 6 {
                    let corners = (0 ..< 6).map { simd_clamp(corner(face * 6 + $0), room.low, room.high) }, size = corners.reduce(corners[0], simd_max) - corners.reduce(corners[0], simd_min)
                    let sides = [size.x, size.y, size.z].sorted()
                    sum += sides[1] * sides[2]
                }
            }
            return sum
        }
        let with = try SetBuilder.build(place, store: Self.store)
        let hole = place.openings.reduce(Float(0)) { $0 + $1.width * $1.height }
        place.openings = []
        let without = try SetBuilder.build(place, store: Self.store)
        #expect(abs(area(without.manifest, without.data) - 2 * (place.width + place.depth) * place.height) < 0.01)
        #expect(abs(area(without.manifest, without.data) - area(with.manifest, with.data) - hole) < 0.01)
        // No sun through the corners: walls and ceiling cover each other's edges.
        let walls = without.manifest.meshes.filter { mesh in without.manifest.instances.contains { $0.item == "walls" && without.manifest.meshes[$0.mesh].indexStart == mesh.indexStart } }
        #expect(walls.allSatisfy { $0.high.y > place.height + 0.1 && max($0.high.x - $0.low.x - place.width, $0.high.z - $0.low.z - place.depth) > 0.2 })
    }

    @Test func `Walls look into the room`() {
        let place = Location.room(named: "Flat")
        for wall in Location.Wall.allCases {
            let frame = place.frame(of: wall)
            #expect(simd_dot(frame.out, -frame.origin) > 0)
            #expect(simd_distance(simd_cross(frame.right, SIMD3(0, 1, 0)), frame.out) < 0.001)
        }
    }

    @Test func `Nothing can be put where it does not fit`() {
        var place = Location.room(named: "Box room")
        (place.width, place.depth, place.height) = (0.5, 90, 1)
        place.openings = [.init(isDoor: false, wall: .back, offset: 9, width: 12, height: 9, sill: 4)]
        place.pieces = [.init(prop: "cabinet", x: 40, z: -40, turn: 0.3), .init(prop: "mirror", x: 0.2, z: 3)]
        place.marks[0].position = SIMD3(99, 0, 99)
        place.tidy()
        #expect(place.width == 1.6 && place.depth == 20 && place.height == 2)
        let hole = place.openings[0]
        #expect(abs(hole.offset) + hole.width / 2 <= place.width / 2 && hole.sill + hole.height <= place.height)
        #expect(abs(place.pieces[0].z) < place.depth / 2 && abs(place.marks[0].position.x) < place.width / 2)
        // The mirror went to a wall and looks away from it.
        let mirror = place.pieces[1], out = SIMD2(sin(mirror.turn), cos(mirror.turn))
        #expect(abs(abs(mirror.x) - place.width / 2) < 0.01 && out.x * mirror.x < 0)
    }

    @Test func `A lamp stands on the table it was put on`() {
        var place = Location.room(named: "Flat")
        let lamp = Location.Piece(prop: "lamp", x: 0.2, z: -0.2)
        place.pieces.append(lamp)
        #expect(place.rest(of: lamp) == 0.415)
        #expect(place.rest(of: .init(prop: "lamp", x: 1.8, z: 1.5)) == 0)
    }
}
