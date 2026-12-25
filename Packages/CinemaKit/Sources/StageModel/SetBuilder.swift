import FilmScience
import Foundation
import simd

/// A set that was put up while the game runs: the list of what stands where, and the geometry behind it, laid out
/// exactly like the files of the studio's own sets.
public struct BuiltSet: Sendable {
    public var manifest: SetManifest
    public var data: Data

    public init(manifest: SetManifest, data: Data) {
        self.manifest = manifest
        self.data = data
    }
}

/// The construction crew. Puts up walls to somebody's measurements, cuts the windows, hangs the doors, and carries in
/// the furniture from the studio's other sets.
public struct SetBuilder {
    public typealias Store = (String) throws -> BuiltSet

    /// One corner of a triangle, byte for byte as the renderer reads it.
    package struct Vertex {
        var position: (Float, Float, Float)
        var normal: UInt32
        var tangent: UInt32
        var uv: (Float, Float)

        init(_ p: SIMD3<Float>, normal: SIMD3<Float>, tangent: SIMD3<Float>, uv: SIMD2<Float>) {
            position = (p.x, p.y, p.z)
            self.normal = Self.pack(normal)
            self.tangent = Self.pack(tangent)
            self.uv = (uv.x, uv.y)
        }

        static func pack(_ v: SIMD3<Float>) -> UInt32 {
            func part(_ x: Float) -> UInt32 { UInt32((min(max(x * 0.5 + 0.5, 0), 1) * 1023).rounded()) }
            return part(v.x) | part(v.y) << 10 | part(v.z) << 20 | 3 << 30
        }
    }

    private let place: Location
    private let store: Store
    private var vertices = Data(), indices: [UInt32] = [], vertexCount = 0
    private var materials: [SetManifest.Material] = [], materialIndex: [String: Int] = [:]
    private var meshes: [SetManifest.Mesh] = [], instances: [SetManifest.Instance] = [], practicals: [Practical] = []
    private var carried: [String: [Carried]] = [:], names: [String: Int] = [:], mirror: SetManifest.Mirror?
    private var blocks: [Bounce.Block] = []

    /// A mesh that came from the store, turned to face the front, with its middle at zero.
    private struct Carried {
        var mesh: Int
        var matrix: simd_float4x4
        var casts: Bool
        /// The practical whose switch it hangs on, as the first copy knows it.
        var practical: String?
        var material: SetManifest.Material
        var source: SetManifest.Mesh
    }

    public static func build(_ place: Location, store: @escaping Store) throws -> BuiltSet {
        var place = place
        place.tidy()
        // Twenty chairs are one walk to the store, not twenty.
        var known: [String: BuiltSet] = [:]
        var builder = SetBuilder(place: place) { set in
            if let there = known[set] { return there }
            let brought = try store(set)
            known[set] = brought
            return brought
        }
        return try builder.build()
    }

    private mutating func build() throws -> BuiltSet {
        try putUpWalls()
        try cutOpenings()
        for piece in place.pieces { try carryIn(piece) }
        let bounce = Bounce.bake(place, floor: groundAlbedo, wall: wallAlbedo, blocks: blocks)

        var data = vertices
        indices.withUnsafeBytes { data.append(contentsOf: $0) }
        data.append(Data(count: (16 - data.count % 16) % 16))
        let surfelOffset = data.count
        bounce.surfels.withUnsafeBytes { data.append(contentsOf: $0) }
        let hitOffset = data.count
        bounce.hits.withUnsafeBytes { data.append(contentsOf: $0) }

        var manifest = SetManifest(
            id: place.id, name: place.name, note: "", isExterior: place.isOutside, low: place.low, high: place.high, reflectionCentre: SIMD3(0, min(1.5, place.height * 0.55), 0),
            materials: materials, meshes: meshes, instances: instances, marks: place.marks, practicals: practicals,
            probes: .init(origin: bounce.origin, spacing: bounce.spacing, count: bounce.count, rays: Bounce.rays, surfelCount: bounce.surfels.count / 12, surfelOffset: surfelOffset, hitOffset: hitOffset),
            vertexCount: vertexCount, indexCount: indices.count
        )
        manifest.mirror = mirror
        manifest.sun = place.sun
        manifest.facing = place.facing
        return BuiltSet(manifest: manifest, data: data)
    }

    // MARK: Walls

