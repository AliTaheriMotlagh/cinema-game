import FilmScience
import Foundation
import simd
import SoundLab
import StageBench
import StageModel
import StudioCore
import Testing
import Wording

/// A machine works on the walkable set the way a player does: it walks, looks, turns and presses.
@Suite("On set", .serialized) struct FloorTests {
    /// What came of a day.
    struct Outcome {
        var day: SetDay
        var verdict: FloorVerdict?
        /// How long each of the crew stood in the film while it was made.
        var strays: [String: Double] = [:]
        /// People who were told to go somewhere and marched on the spot for longer than three seconds.
        var stuck: Set<String> = []
        var lines: [String] = []
        /// Seconds in which the eye of the player stood behind a wall.
        var blind = 0.0
        /// Seconds in which whoever has the camera held it through a wall.
        var walled = 0.0
        /// What was said about each take.
        var sheets: [FloorVerdict] = []
    }

    /// One bench for all days. The tests of this suite run one after another, so nobody uses it at the same moment as somebody else.
    private nonisolated(unsafe) static var ready: StageBench?
    static func openBench() throws -> StageBench {
        if let ready { return ready }
        let new = try StageBench(quality: .light)
        ready = new
        return new
    }

    /// Plays one job from the first hello to the verdict. The camera needs a light meter, everybody else can do without a picture.
    /// Whoever is lazy takes the hand off the wheel as soon as it has a mark for everybody.
    static func work(_ task: String, in scene: String, part: String? = nil, skill: Double = 1, seed: UInt64 = 1, for longest: Double = 600, isLazy: Bool = false, meddle: (FloorAct, inout SetDay) -> Void = { _, _ in }) throws -> Outcome {
        let bench = try openBench(), dt: Float = 1.0 / 30, voices = ScriptScene.onSet.first { $0.id == scene }?.marks.count
        var out = try Outcome(day: bench.day(scene, cast: "theo", seed: seed)), bot = FloorBot(task: task, skill: skill, part: part), eye = Companion(behind: out.day.world.plan.door.facing)
        out.day.begin(isNew: true, name: "Sam")
        var metered = 0.0, steps = 0, moved: [String: (place: SIMD2<Float>, time: Double)] = [:]
        while out.verdict == nil, out.day.world.time < longest {
            let hands = bot.play(out.day, eye: SIMD2(eye.yaw, eye.pitch), dt: dt)
            for act in hands.acts {
                meddle(act, &out.day)
                out.day.act(act)
            }
            eye.turn(hands.turn)
            for thing in out.day.step(dt, lead: .init(go: hands.go), yaw: eye.yaw, pitch: eye.pitch, turned: isLazy && out.day.world.wheel?.chalk.count == voices ? 0 : hands.wheel) {
                switch thing {
                case let .look(yaw, pitch): (eye.yaw, eye.pitch) = (yaw, pitch)
                case let .speech(_, text, _, _): out.lines.append(text)
                case let .verdict(verdict, _): out.verdict = verdict
                case let .sheet(sheet): out.sheets.append(sheet)
                default: break
                }
            }
            let world = out.day.world
            if let me = world.player, let body = world.people[FloorWorld.player] {
                let interest = out.day.partner.flatMap { world.people[$0]?.eyes }
                eye.follow(SIMD3(me.place.x, body.chin.y - 0.08, me.place.y), velocity: me.walker.velocity, interest: interest, isLed: world.bound != nil, dt: dt, ground: world.floor.ground, ceiling: 5)
                let from = SIMD2(eye.camera.position.x, eye.camera.position.z), hall = world.manifest.hall
                let isOutside = hall.map { from.x < $0.low.x || from.x > $0.high.x || from.y < $0.low.z || from.y > $0.high.z } ?? false
                if isOutside || world.floor.ground.sight(from: me.place, to: from, margin: 0) < 1 { out.blind += Double(dt) }
            }
            steps += 1
            if steps.isMultiple(of: 6), world.isRolling, let who = world.operated, let feet = world.floor[who]?.place, world.floor.ground.sight(from: feet, to: SIMD2(world.camera.position.x, world.camera.position.z), margin: 0) < 1 { out.walled += 0.2 }
            if steps.isMultiple(of: 6), world.isRolling, out.day.game?.play != nil { for name in world.intruders { out.strays[name, default: 0] += 0.2 } }
            if steps.isMultiple(of: 15) {
                for person in world.floor.people {
                    let isWalking = person.walker.speed > 0.12
                    if !isWalking || simd_distance(moved[person.id]?.place ?? person.place + 9, person.place) > 0.1 { moved[person.id] = (person.place, world.time) }
                    if world.time - (moved[person.id]?.time ?? 0) > 3 { out.stuck.insert(person.id) }
                }
            }
            if ["set.frame", "set.direct", "set.lamp"].contains(task), world.time >= metered {
                metered = world.time + 0.5
                _ = try bench.photograph(out.day, from: nil, width: 192)
                out.day.change { $0.meters = bench.renderer.meters }
            }
        }
        return out
    }

