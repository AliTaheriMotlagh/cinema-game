import CoreGraphics
import FilmScience
import Foundation
import Metal
import MetalKit
import simd
import StageBench
import StageEngine
import StageModel
import StudioCore
import Testing

/// Whatever draws stands in one row. Side by side they would count each other's memory, and wait for the same chip anyway.
@Suite("The graphics chip", .serialized) enum ChipTests {}

extension ChipTests {
    @Suite("Renderer", .serialized) struct RendererTests {
        let bench: StageBench

        init() throws { bench = try StageBench(quality: .fine) }

        func meter(_ lights: [FilmLight], at position: SIMD3<Float> = SIMD3(0, 1.5, 0), normal: SIMD3<Float> = SIMD3(0, 0, 1), camera: CameraState = CameraState()) throws -> MeterResult {
            var frame = StageFrame(state: StageState(set: Limbo.id, camera: camera, lights: lights, atmosphere: Atmosphere(hour: 0, haze: 0)), poses: [:], time: 0)
            frame.meters = [MeterRequest(id: "m", position: position, normal: normal)]
            _ = try bench.renderer.still(frame, width: 192, height: 108)
            return try #require(bench.renderer.meters["m"])
        }

        func lamp(_ distance: Float, fixture: String = "daylight1200") -> FilmLight {
            FilmLight(id: "key", name: "Key", fixture: fixture, position: SIMD3(0, 1.5, distance), target: SIMD3(0, 1.5, 0), beam: 30)
        }

        @Test("The set obeys the inverse square law")
        func inverseSquare() throws {
            let near = try meter([lamp(2)]).direct.y, far = try meter([lamp(4)]).direct.y
            #expect(abs(near / far - 4) < 0.35, "ratio \(near / far)")
        }

        @Test("The meter agrees with the lamp's own data sheet", arguments: ["daylight1200", "fresnel650", "panel", "softbox"])
        func calibrated(fixture: String) throws {
            let light = lamp(3, fixture: fixture)
            let expected = light.illuminance(at: Double(simd_distance(light.facePosition, SIMD3(0, 1.5, 0))))
            let measured = try ColorScience.luminance(meter([light]).direct)
            #expect(abs(log2(measured / expected)) < 0.35, "\(fixture): \(measured) lux, data sheet \(expected)")
        }

        @Test("Two lamps add up, and a lamp that is off gives nothing")
        func adds() throws {
            var other = lamp(3)
            other.id = "two"
            let one = try meter([lamp(3)]).lux, both = try meter([lamp(3), other]).lux
            #expect(abs(both / one - 2) < 0.05)
            other.isOn = false
            let dark = try meter([other]).lux
            #expect(dark < 0.01)
        }

