import FilmScience
import Foundation
import simd

public extension SetManifest {
    /// Whether this is a room that was built in a studio: one of its walls rolls away, and round it there is a hall.
    var standsInHall: Bool {
        let items = Set(instances.map(\.item))
        return !isExterior && items.contains("wild wall") && !items.contains("lighting grid")
    }
}

/// The studio round a set: what an audience never sees. The same room, with plywood and timber behind its walls, a painted
/// view behind its window, and the dark hall with everything that a crew leaves lying about.
public struct HallBuilder {
    /// A set and the hall round it have one name, and this at its end.
    public static let suffix = ".hall"

    private let set: BuiltSet
    private let store: SetBuilder.Store
    private var timber: Carpentry
    private var practicals: [Practical]
    /// The room, from wall to wall and up to its ceiling.
    private let low: SIMD3<Float>, high: SIMD3<Float>
    private var hallLow = SIMD3<Float>.zero, hallHigh = SIMD3<Float>.zero
    /// The floor of the hall is a little lower than that of the set, which stands on a platform.
    private static let step: Float = 0.03
    private static let roof: Float = 7.2

    public static func build(round set: BuiltSet, store: @escaping SetBuilder.Store) throws -> BuiltSet {
        var known: [String: BuiltSet] = [:]
        var builder = HallBuilder(set) { name in
            if let there = known[name] { return there }
            let brought = try store(name)
            known[name] = brought
            return brought
        }
        return try builder.build()
    }

    /// A board with its middle at a place, and its width, height and depth.
    private static func box(_ x: Float, _ y: Float, _ z: Float, _ width: Float, _ height: Float, _ depth: Float, tilt: Float = 0) -> Carpentry.Box {
        Carpentry.Box(at: SIMD3(x, y, z), size: SIMD3(width, height, depth), tilt: tilt)
    }

    private init(_ set: BuiltSet, store: @escaping SetBuilder.Store) {
        self.set = set
        self.store = store
        timber = Carpentry(set)
        practicals = set.manifest.practicals
        let floor = Self.bounds(of: "floor", in: set.manifest), ceiling = Self.bounds(of: "ceiling", in: set.manifest)
        low = SIMD3(floor.low.x, 0, floor.low.z)
        high = SIMD3(floor.high.x, ceiling.high.y, floor.high.z)
    }

    private static func bounds(of item: String, in m: SetManifest) -> (low: SIMD3<Float>, high: SIMD3<Float>) {
        var low = SIMD3<Float>(repeating: .infinity), high = -low
        for part in m.instances where part.item == item {
            let mesh = m.meshes[part.mesh], matrix = simd_float4x4(list: part.transform)
            for k in 0 ..< 8 {
                let p = matrix * SIMD4(k & 1 == 0 ? mesh.low.x : mesh.high.x, k & 2 == 0 ? mesh.low.y : mesh.high.y, k & 4 == 0 ? mesh.low.z : mesh.high.z, 1)
                low = simd_min(low, SIMD3(p.x, p.y, p.z))
                high = simd_max(high, SIMD3(p.x, p.y, p.z))
            }
        }
        return low.x <= high.x ? (low, high) : (m.low, m.high)
    }

