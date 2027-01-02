import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A day on a set for one player: a crew at work, somebody to talk to at every corner, and a task whenever they want one.
/// It takes hands in and gives back what happened. Pictures and sound are made elsewhere.
public struct SetDay: Sendable {
    public private(set) var world: FloorWorld
    /// The scene that is shot today: its lamps, its camera and its two people.
    public let film: SceneWork
    public let story: Story
    /// Whose body the player has.
    public let cast: String
    public private(set) var game: (any FloorGame)?
    /// What came of the last task and can go into a film: a take, or a whole scene.
    public private(set) var kept: FloorPrint?
    /// What is left of a scene that somebody has changed from inside.
    public private(set) var souvenir: Keepsake?
    /// Whom the player is talking to.
    public private(set) var talk: String?
    /// Whom they are walking over to for that.
    private var meets: String?
    public private(set) var prompt: FloorPrompt?
    /// The scene for whoever wants to walk into it. It takes a moment to shoot it from every side, so somebody may do that before.
    public var inside: InsideScene?
    fileprivate var scene: InsideScene { inside ?? InsideScene(film: film, story: story, manifest: world.manifest, call: CrewCall(troupe: world.floor.troupe, manifest: world.manifest)) }
    /// Where small things can lie on this set. It takes a moment to measure, so somebody does that before.
    public var surfaces: Surfaces?
    /// Whoever comes for the first time is shown round.
    private var isNew = false
    private var isGreeted = false
    private var due = 0.0
    private var tips: [String: Int] = [:]
    private var sulk = 0.0

    public init(film: SceneWork, story: Story, cast: String, manifest: SetManifest, ground: Ground, troupe: Troupe, seed: UInt64 = 1) {
        var film = film
        if let hall = manifest.hall {
            let faces = film.state.actors.map { $0.position + SIMD3(0, 1.55, 0) }
            film.state.grip = film.state.grip.map { Self.inside($0, hall) }
            film.state.lights = film.state.lights.map { Self.hung($0, hall, on: faces) }
        }
        self.film = film
        self.story = story
        self.cast = cast
        // A mark so near to a wall or a car that nobody can stand on it moves to where they can. A chair stays where it is.
        var manifest = manifest
        for i in manifest.marks.indices where manifest.marks[i].posture == .stand {
            let mark = SIMD2(manifest.marks[i].position.x, manifest.marks[i].position.z), free = ground.nearest(mark)
            if simd_distance(mark, free) > 0.02 { manifest.marks[i].position = SIMD3(free.x, manifest.marks[i].position.y, free.y) }
        }
        let plan = FloorPlan(manifest)
        var floor = SetFloor(ground: ground, troupe: troupe)
        for member in CrewMember.all {
            guard let post = plan.posts[member.id] else { continue }
            floor.add(member.id, cast: member.id, isFemale: member.isFemale, at: post.place, facing: post.facing, habits: member.habits, manner: member.manner)
        }
        floor.add(FloorWorld.player, cast: cast, isFemale: CastMember.named(cast).isFemale, at: plan.door.place, facing: plan.door.facing)
        world = FloorWorld(manifest: manifest, plan: plan, floor: floor, seed: seed)
        world.camera = film.state.camera
        world.camera.position = plan.camera
        world.camera.aim(at: SIMD3(0, 1.3, -1))
        // The lamps for the scene are up, but nobody has switched them on.
        world.lamps = film.state.lights.map {
            var lamp = $0
            lamp.isOn = false
            return lamp
        }
        world.pose()
    }

    /// A board that belongs into the room keeps clear of its walls and of what hangs on them. The film never sees it, but whoever
    /// walks about there does.
    static func inside(_ piece: GripPiece, _ hall: SetManifest.Hall) -> GripPiece {
        guard piece.position.z < hall.roomHigh.z else { return piece }
        let right = simd_abs(piece.orientation.act(SIMD3(piece.width / 2, 0, 0))), up = simd_abs(piece.orientation.act(SIMD3(0, piece.height / 2, 0)))
        let half: SIMD3<Float> = right + up + SIMD3(0.16, 0.04, 0.16), low: SIMD3<Float> = hall.roomLow + half, high: SIMD3<Float> = hall.roomHigh - half
        var out = piece
        for axis in 0 ..< 3 { out.position[axis] = low[axis] > high[axis] ? (low[axis] + high[axis]) / 2 : min(max(piece.position[axis], low[axis]), high[axis]) }
        return out
    }