        @Test("One stop of iris is one stop of picture")
        func exposure() throws {
            func grey(_ t: Double) throws -> Double {
                var c = CameraState(position: SIMD3(0, 3, 0.01), exposure: ExposureSettings(tStop: t))
                c.aim(at: .zero)
                var light = lamp(3)
                light.position = SIMD3(1, 3.5, 1)
                light.aim(at: .zero)
                light.dimmer = 0.03
                _ = try meter([light], camera: c)
                return try PictureStatistics(#require(bench.renderer.scope)).averageStops
            }
            let open = try grey(4), closed = try grey(5.6)
            #expect(abs(open - closed - 1) < 0.12)
        }

        @Test("Every set renders a picture with something in it", arguments: ["office", "living", "alley", "desert", "stage", "cafe", "interview", "ward", "school", "yard", "bureau", "parlour", "cinema", "vault", "castle", "tower", "florist", "premiere", "roof"])
        func sets(id: String) throws {
            let manifest = try bench.content.manifest(id), isByDay = ["living", "desert", "yard", "school", "florist"].contains(id)
            #expect(manifest.marks.count >= 4)
            var c = CameraState(position: SIMD3(0.3, 1.5, 4), focalLength: 28)
            c.aim(at: SIMD3(0, 1.3, -1))
            c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: id == "desert" || id == "yard" || id == "florist" ? 5 : id == "living" || id == "school" ? 2 : 0)
            let state = StageState(set: id, camera: c, atmosphere: Atmosphere(hour: isByDay || id == "stage" ? 15 : 23))
            let image = try bench.photograph(Setup(state: state), people: [:], poses: [:], width: 320)
            #expect(image.width == 320)
            let s = try PictureStatistics(#require(bench.renderer.scope))
            #expect(s.averageStops > -7 && s.averageStops < 3 && s.spread > 1, "\(s)")
        }

        @Test("Whoever strikes the neon sign takes its light along")
        func struckLamp() throws {
            let manifest = try bench.content.manifest("cafe"), sign = try #require(manifest.practicals.first { $0.id == "neon" })
            func lux(_ struck: Set<String>) throws -> Double {
                var state = StageState(set: "cafe", atmosphere: Atmosphere(hour: 23, haze: 0))
                state.struck = struck
                for lamp in manifest.practicals where lamp.id != sign.id { state.practicals[lamp.id] = PracticalSetting(isOn: false) }
                var frame = StageFrame(state: state, poses: [:], time: 0)
                frame.meters = [MeterRequest(id: "m", position: sign.position + sign.direction * 1.2, normal: -sign.direction)]
                _ = try bench.renderer.still(frame, width: 192, height: 108)
                return try #require(bench.renderer.meters["m"]).lux
            }
            let lit = try lux([]), dark = try lux(["neon sign"])
            #expect(lit > 5 && dark < lit / 20, "\(lit) lux with the sign, \(dark) without")
        }

        /// Six candles float on the pool. Together they are one lamp in the middle, which nobody may see in the water.
        @Test("A lamp that stands for many flames leaves no highlight of its own")
        func candles() throws {
            var c = CameraState(position: SIMD3(1.6, 2.2, 2.6), focalLength: 32, whiteBalance: 3200, aspect: .scope)
            c.aim(at: SIMD3(0, 0.3, 0))
            c.exposure = ExposureSettings(tStop: 2, exposureIndex: 1600)
            var state = StageState(set: "yard", camera: c, atmosphere: Atmosphere(hour: 21, haze: 0))
            for lamp in ["glass", "lamp", "bulbs", "lantern"] { state.practicals[lamp] = PracticalSetting(isOn: false) }
            let image = try bench.photograph(Setup(state: state), people: [:], poses: [:], width: 480), data = try #require(image.dataProvider?.data as Data?)
            let from = image.height * 58 / 100 ..< image.height * 72 / 100, across = image.width * 50 / 100 ..< image.width * 58 / 100, size = image.bitsPerPixel / 8
            var bright = 0, all = 0
            for y in from {
                for x in across {
                    let at = data.startIndex + y * image.bytesPerRow + x * size
                    all += 1
                    if (0 ..< 3).contains(where: { data[at + $0] > 150 }) { bright += 1 }
                }
            }
            #expect(bright * 20 < all, "\(bright) of \(all) points of the water shine")
        }

        @Test("A bright screen shows lamps brighter than white, and everything else as before")
        func headroom() throws {
            var c = CameraState(position: SIMD3(0.9, 1.35, 1.2), focalLength: 35)
            c.aim(at: SIMD3(-0.12, 1.1, -0.95))
            c.exposure = ExposureSettings(tStop: 2.8, exposureIndex: 800)
            var frame = StageFrame(state: StageState(set: "office", camera: c, atmosphere: Atmosphere(hour: 23, haze: 0)), poses: [:], time: 0)
            frame.hidesGear = true
            let width = 160, height = 90
            func pixels(_ headroom: Float) throws -> [Float16] {
                let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
                d.usage = [.renderTarget, .shaderRead]
                d.storageMode = .shared
                let target = try #require(bench.renderer.device.makeTexture(descriptor: d))
                frame.headroom = headroom
                for i in 0 ..< 5 {
                    frame.isCut = i == 0
                    try bench.renderer.draw(frame, to: target)
                    bench.renderer.waitUntilIdle()
                }
                var out = [Float16](repeating: 0, count: width * height * 4)
                out.withUnsafeMutableBytes { target.getBytes($0.baseAddress!, bytesPerRow: width * 8, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0) }
                return out
            }
            let plain = try pixels(1), bright = try pixels(4)
            let whitest = plain.max() ?? 0, glow = stride(from: 0, to: bright.count, by: 4).map { bright[$0] }.max() ?? 0
            #expect(whitest <= 1 && glow > 1.25, "\(whitest), \(glow)")
            let calm = stride(from: 0, to: plain.count, by: 4).filter { plain[$0] < 0.5 && plain[$0 + 1] < 0.5 }
            let change = calm.map { Double(abs(plain[$0] - bright[$0])) }.reduce(0, +) / Double(max(calm.count, 1))
            #expect(calm.count > 2000 && change < 0.03, "\(calm.count), \(change)")
        }

        @Test("The mirror shows somebody who stands behind the camera")
        func mirror() throws {
            var c = CameraState(position: SIMD3(1.2, 1.6, -0.8), focalLength: 50)
            c.aim(at: SIMD3(1.75, 1.6, -2.95))
            c.exposure = ExposureSettings(tStop: 4, exposureIndex: 800, neutralDensity: 0.6)
            let troupe = try Troupe(content: bench.content.folder, cast: ["walter"])
            func brightness(_ actors: [ActorState]) throws -> [Double] {
                let state = StageState(set: "living", camera: c, actors: actors, atmosphere: Atmosphere(hour: 14, haze: 0))
                let poses = troupe.poses(actors, performance: .waiting(actors, isFemale: { _ in false }), time: 1)
                var frame = StageFrame(state: state, poses: poses, time: 1)
                frame.hidesGear = true
                let image = try bench.renderer.still(frame, width: 160, height: 90)
                let bytes = try #require(image.dataProvider?.data as Data?)
                return (30 ..< 60).flatMap { y in (65 ..< 95).map { x in Double(bytes[(y * 160 + x) * 4 + 1]) / 255 } }
            }
            let empty = try brightness([]), present = try brightness([ActorState(id: "a", cast: "walter", position: SIMD3(2.35, 0, -0.35), facing: .pi)])
            let change = zip(empty, present).map { abs($0 - $1) }.reduce(0, +) / Double(empty.count)
            #expect(change > 0.05, "\(change)")
        }

        @Test("A picture that cannot be made is an error, and the next ones still come")
        func recovers() throws {
            let missing = StageFrame(state: StageState(set: "nowhere"), poses: [:], time: 0)
            for _ in 0 ..< 5 { #expect(throws: (any Error).self) { try bench.renderer.still(missing, width: 192, height: 108) } }
            #expect(try meter([lamp(2)]).direct.y > 0)
        }

        @Test("The same frame renders the same way twice")
        func repeatable() throws {
            guard case let .stage(lesson)? = Lesson.named("op.closeup")?.activity else { return }
            let a = try bench.rehearse(lesson, solved: true, width: 320), statsA = try PictureStatistics(#require(bench.renderer.scope))
            let b = try bench.rehearse(lesson, solved: true, width: 320), statsB = try PictureStatistics(#require(bench.renderer.scope))
            #expect(a.isWon && b.isWon)
            // Film grain and sample jitter differ between frames; the exposure may not.
            #expect(abs(statsA.averageStops - statsB.averageStops) < 0.06)
        }
    }
}

extension ChipTests {
    @Suite("Content") struct ContentTests {
        @Test("Every texture reads to its last byte, and a damaged one is an error")
        func textures() throws {
            let folder = StageContent.locate().appending(path: "textures")
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "ktx" }
            #expect(files.count > 300)
            for file in files {
                let data = try Data(contentsOf: file), texture = try TextureFile(data, name: file.lastPathComponent)
                #expect(texture.levels.last?.upperBound == data.count && max(texture.width, texture.height) >> texture.levels.count == 0, "\(file.lastPathComponent)")
            }
            let good = try Data(contentsOf: #require(files.first))
            var otherMark = good, otherBlocks = good, vast = good, endless = good
            otherMark[0] = 0
            otherBlocks[28] = 0xFF
            vast.replaceSubrange(36 ..< 40, with: [0xFF, 0xFF, 0xFF, 0x7F])
            endless.replaceSubrange(60 ..< 64, with: [0xFF, 0xFF, 0xFF, 0xFF])
            for bad in [Data(), good.prefix(40), good.prefix(good.count / 2), good.dropLast(), otherMark, otherBlocks, vast, endless] {
                #expect(throws: StageError.self) { try TextureFile(bad, name: "bad") }
            }
            // A slice of a longer file counts from its own start.
            #expect(try TextureFile((Data([1, 2, 3]) + good).dropFirst(3), name: "slice").levels.last?.upperBound == good.count)
        }

        /// The two spare bits of a normal say how little light gets there. Without them the sky shines on teeth from inside.
        @Test("No light gets into a mouth from the inside", arguments: ["anna", "bruno", "kian", "navid", "yusef", "laleh", "anton", "bare", "magnus", "felix", "stella", "caspar", "conrad", "adam", "iris", "hugo", "edgar", "hattie", "stella_rose", "caspar_rose", "frank", "helen", "ines", "julian", "leo", "mara", "mina", "nora", "otis", "ruth", "sam", "theo", "viktor", "walter"])
        func mouths(_ cast: String) throws {
            struct Listing: Decodable { var vertexCount: Int }
            let folder = StageContent.locate().appending(path: "actors"), count = try JSONDecoder().decode(Listing.self, from: Data(contentsOf: folder.appending(path: "\(cast).json"))).vertexCount
            let data = try Data(contentsOf: folder.appending(path: "\(cast).bin"), options: .mappedIfSafe)
            let shut = data.withUnsafeBytes { bytes in (0 ..< count).map { bytes.loadUnaligned(fromByteOffset: $0 * 36 + 12, as: UInt32.self) >> 30 } }
            let dark = shut.count { $0 == 3 }, open = shut.count { $0 == 0 }
            #expect(dark > 60 && open > count / 2, "\(dark) points of \(count) are dark, \(open) are open")
        }

        @Test("Textures hold what MetalKit reads from the same files")
        func sameAsMetalKit() async throws {
            let device = try #require(MTLCreateSystemDefaultDevice()), loader = MTKTextureLoader(device: device)
            for name in ["mara_body_base", "Sofa_01_nor", "Sofa_01_arm", "Sofa_01_diff"] {
                let url = StageContent.locate().appending(path: "textures/\(name).ktx")
                let file = try TextureFile(Data(contentsOf: url), name: name), ours = try file.texture(on: device, name: name)
                let theirs = try await loader.newTexture(URL: url, options: [.textureStorageMode: MTLStorageMode.shared.rawValue as NSNumber])
                #expect(ours.pixelFormat == theirs.pixelFormat && ours.width == theirs.width && ours.height == theirs.height && ours.mipmapLevelCount == theirs.mipmapLevelCount)
                #expect(ours.swizzle.red == theirs.swizzle.red && ours.swizzle.alpha == theirs.swizzle.alpha)
                for level in file.levels.indices {
                    var a = [UInt8](repeating: 0, count: file.levels[level].count), b = [UInt8](repeating: 1, count: a.count)
                    ours.getBytes(&a, bytesPerRow: file.rowSize(level), from: file.region(level), mipmapLevel: level)
                    theirs.getBytes(&b, bytesPerRow: file.rowSize(level), from: file.region(level), mipmapLevel: level)
                    #expect(a == b, "\(name), level \(level)")
                }
            }
        }

        @Test("Every actor, texture and mark that data refers to exists")
        func references() throws {
            let bench = try StageBench()
            for member in CastMember.all {
                let troupe = try bench.troupe([member.id])
                #expect(troupe.rigs[member.id] != nil)
            }
            for story in Story.all {
                for scene in story.scenes {
                    let manifest = try bench.content.manifest(scene.set)
                    for mark in scene.marks.values { #expect(manifest.mark(mark) != nil, "\(scene.id) needs \(mark)") }
                    for beat in scene.beats { if case let .walk(name) = beat.kind { #expect(manifest.mark(name) != nil) } }
                    #expect(ScriptScene.defaultCast[scene.id] != nil)
                }
            }
            for lesson in Curriculum.all {
                guard case let .stage(stage) = lesson.activity else { continue }
                let items = try Set(bench.content.manifest(stage.start.state.set).instances.map(\.item))
                for goal in stage.goals { if case let .struck(item) = goal.metric { #expect(items.contains(item), "\(lesson.id) strikes \(item)") } }
                if let plate = stage.start.plate { #expect(FileManager.default.fileExists(atPath: bench.content.folder.appending(path: "textures/\(plate).ktx").path)) }
            }
        }
    }
}