    private mutating func build() throws -> BuiltSet {
        let view = bringViewNearer()
        hallLow = simd_min(low - SIMD3(4.6, 0, 1.9), view.low - SIMD3(1.3, 0, 1.3))
        hallHigh = simd_max(high + SIMD3(4.6, 0, 9), view.high + SIMD3(1.3, 0, 1.3))
        // A corridor is narrow, and the crew in front of it needs as much room as anywhere else.
        (hallLow.x, hallHigh.x) = (min(hallLow.x, -7.8), max(hallHigh.x, 7.8))
        (hallLow.y, hallHigh.y) = (0, Self.roof)
        backsOfWalls()
        try shell()
        paintSky(view)
        try underTheRoof()
        doors()
        try leftLying()
        lamps()

        var manifest = set.manifest, data = timber.vertices
        timber.indices.withUnsafeBytes { data.append(contentsOf: $0) }
        if var probes = manifest.probes {
            // The patches that carry the bounce light of the room stay as they were baked.
            let start = set.data.startIndex, total = Int(probes.count.x * probes.count.y * probes.count.z) * probes.rays * 4, patches = probes.surfelCount * 48
            for (offset, count) in [(probes.surfelOffset, patches), (probes.hitOffset, total)] {
                data.append(Data(count: (16 - data.count % 16) % 16))
                if offset == probes.surfelOffset { probes.surfelOffset = data.count } else { probes.hitOffset = data.count }
                data.append(set.data[start + offset ..< start + offset + count])
            }
            manifest.probes = probes
        }
        manifest.id += Self.suffix
        (manifest.materials, manifest.meshes, manifest.instances, manifest.practicals) = (timber.materials, timber.meshes, timber.instances, practicals)
        (manifest.vertexCount, manifest.indexCount) = (timber.vertexCount, timber.indices.count)
        manifest.hall = .init(low: hallLow + SIMD3(0.35, 0, 0.35), high: hallHigh - SIMD3(0.35, 0, 0.35), roomLow: low, roomHigh: high, work: Self.work, red: Self.red)
        return BuiltSet(manifest: manifest, data: data)
    }

    private static let work = ["hall work", "hall side"]
    private static let red = "hall red"

    private func borrowed(_ from: String, _ name: String, tint: [Float]? = nil) throws -> SetManifest.Material {
        guard var material = try store(from).manifest.materials.first(where: { $0.name == name }) else { throw CocoaError(.fileNoSuchFile) }
        if let tint {
            material.tint = tint
            material.name += " hall"
        }
        material.paint = nil
        return material
    }

    /// Things from another set, moved as a whole.
    private mutating func carry(_ item: String, from: String, named name: String? = nil, by matrix: simd_float4x4 = matrix_identity_float4x4, switchedBy practical: String? = nil) throws {
        let source = try store(from)
        var known: [Int: Int] = [:]
        for part in source.manifest.instances where part.item == item {
            let mesh = known[part.mesh] ?? timber.bring(part.mesh, from: source)
            known[part.mesh] = mesh
            if let practical, timber.materials[timber.meshes[mesh].material].practical != nil {
                var lamp = timber.materials[timber.meshes[mesh].material]
                lamp.name += " hall"
                lamp.practical = practical
                timber.meshes[mesh].material = timber.index(of: lamp)
            }
            let m = matrix * simd_float4x4(list: part.transform)
            timber.instances.append(.init(mesh: mesh, transform: [m.columns.0, m.columns.1, m.columns.2, m.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }, item: name ?? item, castsShadow: part.castsShadow))
        }
    }

    // MARK: The painted view

    /// The city hangs on a cloth behind the window. Nearer and smaller, it looks the same from inside.
    private mutating func bringViewNearer() -> (low: SIMD3<Float>, high: SIMD3<Float>) {
        var least = low, most = high
        let away: Float = 3.9
        for (i, part) in timber.instances.enumerated() where timber.materials[timber.meshes[part.mesh].material].model == "backing" {
            let mesh = timber.meshes[part.mesh], centre = (mesh.low + mesh.high) / 2
            guard let window = practicals.filter(\.isWindow).min(by: { simd_distance($0.position, centre) < simd_distance($1.position, centre) }) else { continue }
            let out = -window.direction, far = simd_dot(centre - window.position, out)
            guard far > away else { continue }
            let s = away / far, about = window.position
            var m = simd_float4x4(diagonal: SIMD4(s, s, s, 1))
            m.columns.3 = SIMD4(about * (1 - s), 1)
            let old = m * simd_float4x4(list: part.transform)
            timber.instances[i].transform = [old.columns.0, old.columns.1, old.columns.2, old.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }
            let a = about + (mesh.low - about) * s, b = about + (mesh.high - about) * s
            least = simd_min(least, simd_min(a, b))
            most = simd_max(most, simd_max(a, b))
            hangCloth(from: simd_min(a, b), to: simd_max(a, b), facing: window.direction)
        }
        return (least, most)
    }

