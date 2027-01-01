import FilmScience
import Foundation
import Metal
import StageEngine
import StageModel
import StudioCore
import simd

/// Looks at a set from anywhere, before a scene is written for it.
///   stageshot place cafe OUT.jpg --from 0.4,1.5,4.4 --to 0,1.2,-1 --lens 24 --hour 21 --stop 2.8 --iso 800 --nd 0 --wb 3400
///             [--do a=listen_door@1.2 b=claphands_01@0.8] [--content DIR] [--off neon,street] [--who theo:-1.2,0.4,90 mara:0.6,-2.2,0,sit ines:window] [--lamps softbox:x,y,z,x,y,z,dimmer,kelvin …]
enum Places {
    private static func numbers(_ text: String?) -> [Float]? { text.map { $0.split(separator: ",").compactMap { Float($0) } } }
    private static func point(_ name: String, _ usual: SIMD3<Float>) -> SIMD3<Float> { numbers(option(name)).flatMap { $0.count == 3 ? SIMD3($0[0], $0[1], $0[2]) : nil } ?? usual }
    private static func number(_ name: String, _ usual: Double) -> Double { option(name).flatMap(Double.init) ?? usual }

    /// Everything after an option and before the next one.
    private static func list(_ name: String) -> [String] {
        guard let i = CommandLine.arguments.firstIndex(of: "--\(name)") else { return [] }
        return CommandLine.arguments.dropFirst(i + 1).prefix { !$0.hasPrefix("--") }.map(\.self)
    }