    /// A lamp fits under the ceiling and between the walls with its housing and all, and gives the faces the light that it gave
    /// them on paper. The largest of them would fill the whole room, so a softbox stands in for it.
    static func hung(_ lamp: FilmLight, _ hall: SetManifest.Hall, on faces: [SIMD3<Float>]) -> FilmLight {
        let from = lamp.position
        guard all(from .> hall.roomLow), all(from .< hall.roomHigh) else { return lamp }
        var out = lamp
        if lamp.fixture == "book" { out.fixture = "softbox" }
        let isSoft = out.fixture == "softbox", radius: Float = isSoft ? 0.6 : max(0.13, Float(max(lamp.kind.width, lamp.kind.height)) * 0.62), depth: Float = isSoft ? 0.84 : 0.3, along = lamp.direction
        let none = SIMD3<Float>.zero, share: SIMD3<Float> = 1 - along * along, across: SIMD3<Float> = simd_max(share, none).squareRoot(), face: SIMD3<Float> = across * radius + 0.05
        // The housing lies behind the glass.
        let low: SIMD3<Float> = hall.roomLow + face + simd_max(along, none) * depth, high: SIMD3<Float> = hall.roomHigh - face - simd_max(-along, none) * depth
        for axis in 0 ..< 3 where low[axis] < high[axis] { out.position[axis] = min(max(from[axis], low[axis]), high[axis]) }
        // Aimed at whom it was aimed at, and as bright on them.
        let middle = faces.isEmpty ? from + along * 2 : faces.reduce(none, +) / Float(faces.count), far = max(0.8, simd_dot(middle - from, along)), target = from + along * far
        out.aim(at: target)
        out.isOn = true
        var old = lamp
        old.isOn = true
        let now = out.illuminance(at: Double(simd_distance(out.position, target)))
        if now > 1e-6 { out.dimmer = min(1, max(0.01, out.dimmer * old.illuminance(at: Double(far)) / now)) }
        out.isOn = lamp.isOn
        return out
    }

    /// The middle of the scene: what is measured, is measured round here.
    public var heart: SIMD2<Float> { MatchGame.heart(film, world) }

    /// Everybody whose body is needed on this set, whichever part the player takes, and when they walk into the scene.
    public static func bodies(for scene: ScriptScene, cast: String) -> [String] {
        let parts = scene.marks.keys.sorted().map { partner(in: scene, as: $0, cast: cast) }
        return Array(company(of: scene).union(CrewMember.all.map(\.id) + [cast] + parts + [double(for: cast, in: scene)].compactMap(\.self))).sorted()
    }

    /// Everybody whom one sees in the scene, with those who have no words.
    static func company(of scene: ScriptScene) -> Set<String> { Set((ScriptScene.defaultCast[scene.id] ?? [:]).values).union(Staging.of(scene.id).extras.map(\.cast)) }

    /// Nobody meets themselves. Whoever walks into a scene in which their own body plays gets another one for as long as that takes.
    static func double(for cast: String, in scene: ScriptScene) -> String? {
        let company = company(of: scene), isFemale = CastMember.named(cast).isFemale
        return company.contains(cast) ? CastMember.all.first { $0.isFemale == isFemale && !company.contains($0.id) }?.id : nil
    }

    /// Who plays a part when the player plays another one: whoever was cast for it, unless that is the player.
    public static func partner(in scene: ScriptScene, as part: String, cast: String) -> String {
        let usual = ScriptScene.defaultCast[scene.id]?[part] ?? "ines"
        guard usual == cast else { return usual }
        let isFemale = CastMember.named(usual).isFemale
        return CastMember.all.first { $0.isFemale == isFemale && $0.id != cast }?.id ?? usual
    }

