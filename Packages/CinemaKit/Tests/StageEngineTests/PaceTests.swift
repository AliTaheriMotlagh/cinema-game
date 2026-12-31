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

/// The graphics of a phone, which choose their own speed, and a screen that shows a new picture only on its own beats. An
/// iPhone 16 Pro does it like that on the set: busy for 70 % of the time at 37 % of the lines as well as at 62 %, and in no
/// hurry to go faster.
private struct Graphics {
    /// Seconds for a picture with all of its lines, at full speed.
    var work: Double
    /// How much faster they go from one picture to the next when they have too much to do.
    var hurry = 1.01
    /// 1 is as fast as they can.
    var speed = 0.3
    private var busy = 0.7, asked = 0.0, before = 0.0
    private(set) var time = 0.0

    init(work: Double, hurry: Double = 1.01, speed: Double = 0.3) { (self.work, self.hurry, self.speed) = (work, hurry, speed) }

    /// Draws one picture and says what it took and how long after the last one it was ready.
    mutating func draw(_ share: Double, rate: Int) -> (taken: Double, since: Double) {
        let beat = 1.0 / 120, taken = work * share * share / speed
        // Two pictures may be on their way, and the next one waits for the beat after that.
        asked = max(asked + 1 / Double(rate), ((before - 0.001) / beat).rounded(.up) * beat)
        let end = max(asked, time) + taken, since = end - time
        (before, time) = (time, end)
        busy += (min(1, taken / since) - busy) * 0.05
        if busy > 0.8 { speed = min(1, speed * hurry) } else if busy < 0.65 { speed = max(0.2, speed * 0.99) }
        return (taken, since)
    }
}

@Suite("Fineness") struct FinenessTests {
    /// Draws for some seconds and tells every share that it went through.
    private func shares(_ graphics: inout Graphics, _ fineness: inout Fineness, seconds: Double, rate: (Double) -> Int) -> [Double] {
        var out = [fineness.share]
        let end = graphics.time + seconds
        while graphics.time < end {
            let wanted = rate(graphics.time), (taken, since) = graphics.draw(fineness.share, rate: wanted)
            fineness.follow(taken, since: since, rate: wanted)
            if fineness.share != out.last { out.append(fineness.share) }
        }
        return out
    }

    /// Somebody walks, stands and walks again. The graphics are never in a hurry, and that is no reason for a coarse picture.
    @Test("A phone that has time to spare keeps all of its lines", arguments: [0.005, 0.008, 0.012, 0.016, 0.02], [4.0, 12, 40])
    func steady(work: Double, seconds: Double) {
        var graphics = Graphics(work: work), fineness = Fineness()
        let seen = shares(&graphics, &fineness, seconds: 600) { Int($0 / seconds).isMultiple(of: 2) ? 30 : 40 }
        #expect(seen == [1], "\(work): \(seen)")
    }

    /// Even with graphics that need half a minute to get going it is never for good.
    @Test("What was taken away for nothing comes back")
    func returns() {
        var graphics = Graphics(work: 0.02, hurry: 1.002), fineness = Fineness()
        _ = shares(&graphics, &fineness, seconds: 300) { Int($0 / 12).isMultiple(of: 2) ? 30 : 40 }
        #expect(fineness.share == 1)
    }

    @Test("A device that cannot keep up draws coarser until it does, and soon", arguments: [(0.045, 30), (0.036, 40), (0.06, 40), (0.2, 30)])
    func slow(work: Double, rate: Int) {
        var graphics = Graphics(work: work, speed: 1), fineness = Fineness()
        let seen = shares(&graphics, &fineness, seconds: 12) { _ in rate }
        #expect(seen.count > 1 && seen == seen.sorted(by: >), "\(work): \(seen)")
        let taken = work * fineness.share * fineness.share
        #expect(taken < 1.12 / Double(rate) || fineness.share == Fineness.least, "\(work) at \(fineness.share)")
        // Now and then it tries whether there is more to it, and less and less often.
        let later = shares(&graphics, &fineness, seconds: 1200) { _ in rate }
        #expect(later.count < 20, "\(work): \(later)")
    }

    @Test("When there is less to draw again, the lines come back")
    func light() {
        var graphics = Graphics(work: 0.1, speed: 1), fineness = Fineness()
        _ = shares(&graphics, &fineness, seconds: 30) { _ in 40 }
        #expect(fineness.share == Fineness.least)
        graphics.work = 0.01
        _ = shares(&graphics, &fineness, seconds: 180) { _ in 40 }
        #expect(fineness.share == 1)
    }

    @Test("A picture that nobody wanted for a while was not late")
    func pauses() {
        var fineness = Fineness()
        for i in 0 ..< 2000 { fineness.follow(0.02, since: i.isMultiple(of: 3) ? 1.5 : 0.025, rate: 40) }
        #expect(fineness.share == 1)
    }
}

extension ChipTests {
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

        /// Whoever goes to another app and comes back finds the picture they left, and meanwhile the game holds next to nothing.
        @Test("A renderer that has rested draws the same picture again")
        func rests() throws {
            let lesson = try #require(Curriculum.all.compactMap { lesson -> StageLesson? in
                guard case let .stage(stage) = lesson.activity, stage.tools.contains(.lights) else { return nil }
                return stage
            }.first)
            let bench = try StageBench(quality: .light), renderer = bench.renderer
            func picture() throws -> CGImage {
                let (setup, _, poses) = try bench.open(lesson, solved: true)
                var frame = StageFrame(state: setup.state, poses: poses, time: 1)
                frame.grade = setup.grade
                return try renderer.still(frame, width: 320, height: 180, warmUp: 24)
            }
            let empty = renderer.device.currentAllocatedSize, first = try autoreleasepool(invoking: picture), full = renderer.device.currentAllocatedSize
            autoreleasepool { renderer.rest() }
            // The chip takes its memory back when it gets round to it, and on a busy Mac that is a moment later.
            var left = renderer.device.currentAllocatedSize
            for _ in 1 ... 100 where left - empty >= (full - empty) / 4 {
                Thread.sleep(forTimeInterval: 0.1)
                left = renderer.device.currentAllocatedSize
            }
            #expect(renderer.isResting)
            #expect(left - empty < (full - empty) / 4, "\(empty >> 20) MB at first, \(full >> 20) with a picture, \(left >> 20) at rest")
            #expect(throws: StageError.self) { _ = try picture() }
            renderer.wake()
            let apart = try distance(first, picture())
            #expect(apart < 0.012, "The pictures are \(apart) apart")
        }

        /// Two players can be called back at the same moment, and a phone may send the game away twice before it has drawn anything.
        @Test("Resting twice is resting once")
        func restsTwice() throws {
            let renderer = try StageBench(quality: .light).renderer
            renderer.rest()
            renderer.rest()
            renderer.wake()
            #expect(!renderer.isResting)
        }
    }
}
