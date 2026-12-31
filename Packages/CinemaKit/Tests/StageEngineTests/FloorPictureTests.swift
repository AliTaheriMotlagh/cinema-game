import CoreGraphics
import FilmScience
import Foundation
import simd
import StageBench
import StageEngine
import StageModel
import StudioCore
import Testing

extension ChipTests {
    /// What somebody sees who stands on the set, and what the film camera beside them sees.
    @Suite("Pictures of the set", .serialized) struct FloorPictureTests {
        let bench: StageBench

        init() throws { bench = try StageBench(quality: .balanced) }

        /// How bright a picture is, in a few large squares. `window` is the part of it that counts.
        static func squares(_ image: CGImage, in window: FrameWindow = .full, columns: Int = 24, rows: Int = 13) throws -> [Double] {
            let size = SIMD2(Float(image.width), Float(image.height)), low = window.origin * size, wide = window.size * size
            let part = try #require(image.cropping(to: CGRect(x: Double(low.x), y: Double(low.y), width: Double(wide.x), height: Double(wide.y))))
            var bytes = [UInt8](repeating: 0, count: columns * rows)
            let context = try #require(CGContext(data: &bytes, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: columns, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            context.interpolationQuality = .high
            context.draw(part, in: CGRect(x: 0, y: 0, width: columns, height: rows))
            return bytes.map { Double($0) / 255 }
        }

        /// 1 when two pictures are bright and dark in the same places.
        static func likeness(_ a: [Double], _ b: [Double]) -> Double {
            let n = Double(a.count), ma = a.reduce(0, +) / n, mb = b.reduce(0, +) / n
            let both = zip(a, b).map { ($0 - ma) * ($1 - mb) }.reduce(0, +), va = a.map { ($0 - ma) * ($0 - ma) }.reduce(0, +), vb = b.map { ($0 - mb) * ($0 - mb) }.reduce(0, +)
            return both / max((va * vb).squareRoot(), 1e-9)
        }

        @Test("The small picture on the glass is what the film camera sees", arguments: ["reel1", "reel2"])
        func feed(_ scene: String) throws {
            var day = try bench.day(scene, cast: "theo")
            let film = day.film
            day.change { world in
                world.camera = film.state.camera
                world.isFeedWanted = true
                world.isWorkLit = false
                for i in world.lamps.indices { world.lamps[i].isOn = true }
            }
            let window = FrameWindow(origin: SIMD2(0.5, 0.5), size: SIMD2(0.5, 0.5)), plan = day.world.plan
            var eye = CameraState(focalLength: 24, aspect: .television)
            eye.position = SIMD3(plan.village.place.x, 1.6, plan.village.place.y)
            eye.aim(at: day.world.camera.position)
            let all = try bench.photograph(day, from: eye, monitor: window, width: 960, warmUp: 40), alone = try bench.photograph(day, from: nil, width: 960, warmUp: 40)
            // The film is a little wider than the glass, so its picture has a narrow black bar above and below.
            let shape = Float(day.world.camera.aspect.rawValue / FrameAspect.television.rawValue), bars = shape > 1 ? (1 - 1 / shape) / 2 : 0
            let inside = FrameWindow(origin: SIMD2(0.5, 0.5 + bars * 0.5), size: SIMD2(0.5, 0.5 * (1 - bars * 2)))
            let same = try Self.likeness(Self.squares(all, in: inside), Self.squares(alone)), other = try Self.likeness(Self.squares(all, in: FrameWindow(origin: .zero, size: SIMD2(0.5, 0.5))), Self.squares(alone))
            #expect(same > 0.85, "The pictures are alike by \(same)")
            #expect(same > other + 0.2, "Another part of the glass is as much like it: \(other)")
        }

        @Test("Whatever stands about on a set can be drawn", arguments: Set(ScriptScene.onSet.map(\.set)).sorted())
        func things(_ set: String) throws {
            let scene = try #require(ScriptScene.onSet.first { $0.set == set }), world = try bench.day(scene.id, cast: "theo").world
            #expect(!world.things.isEmpty)
            for thing in world.things + world.marks {
                #expect(EquipmentModel.make(thing.item, thing.model) != nil, "Nobody has made \(thing.item)")
                // A model that nobody knows would be drawn as another one.
                guard let shelf = EquipmentModel.shelves.first(where: { $0.item == thing.item }), let name = thing.model.split(separator: "|").first else { continue }
                #expect(shelf.models.contains(String(name)), "There is no \(name) among the models of \(thing.item)")
            }
        }

        @Test("Nobody on the floor is invisible")
        func bodies() throws {
            let day = try bench.day("reel1", cast: "theo"), frank = try #require(day.world.people["frank"])
            var eye = CameraState(focalLength: 50, aspect: .television)
            eye.position = frank.eyes + frank.facing * 1.6
            eye.aim(at: frank.eyes)
            var frame = bench.frame(of: day, from: eye)
            // The player stands behind Frank here. To an eye that walks behind the player he is in the way, and dissolves.
            let through = try Self.squares(bench.renderer.still(frame, width: 480, height: 270, warmUp: 20))
            // An eye of its own follows nobody, and sees whoever stands before it.
            frame.followed = nil
            let there = try Self.squares(bench.renderer.still(frame, width: 480, height: 270, warmUp: 20))
            frame.crew.removeAll { $0.id == "frank" }
            let gone = try Self.squares(bench.renderer.still(frame, width: 480, height: 270, warmUp: 20))
            let middle = there.indices.filter { (8 ..< 16).contains($0 % 24) }
            func change(_ picture: [Double]) -> Double { middle.map { abs(picture[$0] - gone[$0]) }.reduce(0, +) / Double(middle.count) }
            #expect(change(there) > 0.04)
            #expect(change(through) < 0.01, "He stands between the eye and the player")
        }

        @Test("Whoever stands right before the eye does not hide the room")
        func inTheWay() throws {
            let day = try bench.day("reel1", cast: "theo"), frank = try #require(day.world.people["frank"])
            /// How much of the picture changes when Frank goes away, seen from in front of his face.
            func share(from distance: Float) throws -> Double {
                var eye = CameraState(focalLength: 24, aspect: .television)
                eye.position = frank.eyes + frank.facing * distance
                eye.aim(at: frank.eyes)
                var frame = bench.frame(of: day, from: eye)
                // This eye follows nobody. It only comes too near.
                frame.followed = nil
                let there = try Self.squares(bench.renderer.still(frame, width: 480, height: 270, warmUp: 20))
                frame.crew.removeAll { $0.id == "frank" }
                let gone = try Self.squares(bench.renderer.still(frame, width: 480, height: 270, warmUp: 20))
                return Double(zip(there, gone).filter { abs($0 - $1) > 0.06 }.count) / Double(there.count)
            }
            let near = try share(from: 0.22), far = try share(from: 1.3)
            #expect(far > 0.08, "From 1.3 m he takes \(far) of the picture")
            #expect(near < far * 0.6, "From a hand's breadth away he takes \(near) of the picture")
        }
    }
}
