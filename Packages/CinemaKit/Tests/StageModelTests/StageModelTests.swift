import FilmScience
import Foundation
import simd
import StageModel
import Testing

@Suite("Camera") struct CameraTests {
    @Test("Aiming puts the target in the middle of the frame")
    func aim() throws {
        var c = CameraState(position: SIMD3(2, 1.6, 4))
        let target = SIMD3<Float>(-1, 1.2, -2)
        c.aim(at: target)
        let p = try #require(CameraGeometry(c).project(target))
        #expect(simd_distance(p.frame, SIMD2(0.5, 0.5)) < 1e-3)
        #expect(CameraGeometry(c).project(c.position - c.forward) == nil)
    }

    @Test("A take plays back what was recorded")
    func take() {
        var c = CameraState(position: SIMD3(0, 1.6, 3))
        var take = CameraTake(base: c)
        for i in 0 ... 60 {
            c.position.x = Float(i) / 60
            c.focalLength = 50 + Double(i)
            take.record(c)
        }
        #expect(abs(take.duration - 2) < 1e-9)
        let middle = take.camera(at: 1)
        #expect(abs(middle.position.x - 0.5) < 0.01 && abs(middle.focalLength - 80) < 0.1)
        #expect(take.camera(at: 99).position.x == 1)
    }

    @Test("Panning past south takes the short way round")
    func wrap() {
        var c = CameraState(), take = CameraTake(base: CameraState())
        c.yaw = .pi - 0.05
        take.record(c)
        c.yaw = -.pi + 0.05
        take.record(c)
        #expect(abs(abs(take.camera(at: 0.5 / CameraTake.sampleRate).yaw) - .pi) < 0.01)
    }

    @Test("Takes survive being saved")
    func codable() throws {
        let take = CameraTake(locked: CameraState(position: SIMD3(1, 2, 3)), duration: 4)
        let saved = try JSONDecoder().decode(CameraTake.self, from: JSONEncoder().encode(take))
        #expect(saved == take)
    }
}

@Suite("Lamps") struct LampTests {
    @Test("Diffusion costs light and makes the source bigger")
    func diffusion() {
        var lamp = FilmLight(id: "a", name: "A", fixture: "fresnel650", position: SIMD3(0, 2, 0), target: SIMD3(0, 1, 3))
        let hard = lamp.illuminance(at: 3), size = lamp.faceSize.x
        lamp.diffusion = .full
        #expect(lamp.illuminance(at: 3) < hard && lamp.faceSize.x > size * 3)
    }

    @Test("Every fixture gives light, and dimming takes it away", arguments: Fixture.all.map(\.id))
    func fixtures(id: String) {
        var lamp = FilmLight(id: "a", name: "A", fixture: id, position: .zero, target: SIMD3(0, 0, 1))
        #expect(lamp.illuminance(at: 2) > 20)
        lamp.dimmer = 0
        #expect(lamp.illuminance(at: 2) < 1e-6)
        #expect(simd_distance(lamp.direction, SIMD3(0, 0, 1)) < 1e-3)
    }
}

@Suite("Speech") struct SpeechTests {
    @Test("Mouth shapes stay inside the line and in order")
    func visemes() {
        // When every sound is known, two with the same form are one movement, and a name nobody knows is a closed mouth.
        let exact = LipSync.keys(for: [("pp", 0, 0.1), ("aa", 0.1, 0.3), ("aa", 0.3, 0.4), ("what", 0.4, 0.5)])
        #expect(exact.map(\.shape) == [.pp, .aa, .silence] && abs(exact[1].length - 0.3) < 1e-9)
        let keys = LipSync.keys(for: "Reel five was never in the fire.", duration: 2)
        #expect(keys.count > 10)
        #expect(zip(keys, keys.dropFirst()).allSatisfy { $0.time <= $1.time })
        #expect(keys.allSatisfy { $0.time >= 0 && $0.time <= 2.05 })
        #expect(LipSync.weights(keys, at: 30).allSatisfy { abs($0) < 0.01 })
    }

