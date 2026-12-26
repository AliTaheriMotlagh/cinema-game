import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// The scene of the day with the player in it: find the mark, hear the roll called, play, and hear what the director thinks.
public struct ActingGame: FloorGame {
    enum Phase: Equatable { case casting, brief, toMark, ready, words, roll, playing, cutting, notes, over }

    public let task = FloorTask.named("set.act")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.casting
    /// The part the player has.
    public private(set) var part = "a"
    /// The last take that was played to its end, and the best one so far.
    public private(set) var take: ActedTake?
    public private(set) var best: (take: ActedTake, verdict: FloorVerdict)?
    public private(set) var verdict: FloorVerdict?
    private var last: FloorVerdict?
    private var still = 0.0
    /// Somebody dried, and the camera has not stopped. It costs less than a new slate, and nobody has time to be ashamed.
    private var isStillRolling = false
    private var dries = 0

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story), cast) }

    private var script: ScriptScene { run.script }
    private var other: String? { script.marks.keys.first { $0 != part } }
    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { [.words, .roll, .playing, .cutting].contains(phase) }
    public var footage: FloorPrint? { take.map { FloorPrint(take: $0, eyes: .crew) } }
    public func interest(_ world: FloorWorld) -> String? { isBusy ? ScenePlay.partner : nil }

    // MARK: Before the first take

    public mutating func begin(_ world: inout FloorWorld) {
        world.title = "Which part do you play?"
        let parts = script.marks.keys.sorted()
        world.floor.command("frank", [.look(.actor(FloorWorld.player))])
        guard parts.count > 1 else { receive(parts.first ?? "a", &world); return }
        world.perform([.line("frank", "Good. Whom do you want to play?".said, .warm)])
        world.choices = parts.map { FloorChoice("part.\($0)", run.story.character($0), run.story.parts[$0]?.said) }
    }

    private mutating func receive(_ part: String, _ world: inout FloorWorld) {
        self.part = part
        phase = .brief
        world.choices = []
        world.title = run.story.title
        run.bringOn(part, cast: cast, as: FloorWorld.player, colour: "red", &world)
        if let other { run.bringOn(other, cast: SetDay.partner(in: script, as: other, cast: cast), as: ScenePlay.partner, colour: "blue", &world) }
        // The lamps for the scene come on while the director talks.
        world.perform([.line("frank", (Staging.of(script.id).wants[part] ?? script.action).said, .determined)])
        world.perform([.line("frank", "Your mark is the red one. Take your time.".said, .warm), .signal("briefed")])
        run.lightScene(&world)
        run.setUp(.master, &world)
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        if phase != .casting { run.step(dt, &world, isWaiting: [.brief, .toMark, .ready].contains(phase)) }
        switch phase {
        case .casting, .over: break
        case .brief: if world.signals.contains("briefed") || isOnMark(world) { call(&world) }
        case .toMark:
            still = isOnMark(world) && (world.player?.walker.speed ?? 1) < 0.1 ? still + Double(dt) : 0
            // Nobody calls the roll while the camera is still on its way.
            let isFramed = isStillRolling || run.isFramed(world)
            if still > 0.3, !isFramed { world.title = "Bruno is looking for his frame" }
            // In the end the picture has to do as it is.
            if still > 0.3, isFramed || still > 9 {
                still = 0
                world.goal = nil
                if let there = world.floor[ScenePlay.partner] { world.floor.command(FloorWorld.player, [.look(.actor(ScenePlay.partner)), .face(Walker.angle(from: world.place, to: there.place))]) }
                if isStillRolling {
                    phase = .roll
                    world.title = ""
                    world.perform([.settled(ScenePlay.partner), .wait(0.5), .line("frank", "Action!".said, .warm), .signal("action")])
                    return
                }
                phase = .ready
                world.title = "You are on your mark"
                world.choices = [FloorChoice("roll", "I am ready."), FloorChoice("words", "First the words, please.")]
            }
        case .ready: if !isOnMark(world, within: 0.8) { call(&world) }
        case .words, .roll: if world.signals.contains("action") { start(&world) }
        case .playing: go(dt, &world)
        case .cutting: if !world.isPerforming { judge(&world) }
        case .notes: break
        }
    }

    private func isOnMark(_ world: FloorWorld, within reach: Float = 0.3) -> Bool {
        script.mark(part, in: world.manifest).map { simd_distance(SIMD2($0.position.x, $0.position.z), world.place) < reach } ?? true
    }

    private mutating func call(_ world: inout FloorWorld) {
        phase = .toMark
        still = 0
        world.choices = []
        world.title = "To your mark"
        if let mark = script.mark(part, in: world.manifest) { world.goal = FloorGoal(mark.position, radius: 0.3, "Your mark") }
    }

    // MARK: A take

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            if phase == .playing {
                run.change { $0.choose(i) }
                return true
            }
            guard world.choices.indices.contains(i) else { return true }
            // Whoever has decided does not have to hear the rest.
            if phase == .notes { world.stopPerforming() }
            decide(SetDay.split(world.choices[i].id), &world)
            return true
        case let .speak(isOn) where phase == .playing:
            var now = world
            run.change { $0.speak(isOn, &now) }
            world = now
            return true
        case let .lookAway(isOn) where phase == .playing:
            world.floor.now(FloorWorld.player, [.look(isOn ? .away : .actor(ScenePlay.partner))])
            return true
        case .use where phase == .playing:
            guard let seat = play?.wantedAt?.seat, simd_distance(world.place, seat.front) < 1.1 else { return true }
            world.floor.command(FloorWorld.player, [.go(seat.front, pace: 0.7), .face(seat.facing), .sit(seat)])
            return true
        default: return false
        }
    }

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard phase == .playing, let seat = play?.wantedAt?.seat, simd_distance(world.place, seat.front) < 1.1 else { return [] }
        return [FloorPrompt("take.sit", "Sit down", at: seat.place + SIMD3(0, 0.8, 0))]
    }

    private mutating func decide(_ choice: (kind: String, rest: String), _ world: inout FloorWorld) {
        switch choice.kind {
        case "part": receive(choice.rest, &world)
        case "roll":
            phase = .roll
            world.choices = []
            world.title = "Quiet on set"
            run.roll(&world)
        case "words":
            phase = .words
            world.choices = []
            world.title = "Only the words"
            world.floor.remembersFrom = world.time
            world.perform([.line("frank", "Just for us. Whenever you like.".said, .warm), .signal("action")])
        case "again":
            // A new take and a new place for the camera: that is how a scene gets its pictures.
            if choice.rest != "same" { run.setUp(next(after: run.angle), &world) }
            back(&world)
        case "keep": finish(&world)
        case "watch": world.happenings.append(.screening)
        default: break
        }
    }

    private func next(after angle: AutoCrew.Angle) -> AutoCrew.Angle {
        let mine: AutoCrew.Angle = part == "a" ? .overA : .overB, close: AutoCrew.Angle = part == "a" ? .closeA : .closeB
        return angle == .master ? mine : angle == mine ? close : .master
    }

    /// What a director calls it. Nobody on the floor says A or B.
    static func name(_ angle: AutoCrew.Angle) -> String {
        switch angle {
        case .master: "Wide shot"
        case .overA, .overB: "Over the shoulder"
        case .closeA, .closeB: "Close-up"
        case .insert: "Insert"
        }
    }

    /// Everybody back to where the scene begins.
    private mutating func back(_ world: inout FloorWorld) {
        world.perform([.line("nora", "Back to one, please!".said)])
        toTheTop(&world)
    }

    private mutating func toTheTop(_ world: inout FloorWorld) {
        run.reset(&world)
        if world.player?.walker.posture == .sitting { world.floor.command(FloorWorld.player, [.stand]) }
        call(&world)
    }

    private mutating func start(_ world: inout FloorWorld) {
        phase = .playing
        world.title = ""
        run.start(&world, part: part)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        run.advance(dt, &world)
        guard let play = run.play else { return }
        show(play, &world)
        guard play.state != .playing else { return }
        (world.choices, world.line, world.goal, world.title) = ([], nil, nil, "")
        let isRolling = world.isRolling
        if isRolling, play.state == .dried, dries < 2 {
            dries += 1
            isStillRolling = true
            world.perform([.line("frank", "Still rolling. From the top.".said, .warm)])
            toTheTop(&world)
            return
        }
        (isStillRolling, dries) = (false, 0)
        if play.state == .over { take = run.inTheCan(of: cast, world) }
        run.cut(&world)
        phase = .cutting
        if isRolling { run.callCut(play.state == .over ? "Cut!" : "And cut.", &world) } else { world.perform([.line("frank", "Good. That is the idea.".said, .warm)]) }
    }

    /// The line in the player's mouth, three ways to say it, and the tape on the floor.
    private func show(_ play: ScenePlay, _ world: inout FloorWorld) {
        world.line = play.nextLine.map(play.words)
        world.choices = play.nextLine == nil ? [] : play.ways.map { FloorChoice("verb.\($0.rawValue)", $0.verb, $0.direction) }
        world.goal = play.wantedAt.map { wanted in
            if let seat = wanted.seat { return FloorGoal(SIMD3(seat.front.x, 0, seat.front.y), radius: 0.6, "Sit down") }
            return FloorGoal(wanted.mark.position, radius: 0.3, "Your mark")
        }
    }

    // MARK: After it

    private mutating func judge(_ world: inout FloorWorld) {
        guard let play else { back(&world); return }
        phase = .notes
        world.comeBack(but: ["frank"])
        let sheet = TakeSheet.verdict(play)
        guard run.number > 0, play.state == .over, let take else {
            // Only the words, or a line that did not come: nothing that anybody writes down.
            if play.state == .dried { world.perform([.line("frank", "No harm done. From the top.".said, .warm)]) }
            back(&world)
            return
        }
        last = sheet
        if sheet.score >= best?.verdict.score ?? 0 { best = (take, sheet) }
        world.title = "What Frank thinks"
        world.floor.command("frank", [.look(.actor(FloorWorld.player))])
        world.perform([.line("frank", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        if let home = world.floor["frank"]?.home, simd_distance(home.place, world.floor["frank"]?.place ?? home.place) > 0.4 { world.perform([.tell("frank", [.go(home.place, pace: 0.8), .face(home.facing)])]) }
        world.happenings.append(.sheet(sheet))
        world.choices = [FloorChoice("watch", "Can I see it?")]
        world.choices += sheet.isPassed || best?.verdict.isPassed == true ? [FloorChoice("keep", "That is the one.")] : run.goHome
        world.choices.append(FloorChoice("again.next", "One more, from another side.", Self.name(next(after: run.angle))))
        if !sheet.isPassed { world.choices.append(FloorChoice("again.same", "Once more, the same.")) }
    }

    private mutating func finish(_ world: inout FloorWorld) {
        phase = .over
        verdict = best?.verdict ?? last
        take = best?.take ?? take
    }

    public mutating func end(_ world: inout FloorWorld) { run.clear(&world) }
}