    static func shoot(_ set: String, to path: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: option("content").map { URL(fileURLWithPath: $0) } ?? StageContent.locate())
        let manifest = try content.manifest(set), eye = point("from", SIMD3(0.4, 1.5, manifest.high.z - 0.6)), aim = point("to", SIMD3(0, 1.2, 0))
        let exposure = ExposureSettings(tStop: number("stop", 2.8), exposureIndex: number("iso", 800), neutralDensity: number("nd", 0))
        var camera = CameraState(position: eye, family: .modern, focalLength: number("lens", 24), exposure: exposure, whiteBalance: number("wb", 3400), aspect: option("tall") == nil ? .scope : .academy)
        camera.aim(at: aim)
        camera.focusDistance = number("focus", Double(simd_distance(eye, aim)))
        let actors: [ActorState] = list("who").enumerated().compactMap { i, text in
            let parts = text.split(separator: ":"), at = parts.last.map { $0.split(separator: ",") } ?? []
            if parts.count == 2, let mark = manifest.marks.first(where: { $0.id == parts[1] }) {
                return ActorState(id: ["a", "b", "c", "d"][i % 4], cast: String(parts[0]), position: mark.position, facing: mark.facing, posture: mark.posture)
            }
            guard parts.count == 2, at.count >= 3, let x = Float(at[0]), let z = Float(at[1]), let turn = Float(at[2]) else { return nil }
            return ActorState(id: ["a", "b", "c", "d"][i % 4], cast: String(parts[0]), position: SIMD3(x, at.count > 4 ? Float(at[4]) ?? 0 : 0, z), facing: turn * .pi / 180, posture: at.count > 3 && at[3] == "sit" ? .sit : .stand)
        }
        let lamps: [FilmLight] = list("lamps").enumerated().compactMap { i, text in
            let parts = text.split(separator: ":"), n = numbers(parts.last.map(String.init)) ?? []
            guard parts.count == 2, n.count >= 8 else { return nil }
            return FilmLight(id: "lamp.\(i)", name: "Lamp", fixture: String(parts[0]), position: SIMD3(n[0], n[1], n[2]), target: SIMD3(n[3], n[4], n[5]), dimmer: Double(n[6]), kelvin: Double(n[7]))
        }
        var state = StageState(set: set, camera: camera, lights: lamps, actors: actors, atmosphere: Atmosphere(hour: number("hour", 21), cloud: number("cloud", 0.35), haze: number("haze", 0.2), wetness: number("wet", 0)))
        for id in (option("off") ?? "").split(separator: ",") { state.practicals[String(id)] = PracticalSetting(isOn: false) }
        for pair in (option("dim") ?? "").split(separator: ",") { let p = pair.split(separator: "="); state.practicals[String(p[0])] = PracticalSetting(dimmer: Double(p.last ?? "1") ?? 1) }
        state.struck = Set((option("struck") ?? "").split(separator: ",").map(String.init))
        let renderer = try StageRenderer(content: content, quality: .fine), troupe = try Troupe(content: content.folder, cast: actors.map(\.cast))
        var performance = Performance.waiting(actors, isFemale: { id in CastMember.all.contains { $0.id == id && $0.isFemale } })
        // "a=listen_door@1.2": what somebody is doing, and how far into it they are.
        for text in list("do") {
            let parts = text.split(separator: "="), motion = parts.last?.split(separator: "@") ?? []
            guard parts.count == 2, let id = parts.first.map(String.init), var track = performance.tracks[id], let name = motion.first else { continue }
            let clip = (track.isFemale ? "f_" : "m_") + name, offset = (motion.count > 1 ? Double(motion[1]) ?? 0 : 0) - 2
            if track.posture == .sit { track.gestures = [.init(time: 0, duration: 4, clip: clip, offset: offset)] } else { track.clips = [.init(time: 0, clip: clip, offset: offset)] }
            performance.tracks[id] = track
        }
        var frame = StageFrame(state: state, poses: troupe.poses(actors, performance: performance, time: 2), time: 2)
        frame.grade = Grade(look: option("look") ?? "ember", lookStrength: 1)
        let width = Int(option("width") ?? "") ?? 1280
        let image = try renderer.still(frame, width: width, height: Int((Double(width) / camera.aspect.rawValue / 2).rounded()) * 2, samples: Int(option("samples") ?? "") ?? 1)
        try write(image, to: path)
    }

    /// Things from the prop store of one's own location, one picture each, with somebody beside them for the size.
    ///   stageshot store FOLDER [--shelf work] [--only pool,neon] [--hour 20]
    static func store(to folder: String) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let content = StageContent(device: device, folder: StageContent.locate()), only = Set((option("only") ?? "").split(separator: ",").map(String.init))
        let renderer = try StageRenderer(content: content, quality: .fine)
        for prop in Prop.all where (only.isEmpty || only.contains(prop.id)) && (option("shelf") == nil || option("shelf") == prop.shelf.rawValue) {
            let isLarge = max(prop.size.x, prop.size.y) > 2.4, reach = max(prop.size.x, prop.size.y, prop.size.z, 0.7)
            var place = isLarge && prop.stands == .floor ? Location.outside(named: "Store") : Location.room(named: "Store")
            place.key = "store.\(prop.id)"
            place.openings = place.isOutside ? place.openings : [.init(isDoor: false, wall: .left, width: 2.4, height: 1.7, sill: 0.8)]
            (place.width, place.depth, place.view) = (place.isOutside ? 10 : 5.4, place.isOutside ? 10 : 5, .nothing)
            let spot = SIMD2<Float>(0, prop.stands == .hanging ? -place.depth / 2 : -0.9)
            place.pieces = (prop.stands == .onTop ? [.init(id: "table", prop: "sideTable", x: spot.x, z: spot.y)] : []) + [.init(id: "it", prop: prop.id, x: spot.x, z: spot.y)]
            place.tidy()
            content.add(place)
            let it = place.pieces[place.pieces.count - 1], manifest = try content.manifest(place.id)
            var low = Float.infinity, high = -Float.infinity
            for part in manifest.instances where part.item == prop.name.lowercased() {
                let mesh = manifest.meshes[part.mesh], centre: SIMD3<Float> = (mesh.low + mesh.high) / 2, t: [Float] = part.transform
                let up = SIMD3<Float>(t[1], t[5], t[9]), y: Float = simd_dot(up, centre) + t[13]
                (low, high) = (min(low, y), max(high, y))
            }
            let height: Float = low < high || low == high ? (low + high) / 2 : 0, back: Float = prop.size.z / 2 + reach * 1.35 + 0.4
            let aim = SIMD3<Float>(it.x, height, it.z), eye = aim + SIMD3<Float>(reach * 0.9, reach * 0.45, back)
            var camera = CameraState(position: eye, family: .modern, focalLength: 28, exposure: ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: place.isOutside ? 6 : 1), whiteBalance: 5200, aspect: .academy)
            camera.aim(at: aim)
            camera.focusDistance = Double(simd_distance(eye, aim))
            let isNight = manifest.practicals.contains { !$0.isWindow }
            if isNight { (camera.exposure.neutralDensity, camera.whiteBalance) = (0, 3400) }
            let actors = [ActorState(id: "a", cast: "theo", position: SIMD3(it.x - prop.size.x / 2 - 0.45, 0, it.z + 0.1), facing: 0.5)]
            let state = StageState(set: place.id, camera: camera, lights: [], actors: actors, atmosphere: Atmosphere(hour: number("hour", isNight ? 20 : 11), cloud: 0.35, haze: 0, wetness: 0))
            let troupe = try Troupe(content: content.folder, cast: ["theo"])
            var frame = StageFrame(state: state, poses: troupe.poses(actors, performance: Performance.waiting(actors, isFemale: { _ in false }), time: 2), time: 2)
            frame.grade = Grade(look: "ember", lookStrength: 0.4)
            try write(renderer.still(frame, width: 560, height: 408, samples: 1), to: "\(folder)/\(prop.shelf.rawValue)-\(prop.id).jpg")
            print(prop.id, prop.size, "at", height, manifest.practicals.map(\.id), "bounce", manifest.probes?.surfelCount ?? 0)
        }
    }
}