    @Test("Longer lines take longer")
    func duration() {
        #expect(LipSync.estimatedDuration("It was full.") < LipSync.estimatedDuration("There is no garage for forty kilometres."))
    }
}

@Suite("Performance") struct PerformanceTests {
    let actors = [ActorState(id: "a", cast: "walter", position: .zero, facing: 0), ActorState(id: "b", cast: "ines", position: SIMD3(0, 0, 2), facing: .pi)]

    @Test("Lines follow each other, and recorded lines keep their length")
    func timing() throws {
        let cues = [SceneCue("a", .speak("One line.")), SceneCue("b", .pause(1)), SceneCue("b", .speak("Another."))]
        let play = PerformanceBuilder(actors: actors, isFemale: [:], recordings: [0: .init(duration: 3)]).build(cues)
        let first = try #require(play.tracks["a"]?.lines.first), second = try #require(play.tracks["b"]?.lines.first)
        #expect(first.duration == 3)
        #expect(second.time >= first.time + first.duration + 1)
        #expect(play.duration > second.time + second.duration)
        #expect(play == PerformanceBuilder(actors: actors, isFemale: [:], recordings: [0: .init(duration: 3)]).build(cues))
    }

    @Test("A mask comes off at its moment, for whoever has a face under it, and for nobody else")
    func masks() throws {
        func play(_ cast: String) -> Performance {
            var off = SceneCue("b", .pause(2), .angry)
            off.act = Act(wears: "bare")
            return PerformanceBuilder(actors: [ActorState(id: "a", cast: "ruth", position: .zero, facing: 0), ActorState(id: "b", cast: cast, position: [0, 0, 1], facing: 0)], isFemale: ["ruth": true])
                .build([SceneCue("b", .pause(3), .tender), off, SceneCue("a", .pause(2), .afraid)])
        }
        let masked = try #require(play("anton").tracks["b"]), other = try #require(play("julian").tracks["b"])
        #expect(masked.cast(at: PerformanceBuilder.handle + 2.99) == nil && masked.cast(at: PerformanceBuilder.handle + 3.01) == "bare" && masked.cast(at: 60) == "bare")
        #expect(other.changes == nil && play("anton").tracks["a"]?.changes == nil)
        // A piece out of the scene remembers what happened before it.
        #expect(masked.piece(from: 5, to: 7).cast(at: 0) == "bare" && masked.piece(from: 1, to: 3).cast(at: 1) == nil && masked.piece(from: 2, to: 6).cast(at: 2.1) == "bare")
        #expect(Act.face(of: "anton", wearing: "bare") == "bare" && Act.face(of: "julian", wearing: "bare") == "julian" && Act.face(of: "anton", wearing: nil) == "anton")
    }

