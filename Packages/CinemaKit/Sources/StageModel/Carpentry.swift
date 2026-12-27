import Foundation
import simd

/// The timber store: planks, sheets and borrowed pieces, listed the way the renderer reads them. Whoever builds a set
/// while the game runs works with this.
package struct Carpentry {
    var vertices = Data(), indices: [UInt32] = [], vertexCount = 0
    var materials: [SetManifest.Material] = []
    private var materialIndex: [String: Int] = [:]
    var meshes: [SetManifest.Mesh] = [], instances: [SetManifest.Instance] = []

    init() {}

    /// Begins with a whole set, to build on.
    init(_ set: BuiltSet) {
        let m = set.manifest, bytes = m.vertexCount * MemoryLayout<Vertex>.stride, start = set.data.startIndex
        vertices = Data(set.data[start ..< start + bytes])
        vertexCount = m.vertexCount
        indices = set.data[start + bytes ..< start + bytes + m.indexCount * 4].withUnsafeBytes { list in (0 ..< m.indexCount).map { list.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) } }
        (materials, meshes, instances) = (m.materials, m.meshes, m.instances)
        for (i, material) in materials.enumerated() where materialIndex[Self.key(material)] == nil { materialIndex[Self.key(material)] = i }
    }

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

    /// A plank, in the frame of a wall.
    struct Box {
        var at: SIMD3<Float>
        var size: SIMD3<Float>
        var tilt: Float = 0
    }

    static func plain(_ name: String, _ tint: [Float], _ roughness: Float) -> SetManifest.Material { SetManifest.Material(name: name, model: "standard", tint: tint, roughness: roughness) }

    private static func key(_ material: SetManifest.Material) -> String { material.name + (material.paint ?? "") }

    mutating func index(of material: SetManifest.Material) -> Int {
        let key = Self.key(material)
        if let known = materialIndex[key] { return known }
        materials.append(material)
        materialIndex[key] = materials.count - 1
        return materials.count - 1
    }

    static let trim: SetManifest.Material = {
        var m = plain("white trim", [0.72, 0.71, 0.67], 0.4)
        m.paint = "trim"
        return m
    }()

    /// Takes over a mesh from another set, with its surface or another one. Returns its number here.
    mutating func bring(_ number: Int, from source: BuiltSet, as surface: SetManifest.Material? = nil) -> Int {
        let old = source.manifest.meshes[number], stride = MemoryLayout<Vertex>.stride
        let start = source.data.startIndex + source.manifest.vertexCount * stride + old.indexStart * 4
        let list = source.data[start ..< start + old.indexCount * 4].withUnsafeBytes { bytes in (0 ..< old.indexCount).map { bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self) } }
        let count = Int(list.max() ?? 0) + 1, from = source.data.startIndex + old.vertexStart * stride
        var mesh = old
        (mesh.material, mesh.vertexStart, mesh.indexStart) = (index(of: surface ?? source.manifest.materials[old.material]), vertexCount, indices.count)
        vertices.append(source.data[from ..< from + count * stride])
        vertexCount += count
        indices += list
        meshes.append(mesh)
        return meshes.count - 1
    }

    mutating func boxes(_ material: SetManifest.Material, _ frame: Location.Frame, _ boxes: [Box], item: String, tile: Float) {
        quads(material, boxes.flatMap { box in
            let half = box.size / 2, c = cos(box.tilt), s = sin(box.tilt)
            func p(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { frame.point(box.at.x + x * half.x, box.at.y + y * half.y * c - z * half.z * s, box.at.z + y * half.y * s + z * half.z * c) }
            return [
                [p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1)], [p(1, -1, -1), p(-1, -1, -1), p(-1, 1, -1), p(1, 1, -1)], [p(1, -1, 1), p(1, -1, -1), p(1, 1, -1), p(1, 1, 1)],
                [p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1), p(-1, 1, -1)], [p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1)], [p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1)],
            ]
        }, item: item, tile: tile)
    }

    /// A round line through points in space: a cable on the floor, a pipe under the roof.
    mutating func line(_ material: SetManifest.Material, through points: [SIMD3<Float>], radius: Float, sides: Int = 6, item: String, casts: Bool = true) {
        guard points.count > 1 else { return }
        var rings: [[SIMD3<Float>]] = []
        for (i, p) in points.enumerated() {
            let along = simd_normalize(points[min(i + 1, points.count - 1)] - points[max(i - 1, 0)])
            let helper: SIMD3<Float> = abs(along.y) > 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
            let side = simd_normalize(simd_cross(along, helper)), up = simd_cross(side, along)
            rings.append((0 ..< sides).map { k in
                let a = Float(k) / Float(sides) * 2 * .pi
                return p + (side * cos(a) + up * sin(a)) * radius
            })
        }
        var faces: [[SIMD3<Float>]] = []
        for (a, b) in zip(rings, rings.dropFirst()) {
            for k in 0 ..< sides { faces.append([a[k], b[k], b[(k + 1) % sides], a[(k + 1) % sides]]) }
        }
        quads(material, faces, item: item, tile: 0.5, casts: casts)
    }

    /// Flat faces, counter-clockwise from the front. The material repeats every `tile` metres, or is stretched over the face once.
    mutating func quads(_ material: SetManifest.Material, _ faces: [[SIMD3<Float>]], item: String, tile: Float?, casts: Bool = true) {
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
