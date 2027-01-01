import Foundation
import Metal
import StageModel
import StageShared
import simd

/// Loads and keeps everything that comes from disk: sets, actors and textures.
public final class StageContent {
    public let device: MTLDevice
    public let folder: URL
    private var textures: [String: MTLTexture] = [:]
    private var sets: [String: SetAsset] = [:]
    private var actors: [String: ActorAsset] = [:]
    /// Places that somebody measured, by the name a scene calls them, and how often each was built again.
    private var locations: [String: Location] = [:], manifests: [String: SetManifest] = [:], built: BuiltSet?, stamps: [String: Int] = [:]
    /// The studio that somebody walked into last.
    private var hall: BuiltSet?

    public init(device: MTLDevice, folder: URL) {
        self.device = device
        self.folder = folder
    }

    /// The content folder: inside the app bundle, or the repository when running from the command line.
    public static func locate() -> URL {
        if let inApp = Bundle.main.url(forResource: "Content", withExtension: nil) { return inApp }
        return URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "../../../../Content").standardized
    }

    /// Lets go of everything that was read from disk or built. It is all read again when somebody asks for it.
    func rest() { (textures, sets, actors, built, hall) = ([:], [:], [:], nil, nil) }

    func texture(_ name: String) throws -> MTLTexture {
        if let texture = textures[name] { return texture }
        let url = folder.appending(path: "textures/\(name).ktx")
        guard FileManager.default.fileExists(atPath: url.path) else { throw StageError.missingAsset("\(name).ktx") }
        let texture = try TextureFile(Data(contentsOf: url, options: .mappedIfSafe), name: "\(name).ktx").texture(on: device, name: name)
        textures[name] = texture
        return texture
    }

    /// Takes in a location, or its newest version. Whoever has it on screen sees the change with the next picture.
    public func add(_ location: Location) {
        var old = locations[location.id]
        guard old != location else { return }
        locations[location.id] = location
        // Another name is no reason to build the walls again.
        old?.name = location.name
        manifests[location.id]?.name = location.name
        if built?.manifest.id == location.id { built?.manifest.name = location.name }
        guard old != location else { return }
        manifests[location.id] = nil
        if built?.manifest.id == location.id { built = nil }
        sets[location.id] = nil
        stamps[location.id, default: 0] += 1
    }

    func stamp(of set: String) -> Int { stamps[set] ?? 0 }

    private func build(_ location: Location) throws -> BuiltSet {
        if let built, built.manifest.id == location.id { return built }
        let done = try SetBuilder.build(location) { set in
            try BuiltSet(manifest: self.manifest(set), data: Data(contentsOf: self.folder.appending(path: "sets/\(set).bin"), options: .mappedIfSafe))
        }
        // The geometry of one location is enough to keep; the lists are small.
        built = done
        manifests[location.id] = done.manifest
        return done
    }

    /// A set and the studio round it, put up when somebody walks in.
    private func hall(_ id: String) throws -> BuiltSet {
        if let hall, hall.manifest.id == id { return hall }
        let done = try HallBuilder.build(round: built(String(id.dropLast(HallBuilder.suffix.count)))) { set in try self.built(set) }
        hall = done
        return done
    }

    public func set(_ id: String) throws -> SetAsset {
        if let asset = sets[id] { return asset }
        let asset = if id.hasSuffix(HallBuilder.suffix) {
            try SetAsset(manifest: hall(id).manifest, data: hall(id).data, content: self)
        } else if id == Limbo.id {
            try Limbo.build(content: self)
        } else if id == Showroom.set {
            try Showroom.build(content: self)
        } else if let location = locations[id] {
            try SetAsset(manifest: build(location).manifest, data: build(location).data, content: self)
        } else {
            try SetAsset(
                manifest: manifest(id), data: Data(contentsOf: folder.appending(path: "sets/\(id).bin"), options: .mappedIfSafe), content: self
            )
        }
        // One set is on stage at a time; let go of the last one so small devices keep memory free.
        let kept = Set(asset.textureNames).union(actors.values.flatMap(\.textureNames))
        textures = textures.filter { kept.contains($0.key) }
        sets = [id: asset]
        return asset
    }

    public func manifest(_ id: String) throws -> SetManifest {
        if id == Showroom.set { return try set(id).manifest }
        if id.hasSuffix(HallBuilder.suffix) { return try hall(id).manifest }
        if let location = locations[id] { return try manifests[id] ?? build(location).manifest }
        return try JSONDecoder().decode(SetManifest.self, from: Data(contentsOf: folder.appending(path: "sets/\(id).json")))
    }

    /// The bare geometry of a set, for whoever wants to walk on it.
    public func built(_ id: String) throws -> BuiltSet {
        if id.hasSuffix(HallBuilder.suffix) { return try hall(id) }
        if let location = locations[id] { return try build(location) }
        return try BuiltSet(manifest: manifest(id), data: Data(contentsOf: folder.appending(path: "sets/\(id).bin"), options: .mappedIfSafe))
    }

    /// Loads the other faces of a performance before it begins, so that the picture does not wait for one in the middle of a cut.
    public func bringFaces(of performance: Performance) {
        for cast in Set(performance.tracks.values.flatMap { $0.changes ?? [] }.map(\.cast)) { _ = try? actor(cast) }
    }

    func actor(_ id: String) throws -> ActorAsset {
        if let asset = actors[id] { return asset }
        let asset = try ActorAsset(id: id, content: self)
        actors[id] = asset
        return asset
    }

    func buffer(_ bytes: UnsafeRawBufferPointer, label: String) throws -> MTLBuffer {
        guard let base = bytes.baseAddress, let buffer = device.makeBuffer(bytes: base, length: bytes.count) else {
            throw StageError.allocationFailed(label)
        }
        buffer.label = label
        return buffer
    }
}