    /// Somebody who looks out from the floor, or from right beside the window, sees past the edge of the cloth. There the wall of the hall is painted like a sky,
    /// and so is the wall next to it as far as the back of the set.
    private mutating func paintSky(_ view: (low: SIMD3<Float>, high: SIMD3<Float>)) {
        guard view.low != low || view.high != high else { return }
        // Several windows in one wall look at the same sky.
        var walls: [SIMD3<Float>] = []
        for window in practicals where window.isWindow && !walls.contains(where: { simd_dot($0, window.direction) > 0.9 }) {
            walls.append(window.direction)
            for side in sides {
                let f = side.frame, faces = simd_dot(f.out, window.direction), half = side.length / 2 - 0.1
                var from = -half, to = half
                if faces > 0.9 {
                    let ends = [simd_dot(view.low - f.origin, f.right), simd_dot(view.high - f.origin, f.right)].sorted()
                    // As far as the corner, where the next wall goes on with it. Only towards the crew it stops.
                    (from, to) = (f.right.z < -0.5 ? max(-half, ends[0] - 1.5) : -half, f.right.z > 0.5 ? min(half, ends[1] + 1.5) : half)
                } else if abs(faces) < 0.1, f.out.z > -0.5 {
                    // From the corner behind the window to the plane of its wall.
                    let edge = simd_dot(window.position - f.origin, f.right)
                    if simd_dot(window.direction, f.right) > 0 { to = min(half, edge) } else { from = max(-half, edge) }
                } else { continue }
                guard to - from > 0.2 else { continue }
                timber.quads(Self.sky, [[f.point(from, -Self.step, 0.12), f.point(to, -Self.step, 0.12), f.point(to, Self.roof - 0.42, 0.12), f.point(from, Self.roof - 0.42, 0.12)]], item: "cloth", tile: nil, casts: false)
            }
        }
    }

    private static let sky = SetManifest.Material(name: "painted sky", model: "backing", tint: [1.25, 1.5, 1.8], roughness: 1)

    private mutating func hangCloth(from a: SIMD3<Float>, to b: SIMD3<Float>, facing: SIMD3<Float>) {
        let right = simd_cross(SIMD3<Float>(0, 1, 0), facing), middle = (a + b) / 2, half = abs(simd_dot(b - a, right)) / 2, top = b.y
        let frame = Location.Frame(origin: SIMD3(middle.x, 0, middle.z), right: right, out: facing)
        let back = Carpentry.plain("cloth back", [0.3, 0.29, 0.27], 0.95)
        timber.quads(back, [[frame.point(half, -Self.step, -0.03), frame.point(-half, -Self.step, -0.03), frame.point(-half, top, -0.03), frame.point(half, top, -0.03)]], item: "cloth", tile: 2)
        let count = 5
        var pipes = [Self.box(0, top + 0.03, -0.05, half * 2 + 0.1, 0.05, 0.05)]
        for i in 0 ..< count {
            let x = -half + half * 2 * Float(i) / Float(count - 1), reach: Float = 0.95
            pipes.append(Self.box(x, top / 2, -0.07, 0.05, top, 0.05))
            // A leg behind every pole, or it falls on somebody.
            let height = top * 0.62, length = (height * height + reach * reach).squareRoot()
            pipes.append(Self.box(x, height / 2, -0.09 - reach / 2, 0.04, length, 0.04, tilt: atan2(reach, height)))
        }
        timber.boxes(Self.pipe, frame, pipes, item: "cloth", tile: 1)
    }

    private static let pipe: SetManifest.Material = {
        var m = Carpentry.plain("scaffold pipe", [0.36, 0.36, 0.37], 0.42)
        m.metallic = 0.85
        return m
    }()

    // MARK: The backs of the walls