    private var groundAlbedo: SIMD3<Float> {
        switch place.ground {
        case .parquet: SIMD3(0.25, 0.13, 0.056)
        case .boards: SIMD3(0.156, 0.052, 0.013)
        case .concrete: SIMD3(0.12, 0.11, 0.09)
        case .asphalt: SIMD3(0.067, 0.066, 0.061)
        case .earth: SIMD3(0.313, 0.157, 0.061)
        }
    }

    private var wallAlbedo: SIMD3<Float> {
        let bare: SIMD3<Float> = switch place.surface {
        case .paint: SIMD3(0.55, 0.53, 0.49)
        case .plaster: SIMD3(0.323, 0.236, 0.15)
        case .brick: SIMD3(0.101, 0.048, 0.03)
        case .concrete: SIMD3(0.164, 0.144, 0.097)
        case .wood: SIMD3(0.13, 0.055, 0.02)
        }
        return simd_clamp(bare * SIMD3<Float>(Float(place.paint.x), Float(place.paint.y), Float(place.paint.z)), SIMD3(repeating: 0.01), SIMD3(repeating: 0.85))
    }

    /// A surface of one of the studio's sets, by name.
    private func borrowed(_ set: String, _ name: String, tint: [Float]? = nil, paint: String? = nil) throws -> SetManifest.Material {
        guard var material = try store(set).manifest.materials.first(where: { $0.name == name }) else { throw CocoaError(.fileNoSuchFile) }
        if let tint { material.tint = tint }
        material.paint = paint
        return material
    }

    private func ground() throws -> (material: SetManifest.Material, tile: Float) {
        switch place.ground {
        case .parquet: try (borrowed("living", "herringbone_parquet", paint: "floor"), 1.6)
        case .boards: try (borrowed("office", "wood_floor_worn", paint: "floor"), 2.2)
        case .concrete: try (borrowed("stage", "smooth_concrete_floor", tint: [1.1, 1.1, 1.1], paint: "floor"), 3)
        case .asphalt: try (borrowed("alley", "asphalt_02", paint: "floor"), 2.4)
        case .earth: try (borrowed("desert", "dry_ground_rocks", paint: "floor"), 3)
        }
    }

    private func wall() throws -> (material: SetManifest.Material, tile: Float) {
        var (material, tile): (SetManifest.Material, Float) = switch place.surface {
        case .paint: (SetManifest.Material(name: "wall paint", model: "standard", tint: [0.55, 0.53, 0.49], roughness: 0.92), 1)
        case .plaster: try (borrowed("living", "beige_wall_001"), 2)
        case .brick: try (borrowed("alley", "brick_wall_001"), 2.2)
        case .concrete: try (borrowed("alley", "concrete_wall_008"), 3)
        case .wood: try (borrowed("office", "dark_wooden_planks"), 1.2)
        }
        for (i, share) in [place.paint.x, place.paint.y, place.paint.z].enumerated() { material.tint[i] *= Float(share) }
        material.paint = "walls"
        return (material, tile)
    }

    /// How far a wall runs on behind its neighbour, in metres.
    private static let seal: Float = 0.25