/// A material ready to bind.
struct SurfaceMaterial {
    var uniforms: MaterialUniforms
    var base: MTLTexture?
    var normal: MTLTexture?
    var surface: MTLTexture?
    var isDoubleSided = false
    var isAlphaTested = false
    var isGlass = false
    /// Skin, hair and eyes. They have their own way with light.
    var isBody: Bool { [MATERIAL_SKIN, MATERIAL_HAIR, MATERIAL_EYE].contains(uniforms.model) }
    var paint: String?
    var practical: String?

    static func model(_ name: String) -> Int32 {
        switch name {
        case "skin": MATERIAL_SKIN
        case "hair": MATERIAL_HAIR
        case "eye": MATERIAL_EYE
        case "fabric": MATERIAL_FABRIC
        case "glass": MATERIAL_GLASS
        case "emissive": MATERIAL_EMISSIVE
        case "ground": MATERIAL_GROUND
        case "backing": MATERIAL_BACKING
        case "mirror": MATERIAL_MIRROR
        default: MATERIAL_STANDARD
        }
    }

    static func plain(
        color: SIMD3<Float>, roughness: Float = 0.6, metallic: Float = 0, model: Int32 = MATERIAL_STANDARD,
        emissive: SIMD3<Float> = .zero, opacity: Float = 1
    ) -> SurfaceMaterial {
        var u = MaterialUniforms()
        u.baseColor = SIMD4(color, opacity)
        u.emissive = SIMD4(emissive, 0)
        u.uv = SIMD4(1, 1, 0, 0)
        u.roughness = roughness
        u.metallic = metallic
        u.normalScale = 1
        u.model = model
        u.specular = 1
        return SurfaceMaterial(uniforms: u, isGlass: model == MATERIAL_GLASS)
    }
}

/// A built set: geometry, materials, and the patches that carry bounce light.
public final class SetAsset {
    public let manifest: SetManifest
    let vertices: MTLBuffer
    let indices: MTLBuffer
    let materials: [SurfaceMaterial]
    let surfels: MTLBuffer?
    let hits: MTLBuffer?
    let textureNames: [String]
    let transforms: [simd_float4x4]