    private mutating func backsOfWalls() {
        let c = (low + high) / 2
        let walls = [
            Location.Frame(origin: SIMD3(low.x, 0, c.z), right: SIMD3(0, 0, -1), out: SIMD3(1, 0, 0)), Location.Frame(origin: SIMD3(high.x, 0, c.z), right: SIMD3(0, 0, 1), out: SIMD3(-1, 0, 0)),
            Location.Frame(origin: SIMD3(c.x, 0, low.z), right: SIMD3(1, 0, 0), out: SIMD3(0, 0, 1)),
        ]
        for (i, frame) in walls.enumerated() {
            let length = i == 2 ? high.x - low.x : high.z - low.z
            let holes = practicals.filter { $0.isWindow && simd_dot($0.direction, frame.out) > 0.9 }.map { w in
                (x: simd_dot(w.position - frame.origin, frame.right), y: w.position.y, w: Float(w.width), h: Float(w.height))
            }
            flat(frame, length: length, holes: holes, braced: true)
        }
        // Where the wall rolled away, one sees how thin the others are.
        let paint = Carpentry.plain("raw timber", Self.timberTint, 0.8), h = high.y, front = Location.Frame(origin: SIMD3(c.x, 0, high.z), right: SIMD3(1, 0, 0), out: SIMD3(0, 0, 1))
        let half = (high.x - low.x) / 2
        timber.boxes(paint, front, [
            Self.box(-half - 0.045, h / 2, -0.02, 0.09, h, 0.045), Self.box(half + 0.045, h / 2, -0.02, 0.09, h, 0.045),
            Self.box(0, h + 0.05, -0.02, half * 2 + 0.18, 0.12, 0.05), Self.box(0, -Self.step / 2 - 0.002, 0.02, half * 2, Self.step, 0.04),
        ], item: "flats", tile: 1)
        // The wall that was in the way of the camera stands on its wheels at the side.
        let aside = Location.Frame(origin: SIMD3(hallLow.x + 1.05, 0.08, high.z + 1.1 + half), right: SIMD3(0, 0, 1), out: SIMD3(-1, 0, 0))
        flat(aside, length: half * 2, holes: [], braced: false)
        let wheel = Carpentry.plain("rubber", [0.02, 0.02, 0.02], 0.7)
        let spots: [Float] = [-0.9, -0.3, 0.3, 0.9]
        timber.boxes(wheel, aside, spots.map { Self.box(half * $0, -0.06, -0.1, 0.1, 0.1, 0.05) }, item: "flats", tile: 1)
    }

    private static let timberTint: [Float] = [0.46, 0.31, 0.17]