    private mutating func putUpWalls() throws {
        let (floor, floorTile) = try ground(), (surface, tile) = try wall()
        if place.isOutside {
            let far: Float = 70
            quads(floor, [[SIMD3(-far, 0, far), SIMD3(far, 0, far), SIMD3(far, 0, -far), SIMD3(-far, 0, -far)]], item: "ground", tile: floorTile)
        } else {
            let x = place.width / 2, z = place.depth / 2, h = place.height, s = Self.seal, front = place.opensUp ? z : z + s
            quads(floor, [[SIMD3(-x, 0, z), SIMD3(x, 0, z), SIMD3(x, 0, -z), SIMD3(-x, 0, -z)]], item: "floor", tile: floorTile)
            quads(Self.plain("ceiling", [0.8, 0.79, 0.76], 0.95), [[SIMD3(-x - s, h, -z - s), SIMD3(x + s, h, -z - s), SIMD3(x + s, h, front), SIMD3(-x - s, h, front)]], item: "ceiling", tile: 2)
        }
        for wall in Location.Wall.allCases where place.standing.contains(wall) {
            let frame = place.frame(of: wall), half = place.length(of: wall) / 2, holes = place.openings.filter { $0.wall == wall }
            // Inside, walls and ceiling run on behind each other, or the sun would draw a bright line along every corner.
            func end(_ side: Float) -> Float { place.isOutside || place.opensUp && frame.point(side * half, 0, 0).z > place.depth / 2 - 0.01 ? side * half : side * (half + Self.seal) }
            // The wall is cut along every edge of every hole, and what lies in a hole is left out.
            let across = ([end(-1), end(1)] + holes.flatMap { [$0.offset - $0.width / 2, $0.offset + $0.width / 2] }).sorted()
            let up = ([0, place.isOutside ? place.height : place.height + Self.seal] + holes.flatMap { [$0.sill, $0.sill + $0.height] }).sorted()
            var faces: [[SIMD3<Float>]] = []
            for (a, b) in zip(across, across.dropFirst()) where b - a > 0.001 {
                for (c, d) in zip(up, up.dropFirst()) where d - c > 0.001 {
                    let middle = SIMD2((a + b) / 2, (c + d) / 2)
                    if holes.contains(where: { abs(middle.x - $0.offset) < $0.width / 2 && middle.y > $0.sill && middle.y < $0.sill + $0.height }) { continue }
                    faces.append([frame.point(a, c, 0), frame.point(b, c, 0), frame.point(b, d, 0), frame.point(a, d, 0)])
                }
            }
            let rollsAway = wall == .front && place.opensUp && !place.isOutside
            quads(surface, faces, item: rollsAway ? "wild wall" : "walls", tile: tile, casts: !rollsAway)
            if !place.isOutside { skirting(frame, half: half, holes: holes) }
            if place.isOutside {
                // Seen from behind or above, a wall outside has a thickness.
                let cap = Self.plain("wall cap", [0.3, 0.29, 0.27], 0.9)
                boxes(cap, frame, [Box(at: SIMD3(0, place.height + 0.03, -0.12), size: SIMD3(half * 2, 0.06, 0.3))], item: "walls", tile: 1)
            }
        }
    }

    private mutating func skirting(_ frame: Location.Frame, half: Float, holes: [Location.Opening]) {
        var from = -half, runs: [Box] = []
        for door in holes.filter(\.isDoor).sorted(by: { $0.offset < $1.offset }) + [Location.Opening(isDoor: true, wall: .back, offset: half + 0.5, width: 1)] {
            let to = door.offset - door.width / 2 - (door.offset > half ? 0 : 0.08)
            if to - from > 0.02 { runs.append(Box(at: SIMD3((from + to) / 2, 0.05, 0.01), size: SIMD3(to - from, 0.1, 0.02))) }
            from = door.offset + door.width / 2 + 0.08
        }
        boxes(Self.trim, frame, runs, item: "trim", tile: 0.6)
    }

    // MARK: Windows and doors

    private static let trim: SetManifest.Material = {
        var m = plain("white trim", [0.72, 0.71, 0.67], 0.4)
        m.paint = "trim"
        return m
    }()

    private mutating func cutOpenings() throws {
        var windows = 0, viewed: Set<Location.Wall> = []
        for hole in place.openings where place.standing.contains(hole.wall) {
            let frame = place.frame(of: hole.wall), w = hole.width, h = hole.height, x = hole.offset, middle = hole.sill + h / 2
            if hole.isDoor {
                let wood = try borrowed("office", "dark_wooden_planks", paint: "doors")
                boxes(wood, frame, [
                    Box(at: SIMD3(x, h / 2, -0.03), size: SIMD3(w, h, 0.05)), Box(at: SIMD3(x - w / 2 - 0.04, h / 2 + 0.03, 0.01), size: SIMD3(0.08, h + 0.06, 0.05)),
                    Box(at: SIMD3(x + w / 2 + 0.04, h / 2 + 0.03, 0.01), size: SIMD3(0.08, h + 0.06, 0.05)), Box(at: SIMD3(x, h + 0.04, 0.01), size: SIMD3(w + 0.16, 0.08, 0.05)),
                ], item: item("door"), tile: 0.9)
                var brass = Self.plain("door knob", [0.7, 0.52, 0.25], 0.28)
                brass.metallic = 1
                boxes(brass, frame, [Box(at: SIMD3(x + w / 2 - 0.09, 1, 0.03), size: SIMD3(0.12, 0.022, 0.03))], item: item("door", isNew: false), tile: 1)
                continue
            }
            windows += 1
            var bars = [
                Box(at: SIMD3(x, hole.sill - 0.02, 0.02), size: SIMD3(w + 0.16, 0.05, 0.2)), Box(at: SIMD3(x, hole.sill + h + 0.03, -0.02), size: SIMD3(w + 0.16, 0.08, 0.12)),
                Box(at: SIMD3(x - w / 2 - 0.03, middle, -0.02), size: SIMD3(0.08, h, 0.12)), Box(at: SIMD3(x + w / 2 + 0.03, middle, -0.02), size: SIMD3(0.08, h, 0.12)),
            ]
            let panes = max(Int((w / 0.8).rounded()), 1)
            for i in 1 ..< max(panes, 1) { bars.append(Box(at: SIMD3(x - w / 2 + w * Float(i) / Float(panes), middle, -0.06), size: SIMD3(0.05, h, 0.05))) }
            boxes(Self.trim, frame, bars, item: item("window frame"), tile: 0.6)
            try cover(hole, frame)
            if place.isOutside {
                // From the street a window is dark glass with somebody else's life behind it.
                var glass = Self.plain("dark glass", [0.012, 0.014, 0.018], 0.08)
                glass.specular = 1
                quads(glass, [rectangle(frame, x, middle, w, h, away: -0.08)], item: "windows", tile: 1)
                continue
            }
            practicals.append(Practical(
                id: windows == 1 ? "window" : "window \(windows)", label: "Window", position: frame.point(x, middle, 0.08), direction: frame.out, width: Double(w), height: Double(h), lumens: 0, kelvin: 6500,
                beam: 170, isWindow: true, castsShadow: windows <= 2
            ))
            if place.view != .nothing, viewed.insert(hole.wall).inserted {
                let view = place.view == .street ? try borrowed("living", "view: street") : try borrowed("office", "view: skyline"), size: SIMD2<Float> = place.view == .street ? SIMD2(24, 12) : SIMD2(26, 13)
                quads(view, [rectangle(frame, 0, place.view == .street ? -0.5 : 3.5, size.x, size.y, away: place.view == .street ? -9 : -10.2)], item: "view", tile: nil, casts: false)
            }
        }
    }