    @Test("What goes from hand to hand changes owners when the hands have met, and no hand jumps")
    func givesAndTakes() throws {
        let folder = LocationTests.folder.deletingLastPathComponent(), troupe = try Troupe(content: folder, cast: ["stella_rose", "caspar"])
        let actors = [ActorState(id: "a", cast: "stella_rose", position: [-0.5, 0, 0], facing: .pi / 2), ActorState(id: "b", cast: "caspar", position: [0.5, 0, 0], facing: -.pi / 2)]
        let offers = Act("idle_breathe_03", right: [-0.05, 1.28, 0.5]), takes = Act("idle_breathe_03", right: [0.05, 1.28, 0.5], wears: "caspar_rose", gives: "stella")
        var first = SceneCue("a", .pause(1), .tender), second = SceneCue("b", .pause(2), .tender)
        (first.act, second.act) = (Act("idle_breathe_03", right: [-0.05, 1.28, 0.5]), Act("idle_breathe_03", right: [0.05, 1.28, 0.5], wears: "caspar_rose", gives: "stella"))
        let play = PerformanceBuilder(actors: actors, isFemale: ["stella_rose": true]).build([first, second, SceneCue("a", .pause(1), .tender)])
        var before: [String: BodyPose] = [:], owners: [String] = []
        for frame in 0 ..< Int(play.duration * 30) {
            let time = Double(frame) / 30, poses = troupe.poses(actors, performance: play, time: time)
            var holders: [String] = []
            for actor in actors {
                let pose = try #require(poses[actor.id]), rig = try #require(troupe.rigs[pose.cast ?? actor.cast], "Nobody is there without a body"), hand = try #require(rig.manifest.bones.firstIndex { $0.name == "R Hand" })
                // Whoever holds something has a bone more, and the pose has to know it.
                #expect(pose.positions.count == rig.manifest.bones.count && rig.skinning(pose).count == rig.manifest.bones.count)
                if rig.manifest.carries != nil { holders.append(actor.id) }
                if let was = before[actor.id], frame > 1 { #expect(simd_distance(was.positions[hand], pose.positions[hand]) < 0.14, "\(actor.id) at \(time)") }
            }
            if frame > 0 { #expect(holders.count <= 1, "at \(time)") }
            if let now = holders.first, now != owners.last {
                if let old = owners.last, let was = before[old], let there = poses[now], let from = was.positions.last, let to = there.positions.last { #expect(simd_distance(from, to) < 0.25, "\(simd_distance(from, to))") }
                owners.append(now)
            }
            before = poses
        }
        #expect(owners == ["a", "b"])
    }

    @Test("Nobody in a crowd stands quite still, nobody leaves their place, and no two of them move together")
    func crowd() {
        let stand = simd_float4x4(translation: SIMD3(2, 0, -3)), head = SIMD4<Float>(0, 1.7, 0, 1), feet = SIMD4<Float>(0, 0, 0, 1)
        func way(_ seed: Int, _ unrest: Float) -> [SIMD4<Float>] { stride(from: 0.0, to: 20, by: 0.1).map { Onlookers.rock(stand, seed: seed, unrest: unrest, at: $0) * head } }
        for seed in 0 ..< 30 {
            let heads = way(seed, 1), glad = way(seed, 2.6)
            #expect((0 ..< 200).allSatisfy { simd_distance(Onlookers.rock(stand, seed: seed, unrest: 1, at: Double($0) / 10) * feet, stand * feet) < 1e-5 }, "The feet slide")
            #expect(heads.allSatisfy { simd_distance($0, stand * head) < 0.06 } && glad.allSatisfy { simd_distance($0, stand * head) < 0.16 }, "Somebody falls over")
            #expect(zip(heads, heads.dropFirst()).allSatisfy { simd_distance($0, $1) < 0.012 }, "Somebody twitches")
            #expect(heads.map(\.x).max()! - heads.map(\.x).min()! > 0.02, "Somebody stands like a post")
            #expect(zip(heads, way(seed + 1, 1)).contains { simd_distance($0, $1) > 0.01 })
        }
        #expect(Onlookers.unrest(of: "ropes") == nil)
    }

    @Test("Somebody without a part walks beside the one who has the part: both leave together, and both are there together")
    func companions() throws {
        let id = ActorState.extra + "friend"
        var builder = PerformanceBuilder(actors: [ActorState(id: "a", cast: "adam", position: [0, 0, -4], facing: 0), ActorState(id: id, cast: "adam", position: [0.6, 0, -4.1], facing: 0)], isFemale: [:])
        let far = Mark(id: "far", label: "", position: [0, 0, 1], facing: 0, posture: .stand), beside = Mark(id: "beside", label: "", position: [0.6, 0, 0.9], facing: 0.7, posture: .stand)
        builder.companions = [id: [1: beside]]
        let play = builder.build([SceneCue("a", .pause(1), .neutral), SceneCue("a", .walk(to: far, gait: .normal, overlaps: false), .warm), SceneCue("a", .pause(2), .warm)])
        let mine = try #require(play.tracks["a"]?.moves.first), theirs = try #require(play.tracks[id]?.moves.first)
        #expect(mine.start == theirs.start && mine.end == theirs.end && play.tracks[id]?.moves.count == 1)
        for time in stride(from: 0.0, to: play.duration, by: 0.2) {
            let a = try #require(play.tracks["a"]).place(at: time).position, b = try #require(play.tracks[id]).place(at: time).position
            #expect(simd_distance(a, b) < 0.75, "They lose each other at \(time)")
        }
    }

    @Test("Whoever lies on a table lies still on their back, feet at the mark, and an arm that goes up goes up slowly")
    func lies() throws {
        let troupe = try Troupe(content: LocationTests.folder.deletingLastPathComponent(), cast: ["adam"]), id = ActorState.extra + "body", bed: SIMD3<Float> = [1, 0.9, 0]
        let actor = ActorState(id: id, cast: "adam", position: bed, facing: .pi / 2, posture: .lie)
        var builder = PerformanceBuilder(actors: [actor, ActorState(id: "a", cast: "adam", position: [0, 0, 2], facing: 0)], isFemale: [:])
        builder.extras = [id: [0: Act(right: [-0.58, 1.01, -0.1]), 1: Act(right: [-0.4, 1.08, 0.22])]]
        let play = builder.build([SceneCue("a", .pause(3), .nervous), SceneCue("a", .pause(5), .afraid)]), rig = try #require(troupe.rigs["adam"])
        func pose(_ time: Double) throws -> BodyPose { try #require(troupe.poses([actor], performance: play, time: time)[id]) }
        let first = try pose(0.5), head = first.positions[rig.head], foot = first.positions[rig.legs[0][2]]
        #expect(head.x < bed.x - 1.4 && abs(head.z - bed.z) < 0.15 && abs(head.y - bed.y) < 0.15, "The head is at \(head)")
        #expect(abs(foot.x - bed.x) < 0.2 && abs(foot.y - bed.y) < 0.15, "A foot is at \(foot)")
        let late = try pose(7.5), hands = try stride(from: 0.0, to: 7.5, by: 0.1).map { try pose($0).positions[rig.rightHand] }
        #expect(simd_distance(head, late.positions[rig.head]) < 0.005, "Nobody breathes on this table, and nobody shifts their weight")
        #expect(hands[0].z > bed.z + 0.4 && hands.last!.y > hands[0].y + 0.25, "The hand hangs over the edge at \(hands[0]), and goes up to \(hands.last!)")
        #expect(zip(hands, hands.dropFirst()).allSatisfy { simd_distance($0, $1) < 0.05 }, "The hand jumps")
    }

    @Test("Hands on keys are never still, and somebody who has fallen stays down whatever is said")
    func stays() throws {
        let floor = Mark(id: "rug", label: "", position: [0, 0, 1], facing: 0), keys = Act(left: [0.2, 0.8, 0.4], right: [-0.2, 0.8, 0.4], wander: [0.1, 0.04, 0.03])
        var builder = PerformanceBuilder(actors: [ActorState(id: "a", cast: "ruth", position: .zero, facing: 0), ActorState(id: "b", cast: "anton", position: [1, 0, 1], facing: 0, posture: .sit)], isFemale: ["ruth": true])
        (builder.marks, builder.rests) = (["a": "stand", "b": "bench"], ["rug": Act("crouch_idle"), "bench": keys])
        let play = builder.build([SceneCue("a", .walk(to: floor, gait: .normal, overlaps: false), .afraid), SceneCue("b", .speak("Listen to me now."), .angry), SceneCue("a", .speak("Let me go."), .afraid), SceneCue("b", .pause(2), .sad)])
        let down = try #require(play.tracks["a"]), player = try #require(play.tracks["b"]), arrived = try #require(down.moves.first?.end)
        #expect(down.clips.filter { $0.time > arrived }.count >= 2 && down.clips.filter { $0.time > arrived }.allSatisfy { $0.clip == "f_crouch_idle" })
        let hands = try #require(player.grasps)
        #expect(hands.count > 10 && zip(hands, hands.dropFirst()).allSatisfy { $0.time <= $1.time })
        #expect(hands.compactMap(\.place).allSatisfy { abs(abs($0.x) - 0.2) <= 0.101 && (0.799 ... 0.841).contains($0.y) } && Set(hands.compactMap { $0.place?.x }).count > 8)
    }

    @Test("Somebody looks from their mark at what they came for, unless they do something else there")
    func sights() throws {
        let hand: SIMD3<Float> = [0.6, 1.1, 0.2], roof: SIMD3<Float> = [0, 5, 0], floor = Mark(id: "rug", label: "", position: [0, 0, 1], facing: 0)
        var builder = PerformanceBuilder(actors: [ActorState(id: "a", cast: "ruth", position: .zero, facing: 0), ActorState(id: "b", cast: "anton", position: [1, 0, 1], facing: 0)], isFemale: ["ruth": true])
        builder.rests = ["rug": Act("crouch_idle", looks: hand)]
        let way = SceneCue("a", .walk(to: floor, gait: .normal, overlaps: false), .afraid), play = builder.build([way, SceneCue("a", .pause(3), .afraid), SceneCue("a", .pause(3), .afraid, act: Act(looks: roof))])
        let track = try #require(play.tracks["a"]), arrived = try #require(track.moves.first?.end)
        func eyes(_ time: Double) -> ActorTrack.Gaze.Target? { track.gazes.last { $0.time <= time }?.target }
        #expect(eyes(arrived - 0.3) != .point(hand) && eyes(arrived + 0.2) == .point(hand) && eyes(arrived + 2.5) == .point(hand), "They look at \(String(describing: eyes(arrived + 0.2)))")
        #expect(eyes(arrived + 3.5) == .point(roof))
    }

    @Test("Walking gets there and stops")
    func walk() throws {
        let mark = Mark(id: "m", label: "M", position: SIMD3(3, 0, 0), facing: 1)
        let play = PerformanceBuilder(actors: actors, isFemale: [:]).build([SceneCue("a", .walk(to: mark, gait: .normal, overlaps: false))])
        let track = try #require(play.tracks["a"])
        #expect(simd_distance(track.place(at: play.duration).position, mark.position) < 0.01)
        #expect(abs(track.place(at: play.duration).facing - 1) < 0.02)
        // Never faster than a person walks.
        for t in stride(from: 0.0, to: play.duration, by: 0.1) { #expect(simd_distance(track.place(at: t).position, track.place(at: t + 0.1).position) < 0.25) }
    }

    @Test("A day outside the door does not close the eyes of whoever works in the hall")
    func eyes() {
        /// What the eye settles at for a hall with a door a third of the picture wide: cd/m² in the hall and in the door.
        func settled(room: Double, door: Double, outside: Float?) -> Double {
            var exposure: Float = 0.02
            for _ in 0 ..< 200 {
                let signal = [room, door].map { UInt8(min(255, max(0, (ColorScience.logEncode($0 * Double(exposure)) * 255).rounded()))) }
                let line = (0 ..< ScopeImage.width).flatMap { [UInt8](repeating: signal[$0 > 128 ? 1 : 0], count: 4) }, picture = Array(repeating: line, count: 108).flatMap { $0 }
                exposure = ScopeImage(height: 108, log: picture, graded: picture).adapted(exposure, limit: 0.12, outside: outside)
            }
            return room * Double(exposure)
        }
        let blind = settled(room: 8, door: 4000, outside: nil), awake = settled(room: 8, door: 4000, outside: 1200)
        #expect(blind < 0.01, "before, the hall was \(blind)")
        #expect(awake > 0.05, "the hall is \(awake)")
        // By night the same hall is seen as it always was: what is lit has its say.
        #expect(settled(room: 8, door: 60, outside: 400) == settled(room: 8, door: 60, outside: nil))
    }

}