    /// The first moments: the player comes in, and whoever keeps the time comes to meet them.
    public mutating func begin(isNew: Bool, name: String) {
        self.isNew = isNew
        let door = world.plan.door, inside = world.floor.ground.nearest(door.place + SIMD2(sin(door.facing), cos(door.facing)) * world.plan.entry)
        world.floor.command(FloorWorld.player, [.go(inside, pace: 0.8)])
        let from = world.floor["nora"]?.place ?? inside, gap = inside - from
        guard simd_length(gap) > 1.6 else { return }
        let beside = world.floor.ground.nearest(inside - simd_normalize(gap) * 1.3)
        world.floor.now(FloorWorld.player, [.look(.actor("nora"))])
        world.perform([
            .command("nora", [.look(.actor(FloorWorld.player)), .go(beside, pace: 0.95), .face(Walker.angle(from: beside, to: inside))]), .settled("nora"),
            .line("nora", isNew ? say("You must be \(name). I am Nora. I keep the time here.") : "There you are. We are lit in five minutes.".said, .warm),
            .line("nora", isNew ? "Have a look round, and talk to whoever you like. Everybody here needs a pair of hands.".said : "Frank is at the monitor, if you want to play.".said, .warm),
            .signal("welcome"),
        ])
    }

    /// Straight to work: the player stands in front of whoever has the job for them, and it begins.
    public mutating func begin(with id: String) {
        guard let task = FloorTask.named(id), Self.isReady(id), let there = world.floor[task.giver] else { return }
        let place = DirectGame.front(of: task.giver, world) ?? there.place, way = Walker.angle(from: place, to: there.place)
        world.floor.put(FloorWorld.player, at: place, facing: way)
        world.floor.now(FloorWorld.player, [.look(.actor(task.giver))])
        world.floor.command(task.giver, [.look(.actor(FloorWorld.player)), .face(way + .pi)])
        isGreeted = true
        world.pose()
        start(id)
    }

    /// What somebody says in the scene that is played round the player. In a silent film it is what its card says.
    public var overheard: (part: String, words: String)? { world.living?.lines.last.map { ($0.part, film.page == nil ? $0.line.text.said : $0.line.text) } }

    /// Whom the player is dealing with, for an eye that wants to see both.
    public var partner: String? {
        if let talk { return talk }
        if let interest = game?.interest(world), world.floor[interest] != nil { return interest }
        return world.isPerforming && game == nil && world.distance(to: "nora") < 3 && !isGreeted ? "nora" : nil
    }

    // MARK: Hands

    public mutating func act(_ act: FloorAct) {
        if let talk, case let .choose(i) = act { answer(i, talk); return }
        if game?.act(act, on: prompt, &world) == true { finishIfOver(); return }
        switch act {
        case .use: if let prompt { use(prompt) }
        case let .talk(person): meet(person)
        case let .gesture(motion): wave(motion)
        case let .walk(place): walk(to: place)
        case .finder: if canLook { world.isInFinder.toggle() }
        case .leave: if talk != nil { closeTalk() } else if world.isInFinder, canLook { world.isInFinder = false }
        case .choose, .lookAway, .speak, .pick: break
        }
    }

    /// Speaks to somebody at once when they are near enough, and otherwise as soon as one is there.
    private mutating func meet(_ person: String) {
        guard let there = world.floor[person], person != FloorWorld.player, person != talk, !world.isInFinder, game?.isBusy != true, world.player?.walker.isBusy == false else { return }
        if talk != nil { closeTalk() }
        guard world.distance(to: person) >= Self.earshot else { openTalk(person); return }
        let gap = world.place - there.place
        walk(to: there.place + gap / simd_length(gap) * 1.15)
        meets = person
    }

    /// From how far away one speaks to somebody.
    private static let earshot: Float = 1.9

    private mutating func walk(to place: SIMD2<Float>) {
        guard world.player?.walker.isBusy == false else { return }
        meets = nil
        if talk != nil { closeTalk() }
        world.floor.command(FloorWorld.player, [.go(world.floor.ground.nearest(place), pace: 0.95)])
    }

    private mutating func wave(_ motion: String) {
        guard let me = world.player, !me.walker.isBusy else { return }
        let length = min(world.floor.troupe.library.duration((me.isFemale ? "f_" : "m_") + motion), 6)
        guard length > 0.2 else { return }
        world.floor.now(FloorWorld.player, [.gesture(motion, length)])
        // Whoever is waved at waves back.
        guard motion == "wave_01", !world.isRolling, let near = nearest(within: 5) else { return }
        world.floor.command(near, [.look(.actor(FloorWorld.player)), .wait(0.7), .gesture("wave_01", 2.2), .wait(2)])
    }