    private func rectangle(_ frame: Location.Frame, _ x: Float, _ y: Float, _ w: Float, _ h: Float, away: Float) -> [SIMD3<Float>] {
        [frame.point(x - w / 2, y - h / 2, away), frame.point(x + w / 2, y - h / 2, away), frame.point(x + w / 2, y + h / 2, away), frame.point(x - w / 2, y + h / 2, away)]
    }

    private mutating func cover(_ hole: Location.Opening, _ frame: Location.Frame) throws {
        switch hole.cover {
        case .bare: break
        case .curtains:
            let cloth = try borrowed("living", "cotton_jersey", paint: "curtains"), wide = min(0.55, hole.width * 0.35), top = min(hole.sill + hole.height + 0.14, place.height - 0.02)
            for side: Float in [-1, 1] {
                let start = hole.offset + side * hole.width / 2 - wide / 2
                let folds = (0 ..< 33).map { i in
                    let a = wide * Float(i) / 33, b = wide * Float(i + 1) / 33
                    return [frame.point(start + a, 0.06, 0.11 + 0.045 * sin(a * 46)), frame.point(start + b, 0.06, 0.11 + 0.045 * sin(b * 46)), frame.point(start + b, top, 0.11 + 0.045 * sin(b * 46)), frame.point(start + a, top, 0.11 + 0.045 * sin(a * 46))]
                }
                quads(cloth, folds, item: item("curtains", isNew: side < 0), tile: 0.5)
            }
        case .blinds:
            let count = Int(hole.height / 0.052)
            boxes(Self.plain("blinds", [0.62, 0.58, 0.48], 0.45), frame, (0 ..< count).map { Box(at: SIMD3(hole.offset, hole.sill + 0.03 + Float($0) * 0.052, 0.09), size: SIMD3(hole.width + 0.04, 0.003, 0.046), tilt: 0.6) }, item: item("blinds"), tile: 1)
        }
    }

    // MARK: Furniture

