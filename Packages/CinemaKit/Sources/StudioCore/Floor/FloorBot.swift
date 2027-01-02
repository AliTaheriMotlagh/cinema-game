import FilmScience
import Foundation
import simd
import StageModel

/// A player made of rules. It walks where it is wanted, answers when it is its turn and presses what is on offer. The tests
/// play every task with it, and a tour of the game can watch it at work.
public struct FloorBot: Sendable {
    /// The task it asks for.
    public var task: String
    /// 1 does everything right. 0 answers late, stops beside the mark and always does the same.
    public var skill: Double
    public var part: String?
    /// How many takes it wants before it is content.
    public var takes: Int
    /// Wants to see the first take on the monitor.
    public var watches: Bool
    private var due = 1.0
    private var sent: SIMD2<Float>?
    private var asked = 0
    private var answered = -1
    private var waited: Double?
    private var went = 0.0
    private var round = 0
    /// Questions with one good answer that it has heard.
    private var questions = 0
    /// Seconds for which it has looked at something without knowing whether it is right.
    private var hesitated: Float = 0

    public init(task: String, skill: Double = 1, part: String? = nil, takes: Int = 1, watches: Bool = false) {
        (self.task, self.skill, self.part, self.takes, self.watches) = (task, skill, part, takes, watches)
    }

    /// What two hands do in one moment.
    public struct Hands: Sendable {
        public var acts: [FloorAct] = []
        /// Which way over the floor.
        public var go = SIMD2<Float>.zero
        /// How far the eyes turn, in radians to the left and up.
        public var turn = SIMD2<Float>.zero
        public var wheel = 0.0
    }

    /// One moment. `eye` is where the view points now: yaw and pitch, as for a camera.
    public mutating func play(_ day: SetDay, eye: SIMD2<Float>, dt: Float) -> Hands {
        guard let game = day.game, !(game is ActingGame) else { return Hands(acts: acts(day)) }
        let world = day.world, move = game.expert(world), lazy = Float(1 - skill)
        var out = Hands(go: move.go ?? .zero, wheel: move.wheel)
        // Whoever has their thoughts elsewhere walks on when everybody else stands still.
        if lazy > 0.5, game is RunGame, world.isRolling { out.go = SIMD2(sin(Float(world.time)), cos(Float(world.time))) * 0.6 }
        // They have a look round, find the first things, and then they think that this is all.
        if lazy > 0.5, let call = game as? CallGame, call.isSearching, call.found >= 2 { return Hands() }
        if lazy > 0.5, let match = game as? MatchGame, match.isSearching, match.found >= 2 { return Hands() }
        if lazy > 0.5, let looks = game as? LooksGame, looks.isLooking, looks.mended >= 1, let i = world.choices.firstIndex(where: { $0.id == "done" }) { return Hands(acts: [.choose(i)]) }
        if lazy > 0.5, let inside = game as? InsideGame, inside.board.wish == nil, inside.board.isHeard, !world.isPerforming { return Hands(acts: [.pick("enough")]) }
        // One look, and then they think that this must be it.
        if lazy > 0.5, game is FinderGame, let i = world.choices.firstIndex(where: { $0.id == "done" }), !world.isPerforming { return Hands(acts: [.choose(i)]) }
        // Somebody who dreams turns the ring late, and never far enough.
        if lazy > 0.5, game is DollyGame, world.isRolling { out.wheel = world.time.truncatingRemainder(dividingBy: 1.7) < 0.12 ? max(-0.2, min(0.2, out.wheel)) : 0 }
        if lazy > 0.5, game is MixerGame, world.isRolling { out.wheel *= world.time.truncatingRemainder(dividingBy: 6) < 1.5 ? 0.25 : 0 }
        // They look at the actors. That a picture is crooked they notice, and nothing else.
        if lazy > 0.5, let check = game as? CheckGame, check.phase == .take, check.fault?.kind != .crooked { return Hands() }
        if lazy > 0.5, game is FocusGame, world.isRolling { out.wheel *= world.time.truncatingRemainder(dividingBy: 5) < 2.4 ? 0.12 : -0.05 }
        if var look = move.look {
            // A beginner is late, and looks a little beside it.
            let clock = Float(world.time)
            look += SIMD2(sin(clock * 0.7) * 0.22, sin(clock * 0.9 + 1) * 0.13) * lazy
            let gap = SIMD2(Walker.difference(eye.x, look.x), look.y - eye.y), rate: Float = 1 - exp(-dt * (5.5 - lazy * 3.5))
            let step = gap * rate, far = simd_length(step), most: Float = 2.4 * dt
            out.turn = far > most ? step / far * most : step
        }
        guard let act = move.act else {
            waited = nil
            // Whoever is not sure of a picture shows it at some point and hears what is wrong with it.
            hesitated = lazy > 0 && move.look != nil && move.go == nil && day.prompt != nil ? hesitated + dt : 0
            if hesitated > 5 { (hesitated, out.acts) = (0, [.use]) }
            return out
        }
        // What lies behind somebody is not on offer, and neither is what lies next to something nearer. A step towards it, and it is.
        if let thing = move.on, day.prompt?.id.hasPrefix(thing) != true {
            waited = nil
            guard let place = game.prompts(world).first(where: { $0.id.hasPrefix(thing) })?.place else { return out }
            out.go = FloorMove.step(to: SIMD2(place.x, place.z), world, within: 0.25) ?? .zero
            return out
        }
        // Nobody presses in the moment in which something can be pressed.
        let since = waited ?? world.time
        waited = since
        guard world.time - since >= 0.35 + Double(lazy) * 1.6, world.time >= due else { return out }
        waited = nil
        due = world.time + 0.5
        if case let .choose(i) = act, world.choices.indices.contains(i), ["want", "turn", "note", "see", "way", "lamp", "word", "depth", "rail", "copy", "rush", "check"].contains(world.choices[i].id.prefix { $0 != "." }) {
            questions += 1
            // Half of what a careless one says is wrong.
            if lazy > 0.5, questions.isMultiple(of: 2) { out.acts = [.choose((i + 1) % world.choices.count)]; return out }
        }
        // Whoever has their thoughts elsewhere shows something before anything has changed, and never looks at the floor.
        if case let .pick(id) = act, lazy > 0.5, id.hasPrefix("way.") {
            questions += 1
            if questions.isMultiple(of: 2) { out.acts = [.pick("show")]; return out }
        }
        if case let .choose(i) = act, world.choices.indices.contains(i), world.choices[i].id == "keep" {
            asked += 1
            if asked < takes { out.acts = [again(world) ?? act]; return out }
        }
        out.acts = [act]
        return out
    }