    /// Plywood on a frame of battens, seen from the side that nobody films.
    private mutating func flat(_ frame: Location.Frame, length: Float, holes: [(x: Float, y: Float, w: Float, h: Float)], braced: Bool) {
        let half = length / 2 + 0.09, h = high.y, sheet: Float = -0.022
        let across = ([-half, half] + holes.flatMap { [$0.x - $0.w / 2, $0.x + $0.w / 2] }).sorted(), up = ([0, h] + holes.flatMap { [$0.y - $0.h / 2, $0.y + $0.h / 2] }).sorted()
        func isOpen(_ x: Float, _ y: Float) -> Bool { holes.contains { abs(x - $0.x) < $0.w / 2 && abs(y - $0.y) < $0.h / 2 } }
        var faces: [[SIMD3<Float>]] = []
        for (a, b) in zip(across, across.dropFirst()) where b - a > 0.001 {
            for (c, d) in zip(up, up.dropFirst()) where d - c > 0.001 && !isOpen((a + b) / 2, (c + d) / 2) {
                faces.append([frame.point(b, c, sheet), frame.point(a, c, sheet), frame.point(a, d, sheet), frame.point(b, d, sheet)])
            }
        }
        timber.quads(Carpentry.plain("plywood", [0.5, 0.36, 0.21], 0.86), faces, item: "flats", tile: 1.2)

        let paint = Carpentry.plain("raw timber", Self.timberTint, 0.8), deep: Float = 0.07, middle = sheet - deep / 2
        var battens = [
            Self.box(0, 0.035, middle, half * 2, 0.07, deep), Self.box(0, h - 0.035, middle, half * 2, 0.07, deep),
            Self.box(0, h + 0.008, -0.045, half * 2, 0.016, 0.1),
        ]
        let count = max(2, Int((half * 2 / 1.22).rounded()))
        for i in 0 ... count {
            let x = -half + 0.022 + (half * 2 - 0.044) * Float(i) / Float(count)
            // Battens stop at a window and go on above it.
            var from: Float = 0.07
            for hole in holes.filter({ abs(x - $0.x) < $0.w / 2 + 0.03 }).sorted(by: { $0.y < $1.y }) {
                let to = hole.y - hole.h / 2
                if to - from > 0.05 { battens.append(Self.box(x, (from + to) / 2, middle, 0.045, to - from, deep)) }
                from = hole.y + hole.h / 2
            }
            battens.append(Self.box(x, (from + h - 0.07) / 2, middle, 0.045, h - 0.07 - from, deep))
            guard braced, i % 2 == 1, i < count else { continue }
            // Short enough for somebody to walk round its foot along the wall of the hall.
            let height = h * 0.72, reach: Float = 0.8, long = (height * height + reach * reach).squareRoot(), root = sheet - deep
            battens.append(Self.box(x, height / 2, root - reach / 2, 0.045, long, 0.07, tilt: atan2(reach, height)))
            battens.append(Self.box(x, 0.02, root - reach / 2, 0.07, 0.04, reach))
        }
        for hole in holes {
            battens += [
                Self.box(hole.x, hole.y - hole.h / 2 - 0.035, middle, hole.w + 0.14, 0.07, deep), Self.box(hole.x, hole.y + hole.h / 2 + 0.035, middle, hole.w + 0.14, 0.07, deep),
                Self.box(hole.x - hole.w / 2 - 0.035, hole.y, middle, 0.07, hole.h, deep), Self.box(hole.x + hole.w / 2 + 0.035, hole.y, middle, 0.07, hole.h, deep),
            ]
        }
        timber.boxes(paint, frame, battens, item: "flats", tile: 0.8)
    }

    // MARK: The hall

    private var sides: [(frame: Location.Frame, length: Float)] {
        let c = (hallLow + hallHigh) / 2, wide = hallHigh.x - hallLow.x, deep = hallHigh.z - hallLow.z
        return [
            (Location.Frame(origin: SIMD3(c.x, 0, hallLow.z), right: SIMD3(1, 0, 0), out: SIMD3(0, 0, 1)), wide), (Location.Frame(origin: SIMD3(hallHigh.x, 0, c.z), right: SIMD3(0, 0, 1), out: SIMD3(-1, 0, 0)), deep),
            (Location.Frame(origin: SIMD3(c.x, 0, hallHigh.z), right: SIMD3(-1, 0, 0), out: SIMD3(0, 0, -1)), wide), (Location.Frame(origin: SIMD3(hallLow.x, 0, c.z), right: SIMD3(0, 0, -1), out: SIMD3(1, 0, 0)), deep),
        ]
    }

