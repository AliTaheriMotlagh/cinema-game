import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A scene while it is being shot: who plays in it, who does what behind the camera, and how far a take has come. Every
/// task that has to do with a take stands on it. A player can have the place of anybody, and then everybody waits for them.
public struct SceneRun: Sendable {
    /// What somebody does in a take.
    public enum Duty: String, CaseIterable, Sendable { case camera, sound, slate, call, direct }

    public let film: SceneWork
    public let story: Story
    /// Who plays which part, by their names on the floor.
    public private(set) var parts: [String: String] = [:]
    /// Who has which duty today, by their names on the floor.
    public private(set) var duties: [Duty: String] = [.camera: "bruno", .sound: "leo", .slate: "mina", .call: "nora", .direct: "frank"]
    public private(set) var play: ScenePlay?
    /// How many times the camera has rolled.
    public private(set) var number = 0
    /// Takes of the shot in hand, as the slate counts them.
    public private(set) var takes = 0
    /// What somebody can say after the third take that was not good enough. Nobody is kept on the set until it works.
    var goHome: [FloorChoice] { number >= 3 ? [FloorChoice("keep", "Enough for today.", "Tomorrow it goes better")] : [] }
    /// Where everybody stands when the scene begins, with stand-ins.
    private(set) var opening: People = [:]
    /// Where everybody stands when they speak. That is the same, unless somebody comes from far away.
    private(set) var speaking: People = [:]
    /// The scene without the way there, for work that needs the faces where the words are said.
    private var gathered: ScriptScene?
    private(set) var tracking: Tracking?
    /// When the last take began: the moment after "Action!".
    private(set) var began = 0.0
    public private(set) var moment = Moment.ready
    private var booming: Booming
    /// What stands on the slate for this setup, when somebody counts them one by one.
    private var label: Int?
    /// Lamps that are not burning yet, and when the next one comes on.
    private var unlit: [FilmLight] = []
    private var spark = 0.0
    /// When whoever is not on their mark is sent there again.
    private var calls = 0.0

    public init(_ film: SceneWork, story: Story, player duty: Duty? = nil) {
        (self.film, self.story) = (film, story)
        if let duty { duties[duty] = FloorWorld.player }
        booming = Booming(duties[.sound] ?? "leo")
    }

    public var script: ScriptScene { gathered ?? film.script }
    public var angle: AutoCrew.Angle { tracking?.angle ?? .master }
    /// The number of the scene in its film.
    public var scene: Int { (story.scenes.firstIndex { $0.id == film.scene } ?? 0) + 1 }
    /// The number of the setup on the slate.
    public var shot: Int { label ?? (AutoCrew.Angle.allCases.firstIndex(of: angle) ?? 0) + 1 }
    public func who(_ duty: Duty) -> String { duties[duty] ?? "nora" }
    private func isPlayers(_ duty: Duty) -> Bool { who(duty) == FloorWorld.player }

    // MARK: Getting ready

    /// Somebody of the cast comes to the set and goes to their mark. A player goes there by themselves.
    mutating func bringOn(_ part: String, cast: String, as id: String, colour: String, _ world: inout FloorWorld) {
        guard let mark = script.mark(part, in: world.manifest) else { return }
        parts[part] = id
        if !world.inScene.contains(id) { world.inScene.append(id) }
        // Whoever begins on a chair needs no tape.
        if seat(part, world) == nil { world.tape.append(TapeMark("mark.\(part)", at: SIMD2(mark.position.x, mark.position.z), facing: mark.facing, colour: colour)) }
        guard id != FloorWorld.player else { return }
        // Whoever comes second waits a step beside the first.
        let corner = world.plan.corner, beside = SIMD2<Float>(cos(corner.facing), -sin(corner.facing)) * Float(parts.count - 1) * 0.8
        world.floor.add(id, cast: Act.face(of: cast, wearing: Staging.of(script.id).wears[part]), isFemale: CastMember.named(cast).isFemale, at: corner.place + beside, facing: corner.facing)
        world.floor.tell(id, wayTo(part, world))
    }

    /// The chair on which a part begins.
    func seat(_ part: String, _ world: FloorWorld) -> Seat? { script.mark(part, in: world.manifest).flatMap(world.seat) }