    private func nearest(within reach: Float) -> String? {
        world.floor.people.filter { $0.id != FloorWorld.player && world.distance(to: $0.id) < reach }.min { world.distance(to: $0.id) < world.distance(to: $1.id) }?.id
    }

    private mutating func use(_ prompt: FloorPrompt) {
        let (kind, id) = Self.split(prompt.id)
        switch kind {
        case "talk": openTalk(id)
        case "sit":
            guard let seat = world.plan.seats.first(where: { $0.id == id }) else { return }
            world.floor.command(FloorWorld.player, [.go(seat.front, pace: 0.7), .face(seat.facing), .sit(seat)])
        case "stand": world.floor.command(FloorWorld.player, [.stand])
        case "finder": world.isInFinder.toggle()
        case "breaker":
            world.isWorkLit.toggle()
            world.noise(.breaker, at: world.plan.power)
        case "bell": ring()
        case "say": world.give(id)
        default: world.happenings.append(.request(kind))
        }
    }

    static func split(_ id: String) -> (kind: String, rest: String) {
        let parts = id.split(separator: ".", maxSplits: 1).map(String.init)
        return (parts.first ?? id, parts.count > 1 ? parts[1] : "")
    }

    /// Nobody rings that bell but Nora.
    private mutating func ring() {
        world.noise(.bell, at: world.plan.bell)
        guard world.time > sulk else { return }
        sulk = world.time + 40
        world.perform([.wait(1.6), .line("leo", "Speed?".said, .suspicious), .line("nora", "Who was that? Nobody rings that bell but me.".said, .angry), .bell(isLong: false)])
    }

    // MARK: Talking

    private mutating func openTalk(_ id: String) {
        guard let there = world.floor[id] else { return }
        (talk, meets) = (id, nil)
        world.stopPerforming()
        let me = world.place, angle = Walker.angle(from: there.place, to: me)
        world.floor.command(FloorWorld.player, [.look(.actor(id)), .face(Walker.angle(from: me, to: there.place))])
        let words = CrewMember.named(id)?.greetings ?? ["Shall we run the lines?"]
        let hello = world.pick(words).said
        world.floor.command(id, [.look(.actor(FloorWorld.player)), .face(angle), .say(hello, .warm)])
        offer(id)
    }

    private mutating func offer(_ id: String) {
        var all: [FloorChoice] = []
        if game == nil || game is InsideGame { all += FloorTask.tasks(of: id).filter { Self.isReady($0.id) && $0.id != game?.task.id }.map { FloorChoice("task.\($0.id)", $0.ask, $0.title) } }
        if CrewMember.named(id)?.tips.isEmpty == false { all.append(FloorChoice("tip", "What should I know about your work?")) }
        all.append(FloorChoice("bye", "I will let you work."))
        world.choices = all
    }

    private mutating func answer(_ i: Int, _ id: String) {
        guard world.choices.indices.contains(i) else { return }
        let choice = world.choices[i], (kind, rest) = Self.split(choice.id)
        switch kind {
        case "task":
            closeTalk(keepsLooking: true)
            start(rest)
        case "tip":
            guard let tips = CrewMember.named(id)?.tips, !tips.isEmpty else { return }
            let n = self.tips[id, default: 0]
            self.tips[id] = n + 1
            world.floor.command(id, [.look(.actor(FloorWorld.player)), .say(tips[n % tips.count].said, .neutral)])
        default: closeTalk()
        }
    }

    private mutating func closeTalk(keepsLooking: Bool = false) {
        guard let id = talk else { return }
        talk = nil
        world.choices = []
        if !keepsLooking {
            // Whoever has the wishes stays beside the player as long as they walk about in the scene.
            if game is InsideGame, id == game?.task.giver { world.floor.command(id, [.look(.actor(FloorWorld.player))]) } else { world.floor.sendHome(id) }
            world.floor.now(FloorWorld.player, [.look(ahead)])
        }
    }

    /// Straight on, at the height of the eyes.
    private var ahead: ActorTrack.Gaze.Target {
        guard let me = world.player else { return .away }
        return .point(me.walker.position + SIMD3(sin(me.walker.facing) * 5, 1.5, cos(me.walker.facing) * 5))
    }

