import Foundation
import simd
import StageModel
import Testing

/// Somebody who goes where a player leads them, on a floor with things in the way.
struct WalkerTests {
    static let troupe: Troupe = {
        let content = URL(filePath: #filePath).resolvingSymlinksInPath().deletingLastPathComponent().appending(path: "../../../../Content").standardized
        guard let troupe = try? Troupe(content: content, cast: ["theo", "mara"]) else { fatalError("The bodies are missing") }
        return troupe
    }()

    /// A floor of eight by eight metres.
    static func floor(_ things: [(at: SIMD2<Float>, radius: Float)] = []) -> Ground { Ground(low: SIMD2(-4, -4), high: SIMD2(4, 4), things: things) }

    /// One way over a floor, written down like a film. `lead` says at every moment where they want to go.
    static func walk(from start: SIMD2<Float>, female: Bool = false, seconds: Double, on ground: Ground, lead: (Double, Walker) -> Walker.Wish) -> (walker: Walker, track: ActorTrack) {
        var walker = Walker(at: SIMD3(start.x, 0, start.y), facing: 0, isFemale: female)
        var track = ActorTrack(start: SIMD3(start.x, 0, start.y), facing: 0, posture: .stand, isFemale: female)
        track.clips = [.init(time: 0, clip: Emotion.neutral.clip(.idle, female: female, variant: 0), offset: 0)]
        var time = 0.0
        while time < seconds {
            time += 1.0 / 60
            walker.step(lead(time, walker), at: time, dt: 1 / 60, ground: ground, troupe: troupe, into: &track)
        }
        return (walker, track)
    }

    static func body(_ track: ActorTrack, _ time: Double) -> (pose: BodyPose, rig: ActorRig)? {
        let cast = track.isFemale ? "mara" : "theo", actor = ActorState(id: "x", cast: cast, position: track.start, facing: track.facing)
        guard let pose = troupe.poses([actor], performance: Performance(duration: 60, tracks: ["x": track]), time: time)["x"], let rig = troupe.rigs[cast] else { return nil }
        return (pose, rig)
    }

    @Test(arguments: [false, true], [Float(0.5), 1])
    func `The foot that carries somebody stays where it is`(female: Bool, push: Float) throws {
        let (walker, track) = Self.walk(from: SIMD2(0, -3.5), female: female, seconds: 4, on: Self.floor()) { _, _ in .init(go: SIMD2(0, push)) }
        #expect(abs(walker.speed - Walker.walk * push) < 0.05)
        var slides: [Float] = [], last: (left: SIMD3<Float>, right: SIMD3<Float>)?
        for i in 0 ..< 120 {
            let (pose, rig) = try #require(Self.body(track, 1.5 + Double(i) / 60))
            let now = (left: pose.positions[rig.leftFoot], right: pose.positions[rig.rightFoot])
            if let last {
                let gone = now.left.y < now.right.y ? now.left - last.left : now.right - last.right
                slides.append(simd_length(SIMD2(gone.x, gone.z)) * 60)
            }
            last = now
        }
        let middle = slides.sorted()[slides.count / 2]
        #expect(middle < walker.speed * 0.3, "It slides with \(middle) metres a second under a body that goes \(walker.speed)")
    }

    @Test func `Whoever stands between the eye and the body it follows is in the way, and nobody else is`() {
        let eye = SIMD2<Float>(0.42, 2.5), me = SIMD2<Float>.zero
        func hides(_ x: Float, _ z: Float) -> Float { Companion.hidden(by: SIMD2(x, z), from: eye, to: me) }
        #expect(hides(0.2, 1.4) == 1 && hides(0.5, 1.2) == 1, "Half way, on the line or a little beside it")
        #expect(hides(1.1, 1.3) == 0 && hides(-0.7, 1.3) == 0, "A step aside")
        #expect(hides(0.5, 0.2) == 0 && hides(-0.5, 0) == 0, "Beside the player")
        #expect(hides(0, -1) == 0 && hides(0.5, 3) == 0, "Before the player, and behind the eye")
        // They come and go softly. The renderer dissolves them by just this much.
        let across = stride(from: Float(-1.2), through: 1.6, by: 0.02).map { hides($0, 1.3) }
        #expect(zip(across, across.dropFirst()).allSatisfy { abs($0 - $1) < 0.16 }, "Somebody pops out of the picture")
        // With a wall behind the player the eye is so near that nobody fits between.
        #expect(Companion.hidden(by: SIMD2(0.1, 0.3), from: SIMD2(0.2, 0.6), to: me) == 0)
    }

    @Test func `The eye behind somebody goes round no corner, but it keeps out of a lamp`() {
        func eye(_ lamps: [SIMD4<Float>]) -> SIMD3<Float> {
            var eye = Companion(behind: .pi)
            for _ in 0 ..< 90 { eye.follow([0, 1.5, 0], dt: 1 / 30, ground: Self.floor([]), ceiling: 5, lamps: lamps) }
            return eye.camera.position
        }
        let free = eye([]), softbox = SIMD4<Float>(free.x + 0.1, free.y + 0.1, free.z - 0.2, 0.7)
        #expect(free.z > 2.3)
        let now = eye([softbox])
        #expect(simd_distance(now, [softbox.x, softbox.y, softbox.z]) > 0.69 && now.z > 0.9, "The eye is at \(now)")
        #expect(eye([SIMD4(free.x + 1.5, free.y, free.z, 0.7)]) == free, "A lamp beside the way is in nobody's way")
        #expect(eye([SIMD4(0.4, 1.6, 0.6, 0.5)]) == free, "Whoever stands with the head in a lamp sees it anyway")
    }

    @Test func `The way leads round whatever stands there`() throws {
        let table = (at: SIMD2<Float>(0, 0), radius: Float(1)), ground = Self.floor([table]), start = SIMD2<Float>(-3, 0.1), goal = SIMD2<Float>(3, -0.1)
        #expect(!ground.isClear(from: start, to: goal) && ground.isFree(start) && !ground.isFree(.zero))
        let way = try #require(ground.path(from: start, to: goal))
        #expect(way.count > 1 && simd_distance(way[way.count - 1], goal) < 0.01)
        var rest = way
        let (walker, track) = Self.walk(from: start, seconds: 9, on: ground) { _, me in
            while rest.count > 1, simd_distance(me.place, rest[0]) < 0.25 { rest.removeFirst() }
            let gap = rest[0] - me.place, far = simd_length(gap)
            return .init(go: far < 0.05 ? .zero : gap / far * min(1, far / 0.4))
        }
        #expect(simd_distance(walker.place, goal) < 0.12)
        let nearest = track.path?.map { simd_length(SIMD2($0.position.x, $0.position.z)) }.min() ?? 0
        #expect(nearest > table.radius + Ground.shoulder - 0.06)
        // A camera on its legs in the middle of the only passage: there is no way, and nobody pretends that there is one.
        let wall = stride(from: Float(-4), through: 4, by: 0.25).filter { abs($0) > 0.5 }.map { (at: SIMD2<Float>(0, $0), radius: Float(0.24)) }, room = Self.floor(wall)
        #expect(room.path(from: start, to: goal) != nil)
        #expect(room.path(from: start, to: goal, round: [.init(at: .zero, radius: 0.3)]) == nil)
    }

    @Test func `A way is as long as somebody walks it, and a place that nobody gets to has none`() throws {
        // A wall that is open at one end, and a box without a door.
        let wall = stride(from: Float(-4), through: 2.6, by: 0.2).map { (at: SIMD2<Float>(0, $0), radius: Float(0.24)) }
        var box: [(at: SIMD2<Float>, radius: Float)] = []
        for i in 0 ..< 24 {
            let turn = Float(i) * .pi / 12, side = SIMD2<Float>(cos(turn), sin(turn))
            box.append((at: SIMD2<Float>(2.6, 2.6) + side * 0.8, radius: 0.2))
        }
        let ground = Self.floor(wall + box), here = SIMD2<Float>(-1, -2), goals: [SIMD2<Float>] = [SIMD2(-2, -2), SIMD2(1, -2), SIMD2(2.6, 2.6)]
        let lengths = ground.walks(from: here, to: goals)
        #expect(abs((lengths[0] ?? 0) - 1) < 0.1)
        var walked: Float = 0, last = here
        for corner in try #require(ground.path(from: here, to: goals[1])) {
            walked += simd_distance(last, corner)
            last = corner
        }
        // Two metres through the wall, and more than ten on foot.
        #expect(walked > 9 && abs((lengths[1] ?? 0) - walked) < walked * 0.15, "\(lengths[1] ?? 0) metres, and \(walked) on foot")
        #expect(lengths[2] == nil && ground.path(from: here, to: goals[2]) == nil)
    }