    /// How somebody comes to where the scene begins for them: onto their mark, or onto their chair.
    private func wayTo(_ part: String, pace: Float = 0.75, _ world: FloorWorld) -> [SetFloor.Order] {
        if let seat = seat(part, world) { return [.go(seat.front, pace: pace), .face(seat.facing), .sit(seat)] }
        guard let place = first(part, world) else { return [] }
        return [.go(place, pace: pace), .face(facing(part, world))]
    }

    /// Sits on their own chair already.
    func sits(_ id: String, as part: String, _ world: FloorWorld) -> Bool {
        guard let seat = seat(part, world), let there = world.floor[id], there.walker.posture == .sitting else { return false }
        return simd_distance(there.place, SIMD2(seat.place.x, seat.place.z)) < 0.3
    }

    /// Both parts for people of the company, while the player does something else.
    mutating func bringOnEverybody(but player: String, _ world: inout FloorWorld) {
        let colours = ["red", "blue", "yellow"]
        for (i, part) in script.marks.keys.sorted().enumerated() {
            bringOn(part, cast: SetDay.partner(in: script, as: part, cast: player), as: ScenePlay.actor(part), colour: colours[i % colours.count], &world)
        }
    }

    /// From one's own mark to that of the other one.
    private func facing(_ part: String, _ world: FloorWorld) -> Float {
        guard let mine = script.mark(part, in: world.manifest) else { return 0 }
        let other = script.marks.keys.first { $0 != part }.flatMap { script.mark($0, in: world.manifest) }
        guard let other, simd_distance(other.position, mine.position) > 0.3 else { return mine.facing }
        return Walker.angle(from: SIMD2(mine.position.x, mine.position.z), to: SIMD2(other.position.x, other.position.z))
    }

    /// The lamps for the scene come on one after another.
    mutating func lightScene(_ world: inout FloorWorld, after seconds: Double = 1.6, but dark: Set<String> = []) {
        unlit = film.state.lights.filter { lamp in !dark.contains(lamp.id) && !world.lamps.contains { $0.id == lamp.id && $0.isOn } }
        spark = world.time + seconds
        guard !unlit.isEmpty, let mark = script.mark(script.marks.keys.min() ?? "a", in: world.manifest) else { return }
        world.floor.command("viktor", [.look(.point(mark.position + SIMD3(0, 1.4, 0))), .gesture("gestic_presentation_left_01", 3)])
    }

    private mutating func lightUp(_ world: inout FloorWorld) {
        guard let lamp = unlit.first, world.time >= spark else { return }
        unlit.removeFirst()
        spark = world.time + 0.8
        world.light(lamp)
    }

    /// Everybody has read the page and knows where the scene begins.
    mutating func read(_ world: FloorWorld) {
        guard opening.isEmpty else { return }
        opening = Tracking.stages(of: script, in: world.manifest).first ?? [:]
        speaking = Tracking.stages(of: script.gathered(in: world.manifest), in: world.manifest).first ?? opening
    }

    /// Stand-ins wait where the words are said. Called before anybody comes to the set.
    mutating func gather(_ world: FloorWorld) { gathered = film.script.gathered(in: world.manifest) }

    /// A new place for the camera, and nothing in the picture that does not belong there.
    mutating func setUp(_ angle: AutoCrew.Angle, _ world: inout FloorWorld) {
        setUp(Tracking(angle, who: who(.camera), script: script, world: world, stock: film.state.camera), &world)
    }

    /// The same for a place that somebody has chosen with their own eyes. `number` is what stands on the slate.
    mutating func setUp(_ new: Tracking, number: Int? = nil, _ world: inout FloorWorld) {
        read(world)
        label = number
        world.laidAside = new.inTheWay(film.state.grip, script: script, world: world, stock: film.state.camera)
        world.shot = new.pictures(of: script, world: world, stock: film.state.camera).map { FilmFrame($0) }
        tracking = new
        takes = 0
    }

    /// The camera has been put on a dolly. Whoever has it turns its head, and somebody else moves it.
    mutating func ride() { tracking?.isOnRails = true }

    /// The camera stands where it is wanted, or nearly.
    func isFramed(_ world: FloorWorld) -> Bool { tracking?.isThere(world, stock: film.state.camera, people: opening) != false }