    private mutating func shell() throws {
        let y = -Self.step, a = hallLow, b = hallHigh, roof = Self.roof
        let concrete = try borrowed("stage", "smooth_concrete_floor", tint: [0.3, 0.3, 0.31])
        // Round the platform, not under it.
        timber.quads(concrete, [
            [SIMD3(a.x, y, b.z), SIMD3(b.x, y, b.z), SIMD3(b.x, y, high.z), SIMD3(a.x, y, high.z)], [SIMD3(a.x, y, high.z), SIMD3(low.x, y, high.z), SIMD3(low.x, y, low.z), SIMD3(a.x, y, low.z)],
            [SIMD3(high.x, y, high.z), SIMD3(b.x, y, high.z), SIMD3(b.x, y, low.z), SIMD3(high.x, y, low.z)], [SIMD3(a.x, y, low.z), SIMD3(b.x, y, low.z), SIMD3(b.x, y, a.z), SIMD3(a.x, y, a.z)],
        ], item: "ground", tile: 3)
        let wall = try borrowed("stage", "concrete_wall_008", tint: [0.2, 0.2, 0.215]), pad = Carpentry.plain("sound pad", [0.028, 0.029, 0.033], 0.96)
        for (i, side) in sides.enumerated() {
            let half = side.length / 2, f = side.frame
            timber.quads(wall, [[f.point(-half, y, 0), f.point(half, y, 0), f.point(half, roof, 0), f.point(-half, roof, 0)]], item: "hall walls", tile: 3)
            // Quilted pads swallow the echo.
            var pads: [Carpentry.Box] = []
            let count = Int(side.length / 1.3), pitch = side.length / Float(count)
            for row in 0 ..< 4 {
                for k in 0 ..< count {
                    let x = -half + pitch * (Float(k) + 0.5), top = 0.75 + Float(row) * 1.3
                    if i == 2, row < 4, isDoorway(x, width: pitch) { continue }
                    pads.append(Self.box(x, top, 0.035, pitch - 0.07, 1.23, 0.07))
                }
            }
            timber.boxes(pad, f, pads, item: "hall walls", tile: 1)
        }
        timber.quads(Carpentry.plain("hall roof", [0.03, 0.03, 0.034], 0.95), [[SIMD3(a.x, roof, a.z), SIMD3(b.x, roof, a.z), SIMD3(b.x, roof, b.z), SIMD3(a.x, roof, b.z)]], item: "ceiling", tile: 2, casts: false)
    }

    private mutating func underTheRoof() throws {
        // Two grids side by side reach over the set and over the crew.
        let middle = (hallLow + hallHigh) / 2, wide = (hallHigh.x - hallLow.x - 0.8) / 11
        for (z, name) in [(high.z + 4.2, "hall work"), (high.z - 6.8, "none")] {
            var m = simd_float4x4(diagonal: SIMD4(wide, 1, 1, 1))
            m.columns.3 = SIMD4(middle.x, 0.1, z - 1, 1)
            if name == "none" {
                try carryPipes(by: m)
            } else {
                try carry("lighting grid", from: "stage", named: "hall grid", by: m, switchedBy: name)
            }
        }
        var ducts = matrix_identity_float4x4
        ducts.columns.3 = SIMD4(hallHigh.x - 0.8, 1.1, hallHigh.z - 0.6, 1)
        try carry("air duct", from: "stage", named: "hall duct", by: ducts)
        // Beams under the roof give it a size.
        let steel = Carpentry.plain("roof steel", [0.05, 0.052, 0.058], 0.6), count = 6
        let across = Location.Frame(origin: SIMD3(middle.x, 0, 0), right: SIMD3(1, 0, 0), out: SIMD3(0, 0, 1))
        timber.boxes(steel, across, (0 ..< count).map { i in
            let z = hallLow.z + (hallHigh.z - hallLow.z) * (Float(i) + 0.5) / Float(count)
            return Self.box(0, Self.roof - 0.2, z, hallHigh.x - hallLow.x, 0.34, 0.16)
        }, item: "hall roof", tile: 1)
    }

    /// The pipes of the grid without the lamp in the middle.
    private mutating func carryPipes(by m: simd_float4x4) throws {
        let source = try store("stage")
        for part in source.manifest.instances where part.item == "lighting grid" && source.manifest.materials[source.manifest.meshes[part.mesh].material].practical == nil {
            let mesh = timber.bring(part.mesh, from: source), t = m * simd_float4x4(list: part.transform)
            timber.instances.append(.init(mesh: mesh, transform: [t.columns.0, t.columns.1, t.columns.2, t.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }, item: "hall grid", castsShadow: false))
        }
    }

    // MARK: Doors

    private static let gate = (x: Float(2.6), wide: Float(4.4), high: Float(4.6))
    private static let door = (x: Float(-3.4), wide: Float(1), high: Float(2.1))

    private func isDoorway(_ x: Float, width: Float) -> Bool { abs(x - Self.gate.x) < (Self.gate.wide + width) / 2 + 0.05 || abs(x - Self.door.x) < (Self.door.wide + width) / 2 + 0.35 }