    @Test func `Somebody who stands on the goal does not close the way to it`() throws {
        let wall = stride(from: Float(-4), through: 2.6, by: 0.2).map { (at: SIMD2<Float>(0, $0), radius: Float(0.24)) }, ground = Self.floor(wall)
        let goal = SIMD2<Float>(1.5, -1), other = Walker.Obstacle(at: goal + SIMD2(0.2, 0.1), radius: 0.3)
        let way = try #require(ground.path(from: SIMD2(-1.5, -1), to: goal, round: [other]))
        #expect(way.contains { $0.y > 2.6 } && simd_distance(way[way.count - 1], goal) < 0.05)
    }

    @Test(arguments: ["theo", "mara"])
    func `Whoever is going to sit has their head where the camera looks for it`(cast: String) throws {
        let isFemale = cast == "mara", rig = try #require(Self.troupe.rigs[cast]), guess = Landmarks(sitting: 1.72, at: .zero, facing: SIMD3(0, 0, 1))
        func body(_ posture: Mark.Posture) throws -> Landmarks {
            let actor = ActorState(id: "x", cast: cast, position: .zero, facing: 0, posture: posture)
            return try rig.landmarks(#require(Self.troupe.poses([actor], performance: Performance.waiting([actor], isFemale: { _ in isFemale }), time: 2)["x"]))
        }
        let sits = try body(.sit), stands = try body(.stand)
        #expect(simd_distance(sits.eyes, guess.eyes) < 0.12, "\(sits.eyes), not \(guess.eyes)")
        #expect(simd_distance(sits.headTop, guess.headTop) < 0.14 && simd_distance(sits.mouth, guess.mouth) < 0.12)
        #expect(sits.eyes.y < stands.eyes.y - 0.25)
    }

    @Test func `Whoever walks into a wall goes along it`() {
        let (walker, track) = Self.walk(from: SIMD2(3, -3), seconds: 3, on: Self.floor()) { _, _ in .init(go: SIMD2(0.7, 0.7)) }
        #expect(walker.place.y > -1 && walker.place.x < 4 - Ground.shoulder + 0.05)
        #expect(track.path?.allSatisfy { $0.position.x < 4 - Ground.shoulder + 0.05 } == true)
        // In a corner nobody marches on the spot.
        let (stuck, _) = Self.walk(from: SIMD2(3.5, 3.5), seconds: 3, on: Self.floor()) { _, _ in .init(go: SIMD2(0.7, 0.7)) }
        #expect(stuck.speed < 0.3)
    }

    @Test(arguments: [false, true])
    func `Whoever sits down sits on the chair and gets up again`(female: Bool) {
        let seat = SIMD3<Float>(1, 0, 1), ground = Self.floor()
        var walker = Walker(at: SIMD3(1, 0, 1.5), facing: 0, isFemale: female), track = ActorTrack(start: SIMD3(1, 0, 1.5), facing: 0, posture: .stand, isFemale: female)
        var time = 0.0
        func wait() {
            for _ in 0 ..< 600 {
                time += 1.0 / 60
                walker.step(.init(), at: time, dt: 1 / 60, ground: ground, troupe: Self.troupe, into: &track)
                if !walker.isBusy { return }
            }
        }
        walker.sit(on: seat, facing: 0, at: time, troupe: Self.troupe, into: &track)
        #expect(walker.isBusy)
        wait()
        #expect(walker.posture == .sitting && simd_distance(walker.place, SIMD2(1, 1)) < 0.05)
        #expect(track.stance(at: time) == .sit)
        // Nobody walks off with a chair.
        walker.step(.init(go: SIMD2(0, 1)), at: time + 0.02, dt: 0.02, ground: ground, troupe: Self.troupe, into: &track)
        #expect(simd_distance(walker.place, SIMD2(1, 1)) < 0.05)
        walker.standUp(at: time, troupe: Self.troupe, into: &track)
        wait()
        #expect(walker.posture == .standing && ground.isFree(walker.place))
    }

    @Test func `A piece of a day is the same as in the day`() throws {
        var (_, track) = Self.walk(from: SIMD2(-3, -3), seconds: 6, on: Self.floor()) { time, _ in .init(go: time < 2 ? SIMD2(0, 1) : time < 4 ? .zero : SIMD2(0.8, 0.3)) }
        track.gestures = [.init(time: 2.5, duration: 1.2, clip: "m_wave_01")]
        track.grasps = [.init(time: 1, hand: .left, place: SIMD3(0.2, 1.1, 0.4), along: SIMD3(0, 1, 0)), .init(time: 5, hand: .left, place: nil)]
        track.moods = [.init(time: 0, emotion: .sad)]
        let copy = try JSONDecoder().decode(ActorTrack.self, from: JSONEncoder().encode(track))
        #expect(copy == track)
        let piece = track.piece(from: 1.8, to: 5.6)
        for time in [0.0, 0.4, 1, 1.9, 2.6, 3.7] {
            let whole = try #require(track.step(at: 1.8 + time)), part = try #require(piece.step(at: time))
            #expect(simd_distance(whole.position, part.position) < 0.002 && abs(Walker.difference(whole.facing, part.facing)) < 0.01)
        }
        #expect(piece.start == piece.path?.first?.position && piece.path?.first.map { $0.time <= 0.05 } == true)
    }

    /// Films on the shelf were written before anybody could walk about.
    @Test func `A performance from before opens, and one without new things looks like one from before`() throws {
        let old = #"{"start":[0,0,1],"facing":0.5,"posture":"stand","isFemale":true,"clips":[{"time":0,"clip":"f_idle_neutral_01","offset":0}],"moves":[],"gazes":[],"lines":[],"moods":[]}"#
        let track = try JSONDecoder().decode(ActorTrack.self, from: Data(old.utf8))
        #expect(track.path == nil && track.stance(at: 3) == .stand && track.grasps == nil)
        let again = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(track)) as? [String: Any]), before = try #require(JSONSerialization.jsonObject(with: Data(old.utf8)) as? [String: Any])
        #expect(Set(again.keys) == Set(before.keys))
        // A hand from the first days of the set did not say which way the thing in it runs.
        let hand = try JSONDecoder().decode(ActorTrack.Grasp.self, from: Data(#"{"time":1,"hand":"left","place":[0,1,0.3]}"#.utf8))
        #expect(hand.along == nil && hand.place?.y == 1)
    }

    @Test(arguments: [false, true])
    func `Hands close round a pole and stay on it`(female: Bool) throws {
        var track = ActorTrack(start: .zero, facing: 0, posture: .stand, isFemale: female)
        track.clips = [.init(time: 0, clip: Emotion.neutral.clip(.idle, female: female, variant: 0), offset: 0)]
        let left = SIMD3<Float>(0.22, 1.35, 0.32), right = SIMD3<Float>(-0.2, 1.15, 0.28), along = simd_normalize(left - right)
        track.grasps = [.init(time: 0, hand: .left, place: left, along: along), .init(time: 0, hand: .right, place: right, along: along)]
        for time in [2.0, 3.3, 5.1] {
            let (pose, rig) = try #require(Self.body(track, time))
            for (hand, place) in [(rig.leftHand, left), (rig.rightHand, right)] {
                let wrist = pose.positions[hand]
                #expect(simd_distance(wrist, place) < 0.13, "The wrist is \(simd_distance(wrist, place)) metres from where it holds on")
                // The pole runs through the hand and not through the wrist.
                let off = wrist - place, beside = simd_length(off - along * simd_dot(off, along))
                #expect(beside > 0.02 && beside < 0.12, "The pole passes the wrist at \(beside) metres")
            }
        }
    }
}