    /// Every scene in both of its parts.
    static let parts: [(scene: String, part: String)] = ScriptScene.onSet.flatMap { scene in scene.marks.keys.sorted().map { (scene.id, $0) } }
    /// Every job in two scenes, so that each scene has one of them.
    static let trades: [(task: String, scene: String)] = FloorTask.ready.map(\.id).filter { $0 != "set.act" }.enumerated().flatMap { i, task in
        ScriptScene.onSet.indices.filter { $0 % 4 == i % 4 }.map { (task, ScriptScene.onSet[$0].id) }
    }

    @Test("A machine that knows its lines plays every part of every scene", arguments: parts)
    func acting(_ one: (scene: String, part: String)) throws {
        let out = try Self.work("set.act", in: one.scene, part: one.part), verdict = try #require(out.verdict, "The day never ended")
        #expect(verdict.score >= 90, "\(verdict.score) for a good take: \(verdict.parts.map { "\($0.name) \($0.share)" })")
        #expect(out.stuck.isEmpty, "\(out.stuck) marched on the spot")
        let footage = try #require(out.day.kept)
        #expect(footage.take.part == one.part && footage.take.performance.duration > 5)
        #expect(footage.take.performance.tracks.count == ScriptScene.onSet.first { $0.id == one.scene }?.marks.count)
    }