    /// Everybody of the company is on their mark and quiet, or as near to it as they get: whoever finds the camera on their mark
    /// plays from beside it.
    func isSet(_ world: FloorWorld) -> Bool {
        parts.allSatisfy { part, id in
            guard id != FloorWorld.player, let there = world.floor[id], let place = first(part, world) else { return true }
            if seat(part, world) != nil { return there.isIdle && sits(id, as: part, world) }
            let gap = simd_distance(there.place, place)
            return there.isIdle && (gap < 0.5 || gap < 1.2 && isTaken(place, from: id, world))
        }
    }

    /// On their mark or on their chair, and quiet.
    private func isInPlace(_ part: String, _ id: String, _ world: FloorWorld) -> Bool {
        guard let there = world.floor[id], there.walker.speed < 0.1, let place = first(part, world) else { return false }
        return seat(part, world) != nil ? sits(id, as: part, world) : simd_distance(there.place, place) < 0.35
    }

    /// Where a part stands when the scene begins.
    private func first(_ part: String, _ world: FloorWorld) -> SIMD2<Float>? { script.mark(part, in: world.manifest).map { SIMD2($0.position.x, $0.position.z) } }

    /// Something or somebody else stands there.
    private func isTaken(_ place: SIMD2<Float>, from id: String, _ world: FloorWorld) -> Bool {
        !world.isClear(place) || world.floor.people.contains { $0.id != id && simd_distance($0.place, place) < 0.46 }
    }

    /// Whoever stopped a step before their mark, because somebody was in the way, goes on when the way is free again.
    private mutating func callAgain(_ world: inout FloorWorld) {
        guard world.time >= calls else { return }
        calls = world.time + 3
        for (part, id) in parts.sorted(by: { $0.key < $1.key }) where id != FloorWorld.player {
            guard let there = world.floor[id], there.isIdle, let place = first(part, world) else { continue }
            if seat(part, world) != nil { if sits(id, as: part, world) { continue } } else if simd_distance(there.place, place) < 0.5 || isTaken(place, from: id, world) { continue }
            world.floor.command(id, wayTo(part, world))
        }
    }

    // MARK: One moment

    /// Bruno has the camera and Leo the pole, and both go where the scene goes, unless the player has one of them.
    mutating func step(_ dt: Float, _ world: inout FloorWorld, isWaiting: Bool) {
        lightUp(&world)
        if isWaiting { callAgain(&world) }
        var people: People = [:]
        // Before a take the camera waits for people who stand where they belong, and whoever is there already is seen as they are.
        if isWaiting { people = opening }
        for (part, id) in parts where !isWaiting || isInPlace(part, id, world) { people[part] = world.people[id] }
        if !isPlayers(.camera) {
            let ends = play == nil ? [:] : ends(world, people)
            // A copy, because the camera changes the world while it reads the run.
            let stock = film.state.camera
            var now = tracking
            now?.step(dt, &world, stock: stock, people: people, ends: ends)
            tracking = now
        }
        guard world.isRolling else { return }
        let isPlaying = play != nil
        world.clearFrame(but: Set([who(.camera), who(.sound)] + (isPlaying ? [] : [who(.slate)])), isWholeShot: !isPlaying)
        guard !isPlayers(.sound) else { return }
        booming.step(dt, &world, on: speaker(world))
    }

    /// Whoever speaks now, or has the next word.
    func speaker(_ world: FloorWorld) -> String {
        if let speaking = world.inScene.first(where: { world.floor.isSpeaking($0) }) { return speaking }
        return nextSpeaker ?? world.inScene.first ?? FloorWorld.player
    }

    /// Whoever has the next line in the script.
    var nextSpeaker: String? {
        guard let play else { return parts[script.beats.first?.part ?? "a"] }
        let next = script.beats.indices.first { i in
            guard i >= play.beat, case .line = script.beats[i].kind else { return false }
            return !(i == play.beat && play.isBeingSaid)
        }
        return next.flatMap { parts[script.beats[$0].part] }
    }