    private mutating func carryIn(_ piece: Location.Piece) throws {
        guard let prop = Prop.named(piece.prop) else { return }
        let parts = try carried[prop.id] ?? fetch(prop)
        carried[prop.id] = parts
        let name = item(prop.name.lowercased()), copy = names[prop.name.lowercased()] ?? 1
        let y: Float = switch prop.stands {
        case .floor: 0
        case .onTop: place.rest(of: piece)
        case .hanging: min(max(prop.shelf == .light ? 2.1 : 1.65 - prop.size.y / 2, 0.3), place.height - prop.size.y - 0.05)
        case .ceiling: place.height - prop.size.y
        }
        let world = simd_float4x4(translation: SIMD3(piece.x, y, piece.z)) * simd_float4x4(simd_quatf(angle: piece.turn, axis: SIMD3(0, 1, 0)))
        for part in parts {
            var mesh = part.mesh
            if copy > 1, let practical = part.practical {
                // Every lamp has a switch of its own, so its shade needs a material of its own.
                var shade = part.material
                shade.name += " \(copy)"
                shade.practical = "\(practical) \(copy)"
                var twin = part.source
                twin.material = index(of: shade)
                meshes.append(twin)
                mesh = meshes.count - 1
            }
            let matrix = world * part.matrix
            instances.append(.init(mesh: mesh, transform: [matrix.columns.0, matrix.columns.1, matrix.columns.2, matrix.columns.3].flatMap { [$0.x, $0.y, $0.z, $0.w] }, item: name, castsShadow: part.casts ? nil : false))
        }
        if let albedo = prop.albedo { blocks.append(Bounce.Block(centre: SIMD3(piece.x, y + prop.size.y / 2, piece.z), half: prop.size / 2, turn: piece.turn, albedo: albedo)) }

        let source = try store(prop.set).manifest, home = try anchor(of: prop, in: source)
        for practical in source.practicals where parts.contains(where: { $0.practical == practical.id }) {
            var lamp = practical
            lamp.id = copy > 1 ? "\(practical.id) \(copy)" : practical.id
            let from = world * home, spot = from * SIMD4(practical.position, 1), way = from * SIMD4(practical.direction, 0)
            lamp.position = SIMD3(spot.x, spot.y, spot.z)
            lamp.direction = SIMD3(way.x, way.y, way.z)
            practicals.append(lamp)
        }
        if let glass = source.mirror, glass.item == prop.item, mirror == nil {
            let from = world * home, spot = from * SIMD4(glass.centre, 1), way = from * SIMD4(glass.normal, 0)
            mirror = .init(item: name, centre: SIMD3(spot.x, spot.y, spot.z), normal: SIMD3(way.x, way.y, way.z), radius: glass.radius)
        }
    }

    /// The instances in a set that make up one prop.
    private static func instances(of prop: Prop, in manifest: SetManifest) -> [SetManifest.Instance] {
        let all = manifest.instances.filter { $0.item == prop.item }
        func spot(_ i: SetManifest.Instance) -> SIMD2<Float> { SIMD2(i.transform[12], i.transform[14]) }
        func isBuilt(_ i: SetManifest.Instance) -> Bool { spot(i) == .zero && i.transform[0] == 1 }
        var places: [[SIMD2<Float>]] = []
        for i in all where !isBuilt(i) {
            if let k = places.firstIndex(where: { simd_distance($0[0], spot(i)) < 0.45 }) { places[k].append(spot(i)) } else { places.append([spot(i)]) }
        }
        let extras = manifest.instances.filter { prop.extras.contains($0.item) }
        guard places.indices.contains(prop.which) else { return all + extras }
        return all.filter { isBuilt($0) ? places.count == 1 : places[prop.which].contains(spot($0)) } + extras
    }

    /// Turns a prop from where it stands in its set to the middle of an empty floor, facing the front.
    private func anchor(of prop: Prop, in manifest: SetManifest) throws -> simd_float4x4 {
        let parts = Self.instances(of: prop, in: manifest)
        guard let first = parts.first else { throw CocoaError(.fileNoSuchFile) }
        let back = simd_float4x4(simd_quatf(angle: -atan2(-first.transform[2], first.transform[0]), axis: SIMD3(0, 1, 0)))
        var low = SIMD3<Float>(repeating: .infinity), high = -low
        for part in parts where !prop.extras.contains(part.item) {
            let mesh = manifest.meshes[part.mesh], matrix = back * simd_float4x4(list: part.transform)
            for k in 0 ..< 8 {
                let corner = SIMD4(k & 1 == 0 ? mesh.low.x : mesh.high.x, k & 2 == 0 ? mesh.low.y : mesh.high.y, k & 4 == 0 ? mesh.low.z : mesh.high.z, 1), p = matrix * corner
                low = simd_min(low, SIMD3(p.x, p.y, p.z))
                high = simd_max(high, SIMD3(p.x, p.y, p.z))
            }
        }
        // A picture touches the wall with its back.
        return simd_float4x4(translation: SIMD3(-(low.x + high.x) / 2, -low.y, prop.stands == .hanging ? -low.z + 0.004 : -(low.z + high.z) / 2)) * back
    }

