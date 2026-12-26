import CoreGraphics
import Foundation
import simd
import StageBench
import StageEngine
import StageModel
import StudioCore
import Testing

@Suite("Pace") struct PaceTests {
    private static let climates: [Climate] = [false, true].flatMap { cooled in
        [false, true].flatMap { saving in [60, 90, 120].flatMap { screen in Climate.Heat.allCases.map { Climate(heat: $0, isSaving: saving, isCooled: cooled, screenRate: screen) } } }
    }

    /// Lines times width times pictures: what the graphics have to work out in a second.
    private func work(_ pace: Pace) -> Double { Double(pace.rate) * pace.share * pace.share }

    @Test("The warmer a device is, the less it has to do", arguments: Bustle.allCases)
    func cools(bustle: Bustle) {
        for climate in Self.climates {
            for warmer in Climate.Heat.allCases where warmer > climate.heat {
                var later = climate
                later.heat = warmer
                #expect(work(Pace(bustle, in: later)) <= work(Pace(bustle, in: climate)), "\(bustle) at \(climate)")
            }
            var saving = climate
            saving.isSaving = true
            #expect(work(Pace(bustle, in: saving)) <= work(Pace(bustle, in: climate)), "\(bustle) at \(climate) with little battery")
        }
    }

    @Test("The less there is to see, the fewer pictures there are, and none for nobody")
    func quiet() {
        for climate in Self.climates {
            let rates = Bustle.allCases.map { Pace($0, in: climate).rate }
            #expect(rates == rates.sorted() && rates[0] == 0, "\(climate): \(rates)")
        }
    }

    @Test("Every picture stands on the screen for the same time")
    func even() {
        for climate in Self.climates {
            for bustle in Bustle.allCases where bustle != .hidden {
                for isSmooth in [false, true] {
                    let rate = Pace(bustle, in: climate, isSmooth: isSmooth).rate
                    #expect(rate > 0 && climate.screenRate.isMultiple(of: rate), "\(rate) pictures on a screen of \(climate.screenRate)")
                }
            }
        }
    }

    @Test("A phone does at most half of what it did when it got hot, and walking about still looks alive")
    func phone() {
        // It drew sixty pictures a second at 55 % of its lines, and had nothing left over.
        let before = 60 * 0.55 * 0.55
        for screen in [60, 120] {
            let phone = Climate(screenRate: screen)
            #expect(work(Pace(.calm, in: phone)) < before * 0.7)
            #expect(work(Pace(.behind, in: phone)) < before * 0.35)
            #expect(Pace(.lively, in: phone).rate >= 30)
            #expect(Pace(.lively, in: phone, isSmooth: true).rate == 60)
        }
        #expect(!Pace(.calm, in: Climate(heat: .warm)).goesPastWhite)
    }

    @Test("Whoever breathes stands still, and whoever walks or looks round does not", arguments: [1.0 / 20, 1.0 / 30, 1.0 / 60])
    func moves(second: Double) {
        let here = CameraState(position: SIMD3(1, 1.6, 2), yaw: .pi, pitch: 0.1)
        var breathing = here, walking = here, looking = here, zooming = here, round = here
        breathing.yaw += 0.0011 * Float(second)
        breathing.position.y += 0.02 * Float(second)
        walking.position.x += 1.2 * Float(second)
        looking.yaw += 0.2 * Float(second)
        zooming.focalLength += 1
        round.yaw -= 2 * .pi
        #expect(!here.hasMoved(since: here, in: second) && !breathing.hasMoved(since: here, in: second) && !round.hasMoved(since: here, in: second))
        #expect(walking.hasMoved(since: here, in: second) && looking.hasMoved(since: here, in: second) && zooming.hasMoved(since: here, in: second))
    }

    @Test("The picture keeps its lines when somebody takes hold of the camera, because new ones start without a memory")
    func steady() {
        for climate in Self.climates { #expect(Set(Bustle.allCases.map { Pace($0, in: climate).share }).count == 1) }
    }
}

@Suite("Lost pictures", .serialized) struct LostPictureTests {
    /// How far two pictures are apart on average, 0...1.
    private func distance(_ a: CGImage, _ b: CGImage) throws -> Double {
        func levels(_ image: CGImage) throws -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: 160 * 90)
            let page = try #require(bytes.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: 160, height: 90, bitsPerComponent: 8, bytesPerRow: 160, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) })
            page.draw(image, in: CGRect(x: 0, y: 0, width: 160, height: 90))
            let data = try #require(page.data)
            return Array(UnsafeRawBufferPointer(start: data, count: 160 * 90))
        }
        let (first, second) = try (levels(a), levels(b))
        return zip(first, second).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(first.count) / 255
    }

    /// The sky, the shadows of the lamps and the bounce light are drawn once. If that one picture is the one the phone takes
    /// away, everything after it has to come out right all the same.
    @Test("A picture that the phone takes away does not spoil the ones after it", arguments: ["alley", "office"])
    func recovers(set: String) throws {
        // A solved lesson brings a set with people in it and lamps that throw their shadows.
        let lesson = try #require(Curriculum.all.compactMap { lesson -> StageLesson? in
            guard case let .stage(stage) = lesson.activity, stage.start.state.set == set, stage.tools.contains(.lights) else { return nil }
            return stage
        }.first)
        let right = try StageBench(quality: .light), lost = try StageBench(quality: .light)
        func picture(_ bench: StageBench) throws -> CGImage {
            let (setup, _, poses) = try bench.open(lesson, solved: true)
            #expect(!setup.state.lights.isEmpty)
            var frame = StageFrame(state: setup.state, poses: poses, time: 1)
            frame.grade = setup.grade
            return try bench.renderer.still(frame, width: 320, height: 180, warmUp: 24)
        }
        lost.renderer.losesNext = true
        let (whole, mended) = try (picture(right), picture(lost))
        #expect(lost.renderer.failure != nil, "No picture was lost")
        let apart = try distance(whole, mended)
        #expect(apart < 0.012, "The pictures are \(apart) apart")
    }
}
