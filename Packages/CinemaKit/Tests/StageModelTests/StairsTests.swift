import Foundation
import simd
import StageModel
import Testing

/// Somebody who goes up and down stairs: one foot on every step, no foot in the stone, and a body that does not jump.
struct StairsTests {
    private static let stairs: [Tread] = {
        var out = [Tread(low: SIMD2(-3, -6), high: SIMD2(3, -2.79), height: 1.395)]
        for k in 0 ..< 9 {
            let near: Float = -0.31 * Float(k), far: Float = near - 0.31, height: Float = 0.155 * Float(k + 1)
            out.append(Tread(low: SIMD2(-1, far), high: SIMD2(1, near), height: height))
        }
        return out
    }()

    @Test func `The mean over one step is a straight slope, and in the middle of a step it is that step`() {
        let way = SIMD2<Float>(0, -1)
        for i in 0 ... 60 {
            let z: Float = -0.2 - Float(i) * 0.035, slope = Self.stairs.slope(at: SIMD2(0, z), along: way, over: 0.31), straight: Float = (0.5 - z / 0.31) * 0.155
            #expect(abs(slope - straight) < 0.001, "\(z): \(slope)")
        }
        #expect(Self.stairs.slope(at: SIMD2(0, -0.465), along: way, over: 0) == Self.stairs.height(at: SIMD2(0, -0.465)) && Self.stairs.height(at: SIMD2(0, 1)) == 0)
    }

    @Test func `A way over stairs takes longer, and a foot comes down at every edge`() throws {
        let climb = try #require(Climb(from: SIMD3(0, 0, 1.2), to: SIMD3(0, 1.395, -4), over: Self.stairs))
        #expect(abs(climb.first - 1.2) < 0.02 && abs(climb.last - 3.68) < 0.02 && abs(climb.run - 0.31) < 0.005)
        var taken = -1.0
        for i in 0 ... 104 {
            let d = Double(i) * 0.05, back = climb.distance(climb.effort(d)), steps = climb.steps(at: d, length: 0.55)
            #expect(abs(back - d) < 1e-6 && steps > taken, "\(d)")
            taken = steps
        }
        for k in 0 ..< 9 {
            let edge = climb.first + Double(k) * climb.run, steps = climb.steps(at: edge, length: 0.55)
            #expect(abs(steps - Double(20 + k)) < 0.02, "\(k): \(steps)")
        }
        #expect(Climb(from: SIMD3(0, 0, 1), to: SIMD3(2, 0, 1), over: Self.stairs) == nil)
    }

    @Test(arguments: [false, true])
    func `Both feet are on the steps, and the body does not jump`(goesDown: Bool) throws {
        let troupe = try Troupe(content: LocationTests.folder.deletingLastPathComponent(), cast: ["julian", "ruth"])
        for (cast, isFemale) in [("julian", false), ("ruth", true)] {
            let below = Mark(id: "below", label: "", position: SIMD3(0.1, 0, 1.1), facing: 0), above = Mark(id: "above", label: "", position: SIMD3(-0.2, 1.395, -3.7), facing: 0), half = Mark(id: "half", label: "", position: SIMD3(0, 0.775, -1.395), facing: 0)
            let (first, last) = goesDown ? (above, below) : (below, above), actor = ActorState(id: "a", cast: cast, position: first.position, facing: 0)
            var builder = PerformanceBuilder(actors: [actor], isFemale: [cast: isFemale])
            builder.treads = Self.stairs
            let play = builder.build([SceneCue("a", .walk(to: half, gait: .slow, overlaps: false), .neutral), SceneCue("a", .pause(1), .neutral), SceneCue("a", .walk(to: last, gait: .normal, overlaps: false), .neutral), SceneCue("a", .pause(1), .neutral)])
            let track = try #require(play.tracks["a"]), rig = try #require(troupe.rigs[cast])
            var before: BodyPose?, deepest: (Float, Int) = (0, 0), highest: (Float, Int) = (0, 0), leap: (Float, Int) = (0, 0)
            for frame in 0 ..< Int(play.duration * 60) {
                let pose = try #require(troupe.poses([actor], performance: play, time: Double(frame) / 60)["a"])
                // The lower of both feet carries the body.
                let gaps = rig.legs.map { leg -> Float in
                    let ball = simd_mix(pose.positions[leg[2]], pose.positions[leg[3]], SIMD3(repeating: 0.5))
                    return pose.positions[leg[2]].y - rig.restPositions[leg[2]].y - Self.stairs.height(at: SIMD2(ball.x, ball.z))
                }
                if gaps.min()! < deepest.0 { deepest = (gaps.min()!, frame) }
                if gaps.min()! > highest.0 { highest = (gaps.min()!, frame) }
                if let before, case let jump = abs(pose.positions[rig.pelvis].y - before.positions[rig.pelvis].y), jump > leap.0 { leap = (jump, frame) }
                before = pose
            }
            #expect(deepest.0 > -0.06, "\(cast): a foot is \(deepest) in the stone")
            #expect(highest.0 < 0.09, "\(cast): hangs \(highest) over the steps")
            #expect(leap.0 < 0.025, "\(cast): jumps \(leap) from one picture to the next")
            #expect(simd_distance(track.place(at: play.duration).position, last.position) < 0.001)
            #expect((10 ... 16).contains(troupe.footsteps(track).count))
        }
    }

    @Test func `The hall of the castle has a way up, and no lamp stands on its stairs`() throws {
        let castle = try LocationTests.store("castle"), ground = Ground(castle), foot = SIMD2<Float>(0.2, 0.6), landing = SIMD2<Float>(0.3, -3.6)
        #expect(ground.isFree(foot) && ground.isFree(landing) && abs(ground.height(at: landing) - 1.395) < 0.01 && ground.height(at: foot) == 0)
        let way = try #require(ground.path(from: foot, to: landing))
        #expect(simd_distance(try #require(way.last), landing) < 0.05)
        // Beside the stairs the landing is a wall, and nobody climbs over it.
        for x: Float in [-3.4, 3.6] { #expect(!ground.isClear(from: SIMD2(x, -2), to: SIMD2(x, -4.6))) }
        for z: Float in [-1, -1.9, -2.8] { #expect(ground.isFree(SIMD2(0.3, z)) && !ground.isLevel(SIMD2(0.3, z))) }
        #expect(ground.isLevel(SIMD2(0.3, 1.2)) && ground.isLevel(SIMD2(0.9, -3.9), reach: 0.3))
    }
}