    private mutating func fetch(_ prop: Prop) throws -> [Carried] {
        let source = try store(prop.set), home = try anchor(of: prop, in: source.manifest), stride = MemoryLayout<Vertex>.stride
        var known: [Int: Int] = [:]
        return Self.instances(of: prop, in: source.manifest).map { part in
            let old = source.manifest.meshes[part.mesh], material = source.manifest.materials[old.material]
            if known[part.mesh] == nil {
                let start = source.data.startIndex + source.manifest.vertexCount * stride + old.indexStart * 4
                let list = source.data[start ..< start + old.indexCount * 4].withUnsafeBytes { bytes in (0 ..< old.indexCount).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) } }
                let count = Int(list.max() ?? 0) + 1, from = source.data.startIndex + old.vertexStart * stride
                var mesh = old
                (mesh.material, mesh.vertexStart, mesh.indexStart) = (index(of: material), vertexCount, indices.count)
                vertices.append(source.data[from ..< from + count * stride])
                vertexCount += count
                indices += list
                meshes.append(mesh)
                known[part.mesh] = meshes.count - 1
            }
            let mesh = known[part.mesh] ?? 0
            return Carried(mesh: mesh, matrix: home * simd_float4x4(list: part.transform), casts: part.castsShadow ?? true, practical: material.practical, material: material, source: meshes[mesh])
        }
    }

    // MARK: Carpentry

    /// A plank, in the frame of a wall.
    private struct Box {
        var at: SIMD3<Float>
        var size: SIMD3<Float>
        var tilt: Float = 0
    }

    private static func plain(_ name: String, _ tint: [Float], _ roughness: Float) -> SetManifest.Material { SetManifest.Material(name: name, model: "standard", tint: tint, roughness: roughness) }

    private mutating func index(of material: SetManifest.Material) -> Int {
        let key = material.name + (material.paint ?? "")
        if let known = materialIndex[key] { return known }
        materials.append(material)
        materialIndex[key] = materials.count - 1
        return materials.count - 1
    }

    /// What the art department calls it. The second chair is `chair 2`.
    private mutating func item(_ name: String, isNew: Bool = true) -> String {
        if isNew { names[name, default: 0] += 1 }
        let count = names[name] ?? 1
        return count > 1 ? "\(name) \(count)" : name
    }

    private mutating func boxes(_ material: SetManifest.Material, _ frame: Location.Frame, _ boxes: [Box], item: String, tile: Float) {
        quads(material, boxes.flatMap { box in
            let half = box.size / 2, c = cos(box.tilt), s = sin(box.tilt)
            func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { frame.point(box.at.x + x * half.x, box.at.y + y * half.y * c - z * half.z * s, box.at.z + y * half.y * s + z * half.z * c) }
            return [
                [p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1)], [p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1)], [p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1)],
                [p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1)], [p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1)], [p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1)],
            ]
        }, item: item, tile: tile)
    }

    /// Flat faces, counter-clockwise from the front. The material repeats every `tile` metres, or is stretched over the face once.
    private mutating func quads(_ material: SetManifest.Material, _ faces: [[SIMD3<Float>]], item: String, tile: Float?, casts: Bool = true) {
        guard !faces.isEmpty else { return }
        var low = SIMD3<Float>(repeating: .infinity), high = -low, list: [UInt32] = [], corners: [Vertex] = []
        for face in faces {
            let along = simd_normalize(face[1] - face[0]), normal = simd_normalize(simd_cross(along, face[3] - face[0])), up = simd_cross(normal, along), base = UInt32(corners.count)
            for (k, p) in face.enumerated() {
                let uv: SIMD2<Float> = if let tile { SIMD2(simd_dot(p, along), -simd_dot(p, up)) / tile } else { [SIMD2(0, 1), SIMD2(1, 1), SIMD2(1, 0), SIMD2(0, 0)][k] }
                corners.append(Vertex(p, normal: normal, tangent: along, uv: uv))
                low = simd_min(low, p)
                high = simd_max(high, p)
            }
            list += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        meshes.append(.init(material: index(of: material), vertexStart: vertexCount, indexStart: indices.count, indexCount: list.count, low: low, high: high))
        instances.append(.init(mesh: meshes.count - 1, transform: [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], item: item, castsShadow: casts ? nil : false))
        corners.withUnsafeBytes { vertices.append(contentsOf: $0) }
        vertexCount += corners.count
        indices += list
    }
}

package extension simd_float4x4 {
    init(list t: [Float]) { self.init(SIMD4(t[0], t[1], t[2], t[3]), SIMD4(t[4], t[5], t[6], t[7]), SIMD4(t[8], t[9], t[10], t[11]), SIMD4(t[12], t[13], t[14], t[15])) }
}