    private mutating func doors() {
        let f = sides[2].frame, gate = Self.gate, door = Self.door
        let steel = Carpentry.plain("hall gate", [0.11, 0.115, 0.125], 0.55), dark = Carpentry.plain("door dark", [0.05, 0.05, 0.055], 0.6)
        var ribs = [Self.box(gate.x, gate.high / 2, 0.05, gate.wide, gate.high, 0.1)]
        for i in 0 ..< 7 { ribs.append(Self.box(gate.x, 0.35 + Float(i) * 0.65, 0.12, gate.wide - 0.1, 0.07, 0.05)) }
        timber.boxes(steel, f, ribs, item: "hall doors", tile: 1)
        timber.boxes(dark, f, [
            Self.box(door.x, door.high / 2, 0.05, door.wide, door.high, 0.1), Self.box(gate.x - gate.wide / 2 - 0.09, gate.high / 2, 0.08, 0.16, gate.high + 0.2, 0.16),
            Self.box(gate.x + gate.wide / 2 + 0.09, gate.high / 2, 0.08, 0.16, gate.high + 0.2, 0.16), Self.box(gate.x, gate.high + 0.09, 0.08, gate.wide + 0.36, 0.18, 0.16),
        ], item: "hall doors", tile: 1)
        // Yellow and black: something heavy moves here.
        let yellow = Carpentry.plain("warning yellow", [0.62, 0.4, 0.02], 0.6)
        var stripes: [Carpentry.Box] = []
        let edges: [Float] = [-1, 1]
        for side in edges {
            let x: Float = gate.x + side * (gate.wide / 2 + 0.09)
            for i in 0 ..< 6 { stripes.append(Self.box(x, 0.2 + Float(i) * 0.36, 0.166, 0.15, 0.17, 0.004)) }
        }
        timber.boxes(yellow, f, stripes, item: "hall doors", tile: 1)
        // The number of the hall, as tall as a person: 4.
        let white = Carpentry.plain("wall figure", [0.62, 0.62, 0.6], 0.8), x: Float = -0.75, y: Float = 3.35
        timber.boxes(white, f, [
            Self.box(x + 0.22, y, 0.078, 0.2, 1.7, 0.012), Self.box(x, y - 0.26, 0.078, 1, 0.2, 0.012), Self.box(x - 0.36, y + 0.32, 0.078, 0.2, 1.06, 0.012),
        ], item: "hall doors", tile: 1)
        // The red lamp over the small door, and one more that everybody sees from the set.
        var glass = SetManifest.Material(name: "red lamp", model: "emissive", tint: [1, 0.06, 0.03], roughness: 0.5)
        glass.emissive = [700, 26, 12]
        glass.practical = Self.red
        timber.boxes(glass, f, [Self.box(door.x, door.high + 0.32, 0.12, 0.34, 0.14, 0.12)], item: "hall red lamp", tile: 1)
        timber.boxes(dark, f, [Self.box(door.x, door.high + 0.32, 0.05, 0.44, 0.24, 0.06)], item: "hall doors", tile: 1)
        var exit = SetManifest.Material(name: "exit sign", model: "emissive", tint: [0.1, 1, 0.35], roughness: 0.5)
        exit.emissive = [3, 60, 20]
        timber.boxes(exit, f, [Self.box(door.x + 0.95, door.high + 0.1, 0.1, 0.36, 0.14, 0.04)], item: "hall doors", tile: 1)
    }

    // MARK: What a crew leaves lying about