    /// Where people will stand when they have arrived, with their faces to each other.
    private func ends(_ world: FloorWorld, _ people: People) -> People {
        var places: [String: SIMD3<Float>] = [:]
        for (part, id) in parts {
            guard let there = world.floor[id], people[part] != nil, there.walker.speed > 0.3 else { continue }
            // A player with a stick goes where the scene wants them. Somebody with an order goes where that says.
            let wanted = id == FloorWorld.player ? play?.wantedAt.map { SIMD2($0.mark.position.x, $0.mark.position.z) } : nil
            guard let end = wanted ?? world.floor.destination(id), simd_distance(end, there.place) > 0.4 else { continue }
            places[part] = world.over(end)
        }
        guard !places.isEmpty else { return [:] }
        var out: People = [:]
        for (part, place) in places {
            let height = (people[part]?.headTop.y ?? 1.72) - (people[part].map { world.floor.ground.height(at: SIMD2($0.chest.x, $0.chest.z)) } ?? 0)
            let gaze = people.first { $0.key != part }.map { places[$0.key] ?? $0.value.chest }
            var way = gaze.map { SIMD3($0.x - place.x, 0, $0.z - place.z) } ?? SIMD3(0, 0, 1)
            if simd_length(way) < 0.1 { way = SIMD3(0, 0, 1) }
            out[part] = Landmarks(standing: min(1.95, max(1.5, height)), at: place, facing: simd_normalize(way))
        }
        return out
    }

    // MARK: A take

    /// How a set gets ready to roll. The words are the same everywhere, because everybody has to know what comes next.
    /// Where a player has one of the duties, everybody waits for them.
    mutating func roll(_ world: inout FloorWorld) {
        run(&world)
        let slate = isPlayers(.slate) ? nil : who(.slate)
        // What stands on the slate, each word behind its label.
        let writing = writing(shot: shot, take: takes), post = world.slatePost(), frames = world.frames(isWholeShot: true)
        var home = slate.flatMap { world.floor[$0]?.home } ?? (post.place, 0)
        // Her own place may be in the picture. Then she goes where it is not.
        if let slate, frames.contains(where: { world.sees(home.place, $0, margin: 0.05) }), let place = world.wayOut(from: post.place, frames, taken: world.floor.people.filter { $0.id != slate }.map(\.place)) {
            home = (place, Walker.angle(from: place, to: world.floor[world.inScene.first ?? ""]?.place ?? world.place))
            world.stoodAside.insert(slate)
        }
        var steps: [FloorWorld.Step] = []
        if let slate { steps += [.command(slate, [.go(post.place, pace: 0.95), .face(post.facing)]), .hold(slate, FloorWorld.slate(at: post.height, shift: post.shift, writing: writing))] }
        steps += word(.call, "quiet", "Quiet on set, please!", .determined) + [.bell(isLong: true), .work(false), .red(true), .wait(0.4)]
        steps += word(.call, "roll.sound", "Roll sound.") + word(.sound, "speed", "Speed.")
        steps += word(.call, "roll.camera", "Roll camera.") + word(.camera, "rolling", "Rolling.")
        if let slate {
            steps += [
                .settled(slate), .lamp(world.torch(on: post.place, height: post.height)), .line(slate, Self.announcement(scene: scene, shot: shot, take: takes)), .clap(slate), .wait(0.35), .out("hand.torch"),
                // Out by the shortest way. Nobody waits until she has sat down again.
                .command(slate, [.go(home.place, pace: 0.98), .face(home.facing)]), .wait(1.6),
            ]
        } else {
            // Whoever has the slate says it, claps, and is gone before the first word.
            steps += [.await("announce", Self.announcement(scene: scene, shot: shot, take: takes)), .await("slate", ""), .wait(1.9)]
        }
        steps += word(.direct, "action", "Action!", .warm)
        if let slate { steps.append(.hold(slate, nil)) }
        world.perform(steps + [.signal("action")])
    }

    /// The machines run, and the microphone goes up.
    private mutating func run(_ world: inout FloorWorld) {
        number += 1
        takes += 1
        play = nil
        world.isRolling = true
        world.floor.remembersFrom = world.time
        if !isPlayers(.sound) { booming.stand(&world, over: world.inScene.compactMap { world.people[$0]?.mouth }) }
    }

    /// The same in a hurry: nobody brings the slate, because it is clapped at the end.
    mutating func rollShort(_ world: inout FloorWorld) {
        moment = .rolling
        run(&world)
        let hush: [FloorWorld.Step] = [.bell(isLong: true), .work(false), .red(true), .wait(1)]
        world.perform(word(.call, "quiet", "Quiet on set, please!", .determined))
        world.perform(hush)
        world.perform(word(.sound, "speed", "Speed."))
        world.perform(word(.camera, "rolling", "Rolling."))
        world.perform([.wait(0.8)])
        world.perform(word(.direct, "action", "Action!", .warm))
        world.perform([.signal("action")])
    }

