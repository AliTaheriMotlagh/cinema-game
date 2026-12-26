import FilmScience
import Foundation
import StageModel
import StageShared
import simd

/// The turntable in the rental house. Everything stands in the same light and fills the picture, whatever its real size.
public struct Showroom: Sendable {
    public var exhibit: Exhibit
    /// How high the eye is above the table, in radians, and how close it has come.
    public var pitch: Float = 0.2
    public var zoom: Float = 1
    /// The part of the thing that the eye rests on. Nothing means the middle of it.
    public var gaze: String?
    /// A lamp that burns: 0 out, 1 full. The room grows dark round it.
    public var burn: Float = 0

    private let model: EquipmentModel
    private let lamp: Lamp?
    /// Its reach at rest: half its height, and the farthest that anything sticks out from its middle.
    private let rest: Reach

    private struct Reach {
        var middle: SIMD3<Float>
        var tall: Float
        var wide: Float
    }

    public init?(_ item: String, _ version: String = "", id: String = "exhibit") {
        guard let model = EquipmentModel.find(item, version) else { return nil }
        self.model = model
        lamp = Self.lamps["\(item)/\(version)"] ?? Self.lamps[item]
        rest = Self.reach(of: model, spread: 0)
        exhibit = Exhibit(id: id, item: item, model: version, turn: EquipmentModel.facing(item), scale: 0.5 / max(rest.tall, rest.wide * 0.8))
        settle()
    }

    private static func reach(of model: EquipmentModel, spread: Float) -> Reach {
        var low = SIMD3<Float>(repeating: .infinity), high = -low
        for part in model.parts { low = simd_min(low, part.low + part.out * spread); high = simd_max(high, part.high + part.out * spread) }
        let middle = (low + high) / 2
        return Reach(middle: middle, tall: (high.y - low.y) / 2, wide: simd_length(SIMD2(high.x - low.x, high.z - low.z)) / 2)
    }

    /// Nothing sinks into the table: what comes apart downwards lifts the rest.
    private mutating func settle() {
        let reach = Self.reach(of: model, spread: exhibit.spread), turned = simd_quatf(angle: exhibit.turn, axis: SIMD3(0, 1, 0)).act(reach.middle * exhibit.scale)
        exhibit.position = SIMD3(-turned.x, (reach.tall - reach.middle.y) * exhibit.scale + 0.004 + 0.03 * exhibit.spread, -turned.z)
    }

    /// Turned by hand from the side that it shows first.
    public mutating func set(turn: Float, spread: Float) {
        exhibit.turn = EquipmentModel.facing(exhibit.item) + turn
        exhibit.spread = spread
        settle()
    }

    private func transform(of part: EquipmentModel.Part) -> simd_float4x4 {
        var transform = exhibit.transform * simd_float4x4(translation: part.out * exhibit.distance(of: part.id))
        for action in model.actions { if let motion = action.motion(of: part.id, exhibit.moves[action.id] ?? action.rest) { transform *= motion } }
        return transform
    }

    /// Where a part is now: the point its label belongs to.
    public func anchor(of id: String) -> SIMD3<Float>? {
        guard let part = model.part(id) else { return nil }
        let p = transform(of: part) * SIMD4(part.anchor, 1)
        return SIMD3(p.x, p.y, p.z)
    }

    /// How far the table has to be turned, by hand, until a part looks at us, a little from the side. Nil for what sits in the middle.
    public func turn(toShow id: String) -> Float? {
        guard let part = model.part(id) else { return nil }
        let reach = Self.reach(of: model, spread: exhibit.spread), p = part.anchor + part.out * exhibit.distance(of: id) - reach.middle
        guard simd_length(SIMD2(p.x, p.z)) > reach.wide * 0.18 else { return nil }
        return 0.35 - atan2(p.x, p.z) - EquipmentModel.facing(exhibit.item)
    }