    private func again(_ world: FloorWorld) -> FloorAct? { world.choices.firstIndex { $0.id == "again.next" }.map { .choose($0) } }

    /// What it does right now with a part in the scene, or on the way to a task.
    public mutating func acts(_ day: SetDay) -> [FloorAct] {
        let world = day.world
        guard world.time >= due else { return [] }
        if let play = (day.game as? ActingGame)?.play, play.state == .playing { return act(play, world) }
        // The next take begins with the same line again.
        answered = -1
        guard let me = world.player, !me.walker.isBusy else { return [] }
        if !world.choices.isEmpty { return choose(world) }
        if day.game == nil { return ask(world, day) }
        if let goal = world.goal {
            // A chair that waits for them: down on it, and then they stay there.
            if day.prompt?.id == ActingGame.sitDown {
                due = world.time + 0.6
                return me.isIdle ? [.use] : []
            }
            return me.walker.posture == .sitting ? [] : go(to: SIMD2(goal.place.x, goal.place.z), world)
        }
        sent = nil
        return []
    }

    /// Goes to whoever has the task and talks to them.
    private mutating func ask(_ world: FloorWorld, _ day: SetDay) -> [FloorAct] {
        guard let giver = FloorTask.named(task)?.giver, let there = world.floor[giver], !world.isPerforming else { return [] }
        if day.prompt?.id == "talk.\(giver)" {
            due = world.time + 0.6
            return [.use]
        }
        // Something else lies nearer to the hand here: a step round them, and it is another one.
        if let sent, simd_distance(sent, world.place) < 0.35, world.player?.isIdle == true, world.time - went > 1.2 {
            round += 1
            went = world.time
        }
        let angle = there.walker.facing + [Float(0), 0.7, -0.7, 1.4, -1.4][round % 5]
        return go(to: there.place + SIMD2(sin(angle), cos(angle)) * 1.05, world)
    }

    private mutating func go(to place: SIMD2<Float>, _ world: FloorWorld) -> [FloorAct] {
        // Whoever is careless stands on the edge of the tape and thinks that will do.
        let off = Float(1 - skill) * 0.24, beside = place + SIMD2(off, off * 0.4), goal = world.floor.ground.isFree(beside) ? beside : place
        if let sent, simd_distance(sent, goal) < 0.2, world.player?.isIdle != true || simd_distance(world.place, goal) < 0.12 { return [] }
        sent = goal
        went = world.time
        due = world.time + 0.25
        return [.walk(goal)]
    }

    private mutating func choose(_ world: FloorWorld) -> [FloorAct] {
        due = world.time + 0.8
        let ids = world.choices.map(\.id)
        func press(_ id: String) -> [FloorAct]? { ids.firstIndex(of: id).map { [.choose($0)] } }
        if let part, let act = press("part.\(part)") { return act }
        if watches, let act = press("watch") {
            watches = false
            due = world.time + 2
            return act
        }
        if ids.contains("keep") || ids.contains("again.next") {
            asked += 1
            if asked >= takes, let act = press("keep") { return act }
            return press("again.next") ?? []
        }
        for id in ["task.\(task)", "roll", "part.a"] { if let act = press(id) { return act } }
        // A conversation about something else.
        return press("bye") ?? [.choose(0)]
    }

    /// Plays: the line that is on the page, after the silence that the page wants.
    private mutating func act(_ play: ScenePlay, _ world: FloorWorld) -> [FloorAct] {
        if let wanted = play.wantedAt {
            if let seat = wanted.seat, simd_distance(world.place, seat.front) < 1 {
                due = world.time + 0.3
                return world.player?.isIdle == true ? [.use] : []
            }
            let mark = SIMD2(wanted.mark.position.x, wanted.mark.position.z), walk = go(to: wanted.seat?.front ?? mark, world)
            if !walk.isEmpty { return walk }
        }
        guard let next = play.nextLine, next != answered, play.isMyCue(at: world.time), !play.ways.isEmpty else { return [] }
        let late = (1 - skill) * 2.6
        guard play.silence(at: world.time) >= play.pause + 0.1 + late else { return [] }
        answered = next
        if skill < 0.5 { return [.choose(play.ways.firstIndex(of: .angry) ?? 0)] }
        return [.choose(play.ways.firstIndex(of: play.scene.beats[next].emotion) ?? 0)]
    }
}