    init(manifest: SetManifest, data: Data, content: StageContent) throws {
        self.manifest = manifest
        let id = manifest.id
        let vertexBytes = manifest.vertexCount * MemoryLayout<StageVertex>.stride
        let indexBytes = manifest.indexCount * 4
        (vertices, indices, surfels, hits) = try data.withUnsafeBytes { bytes in
            var surfels: MTLBuffer?, hits: MTLBuffer?
            if let probes = manifest.probes {
                let total = Int(probes.count.x) * Int(probes.count.y) * Int(probes.count.z) * probes.rays
                let surfelBytes = probes.surfelCount * MemoryLayout<Surfel>.stride
                surfels = try content.buffer(.init(rebasing: bytes[probes.surfelOffset ..< probes.surfelOffset + surfelBytes]), label: "surfels")
                hits = try content.buffer(.init(rebasing: bytes[probes.hitOffset ..< probes.hitOffset + total * 4]), label: "probe hits")
            }
            return try (
                content.buffer(.init(rebasing: bytes[0 ..< vertexBytes]), label: "\(id) vertices"),
                content.buffer(.init(rebasing: bytes[vertexBytes ..< vertexBytes + indexBytes]), label: "\(id) indices"), surfels, hits
            )
        }
        var names: [String] = []
        materials = try manifest.materials.map { m in
            var u = MaterialUniforms()
            u.baseColor = SIMD4(m.tint[0], m.tint[1], m.tint[2], m.opacity ?? 1)
            if let e = m.emissive { u.emissive = SIMD4(e[0], e[1], e[2], 0) }
            u.uv = SIMD4(1, 1, 0, 0)
            u.roughness = m.roughness
            u.metallic = m.metallic
            u.normalScale = m.normalScale ?? 1
            u.specular = m.specular ?? 1
            u.alphaCutoff = m.cutoff ?? 0
            u.wetResponse = m.wet ?? 0
            u.model = SurfaceMaterial.model(m.model)
            func load(_ name: String?, _ bit: Int32) throws -> MTLTexture? {
                guard let name else { return nil }
                u.maps |= bit
                names.append(name)
                return try content.texture(name)
            }
            let base = try load(m.base, MAP_BASE), normal = try load(m.normal, MAP_NORMAL), surface = try load(m.surface, MAP_SURFACE)
            return SurfaceMaterial(
                uniforms: u, base: base, normal: normal, surface: surface, isDoubleSided: m.doubleSided ?? false,
                isAlphaTested: (m.cutoff ?? 0) > 0, isGlass: m.model == "glass", paint: m.paint, practical: m.practical
            )
        }
        textureNames = names
        transforms = manifest.instances.map { instance in
            let t = instance.transform
            return simd_float4x4(columns: (
                SIMD4(t[0], t[1], t[2], t[3]), SIMD4(t[4], t[5], t[6], t[7]), SIMD4(t[8], t[9], t[10], t[11]), SIMD4(t[12], t[13], t[14], t[15])
            ))
        }
    }
}

/// An empty grey space: a floor and nothing else. Used for lighting tests and for wardrobe fittings.
public enum Limbo {
    public static let id = "limbo"
    /// Reflectance of a photographer's grey card.
    static let grey: Float = 0.18