    private mutating func leftLying() throws {
        let right = hallHigh.x, front = high.z
        func at(_ x: Float, _ z: Float, turn: Float = 0, from home: SIMD3<Float>) -> simd_float4x4 {
            simd_float4x4(translation: SIMD3(x, -Self.step, z)) * simd_float4x4(simd_quatf(angle: turn, axis: SIMD3(0, 1, 0))) * simd_float4x4(translation: SIMD3(-home.x, 0, -home.z))
        }
        try carry("tool cart", from: "stage", named: "hall cart", by: at(right - 1.1, front + 1.6, from: SIMD3(4.7, 0, -1.8)))
        try carry("old camera", from: "stage", named: "hall cart", by: at(right - 1.1, front + 1.6, from: SIMD3(4.7, 0, -1.8)))
        try carry("crates", from: "stage", named: "hall crates", by: at(right - 0.9, front + 6.3, turn: .pi, from: SIMD3(-4.9, 0, 1)))
        try carry("ladder", from: "stage", named: "hall ladder", by: at(right - 0.7, front + 3.6, turn: .pi, from: SIMD3(-5.1, 0, -2.25)))
        try carry("boxes", from: "stage", named: "hall boxes", by: at(right - 0.9, front + 5, from: SIMD3(4.9, 0, 0.4)))

        // Cables run from the box at the wall to whatever burns.
        let rubber = Carpentry.plain("cable", [0.018, 0.018, 0.02], 0.55), orange = Carpentry.plain("cable orange", [0.5, 0.13, 0.02], 0.6), y = -Self.step + 0.011
        func run(_ material: SetManifest.Material, _ stops: [SIMD2<Float>]) {
            var points: [SIMD3<Float>] = []
            for i in 0 ..< stops.count - 1 {
                let a = stops[max(i - 1, 0)], b = stops[i], c = stops[i + 1], d = stops[min(i + 2, stops.count - 1)]
                for k in 0 ..< 9 {
                    let t = Float(k) / 9, t2 = t * t, t3 = t2 * t
                    let one: SIMD2<Float> = b * 2 + (c - a) * t
                    let two: SIMD2<Float> = (a * 2 - b * 5 + c * 4 - d) * t2
                    let three: SIMD2<Float> = (b * 3 - a - c * 3 + d) * t3
                    let p = (one + two + three) * 0.5
                    points.append(SIMD3(p.x, y, p.y))
                }
            }
            if let last = stops.last { points.append(SIMD3(last.x, y, last.y)) }
            timber.line(material, through: points, radius: 0.011, item: "ground", casts: false)
        }
        run(rubber, [SIMD2(right - 0.5, front + 7.6), SIMD2(right - 2.2, front + 6.9), SIMD2(right - 3, front + 4.2), SIMD2(high.x + 0.5, front + 2.2), SIMD2(high.x - 0.4, front + 0.7)])
        run(rubber, [SIMD2(right - 0.5, front + 7.7), SIMD2(right - 2.5, front + 7.4), SIMD2(right - 3.6, front + 4.6), SIMD2(1, front + 2.6), SIMD2(low.x + 0.8, front + 1.1)])
        run(orange, [SIMD2(right - 0.5, front + 7.8), SIMD2(right - 1.9, front + 5.6), SIMD2(right - 1.5, front + 2.4), SIMD2(high.x + 1, front - 0.6), SIMD2(high.x + 0.7, low.z + 1)])
        run(rubber, [SIMD2(low.x - 0.5, front + 0.4), SIMD2(low.x - 1.3, front - 1.2), SIMD2(low.x - 0.8, low.z + 1.3), SIMD2(low.x - 1.2, low.z - 0.4)])
    }

    private mutating func lamps() {
        let c = (low + high) / 2
        practicals.append(Practical(id: "hall work", label: "Work light", position: SIMD3(c.x, 5.68, high.z + 4.7), direction: SIMD3(0, -1, 0), width: 2.4, height: 1.2, lumens: 30000, kelvin: 4300, beam: 140, isWindow: false, castsShadow: true))
        // Too narrow to reach into the set from above, so it needs no shadows.
        practicals.append(Practical(id: "hall side", label: "Work light", position: SIMD3(high.x + 2.5, 5.6, c.z), direction: SIMD3(0, -1, 0), width: 0.5, height: 0.5, lumens: 3600, kelvin: 4300, beam: 46, isWindow: false, castsShadow: false))
        let door = sides[2].frame.point(Self.door.x, Self.door.high + 0.32, 0.3)
        practicals.append(Practical(id: Self.red, label: "Red lamp", position: door, direction: SIMD3(0, -0.3, -1), width: 0.34, height: 0.14, lumens: 160, kelvin: 1000, beam: 150, isWindow: false, castsShadow: false))
    }
}