    @Test("A machine that knows the trade finishes every job", arguments: trades)
    func trade(_ one: (task: String, scene: String)) throws {
        // A scene of a real film may last a minute and a half, and a director shoots it four times.
        let out = try Self.work(one.task, in: one.scene, for: 900), verdict = try #require(out.verdict, "The day never ended")
        #expect(verdict.score >= 75, "\(verdict.score): \(verdict.parts.map { "\($0.name) \($0.share)" })")
        #expect(out.stuck.isEmpty, "\(out.stuck) marched on the spot")
        // Now and then somebody is late, but nobody stays in the picture.
        #expect(out.walled < 2, "The camera was held through a wall for \(out.walled) seconds")
        for (name, seconds) in out.strays { #expect(seconds < 6, "\(name) was in the picture for \(seconds) seconds") }
        #expect(verdict.parts.allSatisfy { (0 ... 1).contains($0.share) && !$0.note.isEmpty })
        if ["set.frame", "set.direct", "set.focus", "set.dolly"].contains(one.task) { #expect(out.day.kept?.angles.isEmpty == false) }
    }

    @Test("A lamp and a microphone go where the words are said, not where the car stops")
    func speaking() throws {
        for scene in ScriptScene.onSet {
            let manifest = try Self.openBench().day(scene.id, cast: "theo").world.manifest, near = scene.gathered(in: manifest)
            let places = near.marks.keys.sorted().compactMap { near.mark($0, in: manifest)?.position }
            #expect(places.allSatisfy { simd_distance($0, places[0]) < 7 }, "\(scene.id): nobody reaches all of them")
            #expect((near == scene) == (scene.id != "star1"), "\(scene.id)")
            #expect(near.beats.filter { if case .line = $0.kind { true } else { false } } == scene.beats.filter { if case .line = $0.kind { true } else { false } })
        }
        let out = try Self.work("set.boom", in: "star1", for: 900), verdict = try #require(out.verdict, "Nobody found a place for the pole")
        #expect(verdict.score >= 75, "\(verdict.score): \(verdict.parts.map { "\($0.name) \($0.share)" })")
    }

    /// Says the line when it is asked for, goes where the scene wants somebody, and touches nothing else.
    @Test("Whoever plays with one finger gets through every real scene, in either part", arguments: Story.all.filter { $0.source != nil }.flatMap(\.scenes).map(\.id), ["a", "b"])
    func playing(_ scene: String, as part: String) throws {
        var day = try Self.openBench().day(scene, cast: "theo", seed: 3), look = SIMD2<Float>.zero, verdict: FloorVerdict?
        day.begin(with: "set.act")
        for i in 0 ..< 240 * 30 where verdict == nil {
            for thing in day.step(1.0 / 30, lead: .init(), yaw: look.x, pitch: look.y) {
                if case let .look(yaw, pitch) = thing { look = SIMD2(yaw, pitch) }
                if case let .verdict(one, _) = thing { verdict = one }
            }
            guard i % 12 == 0 else { continue }
            let ids = day.world.choices.map(\.id), goal = day.world.goal.flatMap { day.world.distance(to: $0.place) > $0.radius ? SIMD2($0.place.x, $0.place.z) : nil }
            if let goal { day.act(.walk(goal)) } else if ids.first?.hasPrefix("verb.") == true { day.act(.choose(min(1, ids.count - 1))) } else if let next = ["part.\(part)", "roll", "keep"].lazy.compactMap({ ids.firstIndex(of: $0) }).first {
                day.act(.choose(next))
            } else if day.world.title == "To your chair" { day.act(.use) }
        }
        let score = try #require(verdict?.score, "\(scene) as \(part) never comes to an end: \(day.world.title), \(day.world.choices.map(\.id))")
        #expect(score > 60, "\(scene) as \(part): \(score)")
    }

    @Test("The finder says what is wrong with a picture, one thing at a time", arguments: ["ring1", "suitor1", "cemetery1"])
    func finding(in scene: String) throws {
        var day = try Self.openBench().day(scene, cast: "theo", seed: 3)
        day.start("set.finder")
        let game = try #require(day.game as? FinderGame), shot = try #require(game.shots.first), face = shot.face.eyes
        #expect(game.shots.count >= 2)
        /// The advice for a picture that is a little different. `far` is how many times as far away, `turn` how far round the face.
        func hear(far: Float = 1, turn: Float = 0, up: Float = 0, lens: Double = 1) -> String {
            var mine = shot.camera
            let way = simd_quatf(angle: turn, axis: SIMD3(0, 1, 0)).act((shot.camera.position - face) * SIMD3(far, 1, far))
            mine.position = face + way + SIMD3(0, up, 0)
            mine.focalLength *= lens
            Operator.compose(&mine, on: face, at: shot.face.framed(by: shot.camera)?.eyes ?? SIMD2<Double>(0.5, 0.4))
            return FinderGame.advice(FinderGame.gap(mine, shot))
        }
        #expect(FinderGame.gap(shot.camera, shot).alike > 0.99)
        // The face is as large as in the film, and the picture is another one. That is what this job is about.
        #expect(hear(far: 1.4, lens: 1.4).contains("too large") && hear(far: 0.68, lens: 0.68).contains("too small"))
        #expect(hear(far: 1.4).contains("stood nearer") && hear(far: 0.68).contains("further away"))
        #expect(hear(turn: 0.5).contains("to your left") && hear(turn: -0.5).contains("to your right"))
        #expect(hear(up: 0.35).contains("lower down") && hear(up: -0.35).contains("higher up"))
        #expect(hear(lens: 1.3).contains("wider one") && hear(lens: 0.75).contains("longer one"))
        var lost = shot.camera
        lost.yaw += 2.4
        #expect(FinderGame.advice(FinderGame.gap(lost, shot)).contains("Turn round"))
    }

    @Test("A dolly comes after the hands, stops where they stop, and runs into the wedge when nobody stops it")
    func mass() {
        var soft = DollyMass(), hard = DollyMass(), fastest = 0.0
        for i in 0 ..< 300 {
            let t = Double(i) / 30
            soft.step(1 / 30, hands: min(1.2, t * 0.3), way: -0.1 ... 1.5)
            hard.step(1 / 30, hands: 3, way: -0.1 ... 1.5)
            fastest = max(fastest, hard.speed)
            if t > 0, t < 1 { #expect(soft.along < t * 0.3, "It is there before the hand") }
        }
        #expect(abs(soft.along - 1.2) < 0.01 && abs(soft.speed) < 0.01 && !soft.hasBumped)
        #expect(hard.hasBumped && hard.along == 1.5 && fastest < 2.5)
    }

    @Test("Every scene has a word with which the camera begins, somebody to go to, and room on the floor for the rails", arguments: ScriptScene.onSet.map(\.id))
    func rails(scene: String) throws {
        var day = try Self.openBench().day(scene, cast: "theo", seed: 3), bot = FloorBot(task: "set.dolly")
        day.begin(isNew: false, name: "Sam")
        while day.world.rails == nil, day.world.time < 90 {
            let hands = bot.play(day, eye: SIMD2(day.world.yaw, day.world.pitch), dt: 1.0 / 30)
            for act in hands.acts { day.act(act) }
            _ = day.step(1.0 / 30, lead: .init(go: hands.go), yaw: day.world.yaw + hands.turn.x, pitch: day.world.pitch + hands.turn.y)
        }
        let found = day.world.rails, rails = try #require(found, "No rails after \(day.world.time) seconds: \(day.world.title)"), ground = day.world.floor.ground
        #expect(rails.length > 0.75)
        for along in stride(from: Float(0), through: rails.length, by: 0.1) {
            for side in [-0.3, 0.3] as [Float] { let at = rails.place(at: along) + SIMD3(cos(rails.facing), 0, -sin(rails.facing)) * side; #expect(ground.room(at: SIMD2(at.x, at.z)) > 0, "Something stands on the rails at \(along) m") }
        }
        // Whoever has the camera stands on the deck, and whoever pushes stands behind the bar.
        let bruno = try #require(day.world.floor["bruno"]).walker.position, me = try #require(day.world.player).place, bar = rails.place(-Rails.feet)
        #expect(abs(bruno.y - rails.start.y - Rails.deck) < 0.02 && simd_distance(me, SIMD2(bar.x, bar.z)) < 0.3)
    }

    @Test("The ring of a lens goes from near to far, and every distance has one place on it")
    func ring() {
        #expect(FocusScale.share(of: FocusScale.near) == 0 && FocusScale.share(of: FocusScale.far) == 1)
        for metres in [0.6, 1, 1.86, 3, 7.5] { #expect(abs(FocusScale.metres(at: FocusScale.share(of: metres)) - metres) < 1e-9) }
        // Near by the same turn is a shorter way.
        #expect(FocusScale.metres(at: 0.3) - FocusScale.metres(at: 0.2) < FocusScale.metres(at: 0.8) - FocusScale.metres(at: 0.7))
        #expect(FocusScale.share(of: 40) == 1 && FocusScale.share(of: 0.1) == 0)
    }

    /// On every day other things are wrong, and they lie in other places. All of them can be found, and nobody gets stuck on the way.
    @Test("A set can be made ready on any day", arguments: ScriptScene.onSet.map(\.id))
    func anyDay(_ scene: String) throws {
        for seed in UInt64(21) ... 24 {
            let out = try Self.work("set.call", in: scene, seed: seed), verdict = try #require(out.verdict, "Day \(seed) never ended")
            #expect(verdict.score >= 90, "Day \(seed): \(verdict.score), \(verdict.parts.map { "\($0.name) \($0.share)" })")
            #expect(out.stuck.isEmpty, "Day \(seed): \(out.stuck) marched on the spot")
        }
    }

    /// The camera stands in the middle of the only way out, as it does when Bruno puts it down between a desk and a wall.
    @Test("Nobody is shut in by the camera, and nobody walks through it", arguments: [false, true])
    func squeezing(_ isLed: Bool) throws {
        let wall = stride(from: Float(-4), through: 4, by: 0.2).filter { abs($0) > 0.75 }.map { (at: SIMD2<Float>(0, $0), radius: Float(0.24)) }
        let ground = Ground(low: SIMD2(-4, -4), high: SIMD2(4, 4), things: wall), camera = Walker.Obstacle(at: .zero, radius: 0.3)
        #expect(ground.path(from: SIMD2(-2, 0), to: SIMD2(2, 0), round: [camera]) == nil)
        var floor = try SetFloor(ground: ground, troupe: Self.openBench().day("reel1", cast: "theo", seed: 1).world.floor.troupe)
        floor.add("sam", cast: "theo", isFemale: false, at: SIMD2(-2, 0), facing: .pi / 2)
        floor.obstacles = [camera]
        if !isLed { floor.command("sam", [.go(SIMD2(2, 0), pace: 0.95)]) }
        var nearest = Float.infinity, here = SIMD2<Float>(-2, 0)
        while here.x < 1.6, floor.time < 20 {
            // A hand on the stick goes for the gap and then on.
            let way = (here.x < 0 ? SIMD2<Float>(0.05, 0.36) : SIMD2(2, 0.36)) - here
            _ = floor.step(1 / 30, player: isLed ? "sam" : nil, lead: isLed ? .init(go: simd_normalize(way)) : .init())
            here = try #require(floor["sam"]).place
            nearest = min(nearest, simd_length(here))
        }
        #expect(here.x >= 1.6, "Still at \(here) after \(floor.time) seconds")
        #expect(nearest > 0.14, "\(nearest) metres from the middle of the camera")
    }

    /// A lamp stands where the way between two rows of desks begins, and somebody stands beside it. Whoever comes round the desk
    /// has to be past the corner before they turn, and slim when they pass the lamp. There is room for a body that goes sideways,
    /// and it used to take them ten seconds to find it.
    @Test("Nobody swings to and fro at a narrow corner", arguments: [Float(0.42), 0.45])
    func corner(_ lampAt: Float) throws {
        var desks: [(at: SIMD2<Float>, radius: Float)] = []
        for i in 0 ... 43 {
            let x: Float = -3.4 + 0.1 * Float(i)
            for z: Float in [-0.85, -0.65, -0.45, -0.2, 0.93] { desks.append((at: SIMD2(x, z), radius: 0.15)) }
        }
        let ground = Ground(low: SIMD2(-4, -1.1), high: SIMD2(2.2, 1.1), things: desks), lamp = Walker.Obstacle(at: SIMD2(1.08, lampAt), radius: 0.16), goal = SIMD2<Float>(-2.5, 0.4)
        #expect(ground.path(from: SIMD2(1.7, -0.4), to: goal) != nil && ground.path(from: SIMD2(1.7, -0.4), to: goal, round: [lamp]) == nil)
        var floor = try SetFloor(ground: ground, troupe: Self.openBench().day("reel1", cast: "theo", seed: 1).world.floor.troupe)
        floor.add("sam", cast: "theo", isFemale: false, at: SIMD2(1.7, -0.4), facing: 0)
        floor.add("mina", cast: "mina", isFemale: true, at: SIMD2(1.75, 0.68), facing: 0)
        floor.obstacles = [lamp]
        floor.command("sam", [.go(goal, pace: 0.95)])
        var here = SIMD2<Float>(1.7, -0.4), nearest = Float.infinity
        while simd_distance(here, goal) > 0.3, floor.time < 25 {
            _ = floor.step(1 / 30, player: nil, lead: .init())
            here = try #require(floor["sam"]).place
            nearest = min(nearest, simd_distance(here, lamp.at))
        }
        #expect(floor.time < 6, "At \(here) after \(floor.time) seconds")
        #expect(nearest > 0.14, "\(nearest) metres from the middle of the lamp")
    }

    @Test("Care is worth something, and whoever has none gets home as well", arguments: FloorTask.ready.map(\.id))
    func care(_ task: String) throws {
        // The scene of a real film may be long, and a director shoots it four times.
        let good = try #require(Self.work(task, in: "ring1", for: 1200).verdict), bad = try #require(Self.work(task, in: "ring1", skill: 0, for: 1200).verdict, "The day never ended")
        #expect(good.score > bad.score + 5, "\(good.score) with care, \(bad.score) without")
        #expect(good.remark != bad.remark)
    }

    @Test("A fader that stays where it was found loses words wherever two people talk", arguments: ScriptScene.onSet.filter { Set($0.beats.compactMap { beat in if case .line = beat.kind { beat.part } else { nil } }).count > 1 }.map(\.id))
    func fader(in scene: String) throws {
        let still = try #require(Self.work("set.mixer", in: scene, isLazy: true).sheets.first, "Nobody ever heard the take")
        #expect(still.score < Scoring.pass, "\(scene): \(still.score) without touching it: \(still.parts.map { "\($0.name) \($0.share)" })")
    }

    @Test("At the monitor everything that goes wrong can be found, whoever is silent finds nothing, and the camera is straight again afterwards", arguments: ScriptScene.onSet.map(\.id))
    func monitor(in scene: String) throws {
        let good = try Self.work("set.check", in: scene), seen = try #require(good.sheets.first, "Nobody ever watched a take").parts
        #expect(seen[0].share > 0.99 && seen[1].share > 0.9 && seen[2].share > 0.99, "\(scene): \(seen.map { "\($0.name) \($0.share) \($0.note)" })")
        #expect(good.verdict?.parts.last?.share == 1, "The card did not come home")
        let level = good.day.world.camera.orientation.act(SIMD3(1, 0, 0)).y
        #expect(abs(level) < 0.02, "The camera still leans by \(level)")
        let bad = try #require(Self.work("set.check", in: scene, skill: 0).sheets.first)
        #expect(bad.score < Scoring.pass, "\(scene): \(bad.score) for somebody who looks at the actors: \(bad.parts.map { "\($0.name) \($0.note)" })")
    }

    /// With the back to a wall there is hardly room for an eye behind the shoulder. It used to stand outside then, and the wall was the whole picture.
    @Test("The eye behind somebody never leaves the studio, wherever they stand and look", arguments: Set(ScriptScene.onSet.map(\.set)).sorted())
    func indoors(_ set: String) throws {
        let scene = try #require(ScriptScene.onSet.first { $0.set == set }), world = try Self.openBench().day(scene.id, cast: "theo").world, ground = world.floor.ground, plan = world.plan
        guard let hall = world.manifest.hall else { return }
        for place in plan.tables.map(\.place) + plan.stores + [plan.mirror.place, plan.door.place, plan.village.place] + plan.posts.values.map(\.place) {
            let here = ground.nearest(place)
            for turn in 0 ..< 16 {
                var eye = Companion(behind: Float(turn) * .pi / 8)
                for _ in 0 ..< 60 { eye.follow(SIMD3(here.x, 1.5, here.y), isLed: true, dt: 1 / 30, ground: ground, ceiling: 5, lamps: world.bulks) }
                let at = SIMD2(eye.camera.position.x, eye.camera.position.z), wall: Float = 0.2
                // Nor does it stand in a lamp, unless the player has their head in it as well.
                for lamp in world.bulks where simd_distance(SIMD3(lamp.x, lamp.y, lamp.z), SIMD3(here.x, 1.6, here.y)) > lamp.w + 1.1 {
                    #expect(simd_distance(SIMD3(lamp.x, lamp.y, lamp.z), eye.camera.position) > lamp.w - 0.06, "From \(here) the eye goes into the lamp at \(lamp)")
                }
                #expect(at.x > hall.low.x - wall && at.x < hall.high.x + wall && at.y > hall.low.z - wall && at.y < hall.high.z + wall, "From \(here) the eye goes to \(at)")
                // It looks past the shoulder, so a corner beside the head does not count.
                let yaw = Float(turn) * .pi / 8 + .pi, shoulders = [0, 0.2, 0.42].map { here + SIMD2(cos(yaw), -sin(yaw)) * $0 }
                #expect(shoulders.contains { ground.sight(from: $0, to: at, margin: 0) == 1 }, "Something stands between \(here) and the eye at \(at)")
            }
        }
    }

    @Test("Everybody has a place on the set, and there is a way to it", arguments: Set(ScriptScene.onSet.map(\.set)).sorted())
    func places(_ set: String) throws {
        let scene = try #require(ScriptScene.onSet.first { $0.set == set }), world = try Self.openBench().day(scene.id, cast: "theo").world, ground = world.floor.ground, plan = world.plan
        let door = plan.door, inside = ground.nearest(door.place + SIMD2(sin(door.facing), cos(door.facing)) * plan.entry)
        #expect(Set(plan.posts.keys) == Set(CrewMember.all.map(\.id)))
        for (name, post) in plan.posts {
            #expect(ground.isFree(post.place, radius: Ground.shoulder - 0.03), "No room for \(name)")
            #expect(ground.path(from: inside, to: post.place, round: world.floor.obstacles) != nil, "No way to \(name)")
            #expect(plan.posts.allSatisfy { $0.key == name || simd_distance($0.value.place, post.place) > 0.6 }, "Somebody stands on the feet of \(name)")
        }
        for mark in world.manifest.marks {
            let place = SIMD2(mark.position.x, mark.position.z)
            if mark.posture == .sit {
                // This mark is on a chair, and nobody stands in the middle of a chair. They have to get to it, and it has to be under them.
                let seat = try #require(plan.seats.first { $0.id == mark.id }, "Nothing to sit on at the mark \(mark.id)")
                #expect(simd_distance(SIMD2(seat.place.x, seat.place.z), place) < 0.2, "The chair is not under the mark \(mark.id)")
                #expect(ground.path(from: inside, to: seat.front) != nil, "Nobody gets to the chair \(mark.id)")
            } else if mark.posture == .lie {
                // Nobody walks there, but somebody has to be able to stand beside them.
                #expect(world.manifest.marks.contains { $0.posture == .stand && simd_distance(SIMD2($0.position.x, $0.position.z), place) < 1.8 }, "Nobody can stand beside \(mark.id)")
            } else {
                #expect(ground.isFree(place, radius: Ground.shoulder - 0.03) && ground.path(from: inside, to: place) != nil, "Nobody gets to the mark \(mark.id)")
            }
        }
        for seat in plan.seats {
            let off = ground.path(from: inside, to: seat.front).map { simd_distance($0[$0.count - 1], seat.front) } ?? .infinity
            // A chair at a table is pushed under it, so one comes from the side.
            #expect(off < 0.5, "Whoever wants to sit on \(seat.id) stands \(off) metres beside it")
        }
        for (name, post) in [("the monitor", plan.village), ("the mirror", plan.mirror), ("the corner", plan.corner)] { #expect(ground.path(from: inside, to: post.place) != nil, "No way to \(name)") }
        // Whoever fetches something finds two tables and four large things, and gets to each of them past all the others.
        #expect(plan.tables.count == 2 && plan.stores.count == 4)
        let store = plan.tables.map(\.place) + plan.stores
        for (i, spot) in store.enumerated() {
            #expect(ground.isFree(spot, radius: 0.24), "No room for the thing at \(spot)")
            #expect(store.enumerated().allSatisfy { $0.offset == i || simd_distance($0.element, spot) > 0.6 }, "Two things stand on one place at \(spot)")
            let around = store.enumerated().filter { $0.offset != i }.map { Walker.Obstacle(at: $0.element, radius: 0.34) }
            let feet = (0 ..< 12).map { spot + SIMD2(sin(Float($0) * .pi / 6), cos(Float($0) * .pi / 6)) * 0.8 }
            #expect(feet.contains { ground.isFree($0) && ground.path(from: inside, to: $0, round: world.floor.obstacles + around) != nil }, "Nobody gets to the thing at \(spot)")
        }
        // Whoever keeps walking ends at a wall or at the edge, and not in the dark behind it.
        for way in [SIMD2<Float>(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] { #expect(!ground.isFree(inside + way * 60)) }
    }

    /// The lamps of the crew stand on legs, and the camera has its place. The parts still come to their marks past all of that.
    @Test("No lamp shuts in whoever has to walk", arguments: ScriptScene.onSet.map(\.id))
    func between(_ id: String) throws {
        let scene = try #require(ScriptScene.onSet.first { $0.id == id }), world = try Self.openBench().day(id, cast: "theo").world, ground = world.floor.ground, door = world.plan.door
        let inside = ground.nearest(door.place + SIMD2(sin(door.facing), cos(door.facing)) * world.plan.entry)
        let walked = scene.beats.compactMap { if case let .walk(mark) = $0.kind { mark } else { nil } }, marks = Set(scene.marks.values).union(walked)
        for name in marks.sorted() {
            let mark = try #require(world.manifest.mark(name)), place = SIMD2(mark.position.x, mark.position.z)
            // Whoever sits down comes to the chair from one side of it.
            let ends = mark.posture == .sit ? world.plan.seats.filter { simd_distance(SIMD2($0.place.x, $0.place.z), place) < 0.4 }.map(\.front) : [place]
            let culprits = world.floor.obstacles.filter { one in ends.allSatisfy { ground.path(from: inside, to: $0, round: [one]) == nil } }
            #expect(ends.contains { ground.path(from: inside, to: $0, round: world.floor.obstacles) != nil }, "Nobody gets to \(name), and \(culprits) stand in the way")
        }
    }

    @Test("Whoever plays somebody on a chair sits on it when the camera runs", arguments: ScriptScene.onSet.flatMap { scene in scene.marks.keys.sorted().map { (scene.id, $0) } })
    func chairs(_ one: (scene: String, part: String)) throws {
        let scene = try #require(ScriptScene.onSet.first { $0.id == one.scene }), manifest = try Self.openBench().content.manifest(scene.set), name = try #require(scene.marks[one.part]), mark = try #require(manifest.mark(name))
        guard mark.posture == .sit else { return }
        let out = try Self.work("set.act", in: one.scene, part: one.part), track = try #require(out.day.kept?.take.performance.tracks[one.part])
        #expect(track.posture == .sit && simd_distance(SIMD2(track.start.x, track.start.z), SIMD2(mark.position.x, mark.position.z)) < 0.2, "\(track.posture) at \(track.start)")
    }

    @Test("What was shot on the set becomes a scene of a film")
    func intoTheFilm() throws {
        let bench = try Self.openBench(), story = Story.of("chair2"), index = try #require(story.scenes.firstIndex { $0.id == "chair2" })
        var film = FilmProject(story: story) { try? bench.content.manifest($0) }
        let others = film.scenes
        let footage = try #require(Self.work("set.direct", in: "chair2").day.kept)
        let work = try bench.call(footage.take.work(from: film.scenes[index])).assemble(footage, into: film.scenes[index], isForFilm: true)
        #expect(work.shots.count == footage.angles.count && work.shots.allSatisfy(\.isPlayers) && !work.cuts.isEmpty)
        #expect(work.cuts.map(\.time) == work.cuts.map(\.time).sorted() && work.cuts.allSatisfy { work.shot($0.shot) != nil })
        film.insert(work, at: index, from: footage)
        #expect(film.done == [.direction, .camera] && film.premiere == nil && film.acted == nil)
        #expect(film.scenes.indices.allSatisfy { $0 == index || film.scenes[$0] == others[$0] })
        #expect(film.credits(player: "Sam", earned: []).first { $0.role.id == "director" }?.name == "Sam")
        // Whoever was in front of the camera stands in the credits as well.
        let played = try #require(Self.work("set.act", in: "chair2", part: "a").day.kept), scene = try bench.call(played.take.work(from: film.scenes[index])).assemble(played, into: film.scenes[index], isForFilm: true)
        film.insert(scene, at: index, from: played)
        #expect(film.acted == [scene.script.character("a")] && film.cast[scene.script.character("a")] == "theo")
        #expect(film.credits(player: "Sam", earned: []).first { $0.role.id == "actor" }?.name.contains("Sam") == true)
        // The company covered it from every side, and it opens again from the shelf as it was put there.
        #expect(scene.shots.count > 1 && scene.cuts.count > 1)
        let again = try JSONDecoder().decode(FilmProject.self, from: JSONEncoder().encode(film))
        #expect(again.scenes[index].performance == film.scenes[index].performance && again.scenes[index].cuts == film.scenes[index].cuts && again.acted == film.acted)
    }

    @Test("Films and players from before the set opened are still there")
    func before() throws {
        let bench = try Self.openBench(), film = FilmProject(story: Story.all[0]) { try? bench.content.manifest($0) }
        var shelf = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(film)) as? [String: Any])
        shelf["acted"] = nil
        #expect(try JSONDecoder().decode(FilmProject.self, from: JSONSerialization.data(withJSONObject: shelf)).acted == nil)
        var diary = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(Progress())) as? [String: Any])
        diary["body"] = nil
        #expect(try JSONDecoder().decode(Progress.self, from: JSONSerialization.data(withJSONObject: diary)).body == nil)
    }

    @Test("The next job is always one that is still open")
    func order() {
        var progress = Progress(), seen: Set<String> = []
        #expect(!progress.knowsTheSet)
        for i in 0 ..< FloorTask.ready.count * ScriptScene.onSet.count {
            let next = progress.nextOnSet, key = "\(next.task.id).\(next.scene.id)"
            #expect(!seen.contains(key), "\(key) comes twice")
            // First each job once, and every time on another set.
            if i < FloorTask.ready.count { #expect(next.task.id == FloorTask.ready[i].id) }
            seen.insert(key)
            _ = progress.record(next.task.id, score: 80)
            _ = progress.record(key, score: 80)
        }
        #expect(progress.knowsTheSet && seen.count == FloorTask.ready.count * ScriptScene.onSet.count)
    }

    @Test("Every job says who gives it, what it is for and how it is done")
    func tasks() {
        #expect(FloorTask.ready.count >= 5 && Set(FloorTask.all.map(\.id)).count == FloorTask.all.count)
        for task in FloorTask.all { #expect(CrewMember.named(task.giver) != nil && !task.ask.isEmpty && !task.note.isEmpty && !task.symbol.isEmpty) }
        for task in FloorTask.ready { #expect(task.steps.count >= 3, "\(task.id) does not say how") }
    }

    @Test("A newcomer learns to walk, to look round and to talk, each of them once")
    func firstSteps() {
        var steps = FirstSteps()
        #expect(steps.step == .walk)
        // Looking round first is no reason to forget the feet.
        steps.turn(radians: -0.7)
        #expect(steps.step == .walk)
        steps.walk(metres: 0.6)
        #expect(steps.step == .walk)
        steps.walk(metres: 0.6)
        #expect(steps.step == .talk)
        steps.talk()
        #expect(steps.step == nil)
        // Whoever walks straight up to somebody and talks needs no lesson at all.
        var quick = FirstSteps()
        quick.talk()
        #expect(quick.step == nil)
    }

    @Test("A lamp without a sandbag falls sooner or later, and Viktor says so")
    func fallenLamp() throws {
        var fallen = 0, stood = 0
        for seed in UInt64(1) ... 6 where fallen == 0 || stood == 0 {
            let out = try Self.work("set.lamp", in: "reel1", seed: seed, for: 160) { act, day in
                // The last thing before the take: somebody borrows the bag.
                guard case .use = act, day.prompt?.id == "lamp.done", let i = day.world.choices.firstIndex(where: { $0.id == "tool.bag" && $0.isOn }) else { return }
                day.act(.choose(i))
            }
            let words = Wording.$rehearsed.withValue(.english) { "That is why every stand gets a sandbag. Every one. Every time." }
            let sheet = try #require(out.sheets.first), bag = try #require(sheet.parts.last)
            #expect(bag.share == 0 && sheet.score < 95)
            if out.lines.contains(words) { fallen += 1 } else { stood += 1 }
        }
        #expect(fallen > 0 && stood > 0, "It fell \(fallen) times and stood \(stood) times")
    }

    @Test("The lamp that somebody has set burns in the film as well")
    func lampInTheFilm() throws {
        let bench = try Self.openBench(), footage = try #require(Self.work("set.lamp", in: "reel1").day.kept)
        #expect(footage.jobs == [.lighting] && footage.angles.isEmpty)
        let story = Story.of("reel1"), film = FilmProject(story: story) { try? bench.content.manifest($0) }
        let work = try bench.call(footage.take.work(from: film.scenes[0])).assemble(footage, into: film.scenes[0], isForFilm: true)
        #expect(work.isLitByPlayer && work.state.lights.contains { $0.id == "key.player" && $0.isOn })
        #expect(!work.shots.isEmpty && !work.cuts.isEmpty)
    }

    @Test("Whatever happens on the set can be heard", arguments: FloorWorld.Noise.allCases)
    func sounds(_ noise: FloorWorld.Noise) {
        let audio = noise.audio(SoundKit()), peak = audio.left.reduce(Float(0)) { max($0, abs($1)) }, isWhole = audio.left.allSatisfy(\.isFinite)
        #expect(audio.left.count > 1500 && peak > 0.02 && peak <= 1.01, "\(audio.left.count) samples, peak \(peak)")
        #expect(isWhole)
    }

    @Test("The studio lives between two takes, and holds its breath under the red lamp")
    func studioLife() throws {
        var world = try Self.openBench().day("reel1", cast: "theo", seed: 7).world, life = StudioLife(seed: 7), heard: [StudioLife.Sound] = []
        for _ in 0 ..< 3600 { if let sound = life.step(1.0 / 30, world) { heard.append(sound) } }
        #expect((8 ... 30).contains(heard.count), "\(heard.count) in two minutes")
        let isFar = heard.allSatisfy { simd_distance(SIMD2($0.place.x, $0.place.z), world.place) > 6 }
        #expect(isFar)
        world.isRolling = true
        let silent = (0 ..< 3600).allSatisfy { _ in life.step(1.0 / 30, world) == nil }
        #expect(silent)
    }

    @Test("Nobody plays against their own face")
    func partners() {
        for scene in ScriptScene.onSet {
            for part in scene.marks.keys {
                for member in CastMember.all { #expect(scene.marks.keys.filter { $0 != part }.allSatisfy { SetDay.partner(in: scene, as: $0, cast: member.id) != member.id }) }
            }
        }
    }
}