    static func build(content: StageContent) throws -> SetAsset {
        var floor = MeshBuilder()
        let r: Float = 12
        floor.quad(SIMD3(-r, 0, r), SIMD3(r, 0, r), SIMD3(r, 0, -r), SIMD3(-r, 0, -r))
        let identity: [Float] = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        let manifest = SetManifest(
            id: id, name: "Limbo", note: "Nothing but floor.", isExterior: false, low: SIMD3(-6, 0, -6), high: SIMD3(6, 4, 6),
            reflectionCentre: SIMD3(0, 1.5, 0),
            materials: [.init(name: "grey", model: "standard", tint: [grey, grey, grey], roughness: 1, metallic: 0, specular: 0)],
            meshes: [.init(material: 0, vertexStart: 0, indexStart: 0, indexCount: floor.indices.count, low: SIMD3(-r, 0, -r), high: SIMD3(r, 0, r))],
            instances: [.init(mesh: 0, transform: identity, item: "floor")],
            marks: [Mark(id: "centre", label: "Centre", position: .zero, facing: 0)], practicals: [],
            vertexCount: floor.vertices.count, indexCount: floor.indices.count
        )
        let data = floor.vertices.withUnsafeBytes { Data($0) } + floor.indices.withUnsafeBytes { Data($0) }
        return try SetAsset(manifest: manifest, data: data, content: content)
    }
}

/// An actor's body, ready for skinning.
final class ActorAsset {
    let manifest: ActorManifest
    let source: MTLBuffer
    let indices: MTLBuffer
    let materials: [SurfaceMaterial]
    let textureNames: [String]
    /// Face-shape offsets: shapes one after another, each `morphCount` vertices of three half floats.
    private let morphs: [Float]

    init(id: String, content: StageContent) throws {
        let folder = content.folder.appending(path: "actors")
        manifest = try JSONDecoder().decode(ActorManifest.self, from: Data(contentsOf: folder.appending(path: "\(id).json")))
        let manifest = manifest
        let data = try Data(contentsOf: folder.appending(path: "\(id).bin"))
        let vertexBytes = manifest.vertexCount * MemoryLayout<SkinnedVertex>.stride, indexBytes = manifest.indexCount * 4
        (source, indices, morphs) = try data.withUnsafeBytes { bytes in
            let shapes = bytes[(vertexBytes + indexBytes)...].withMemoryRebound(to: Float16.self) { $0.map { Float($0) } }
            return try (
                content.buffer(.init(rebasing: bytes[0 ..< vertexBytes]), label: "\(id) body"),
                content.buffer(.init(rebasing: bytes[vertexBytes ..< vertexBytes + indexBytes]), label: "\(id) indices"), shapes
            )
        }
        var names: [String] = []
        materials = try manifest.submeshes.map { part in
            var material = SurfaceMaterial.plain(color: .one, roughness: 1, model: SurfaceMaterial.model(part.model))
            names += ["\(part.texture)_base", "\(part.texture)_surface"]
            material.base = try content.texture("\(part.texture)_base")
            material.surface = try content.texture("\(part.texture)_surface")
            material.uniforms.maps = MAP_BASE | MAP_SURFACE
            material.uniforms.metallic = part.model == "standard" ? 1 : 0  // a medal: the picture says where
            if part.model == "hair" {
                material.uniforms.roughness = 0.62
                material.uniforms.alphaCutoff = 0.42
                material.uniforms.specular = 0.45
                material.isAlphaTested = true
                material.isDoubleSided = true
            } else {
                names.append("\(part.texture)_normal")
                material.normal = try content.texture("\(part.texture)_normal")
                material.uniforms.maps |= MAP_NORMAL
            }
            if part.model == "fabric" { material.paint = "wardrobe" }
            if let glow = part.glow { material.uniforms.emissive = SIMD4(glow, 0) }
            return material
        }
        textureNames = names
    }

    /// Sums the active face shapes into `target`, three floats per vertex.
    func writeMorphs(_ weights: [Float], to target: UnsafeMutablePointer<Float>) {
        let count = manifest.morphCount * 3
        target.update(repeating: 0, count: count)
        morphs.withUnsafeBufferPointer { source in
            for (shape, weight) in weights.enumerated() where abs(weight) > 0.002 && (shape + 1) * count <= source.count {
                let offsets = source.baseAddress! + shape * count
                for i in 0 ..< count { target[i] += offsets[i] * weight }
            }
        }
    }
}
