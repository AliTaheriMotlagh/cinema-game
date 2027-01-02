import CoreGraphics
import FilmScience
import Foundation
import Metal
import simd
import StageBench
import StageEngine
import StageModel
import StudioCore

/// A day on the set, played by a machine: who says what, what the director thinks, and pictures from behind the shoulder
/// and through the film camera.
enum Days {
    /// stageshot day SCENE FOLDER [--task set.act] [--part a] [--cast theo] [--skill 1] [--takes 1] [--every 3] [--from 0] [--seconds 240] [--seed 1] [--near call.]
    static func play(_ scene: String, to folder: String) throws {
        let bench = try StageBench(quality: .balanced), cast = option("cast") ?? "theo"
        var day = try bench.day(scene, cast: cast, seed: option("seed").flatMap(UInt64.init) ?? 1)
        var bot = FloorBot(task: option("task") ?? "set.act", skill: option("skill").flatMap(Double.init) ?? 1, part: option("part"), takes: option("takes").flatMap(Int.init) ?? 1)
        let every = option("every").flatMap(Double.init) ?? 3, longest = option("seconds").flatMap(Double.init) ?? 240
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        day.begin(isNew: true, name: "Sam")
        // --lamps: what burns for the scene, and what stands in its light.
        if CommandLine.arguments.contains("--lamps") {
            for lamp in day.world.lamps { print(String(format: "%@ %@ at %.2f %.2f %.2f along %.2f %.2f %.2f, %.0f cd, beam %.0f", lamp.id, lamp.fixture, lamp.position.x, lamp.position.y, lamp.position.z, lamp.direction.x, lamp.direction.y, lamp.direction.z, lamp.candela, lamp.beam), lamp.diffusion.rawValue) }
            for piece in day.film.state.grip { print(String(format: "%@ %@ at %.2f %.2f %.2f, %.2f x %.2f", piece.id, piece.kind.rawValue, piece.position.x, piece.position.y, piece.position.z, piece.width, piece.height)) }
        }
        var eye = Companion(behind: day.world.player?.walker.facing ?? 0), shot = option("from").flatMap(Double.init) ?? 0, metered = 0.0, title = "", prompt = "", last = Date(), work = 0.0, steps = 0, crowd: [String] = [], strays: [String: Double] = [:], near: [String] = []
        let dt: Float = 1.0 / 30, ceiling = Float(day.world.manifest.hall == nil ? 6 : 5)
        var began: Double?, hasPicked = false
        func note(_ text: String) { print(String(format: "%6.1f  ", day.world.time) + text) }
        while day.world.time < longest {
            last = Date()
            // --pick way.hour.night,way.light.below: what somebody touches on the desk of a scene, who then only stands and looks.
            var hands = bot.play(day, eye: SIMD2(eye.yaw, eye.pitch), dt: dt)
            if let picks = option("pick"), day.game is InsideGame {
                (hands.acts, hands.go, hands.turn, hands.wheel) = ([], .zero, .zero, 0)
                if began == nil { began = day.world.time }
                if !hasPicked, day.world.time > (began ?? 0) + 1 { hasPicked = true; for id in picks.split(separator: ",") { day.act(.pick(String(id))) } }
            }
            for act in hands.acts {
                // --undo ID: what is switched on is switched off again before the next press, as by somebody who forgets it.
                if case .use = act, let id = option("undo"), let i = day.world.choices.firstIndex(where: { $0.id == id && $0.isOn }) { day.act(.choose(i)) }
                note("[\(act)] \(day.prompt?.id ?? "") \(day.world.choices.map(\.id))".replacingOccurrences(of: "StudioCore.", with: ""))
                day.act(act)
            }
            eye.turn(hands.turn)
            let happened = day.step(dt, lead: .init(go: hands.go), yaw: eye.yaw, pitch: eye.pitch, turned: hands.wheel)
            work += Date().timeIntervalSince(last)
            steps += 1
            if let me = day.world.player, let neck = day.world.people[FloorWorld.player] { eye.follow(SIMD3(me.place.x, neck.chin.y - 0.08, me.place.y), velocity: me.walker.velocity, interest: day.partner.flatMap { day.world.people[$0]?.eyes }, isLed: day.world.bound != nil, dt: dt, ground: day.world.floor.ground, ceiling: ceiling, lamps: day.world.bulks) }
            var isOver = false
            for thing in happened {
                switch thing {
                case .footstep: break
                case let .look(yaw, pitch): (eye.yaw, eye.pitch) = (yaw, pitch)
                case let .speech(person, text, emotion, cue): note("\(person) (\(emotion.rawValue)\(cue.map { ", \($0)" } ?? "")): \(text)")
                case let .sheet(verdict): note("sheet " + describe(verdict))
                case let .verdict(verdict, _): note("VERDICT " + describe(verdict)); isOver = true
                default: note("· \(thing)")
                }
            }
            if day.world.title != title { title = day.world.title; note("title: \(title)") }
            // --eye: where the player stands and from where one sees them, once a second.
            if CommandLine.arguments.contains("--eye"), steps % 30 == 0, let me = day.world.player { note(String(format: "player at %.2f %.2f, eye at %.2f %.2f %.2f yaw %.2f pitch %.2f", me.place.x, me.place.y, eye.camera.position.x, eye.camera.position.y, eye.camera.position.z, eye.yaw, eye.pitch) + (day.world.goal.map { String(format: ", goal at %.2f %.2f", $0.place.x, $0.place.z) } ?? "") + ", tape " + day.world.tape.map { String(format: "%@ %.2f %.2f", $0.id, $0.place.x, $0.place.y) }.joined(separator: ", ") + ", people " + day.world.floor.people.map { String(format: "%@ %.2f %.2f", $0.id, $0.place.x, $0.place.y) }.joined(separator: ", ")) }
            // --around: what stands within three metres of the player's eye, once a second.
            if CommandLine.arguments.contains("--around"), steps % 30 == 0 {
                let from = eye.camera.position, picture = bench.frame(of: day, from: eye.camera)
                func far(_ at: SIMD3<Float>) -> Float { simd_distance(SIMD2(at.x, at.z), SIMD2(from.x, from.z)) }
                note(String(format: "eye at %.2f %.2f %.2f", from.x, from.y, from.z))
                for one in picture.state.grip where far(one.position) < 3 { note(String(format: "   cloth %@ %@ at %.2f %.2f %.2f, %.2f x %.2f", one.id, one.kind.rawValue, one.position.x, one.position.y, one.position.z, one.width, one.height)) }
                for one in picture.state.lights where far(one.position) < 3 { note(String(format: "   lamp %@ %@ at %.2f %.2f %.2f, %@ %.2f", one.id, one.fixture, one.position.x, one.position.y, one.position.z, one.diffusion.rawValue, one.diffusion.frameSize)) }
                for one in picture.dressing + picture.exhibits where far(one.position) < 3 { note(String(format: "   thing %@ %@ %@ at %.2f %.2f %.2f", one.id, one.item, one.model, one.position.x, one.position.y, one.position.z)) }
            }
            // --board: what lies on the desk of whoever walks about in the scene.
            if CommandLine.arguments.contains("--board"), steps % 30 == 0, let inside = day.game as? InsideGame, let living = day.world.living {
                let one = inside.board
                note(String(format: "%4.1f of %.1f s  %@  %@  ", living.time, living.length, one.changed.map { "\($0.rawValue).\(inside.version[$0])" }.joined(separator: " "), one.about ?? "-") + day.world.gauges.map { String(format: "%@ %.2f%@", String($0.id.prefix(4)), $0.value, $0.good == 0 ... 1 ? "" : $0.good.contains($0.value) ? "✓" : "✗") }.joined(separator: " ") + (one.isInPicture ? "  YOU ARE IN THE PICTURE" : ""))
            }
            if (day.prompt?.id ?? "") != prompt { prompt = day.prompt?.id ?? ""; if !prompt.isEmpty { note("prompt: \(prompt)") } }
            // --watch NAME: where somebody is, what they still have to do, and who and what is next to them.
            if let name = option("watch"), steps % 15 == 0, let who = day.world.floor[name] {
                var near = day.world.floor.people.filter { $0.id != name && simd_distance($0.place, who.place) < 0.7 }.map(\.id)
                near += (day.world.things + day.world.plan.equipment).filter { simd_distance(SIMD2($0.position.x, $0.position.z), who.place) < 0.8 }.map(\.item)
                near += day.world.lamps.filter { simd_distance(SIMD2($0.position.x, $0.position.z), who.place) < 0.8 }.map(\.id)
                if simd_distance(SIMD2(day.world.camera.position.x, day.world.camera.position.z), who.place) < 0.8 { near.append(String(format: "the film camera at %.2f %.2f", day.world.camera.position.x, day.world.camera.position.z)) }
                note(String(format: "%@ at %.2f %.2f, %.2f m/s, ", name, who.place.x, who.place.y, who.walker.speed) + "\(who.orders.prefix(2)), near \(near)".replacingOccurrences(of: "StudioCore.SetFloor.Order.", with: ""))
            }
            // --watch finder: what somebody sees who looks through a finder of their own.
            if option("watch") == "finder", steps % 45 == 0, let glass = day.world.finder {
                note(String(format: "finder at %.2f %.2f %.2f, yaw %.2f pitch %.2f, %.0f mm", glass.position.x, glass.position.y, glass.position.z, glass.yaw, glass.pitch, glass.focalLength))
                for (name, face) in day.world.people.sorted(by: { $0.key < $1.key }) where day.world.inScene.contains(name) {
                    guard let seen = face.framed(by: glass) else { note("   \(name) behind"); continue }
                    note(String(format: "   %@ at %.2f %.2f, %.2f high, turned %.2f", name, seen.eyes.x, seen.eyes.y, seen.headHeight, simd_dot(face.facing, simd_normalize(glass.position - face.eyes))))
                }
            }
            // Nobody of the crew may be in the film while a scene is played.
            if day.world.isRolling, day.game?.play != nil, steps % 6 == 0 {
                let seen = day.world.intruders
                for name in seen { strays[name, default: 0] += 0.2 }
                if seen != crowd {
                    crowd = seen
                    let eye = day.world.camera, places = seen.compactMap { name in day.world.floor[name].map { String(format: "%@ %.1f %.1f", name, $0.place.x, $0.place.y) } }
                    note(String(format: "IN THE PICTURE: %@ of the camera at %.1f %.1f, %.0f° to the right of the back wall, %.0f mm", places.description, eye.position.x, eye.position.z, -eye.yaw * 180 / .pi, eye.focalLength))
                }
            } else if !day.world.isRolling { crowd = [] }
            if day.world.time >= metered {
                metered = day.world.time + 0.5
                _ = try bench.photograph(day, from: nil, width: 192)
                day.change { $0.meters = bench.renderer.meters }
            }
            if every > 0, day.world.time >= shot {
                shot = day.world.time + every
                let stamp = String(format: "%05.1f", day.world.time)
                try write(bench.photograph(day, from: day.world.isInFinder ? nil : eye.camera, monitor: FrameWindow(origin: SIMD2(0.72, 0.03), size: SIMD2(0.26, 0.26 * 1.85 * 9 / 16)), width: 1000, warmUp: 12), to: "\(folder)/\(scene)-\(stamp)-eye.jpg")
                try write(bench.photograph(day, from: nil, width: 800, warmUp: 6), to: "\(folder)/\(scene)-\(stamp)-film.jpg")
                // --hands NAME: somebody's hands from near by, from the front and from behind.
                if let name = option("hands"), let body = day.world.people[name], let who = day.world.floor[name] {
                    let middle: SIMD3<Float> = (body.leftHand + body.rightHand) * 0.5
                    let sides: [Float] = [0.6, 2.6]
                    for (i, side) in sides.enumerated() {
                        let angle: Float = who.walker.facing + side
                        var camera = CameraState(focalLength: 50, aspect: .wide)
                        camera.position = middle + SIMD3<Float>(sin(angle) * 0.95, 0.16, cos(angle) * 0.95)
                        camera.aim(at: middle)
                        let picture = try bench.photograph(day, from: camera, width: 1000, warmUp: 12)
                        try write(picture, to: "\(folder)/\(scene)-\(stamp)-hands\(i + 1).jpg")
                    }
                }
            }
            // --near call.: every thing whose name begins like that, once, from an arm's length.
            if let start = option("near"), day.world.time > 1, near.isEmpty {
                for thing in day.world.things where thing.id.hasPrefix(start) {
                    var camera = CameraState(focalLength: 35, aspect: .wide)
                    let middle: SIMD3<Float> = thing.position + SIMD3<Float>(0, 0.06, 0)
                    let away: SIMD2<Float> = SIMD2(day.world.plan.camera.x, day.world.plan.camera.z) - SIMD2(middle.x, middle.z)
                    let way: SIMD2<Float> = simd_length(away) > 0.01 ? simd_normalize(away) : SIMD2(0, 1)
                    camera.position = middle + SIMD3<Float>(way.x * 1.1, 0.5, way.y * 1.1)
                    camera.aim(at: middle)
                    try write(bench.photograph(day, from: camera, width: 900, warmUp: 12), to: "\(folder)/\(scene)-near-\(thing.id).jpg")
                    note(String(format: "%@ (%@) at %.2f %.2f %.2f", thing.id, thing.model, thing.position.x, thing.position.y, thing.position.z))
                    near.append(thing.id)
                }
            }
            if isOver { break }
        }
        if !day.world.time.isLess(than: longest) { note("NOT FINISHED") }
        // --dailies: the scene that was directed, cut together from its own pictures; one picture for every cut and one between.
        if CommandLine.arguments.contains("--dailies"), let footage = day.kept {
            let work = try bench.call(footage.take.work(from: day.film)).assemble(footage, into: day.film, isForFilm: CommandLine.arguments.contains("--film"))
            print("dailies: " + footage.angles.map(\.rawValue).joined(separator: ", ") + String(format: ", %.1f s", work.length))
            for (i, cut) in work.cuts.enumerated() {
                let end = i + 1 < work.cuts.count ? work.cuts[i + 1].time : work.range.upperBound
                print(String(format: "  %5.1f  %@", cut.time, work.shot(cut.shot)?.angle?.rawValue ?? cut.shot))
                for share in [0.25, 0.8] {
                    let time = cut.time + (end - cut.time) * share
                    if let image = try bench.frame(work, at: time, width: 640) { try write(image, to: "\(folder)/cut-\(String(format: "%05.1f", time)).jpg") }
                }
            }
        }
        print("strays: " + strays.sorted { $0.key < $1.key }.map { String(format: "%@ %.1f s", $0.key, $0.value) }.joined(separator: ", "))
        print(String(format: "%@: %.3f ms for a moment of the day", scene, work / Double(max(steps, 1)) * 1000))
    }

