import Foundation
import Metal
import StageModel
import StageShared
import simd

/// Simple solid geometry for film equipment: lamp heads, stands, flags and the camera itself.
struct MeshBuilder {
    private(set) var vertices: [StageVertex] = []
    private(set) var indices: [UInt32] = []

    static func pack(_ v: SIMD3<Float>, sign: Float = 1) -> UInt32 {
        let q = (simd_clamp(v * 0.5 + 0.5, .zero, .one) * 1023).rounded(.toNearestOrEven)
        return UInt32(q.x) | UInt32(q.y) << 10 | UInt32(q.z) << 20 | (sign < 0 ? 0 : 3 << 30)
    }

    mutating func append(_ vertex: StageVertex) { vertices.append(vertex) }
    mutating func append(_ faces: [UInt32]) { indices += faces }

    mutating func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>) {
        let normal = simd_normalize(simd_cross(b - a, d - a)), tangent = simd_normalize(b - a)
        let base = UInt32(vertices.count)
        for (p, uv) in [(a, SIMD2<Float>(0, 1)), (b, SIMD2(1, 1)), (c, SIMD2(1, 0)), (d, SIMD2(0, 0))] {
            vertices.append(StageVertex(px: p.x, py: p.y, pz: p.z, normal: Self.pack(normal), tangent: Self.pack(tangent), u: uv.x, v: uv.y))
        }
        indices += [base, base + 1, base + 2, base, base + 2, base + 3]
    }

    mutating func box(centre c: SIMD3<Float>, size s: SIMD3<Float>, transform: simd_float4x4 = matrix_identity_float4x4) {
        let h = s / 2
        func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> {
            let v = transform * SIMD4(c + SIMD3(x, y, z) * h, 1)
            return SIMD3(v.x, v.y, v.z)
        }
        quad(p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1))
        quad(p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1))
        quad(p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1))
        quad(p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1))
        quad(p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1))
        quad(p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1))
    }

    /// A tube or cone between two points.
    mutating func rod(from a: SIMD3<Float>, to b: SIMD3<Float>, radius ra: Float, endRadius: Float? = nil, sides: Int = 14, capped: Bool = true) {
        let rb = endRadius ?? ra
        let axis = simd_normalize(b - a)
        let helper: SIMD3<Float> = abs(axis.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let x = simd_normalize(simd_cross(helper, axis)), y = simd_cross(axis, x)
        let base = UInt32(vertices.count)
        for i in 0 ... sides {
            let angle = Float(i) / Float(sides) * 2 * .pi
            let n = x * cos(angle) + y * sin(angle)
            for (p, v) in [(a + n * ra, Float(0)), (b + n * rb, Float(1))] {
                vertices.append(StageVertex(px: p.x, py: p.y, pz: p.z, normal: Self.pack(n), tangent: Self.pack(axis), u: Float(i) / Float(sides), v: v))
            }
        }
        for i in 0 ..< UInt32(sides) {
            let k = base + i * 2
            indices += [k, k + 2, k + 3, k, k + 3, k + 1]
        }
        guard capped else { return }
        for (centre, radius, normal) in [(a, ra, -axis), (b, rb, axis)] where radius > 0.001 {
            let start = UInt32(vertices.count)
            vertices.append(StageVertex(px: centre.x, py: centre.y, pz: centre.z, normal: Self.pack(normal), tangent: Self.pack(x), u: 0.5, v: 0.5))
            for i in 0 ... sides {
                let angle = Float(i) / Float(sides) * 2 * .pi
                let p = centre + (x * cos(angle) + y * sin(angle)) * radius
                vertices.append(StageVertex(px: p.x, py: p.y, pz: p.z, normal: Self.pack(normal), tangent: Self.pack(x), u: 0, v: 0))
            }
            for i in 1 ... UInt32(sides) {
                indices += simd_dot(normal, axis) > 0 ? [start, start + i, start + i + 1] : [start, start + i + 1, start + i]
            }
        }
    }

    mutating func ball(centre: SIMD3<Float>, radius: Float, rings: Int = 12, sides: Int = 20) {
        let base = UInt32(vertices.count)
        for r in 0 ... rings {
            let phi = Float(r) / Float(rings) * .pi
            for s in 0 ... sides {
                let theta = Float(s) / Float(sides) * 2 * .pi
                let n = SIMD3<Float>(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
                let p = centre + n * radius
                vertices.append(StageVertex(px: p.x, py: p.y, pz: p.z, normal: Self.pack(n), tangent: Self.pack(SIMD3(-sin(theta), 0, cos(theta))), u: Float(s) / Float(sides), v: Float(r) / Float(rings)))
            }
        }
        let row = UInt32(sides + 1)
        for r in 0 ..< UInt32(rings) {
            for s in 0 ..< UInt32(sides) {
                let k = base + r * row + s
                indices += [k, k + 1, k + row + 1, k, k + row + 1, k + row]
            }
        }
    }
}

extension MeshBuilder {
    /// How far along a line the surface is, in lengths of `along`. Nil when the line goes past.
    func distance(from: SIMD3<Float>, along: SIMD3<Float>) -> Float? {
        var best: Float?
        func corner(_ i: Int) -> SIMD3<Float> { let c = vertices[Int(indices[i])]; return SIMD3(c.px, c.py, c.pz) }
        for i in stride(from: 0, to: indices.count - 2, by: 3) {
            let a = corner(i), u = corner(i + 1) - a, v = corner(i + 2) - a, p = simd_cross(along, v), d = simd_dot(u, p)
            guard abs(d) > 1e-12 else { continue }
            let s = from - a, x = simd_dot(s, p) / d
            guard x >= 0, x <= 1 else { continue }
            let q = simd_cross(s, u), y = simd_dot(along, q) / d
            guard y >= 0, x + y <= 1 else { continue }
            let t = simd_dot(v, q) / d
            if t > 1e-6, t < best ?? .infinity { best = t }
        }
        return best
    }
}

/// One drawable piece of equipment.
struct GearPart {
    enum Finish: CaseIterable {
        case paint, metal, cloth, glow, lens, white, black
        // What the equipment room needs besides.
        case steel, brass, rubber, wood, silver, red, blue, yellow, orange, green, grey, foam, fur, screen, silk, readout
        /// Cloth with a lamp behind it: brighter in the middle than at its edges.
        case face

        /// It gives light, and does not stand in its own way.
        var isLight: Bool { self == .glow || self == .face }
    }

    var vertices: MTLBuffer
    var indices: MTLBuffer
    var indexCount: Int
    var finish: Finish
}

/// Builds and caches equipment models.
final class GearRoom {
    private let device: MTLDevice
    private var cache: [String: [GearPart]] = [:]
    private var shown: [String: Shown] = [:]
    typealias Shown = (parts: [(part: EquipmentModel.Part, solids: [GearPart])], actions: [EquipmentModel.Action])
    private(set) var materials: [GearPart.Finish: SurfaceMaterial] = [
        .paint: .plain(color: SIMD3(0.045, 0.047, 0.05), roughness: 0.52),
        .metal: .plain(color: SIMD3(0.72, 0.72, 0.74), roughness: 0.32, metallic: 1),
        .cloth: .plain(color: SIMD3(0.02, 0.02, 0.022), roughness: 0.95, model: MATERIAL_FABRIC),
        .glow: .plain(color: SIMD3(0.8, 0.8, 0.8), roughness: 0.5, model: MATERIAL_EMISSIVE, emissive: SIMD3(1, 1, 1)),
        .lens: .plain(color: SIMD3(0.02, 0.025, 0.035), roughness: 0.06),
        .white: .plain(color: SIMD3(0.86, 0.86, 0.84), roughness: 0.85),
        .black: .plain(color: SIMD3(0.012, 0.012, 0.013), roughness: 0.92),
        .steel: .plain(color: SIMD3(0.56, 0.57, 0.6), roughness: 0.2, metallic: 1),
        .brass: .plain(color: SIMD3(0.83, 0.6, 0.27), roughness: 0.28, metallic: 1),
        .rubber: .plain(color: SIMD3(0.022, 0.022, 0.024), roughness: 0.78),
        .wood: .plain(color: SIMD3(0.5, 0.31, 0.15), roughness: 0.6),
        .silver: .plain(color: SIMD3(0.8, 0.8, 0.82), roughness: 0.42, metallic: 0.9),
        .red: .plain(color: SIMD3(0.6, 0.035, 0.03), roughness: 0.4),
        .blue: .plain(color: SIMD3(0.05, 0.16, 0.5), roughness: 0.42),
        .yellow: .plain(color: SIMD3(0.82, 0.55, 0.05), roughness: 0.45),
        .orange: .plain(color: SIMD3(0.86, 0.26, 0.03), roughness: 0.6),
        .green: .plain(color: SIMD3(0.05, 0.42, 0.12), roughness: 0.6),
        .grey: .plain(color: SIMD3(0.18, 0.185, 0.195), roughness: 0.5),
        .foam: .plain(color: SIMD3(0.05, 0.05, 0.055), roughness: 1, model: MATERIAL_FABRIC),
        .fur: .plain(color: SIMD3(0.16, 0.155, 0.15), roughness: 1, model: MATERIAL_FABRIC),
        .screen: .plain(color: SIMD3(1, 1, 1), roughness: 0.12, model: MATERIAL_EMISSIVE, emissive: SIMD3(1, 1, 1)),
        .silk: .plain(color: SIMD3(0.8, 0.8, 0.79), roughness: 1, model: MATERIAL_FABRIC, emissive: SIMD3(1, 0.98, 0.94)),
        .readout: .plain(color: SIMD3(1, 1, 1), roughness: 0.12, model: MATERIAL_EMISSIVE, emissive: SIMD3(1, 1, 1)),
        .face: .plain(color: SIMD3(1, 1, 1), roughness: 0.7, model: MATERIAL_EMISSIVE, emissive: SIMD3(1, 1, 1)),
    ]

    init(device: MTLDevice) {
        self.device = device
        materials[.face]?.base = Self.hotspot(on: device)
        materials[.face]?.uniforms.maps = MAP_BASE
    }

    /// How the light of a lamp spreads over the cloth in front of it.
    private static func hotspot(on device: MTLDevice) -> MTLTexture? {
        let size = 64, d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: false)
        guard let texture = device.makeTexture(descriptor: d) else { return nil }
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0 ..< size {
            for x in 0 ..< size {
                let u: Float = (Float(x) + 0.5) / Float(size) * 2 - 1, v: Float = (Float(y) + 0.5) / Float(size) * 2 - 1
                let far: Float = u * u + v * v, light: Float = 0.34 + 0.66 * exp(-far * 1.5), i = (y * size + x) * 4
                pixels[i] = UInt8(light * 255)
                // What comes through at the edges has gone further through the cloth, and that makes it a little warmer.
                pixels[i + 1] = UInt8(light * (1 - 0.03 * min(far, 1)) * 255)
                pixels[i + 2] = UInt8(light * (1 - 0.09 * min(far, 1)) * 255)
            }
        }
        texture.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, withBytes: pixels, bytesPerRow: size * 4)
        return texture
    }

    func parts(_ key: String, _ build: () -> [(GearPart.Finish, MeshBuilder)]) -> [GearPart] {
        if let parts = cache[key] { return parts }
        let parts = build().compactMap { buffers($0.0, $0.1) }
        cache[key] = parts
        return parts
    }

    /// Every part of a piece of equipment. What stands about on a set is kept, and the rental house does not grow for ever.
    func equipment(_ item: String, _ model: String) -> Shown {
        let key = "\(item)/\(model)"
        if let known = shown[key] { return known }
        guard let equipment = EquipmentModel.find(item, model) else { return ([], []) }
        if shown.count >= 48 { shown.removeAll() }
        let made: Shown = (equipment.parts.map { part in (part: part, solids: part.solids.compactMap { self.buffers($0.finish, $0.mesh) }) }, equipment.actions)
        shown[key] = made
        return made
    }

    /// Gives the surfaces that carry a picture their picture.
    func dress(_ content: StageContent) {
        guard materials[.screen]?.base == nil, let picture = try? content.texture("plate_alley"), let figures = Readout.texture(on: device) else { return }
        for (finish, texture) in [(GearPart.Finish.screen, picture), (.readout, figures)] {
            materials[finish]?.base = texture
            materials[finish]?.uniforms.maps = MAP_BASE
        }
    }

    private func buffers(_ finish: GearPart.Finish, _ mesh: MeshBuilder) -> GearPart? {
        guard let v = device.makeBuffer(bytes: mesh.vertices, length: mesh.vertices.count * MemoryLayout<StageVertex>.stride),
              let i = device.makeBuffer(bytes: mesh.indices, length: mesh.indices.count * 4) else { return nil }
        return GearPart(vertices: v, indices: i, indexCount: mesh.indices.count, finish: finish)
    }

    /// Lamp head pointing down −Z from the origin.
    func head(_ lamp: FilmLight) -> [GearPart] {
        let fixture = lamp.kind
        let w = Float(fixture.width), h = Float(fixture.height)
        return parts("head-\(fixture.id)-\(lamp.diffusion.rawValue)-\(lamp.hasGrid)") {
            var body = MeshBuilder(), metal = MeshBuilder(), glow = MeshBuilder(), cloth = MeshBuilder()
            switch fixture.shape {
            case .spot:
                let r = w * 0.62 + 0.03, length = r * 2.3
                body.rod(from: SIMD3(0, 0, length), to: SIMD3(0, 0, 0.02), radius: r, sides: 22)
                body.rod(from: SIMD3(0, 0, length + r * 0.5), to: SIMD3(0, 0, length), radius: r * 0.55, endRadius: r, sides: 22)
                for i in 0 ..< 4 { body.box(centre: SIMD3(0, r * 1.04, length * (0.25 + 0.16 * Float(i))), size: SIMD3(r * 1.1, r * 0.16, r * 0.1)) }
                glow.rod(from: SIMD3(0, 0, 0.0), to: SIMD3(0, 0, -0.004), radius: w * 0.5, sides: 26)
                // Barn doors.
                let d = r * 1.25
                for (axis, sign) in [(0, Float(1)), (0, -1), (1, 1), (1, -1)] as [(Int, Float)] {
                    let hinge: SIMD3<Float> = axis == 0 ? SIMD3(sign * r, 0, 0) : SIMD3(0, sign * r, 0)
                    let turn = simd_quatf(angle: axis == 0 ? sign * -0.62 : sign * 0.62, axis: axis == 0 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0))
                    let t = simd_float4x4(position: hinge, rotation: turn)
                    body.box(centre: SIMD3(0, 0, -d / 2), size: axis == 0 ? SIMD3(0.004, r * 1.7, d) : SIMD3(r * 1.7, 0.004, d), transform: t)
                }
                metal.rod(from: SIMD3(-r * 1.15, 0, length * 0.5), to: SIMD3(r * 1.15, 0, length * 0.5), radius: 0.012)
                metal.box(centre: SIMD3(-r * 1.15, -r * 0.6, length * 0.5), size: SIMD3(0.012, r * 1.3, 0.03))
                metal.box(centre: SIMD3(r * 1.15, -r * 0.6, length * 0.5), size: SIMD3(0.012, r * 1.3, 0.03))
                metal.box(centre: SIMD3(0, -r * 1.25, length * 0.5), size: SIMD3(r * 2.3, 0.014, 0.03))
                if lamp.diffusion != .none {
                    let s = Float(lamp.diffusion.frameSize), z = -s * 0.5
                    Self.frame(&metal, size: SIMD2(s, s), z: z)
                    glow.quad(SIMD3(s / 2, -s / 2, z), SIMD3(-s / 2, -s / 2, z), SIMD3(-s / 2, s / 2, z), SIMD3(s / 2, s / 2, z))
                }
            case .panel where w > 0.6:
                let z: Float = 0.45
                glow.quad(SIMD3(w / 2, -h / 2, 0), SIMD3(-w / 2, -h / 2, 0), SIMD3(-w / 2, h / 2, 0), SIMD3(w / 2, h / 2, 0))
                let back = SIMD2<Float>(0.14, 0.14)
                for (a, b, c, d) in [
                    (SIMD3(-w / 2, h / 2, 0), SIMD3(w / 2, h / 2, 0), SIMD3(back.x, back.y, z), SIMD3(-back.x, back.y, z)),
                    (SIMD3(w / 2, -h / 2, 0), SIMD3(-w / 2, -h / 2, 0), SIMD3(-back.x, -back.y, z), SIMD3(back.x, -back.y, z)),
                    (SIMD3(w / 2, h / 2, 0), SIMD3(w / 2, -h / 2, 0), SIMD3(back.x, -back.y, z), SIMD3(back.x, back.y, z)),
                    (SIMD3(-w / 2, -h / 2, 0), SIMD3(-w / 2, h / 2, 0), SIMD3(-back.x, back.y, z), SIMD3(-back.x, -back.y, z)),
                ] as [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] { cloth.quad(a, b, c, d) }
                body.box(centre: SIMD3(0, 0, z + 0.12), size: SIMD3(0.28, 0.28, 0.24))
                Self.frame(&metal, size: SIMD2(w, h), z: 0)
            case .panel:
                body.box(centre: SIMD3(0, 0, 0.035), size: SIMD3(w + 0.03, h + 0.03, 0.06))
                glow.quad(SIMD3(w / 2, -h / 2, -0.001), SIMD3(-w / 2, -h / 2, -0.001), SIMD3(-w / 2, h / 2, -0.001), SIMD3(w / 2, h / 2, -0.001))
                metal.box(centre: SIMD3(0, -h * 0.62, 0.05), size: SIMD3(0.05, 0.06, 0.03))
            case .tube:
                glow.rod(from: SIMD3(-w / 2 + 0.04, 0, 0), to: SIMD3(w / 2 - 0.04, 0, 0), radius: 0.02, sides: 14)
                body.rod(from: SIMD3(-w / 2, 0, 0), to: SIMD3(-w / 2 + 0.05, 0, 0), radius: 0.024)
                body.rod(from: SIMD3(w / 2 - 0.05, 0, 0), to: SIMD3(w / 2, 0, 0), radius: 0.024)
            case .lantern:
                glow.ball(centre: .zero, radius: w / 2)
                body.rod(from: SIMD3(0, w * 0.48, 0), to: SIMD3(0, w * 0.48 + 0.05, 0), radius: 0.05)
            }
            return [(.paint, body), (.metal, metal), (.glow, glow), (.cloth, cloth)].filter { !$0.1.indices.isEmpty }
        }
    }

    static func frame(_ mesh: inout MeshBuilder, size: SIMD2<Float>, z: Float) {
        let x = size.x / 2, y = size.y / 2, r: Float = 0.012
        mesh.rod(from: SIMD3(-x, -y, z), to: SIMD3(x, -y, z), radius: r, sides: 8)
        mesh.rod(from: SIMD3(-x, y, z), to: SIMD3(x, y, z), radius: r, sides: 8)
        mesh.rod(from: SIMD3(-x, -y, z), to: SIMD3(-x, y, z), radius: r, sides: 8)
        mesh.rod(from: SIMD3(x, -y, z), to: SIMD3(x, y, z), radius: r, sides: 8)
    }

    /// Three-legged stand from the floor up to `height`, at the origin.
    func stand(height: Float) -> [GearPart] {
        let steps = (height * 10).rounded()
        return parts("stand-\(steps)") {
            let top = max(steps / 10, 0.3)
            var metal = MeshBuilder(), black = MeshBuilder()
            metal.rod(from: SIMD3(0, 0.16, 0), to: SIMD3(0, top * 0.55, 0), radius: 0.017)
            metal.rod(from: SIMD3(0, top * 0.5, 0), to: SIMD3(0, top, 0), radius: 0.012)
            black.rod(from: SIMD3(0, top * 0.53, 0), to: SIMD3(0, top * 0.57, 0), radius: 0.026)
            for i in 0 ..< 3 {
                let a = Float(i) / 3 * 2 * .pi + 0.4
                let foot = SIMD3<Float>(cos(a) * 0.46, 0.02, sin(a) * 0.46)
                metal.rod(from: SIMD3(0, 0.34 + 0.05 * Float(i), 0), to: foot, radius: 0.011, sides: 8)
                black.rod(from: foot, to: foot + SIMD3(cos(a) * 0.03, -0.015, sin(a) * 0.03), radius: 0.017, sides: 8)
            }
            return [(.metal, metal), (.paint, black)]
        }
    }

    /// Flag, bounce board or silk facing −Z.
    func board(_ piece: GripPiece) -> [GearPart] {
        parts("board-\(piece.kind.rawValue)-\(piece.width)-\(piece.height)") {
            var cloth = MeshBuilder(), metal = MeshBuilder()
            cloth.box(centre: .zero, size: SIMD3(piece.width, piece.height, 0.012))
            Self.frame(&metal, size: SIMD2(piece.width, piece.height), z: 0)
            return [(piece.kind == .flag ? .black : .white, cloth), (.metal, metal)]
        }
    }

    /// The camera on its head, looking down −Z, with the lens at the origin.
    func camera() -> [GearPart] {
        parts("camera") {
            var body = MeshBuilder(), metal = MeshBuilder(), lens = MeshBuilder()
            body.box(centre: SIMD3(0, 0, 0.24), size: SIMD3(0.15, 0.16, 0.24))
            body.box(centre: SIMD3(0, 0.02, 0.41), size: SIMD3(0.12, 0.14, 0.09))
            body.box(centre: SIMD3(0, 0.125, 0.22), size: SIMD3(0.03, 0.03, 0.2))
            body.box(centre: SIMD3(0, 0.095, 0.14), size: SIMD3(0.026, 0.05, 0.02))
            body.box(centre: SIMD3(0, 0.095, 0.3), size: SIMD3(0.026, 0.05, 0.02))
            body.rod(from: SIMD3(0, 0, 0.13), to: SIMD3(0, 0, 0.0), radius: 0.055, sides: 24)
            metal.rod(from: SIMD3(0, 0, 0.09), to: SIMD3(0, 0, 0.075), radius: 0.058, sides: 24)
            metal.rod(from: SIMD3(0, 0, 0.05), to: SIMD3(0, 0, 0.035), radius: 0.058, sides: 24)
            lens.rod(from: SIMD3(0, 0, 0.0), to: SIMD3(0, 0, -0.003), radius: 0.045, sides: 24)
            // Matte box and monitor.
            for (c, s) in [(SIMD3<Float>(0, 0.075, -0.05), SIMD3<Float>(0.2, 0.004, 0.1)), (SIMD3(0, -0.075, -0.05), SIMD3(0.2, 0.004, 0.1)),
                           (SIMD3(0.1, 0, -0.05), SIMD3(0.004, 0.15, 0.1)), (SIMD3(-0.1, 0, -0.05), SIMD3(0.004, 0.15, 0.1))] { body.box(centre: c, size: s) }
            body.box(centre: SIMD3(-0.14, 0.13, 0.12), size: SIMD3(0.15, 0.09, 0.018))
            lens.box(centre: SIMD3(-0.14, 0.13, 0.131), size: SIMD3(0.135, 0.078, 0.002))
            metal.box(centre: SIMD3(0, -0.1, 0.22), size: SIMD3(0.09, 0.035, 0.2))
            metal.rod(from: SIMD3(0.04, -0.12, 0.3), to: SIMD3(0.12, -0.26, 0.72), radius: 0.009)
            return [(.paint, body), (.metal, metal), (.lens, lens)]
        }
    }

    /// Microphone in its zeppelin, pointing down −Z, with the pole running back.
    /// The same without its pole, and a pole of one metre that goes off along +Z.
    func capsule() -> [GearPart] {
        parts("capsule") {
            var cloth = MeshBuilder()
            cloth.rod(from: SIMD3(0, 0, -0.14), to: SIMD3(0, 0, 0.14), radius: 0.042, sides: 18)
            cloth.ball(centre: SIMD3(0, 0, -0.14), radius: 0.042)
            cloth.ball(centre: SIMD3(0, 0, 0.14), radius: 0.042)
            return [(.cloth, cloth)]
        }
    }

    func pole() -> [GearPart] {
        parts("pole") {
            var pole = MeshBuilder()
            pole.rod(from: .zero, to: SIMD3(0, 0, 1), radius: 0.013, sides: 14)
            return [(.paint, pole)]
        }
    }

    func boom() -> [GearPart] {
        parts("boom") {
            var cloth = MeshBuilder(), pole = MeshBuilder()
            cloth.rod(from: SIMD3(0, 0, -0.14), to: SIMD3(0, 0, 0.14), radius: 0.042, sides: 18)
            cloth.ball(centre: SIMD3(0, 0, -0.14), radius: 0.042)
            cloth.ball(centre: SIMD3(0, 0, 0.14), radius: 0.042)
            pole.rod(from: SIMD3(0, 0.05, 0), to: SIMD3(0, 0.75, 2.6), radius: 0.013)
            return [(.cloth, cloth), (.paint, pole)]
        }
    }
}