    /// The part under a finger. The point is in the picture, (0, 0) top left, (1, 1) bottom right.
    public func part(at point: SIMD2<Double>, in camera: CameraState) -> String? {
        let geometry = CameraGeometry(camera), toWorld = geometry.view.inverse
        let parts = model.parts.filter { !exhibit.missing.contains($0.id) }.map { (part: $0, inverse: transform(of: $0).inverse) }
        func hit(_ x: Double, _ y: Double) -> String? {
            let along = toWorld * SIMD4((Float(x) * 2 - 1) * geometry.tangent.x, (1 - Float(y) * 2) * geometry.tangent.y, -1, 0)
            var best: (id: String, distance: Float)?
            for (part, inverse) in parts {
                let a = inverse * SIMD4(camera.position, 1), d = inverse * along
                let from = SIMD3(a.x, a.y, a.z), way = SIMD3(d.x, d.y, d.z)
                guard Self.crosses(part.low, part.high, from, way) else { continue }
                for solid in part.solids { if let t = solid.mesh.distance(from: from, along: way), t < best?.distance ?? .infinity { best = (part.id, t) } }
            }
            return best?.id
        }
        if let id = hit(point.x, point.y) { return id }
        // A finger is wider than a cable: look round the point as well, near it first.
        let wide = Double(geometry.tangent.x / geometry.tangent.y)
        for ring in [0.018, 0.036] {
            var found: [String: Int] = [:]
            for i in 0 ..< 10 { let a = Double(i) / 10 * 2 * .pi; if let id = hit(point.x + cos(a) * ring / wide, point.y + sin(a) * ring) { found[id, default: 0] += 1 } }
            if let most = found.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) { return most.key }
        }
        return nil
    }

    private static func crosses(_ low: SIMD3<Float>, _ high: SIMD3<Float>, _ from: SIMD3<Float>, _ along: SIMD3<Float>) -> Bool {
        let a = (low - from) / along, b = (high - from) / along, near = simd_min(a, b).max(), far = simd_max(a, b).min()
        return far >= max(near, 0)
    }

    /// What a hand can do with it, and how far that is done now.
    public var actions: [(id: String, amount: Float)] { model.actions.map { ($0.id, exhibit.moves[$0.id] ?? $0.rest) } }

    public var parts: [String] { model.parts.map(\.id) }
    /// The real height in metres.
    public var height: Float { model.high.y - model.low.y }

    /// The camera, the lamps and the empty floor round the table.
    public func state(aspect: FrameAspect = .television) -> StageState {
        let reach = Self.reach(of: model, spread: exhibit.spread), tall = reach.tall * exhibit.scale, wide = reach.wide * exhibit.scale
        var target = SIMD3<Float>(0, exhibit.position.y + reach.middle.y * exhibit.scale, 0)
        if let gaze, let at = anchor(of: gaze) { target = simd_mix(target, at, SIMD3(repeating: min(max(zoom - 1, 0), 1))) }
        var camera = CameraState(focalLength: 65, exposure: ExposureSettings(tStop: 8), whiteBalance: 4800, aspect: aspect)
        let up = Float(tan(camera.verticalFieldOfView / 2)), side = up * Float(aspect.rawValue)
        let seen = tall * cos(pitch) + wide * abs(sin(pitch))
        let distance = (max(seen / up, wide / side) * 1.06 + wide * 0.35) / zoom
        camera.position = target + SIMD3(0, sin(pitch), cos(pitch)) * distance
        camera.position.y = max(camera.position.y, 0.05)
        camera.aim(at: target)
        camera.focusDistance = Double(simd_length(camera.position - target))
        let middle = SIMD3<Float>(0, 0.5, 0), house = Double(1 - 0.8 * burn)
        return StageState(
            set: Self.set, camera: camera,
            // Black things are lit at their edges: wide soft lamps behind them and to the sides, and only a little from the front.
            lights: [
                FilmLight(id: "top", name: "Top", fixture: "book", position: SIMD3(-0.3, 2.9, -1.5), target: middle, dimmer: 0.42 * house, kelvin: 5200),
                FilmLight(id: "key", name: "Key", fixture: "softbox", position: SIMD3(-2.1, 1.7, 1.5), target: middle, dimmer: 0.8 * house, kelvin: 4600),
                FilmLight(id: "edge", name: "Edge", fixture: "softbox", position: SIMD3(2.2, 1.3, -0.7), target: middle, dimmer: 0.75 * house, kelvin: 3300),
                FilmLight(id: "fill", name: "Fill", fixture: "book", position: SIMD3(1.6, 2.4, 3.4), target: middle, dimmer: 0.22 * house, kelvin: 5000),
            ] + [light].compactMap(\.self),
            // A beam can only be seen in haze. A soft light would only turn it into fog.
            atmosphere: Atmosphere(hour: 23, haze: lamp?.beam == nil ? 0 : 0.22 * Double(burn))
        )
    }

    // MARK: Its own light

    /// What a lamp in the house does to the wall: which one it is on the lighting truck, from which part its light comes, and how wide it can go.
    private struct Lamp {
        var fixture: String
        var from: String
        var kelvin: Double = 3200
        /// Narrowest and widest beam in degrees, for the ones that can be focused.
        var beam: ClosedRange<Double>?
        /// How many times brighter than white paper it looks.
        var glare: Float = 14
    }

    private static let lamps: [String: Lamp] = [
        "fresnel": Lamp(fixture: "fresnel650", from: "bulb", beam: 12 ... 55), "fresnel/led": Lamp(fixture: "fresnel650", from: "bulb", kelvin: 4300, beam: 15 ... 50),
        "daylight": Lamp(fixture: "daylight1200", from: "bulb", kelvin: 5600, beam: 14 ... 52), "openface": Lamp(fixture: "fresnel2k", from: "bulb", beam: 34 ... 55),
        "spot": Lamp(fixture: "daylight1200", from: "chip", kelvin: 5600, beam: 34 ... 34), "panel": Lamp(fixture: "panel", from: "diodes", kelvin: 4600, glare: 5),
        "softbox": Lamp(fixture: "softbox", from: "front", kelvin: 4600, glare: 4), "softbox/lantern": Lamp(fixture: "lantern", from: "front", kelvin: 4600, glare: 4),
        "tube": Lamp(fixture: "tube", from: "tube", kelvin: 4300, glare: 9),
        "projector": Lamp(fixture: "daylight1200", from: "lens", kelvin: 5600, beam: 24 ... 24),
    ]

    /// Something that can be switched on and gives light.
    public var isLamp: Bool { lamp != nil }

    /// Switches it on, a little or fully. Its glass glows, and its beam really falls on whatever it is turned to.
    public mutating func light(_ amount: Float) {
        guard let lamp else { return }
        burn = min(max(amount, 0), 1)
        let c = ColorScience.lampColor(kelvin: lamp.kelvin, tint: 0)
        exhibit.glow = burn > 0.001 ? SIMD4(Float(c.x), Float(c.y), Float(c.z), lamp.glare * burn) : nil
    }

    private var light: FilmLight? {
        guard let lamp, burn > 0.001, let source = model.part(lamp.from) ?? model.parts.last else { return nil }
        let place = transform(of: source), centre = (source.low + source.high) / 2, isLantern = Fixture.named(lamp.fixture).shape == .lantern
        // The light leaves through the front of the head. Its own glass and case would stand in its way; its doors may.
        let head = model.actions.first { $0.id == "tilt" }?.parts.subtracting(["doors", "grid"]) ?? [source.id]
        let nose = model.parts.filter { head.contains($0.id) }.min { $0.low.z < $1.low.z } ?? source
        let ahead = place * SIMD4(0, 0, -1, 0), way = simd_normalize(SIMD3(ahead.x, ahead.y, ahead.z))
        let out = isLantern ? place * SIMD4(centre, 1) : transform(of: nose) * SIMD4(centre.x, centre.y, nose.low.z, 1)
        let from = SIMD3(out.x, out.y, out.z) + (isLantern ? .zero : way * 0.012)
        var new = FilmLight(id: "exhibit", name: "Exhibit", fixture: lamp.fixture, position: from, target: from + way, kelvin: lamp.kelvin)
        if let beam = lamp.beam { new.beam = (beam.lowerBound + beam.upperBound) / 2 }
        // All of them are shown equally bright. How strong each one really is, the words tell.
        new.dimmer = Double(burn) * (lamp.beam == nil ? 7000 : 16000) / max(new.candela, 1)
        if let beam = lamp.beam { new.beam = beam.lowerBound + (beam.upperBound - beam.lowerBound) * Double(exhibit.moves["flood"] ?? 0) }
        return new
    }

    // MARK: The room

    public static let set = "showroom"

    /// A round table in a bay without corners: the floor bends up into the wall, so there is nothing behind the thing but light.
    static func build(content: StageContent) throws -> SetAsset {
        var bay = MeshBuilder(), table = Sculpt()
        let outline: [SIMD2<Float>] = (0 ... 24).map { i in
            // From the front of the floor, round the bend, and up the wall.
            if i == 0 { return SIMD2(5, 0) }
            if i == 24 { return SIMD2(-3.6, 6) }
            let a = Float(i - 1) / 22 * .pi / 2
            return SIMD2(-1.8 - sin(a) * 1.8, 1.8 - cos(a) * 1.8)
        }
        let wide: Float = 9
        for (i, p) in outline.enumerated() {
            let before = outline[max(i - 1, 0)], after = outline[min(i + 1, outline.count - 1)], along = simd_normalize(after - before)
            for x in [-wide, wide] {
                bay.append(StageVertex(px: x, py: p.y - 0.02, pz: p.x, normal: MeshBuilder.pack(SIMD3(0, -along.x, along.y)), tangent: MeshBuilder.pack(SIMD3(1, 0, 0)), u: x, v: Float(i)))
            }
        }
        for i in 0 ..< UInt32(outline.count - 1) { bay.append([i * 2, i * 2 + 1, i * 2 + 3, i * 2, i * 2 + 3, i * 2 + 2]) }
        let r: Float = 1.15
        table.turned(.black, from: SIMD3(0, -0.02, 0), along: SIMD3(0, 1, 0), [(0, 0), (0, r), (0.016, r), (0.02, r - 0.004), (0.02, 0)], sides: 96)
        table.turned(.brass, from: SIMD3(0, -0.012, 0), along: SIMD3(0, 1, 0), [(0, r), (0, r + 0.006), (0.006, r + 0.006), (0.006, r)], sides: 96)

        var vertices: [StageVertex] = [], indices: [UInt32] = [], meshes: [SetManifest.Mesh] = []
        for (i, mesh) in [bay, table.solids[.black]!, table.solids[.brass]!].enumerated() {
            let points = mesh.vertices.map { SIMD3($0.px, $0.py, $0.pz) }
            meshes.append(.init(material: i, vertexStart: vertices.count, indexStart: indices.count, indexCount: mesh.indices.count,
                                low: points.reduce(SIMD3(repeating: .infinity), simd_min), high: points.reduce(SIMD3(repeating: -.infinity), simd_max)))
            vertices += mesh.vertices
            indices += mesh.indices
        }
        let identity: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        let manifest = SetManifest(
            id: set, name: "Rental house", note: "A round table in soft light.", isExterior: false, low: SIMD3(-4, 0, -3), high: SIMD3(4, 4, 5),
            reflectionCentre: SIMD3(0, 1, 0),
            materials: [
                .init(name: "bay", model: "standard", tint: [0.085, 0.09, 0.105], roughness: 0.8, metallic: 0, specular: 0.4),
                .init(name: "table", model: "standard", tint: [0.016, 0.017, 0.02], roughness: 0.22, metallic: 0),
                .init(name: "edge", model: "standard", tint: [0.83, 0.6, 0.27], roughness: 0.3, metallic: 1),
            ],
            meshes: meshes, instances: meshes.indices.map { .init(mesh: $0, transform: identity, item: "room") },
            marks: [Mark(id: "centre", label: "Centre", position: .zero, facing: 0)], practicals: [],
            vertexCount: vertices.count, indexCount: indices.count
        )
        return try SetAsset(manifest: manifest, data: vertices.withUnsafeBytes { Data($0) } + indices.withUnsafeBytes { Data($0) }, content: content)
    }
}