    /// stageshot cost SCENE [--task set.boom] [--at 40,55] [--size 2560x1520] [--lines 495] [--frames 90]: what a picture of the day costs the graphics,
    /// with the monitor of the film camera and without it, as an app would draw it. With --passes yes also what each pass of it costs, and
    /// with --pictures FOLDER what it looks like then, to see whether something cheaper looks the same.
    static func cost(_ scene: String) throws {
        let bench = try StageBench(quality: .fine), renderer = bench.renderer
        renderer.quality.maxHeight = option("lines").flatMap(Int.init) ?? 495
        if option("passes") != nil { renderer.clock = PassClock(renderer.device) }
        let size = (option("size") ?? "2560x1520").split(separator: "x").compactMap { Int($0) }, frames = option("frames").flatMap(Int.init) ?? 90
        let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: size[0], height: size[1], mipmapped: false)
        shape.usage = [.renderTarget, .shaderRead]
        shape.storageMode = .private
        guard let target = renderer.device.makeTexture(descriptor: shape) else { return }
        var day = try bench.day(scene, cast: option("cast") ?? "theo", seed: 1), bot = FloorBot(task: option("task") ?? "set.boom", skill: 1, part: nil, takes: 1)
        day.begin(isNew: true, name: "Sam")
        var eye = Companion(behind: day.world.player?.walker.facing ?? 0), moments = (option("at") ?? "40,55").split(separator: ",").compactMap { Double($0) }
        let ceiling = Float(day.world.manifest.hall == nil ? 6 : 5)
        func live(_ dt: Float) {
            let hands = bot.play(day, eye: SIMD2(eye.yaw, eye.pitch), dt: dt)
            for act in hands.acts { day.act(act) }
            eye.turn(hands.turn)
            for case let .look(yaw, pitch) in day.step(dt, lead: .init(go: hands.go), yaw: eye.yaw, pitch: eye.pitch, turned: hands.wheel) { (eye.yaw, eye.pitch) = (yaw, pitch) }
            guard let me = day.world.player, let body = day.world.people[FloorWorld.player] else { return }
            let neck = SIMD3<Float>(me.place.x, body.chin.y - 0.08, me.place.y), interest = day.partner.flatMap { day.world.people[$0]?.eyes }
            eye.follow(neck, velocity: me.walker.velocity, interest: interest, isLed: day.world.bound != nil, dt: dt, ground: day.world.floor.ground, ceiling: ceiling, lamps: day.world.bulks)
        }
        while let at = moments.first {
            moments.removeFirst()
            while day.world.time < at { live(1 / 30) }
            if let folder = option("pictures") {
                try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
                try write(bench.photograph(day, from: eye.camera, width: 960, warmUp: 60), to: "\(folder)/\(scene)-\(Int(at)).png")
            }
            for hasMonitor in [true, false] {
                var before = day, sum = 0.0, most = 0.0, eyes = eye
                var laps: [String: (corners: Double, points: Double)] = [:]
                for i in 0 ..< frames + 20 {
                    live(1 / 60)
                    var frame = bench.frame(of: day, from: day.world.isInFinder ? nil : eye.camera, monitor: FrameWindow(origin: SIMD2(0.72, 0.03), size: SIMD2(0.26, 0.246)))
                    frame.isCut = i == 0
                    if !hasMonitor { frame.feed = nil }
                    try renderer.draw(frame, to: target)
                    renderer.waitUntilIdle()
                    if i >= 20 { sum += renderer.gpuTime; most = max(most, renderer.gpuTime) }
                    for lap in renderer.clock?.laps() ?? [] where i >= 20 {
                        // All shadows and all faces of the reflection are one thing each.
                        let name = String(lap.name.split(separator: " ").first ?? "")
                        laps[name, default: (0, 0)].corners += lap.corners
                        laps[name, default: (0, 0)].points += lap.points
                    }
                    day.change { $0.meters = renderer.meters }
                }
                // Both ways see the same moment.
                if hasMonitor { swap(&day, &before); swap(&eye, &eyes) }
                print(String(format: "%@ at %.0f s, %@: %.1f ms a picture, %.1f at most", scene, at, hasMonitor ? "with the monitor" : "without it", sum / Double(frames) * 1000, most * 1000))
                for (name, lap) in laps.sorted(by: { $0.value.corners + $0.value.points > $1.value.corners + $1.value.points }).prefix(16) {
                    print(String(format: "    %6.2f ms  %@ (%.2f for the corners)", (lap.corners + lap.points) / Double(frames) * 1000, name, lap.corners / Double(frames) * 1000))
                }
                if !hasMonitor { for lamp in renderer.clock?.lamps ?? [] { print("    lamp", lamp) } }
            }
        }
    }

    /// stageshot eyes FOLDER [--cast walter] [--look ember] [--width 960]: both pictures of every round of the eye test, under the
    /// name of what is different in them. What the game says about it has to be seen.
    static func eyes(to folder: String) throws {
        let bench = try StageBench(quality: .balanced), manifest = try bench.content.manifest(BlindTest.place.set)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        var state = BlindTest.stage(cast: option("cast") ?? "walter", in: manifest)
        let poses = try bench.poses(state.actors), people = try bench.people(state.actors, poses: poses)
        BlindTest.prepare(&state, people: people, manifest: manifest)
        let test = BlindTest(CameraPackage(state.camera, look: option("look") ?? "ember"), seed: 1, count: 6), width = option("width").flatMap(Int.init) ?? 960
        for round in test.rounds {
            for (name, package) in [("1", round.first), ("2", round.second)] {
                var setup = Setup(state: state, grade: Grade(look: package.look, lookStrength: 0.8))
                setup.camera = package.load(state.camera, isLit: true)
                let e = setup.camera.exposure
                print(round.answer, name, String(format: "%.0f mm T%.1f EI%.0f ND%.1f", setup.camera.focalLength, e.tStop, e.exposureIndex, e.neutralDensity))
                try write(bench.photograph(setup, people: people, poses: poses, width: width, samples: option("samples").flatMap(Int.init) ?? 1, hidesGear: true), to: "\(folder)/\(round.answer.rawValue)-\(name).jpg")
            }
        }
    }

    /// stageshot scenes FOLDER [--only reel1] [--pick 0] [--from x,y,z --to x,y,z]: the photographs on the board, taken on every set while it is at work.
    /// Without a pick there are several to choose from, and with a place of one's own there is that one.
    static func scenes(to folder: String) throws {
        let bench = try StageBench(quality: .master)
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for scene in ScriptScene.onSet where option("only") == nil || option("only") == scene.id {
            var day = try bench.day(scene.id, cast: "theo", seed: 1), bot = FloorBot(task: "set.boom", skill: 1, part: nil, takes: 1), rolled: Double?
            day.begin(isNew: false, name: "Sam")
            var eye = Companion(behind: day.world.player?.walker.facing ?? 0), metered = 0.0
            let dt: Float = 1.0 / 30, wait = option("wait").flatMap(Double.init) ?? 4.5
            while day.world.time < 200 {
                let hands = bot.play(day, eye: SIMD2(eye.yaw, eye.pitch), dt: dt)
                for act in hands.acts { day.act(act) }
                eye.turn(hands.turn)
                for case let .look(yaw, pitch) in day.step(dt, lead: .init(go: hands.go), yaw: eye.yaw, pitch: eye.pitch, turned: hands.wheel) { (eye.yaw, eye.pitch) = (yaw, pitch) }
                if let me = day.world.player, let neck = day.world.people[FloorWorld.player] { eye.follow(SIMD3(me.place.x, neck.chin.y - 0.08, me.place.y), velocity: me.walker.velocity, dt: dt, ground: day.world.floor.ground, ceiling: 5, lamps: day.world.bulks) }
                if day.world.time >= metered {
                    metered = day.world.time + 0.5
                    _ = try bench.photograph(day, from: nil, width: 192)
                    day.change { $0.meters = bench.renderer.meters }
                }
                if day.world.isRolling, rolled == nil { rolled = day.world.time }
                if let rolled, day.world.time > rolled + wait { break }
            }
            let film = day.world.camera, heads = day.world.inScene.compactMap { day.world.people[$0]?.eyes }
            guard !heads.isEmpty else { continue }
            let faces: SIMD3<Float> = heads.reduce(SIMD3<Float>.zero, +) / Float(heads.count)
            var ahead: SIMD3<Float> = faces - film.position
            ahead.y = 0
            ahead = simd_normalize(ahead)
            let across = SIMD3<Float>(-ahead.z, 0, ahead.x)
            // Behind the camera, on either side of it, low and high.
            let places: [SIMD3<Float>] = [SIMD3(-1.5, 1.7, 2.3), SIMD3(1.5, 1.7, 2.3), SIMD3(-2.3, 2.3, 1.7), SIMD3(2.3, 2.3, 1.7), SIMD3(-0.6, 2.4, 3.2), SIMD3(0.6, 2.4, 3.2)]
            var spots: [SIMD3<Float>] = places.map { place in
                let at: SIMD3<Float> = film.position + across * place.x - ahead * place.z
                return SIMD3(at.x, place.y, at.z)
            }
            // From the hall, where the fourth wall would be.
            if let hall = day.world.manifest.hall {
                let sides: [Float] = [-1.8, 0, 1.8]
                for side in sides { spots.append(SIMD3((hall.roomLow.x + hall.roomHigh.x) / 2 + side, 2.1, hall.roomHigh.z + 1.1)) }
            }
            func place(_ name: String) -> SIMD3<Float>? {
                let numbers = option(name)?.split(separator: ",").compactMap { Float($0) } ?? []
                return numbers.count == 3 ? SIMD3(numbers[0], numbers[1], numbers[2]) : nil
            }
            if let own = place("from") { spots = [own] }
            for (i, spot) in spots.enumerated() where option("pick") == nil || option("pick") == "\(i)" {
                var view = CameraState(focalLength: 24, aspect: .television)
                view.position = spot
                let middle: SIMD3<Float> = faces * 0.62 + film.position * 0.38
                view.aim(at: place("to") ?? SIMD3(middle.x, 1.35, middle.z))
                view.focusDistance = Double(simd_distance(view.position, faces))
                var frame = bench.frame(of: day, from: view)
                frame.clearance = 0.4
                let picture = try bench.renderer.still(frame, width: 960, height: 540, samples: 4, warmUp: 48)
                try write(picture, to: option("pick") == nil ? "\(folder)/\(scene.id)-\(i).jpg" : "\(folder)/\(scene.id).jpg")
            }
            print("\(scene.id): at \(day.world.time) s")
        }
    }

    static func describe(_ verdict: FloorVerdict) -> String {
        "\(verdict.score) by \(verdict.by): \(verdict.remark)\n" + verdict.parts.map { "          \($0.name) \(String(format: "%.2f", $0.share)) \($0.note)" }.joined(separator: "\n")
    }
}