    /// The player has called the whole roll by themselves, and the last word is said. Now only the camera and the director are missing.
    mutating func rollCalled(_ world: inout FloorWorld) {
        moment = .rolling
        run(&world)
        world.perform([.wait(1.2)] + word(.camera, "rolling", "Rolling.") + [.wait(0.8)] + word(.direct, "action", "Action!", .warm) + [.signal("action")])
    }

    static func announcement(scene: Int, shot: Int, take: Int) -> String { say("Scene \(scene), shot \(shot), take \(take).") }

    /// The words on a slate.
    func writing(shot: Int, take: Int) -> [String] {
        let director = CrewMember.named(who(.direct))?.name ?? "", camera = CrewMember.named(who(.camera))?.name ?? ""
        return [story.title, "Scene".said, numeral(scene), "Shot|on a slate".said, numeral(shot), "Take|on a slate".said, numeral(take), "Director".said, director, "Camera".said, camera]
    }

    /// One of the words that everybody waits for: whoever has the duty says it, and a player says it with a press.
    private func word(_ duty: Duty, _ id: String, _ words: String, _ emotion: Emotion = .neutral) -> [FloorWorld.Step] {
        isPlayers(duty) ? [.await(id, words.said)] : [.line(who(duty), words.said, emotion)]
    }

    /// The first word may be said.
    mutating func start(_ world: inout FloorWorld, part: String? = nil, reading: Reading = Reading(), waits: [Int: Double] = [:]) {
        began = world.time
        play = ScenePlay(script, part: part, people: parts, reading: reading, waits: waits, at: world.time, place: world.place)
        for (part, id) in parts {
            let other = parts.first { $0.key != part }?.value
            if let other { world.floor.now(id, [.look(.actor(other))]) }
        }
    }

    /// What everybody did since the last "Action!", with a moment before it. It has to be asked for before the camera stops,
    /// because after that nobody remembers.
    func inTheCan(of cast: String, _ world: FloorWorld) -> ActedTake? {
        guard let play else { return nil }
        let names = Dictionary(uniqueKeysWithValues: parts.map { ($0.value, $0.key) })
        return ActedTake(scene: script, part: play.part, cast: cast, performance: world.take(names, from: began - ActedTake.handle, to: world.time), reading: play.reading, cues: play.cues, number: number)
    }

    /// The scene goes on for a moment.
    mutating func advance(_ dt: Float, _ world: inout FloorWorld) {
        // A copy, because the play changes the world while it reads the run.
        guard var now = play else { return }
        now.step(dt, &world)
        play = now
    }

    /// Changes the play in hand, as when a player chooses how to say a line.
    mutating func change(_ change: (inout ScenePlay) -> Void) {
        guard var now = play else { return }
        change(&now)
        play = now
    }

    // MARK: A take of the company

    /// How far a take has come in which the company plays, while the player has one of the jobs behind the camera.
    public enum Moment: Hashable, Sendable { case ready, rolling, playing, cutting }
    /// What has just begun or ended.
    enum Turn: Hashable, Sendable { case action, over, quiet }

    /// The roll is called for a take in which the company plays.
    mutating func rollForAll(_ world: inout FloorWorld) {
        moment = .rolling
        roll(&world)
    }

    /// A take of the company goes on for a moment, from the first word of the roll to the last bell. Where a player directs, it
    /// goes on until they say that it is over.
    mutating func pass(_ dt: Float, _ world: inout FloorWorld, reading: Reading = Reading(), waits: [Int: Double] = [:]) -> Turn? {
        switch moment {
        case .ready: return nil
        case .rolling:
            guard world.signals.contains("action") else { return nil }
            moment = .playing
            start(&world, reading: reading, waits: waits)
            return .action
        case .playing:
            advance(dt, &world)
            guard play?.state != .playing, !isPlayers(.direct) else { return nil }
            moment = .cutting
            cut(&world)
            callCut("Cut!", &world)
            return .over
        case .cutting:
            guard !world.isPerforming else { return nil }
            moment = .ready
            return .quiet
        }
    }