    // MARK: Tasks

    /// Tasks that can be played.
    static func isReady(_ id: String) -> Bool { make(id) != nil }

    private static func make(_ id: String) -> (@Sendable (SetDay) -> any FloorGame)? {
        switch id {
        case "set.act": { ActingGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.boom": { BoomGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.frame": { FrameGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.slate": { SlateGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.lamp": { LampGame($0.film, story: $0.story, cast: $0.cast, isSunny: $0.world.manifest.isExterior && (7 ... 17).contains($0.film.script.hour)) }
        case "set.direct": { DirectGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.call": { CallGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.match": { MatchGame($0.film, story: $0.story, cast: $0.cast, surfaces: $0.surfaces) }
        case "set.looks": { LooksGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.focus": { FocusGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.mixer": { MixerGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.check": { CheckGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.dolly": { DollyGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.run": { RunGame($0.film, story: $0.story, cast: $0.cast) }
        case "set.inside": { InsideGame($0.film, story: $0.story, cast: $0.cast, scene: $0.scene) }
        case "set.finder": { FinderGame($0.film, story: $0.story, cast: $0.cast, scene: $0.scene) }
        default: nil
        }
    }

    public mutating func start(_ id: String) {
        guard var new = Self.make(id)?(self) else { return }
        stopTask()
        (kept, souvenir, meets) = (nil, nil, nil)
        new.begin(&world)
        game = new
    }

    /// Everybody goes back to their own work.
    public mutating func stopTask() {
        guard var old = game else { return }
        old.end(&world)
        game = nil
        world.stopPerforming()
        (world.title, world.hint, world.goal, world.choices, world.line, world.gauges) = ("", "", nil, [], nil, [])
        (world.isRolling, world.isRedLit, world.isWorkLit, world.isInFinder) = (false, false, true, false)
        (world.inScene, world.ears, world.mix, world.isFeedWanted, world.isFeedBeside, world.wheel) = ([], nil, nil, false, false, nil)
        (world.bound, world.burden, world.finder) = (nil, 1, nil)
        (world.photograph, world.isPhotoUp, world.handled) = (nil, false, nil)
        world.floor.remembersFrom = nil
        world.lower()
        world.follow(camera: nil)
        world.camera.support = .sticks
        world.lamps.removeAll { $0.id.hasPrefix("hand.") }
        for member in CrewMember.all {
            world.hold(member.id, nil)
            world.floor.sendHome(member.id)
        }
        world.floor.command(FloorWorld.player, [])
    }

    /// What can be watched on the monitor while the task is still on.
    public var footage: FloorPrint? { game?.footage }
    /// The version of a scene that can be taken home right now, and after the task the one that is left of it.
    public var keepsake: Keepsake? { (game as? InsideGame)?.keepsake ?? souvenir }
    /// The film and that version at the same moment, while somebody is in the scene.
    public var beside: (pair: Beside, share: Double)? { (game as? InsideGame)?.beside(world) }
    /// Whether the button of the finder does anything right now.
    public var canLook: Bool { world.hasCamera && game?.ownsFinder != true && (world.isInFinder || game?.isBusy != true || world.photograph != nil || game is FinderGame) }

    private mutating func finishIfOver() {
        guard let game, let verdict = game.verdict else { return }
        (kept, souvenir) = (game.footage, keepsake)
        let id = game.task.id
        stopTask()
        world.happenings.append(.verdict(verdict, task: id))
    }

    // MARK: One moment

    /// Goes on for a moment and says what happened in it.
    public mutating func step(_ dt: Float, lead: Walker.Wish, yaw: Float, pitch: Float, turned: Double = 0) -> [FloorWorld.Happening] {
        (world.lead, world.yaw, world.pitch, world.turned) = (lead, yaw, pitch, turned)
        // Two people who talk stand still, and whoever walks off has said good-bye.
        if let talk, world.distance(to: talk) > 2.6 { closeTalk() }
        // Whoever was on the way to somebody is there, or has gone somewhere else.
        if let person = meets, let me = world.player {
            if simd_length(lead.go) > 0.1 || game?.isBusy == true { meets = nil } else if me.isIdle {
                meets = nil
                if world.distance(to: person) < Self.earshot { openTalk(person) }
            }
        }
        world.step(dt)
        game?.step(dt, &world)
        finishIfOver()
        if world.signals.contains("welcome") {
            world.floor.sendHome("nora")
            isGreeted = true
            world.floor.now(FloorWorld.player, [.look(ahead)])
        }
        world.pose()
        if world.time >= due {
            due = world.time + 0.1
            prompt = nearestPrompt()
        }
        defer { world.happenings = [] }
        return world.happenings
    }

    /// What the app has to tell the world: the readings of its meters, and how long a voice really took.
    public mutating func change(_ change: (inout FloorWorld) -> Void) { change(&world) }

    // MARK: What is within reach

    private func nearestPrompt() -> FloorPrompt? {
        guard let me = world.player, !me.walker.isBusy, talk == nil else { return nil }
        // A word that everybody waits for comes before anything that lies about.
        if let asked = world.asked, !asked.words.isEmpty { return FloorPrompt("say.\(asked.id)", "Say", asked.words, at: world.over(me.place, 1.5)) }
        var all = game?.prompts(world) ?? []
        if world.isInFinder { return all.first ?? (canLook ? FloorPrompt("finder", "Leave the finder", at: world.camera.position) : nil) }
        if me.walker.posture == .sitting { return all.first ?? FloorPrompt("stand", "Stand up", at: world.over(me.place, 1.3)) }
        // At the chair on which the scene begins one sits down. In a row of seats the neighbour is as near as the seat, and has to wait.
        if let chair = all.first(where: { $0.id == ActingGame.sitDown }), let goal = world.goal, simd_distance(world.place, SIMD2(goal.place.x, goal.place.z)) < 0.4 { return chair }
        if game?.isBusy != true { all += everyday() }
        return all.map { ($0, world.effort(to: $0.place)) }.filter { $0.1 < FloorWorld.arm }.min { $0.1 < $1.1 }?.0
    }

    /// What people here call somebody: the crew by their names, and the actors by the names of their parts.
    public func called(_ person: String) -> String {
        if let crew = CrewMember.named(person) { return crew.name.said }
        let parts = film.script.marks.keys.sorted(), mine = (game as? ActingGame)?.part
        let part = person == ScenePlay.partner ? parts.first { $0 != mine } : parts.first { ScenePlay.actor($0) == person }
        if let part { return story.character(part).said }
        return world.floor[person].map { CastMember.named($0.cast).name } ?? person
    }

    private func everyday() -> [FloorPrompt] {
        var out: [FloorPrompt] = []
        // In the middle of a scene there is enough to do already, and one goes up to somebody to talk to them.
        let near: Float = game is InsideGame ? 1.25 : Self.earshot
        for person in world.floor.people where person.id != FloorWorld.player && world.distance(to: person.id) < near {
            out.append(FloorPrompt("talk.\(person.id)", "Talk to", called(person.id), at: world.over(person.place, 1.5)))
        }
        for seat in world.plan.seats {
            let at = SIMD2(seat.place.x, seat.place.z)
            let isTaken = world.floor.people.contains { $0.walker.posture == .sitting && simd_distance($0.place, at) < 0.4 }
            if !isTaken, min(simd_distance(world.place, at), simd_distance(world.place, seat.front)) < 1 { out.append(FloorPrompt("sit.\(seat.id)", "Sit down", at: SIMD3(at.x, 0.75, at.y))) }
        }
        if world.hasCamera, world.distance(to: world.camera.position) < 1.2 { out.append(FloorPrompt("finder", "Look through the finder", at: world.camera.position)) }
        if world.distance(to: world.plan.power) < 1.2 { out.append(FloorPrompt("breaker", world.isWorkLit ? "Work lights off" : "Work lights on", at: world.plan.power)) }
        if world.distance(to: world.plan.bell) < 1.1 { out.append(FloorPrompt("bell", "Ring the bell", at: world.plan.bell)) }
        let mirror = world.plan.mirror.place, door = world.plan.door.place
        if simd_distance(world.place, mirror) < 1.1 { out.append(FloorPrompt("mirror", "Look into the mirror", at: world.over(mirror, 1.5))) }
        if simd_distance(world.place, door) < 0.9 { out.append(FloorPrompt("door", "Leave the set", at: world.over(door, 1.5))) }
        return out
    }
}