    /// A player who directs says the word.
    mutating func sayCut(_ world: inout FloorWorld) {
        guard moment == .playing else { return }
        moment = .cutting
        world.floor.now(FloorWorld.player, [.say("Cut!".said)])
        cut(&world)
        world.perform([.wait(0.5), .bell(isLong: false), .red(false), .work(true)])
    }

    /// Something has gone wrong in the middle of a take, and nobody waits for the last word of the scene.
    mutating func breakOff(_ world: inout FloorWorld, _ steps: [FloorWorld.Step]) {
        guard moment == .playing else { return }
        moment = .cutting
        cut(&world)
        world.perform(steps + [.bell(isLong: false), .red(false), .work(true)])
    }

    /// Leo's arms get tired, or he thinks of something else, and the microphone comes down into the picture.
    mutating func tire(_ isTired: Bool) { booming.isTired = isTired }

    /// The part with the most to say. Whoever has it is the face that a first setup is for.
    var talker: String {
        var count: [String: Int] = [:]
        for beat in script.beats { if case .line = beat.kind { count[beat.part, default: 0] += 1 } }
        return count.sorted { $0.key < $1.key }.max { $0.value < $1.value }?.key ?? "a"
    }

    /// Setups in the order in which a scene is usually covered from the side of one part.
    static func setups(_ part: String, isAlone: Bool) -> [AutoCrew.Angle] {
        if isAlone { return [.closeA, .master] }
        return part == "a" ? [.overA, .master, .closeA, .overB] : [.overB, .master, .closeB, .overA]
    }

    /// Everybody back to where the scene begins, while the camera may still roll.
    mutating func reset(_ world: inout FloorWorld) {
        play = nil
        for (part, id) in parts.sorted(by: { $0.key < $1.key }) {
            guard let mark = script.mark(part, in: world.manifest), id != FloorWorld.player else { continue }
            // The mask is on again.
            world.floor.change(id) { $0.cast = Act.face(of: CastMember.named($0.cast).id, wearing: Staging.of(script.id).wears[part]) }
            // With their eyes on the other one again, or on nothing.
            let way = facing(part, world), ahead = mark.position + SIMD3(sin(way) * 4, 1.5, cos(way) * 4)
            let gaze: ActorTrack.Gaze.Target = parts.first { $0.key != part }.map { .actor($0.value) } ?? .point(ahead)
            // Nobody gets up to sit down again.
            world.floor.command(id, (sits(id, as: part, world) ? [] : wayTo(part, pace: 0.85, world)) + [.look(gaze)])
        }
    }

    /// The camera stops. What it has seen may be forgotten now.
    mutating func cut(_ world: inout FloorWorld) {
        world.isRolling = false
        world.floor.remembersFrom = nil
        guard !isPlayers(.sound), world.boom != nil else { return }
        world.lower()
        world.floor.sendHome(who(.sound))
    }

    /// The end of a take: the bell says that everybody may breathe again.
    func callCut(_ word: String = "Cut!", _ world: inout FloorWorld) {
        world.perform(self.word(.direct, "cut", word) + [.bell(isLong: false), .red(false), .work(true)])
    }

    /// Everybody of the cast goes home, and what was put up for the scene is taken away again.
    func clear(_ world: inout FloorWorld) {
        for id in parts.values where id != FloorWorld.player { world.floor.remove(id) }
        world.lower()
        (world.tape, world.inScene) = ([], [])
        (world.laidAside, world.stoodAside, world.shot) = ([], [], [])
    }
}

extension ScriptScene {
    /// The scene as it stands where the words are said, without the way there. Somebody may come from far away, like a star from
    /// her car, and nobody sets a lamp or holds a microphone over a parking place. Every other scene stays as it is.
    public func gathered(in manifest: SetManifest) -> ScriptScene {
        let places = marks.keys.sorted().compactMap { mark($0, in: manifest) }.map { SIMD2($0.position.x, $0.position.z) }
        guard let first = places.first, places.contains(where: { simd_distance($0, first) > 7 }) else { return self }
        var near = self, spoken: Set<String> = []
        near.beats = []
        for beat in beats {
            if case let .walk(mark) = beat.kind, !spoken.contains(beat.part) {
                near.marks[beat.part] = mark
                continue
            }
            if case .line = beat.kind { spoken.insert(beat.part) }
            near.beats.append(beat)
        }
        return near
    }
}
