import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A whole scene in the hands of the player: what the two of them want, where the camera stands, when it begins and when it
/// is over, what was wrong with a take, how one says that to somebody, and when one has it. In the end it is cut together
/// from the pictures that were really shot.
public struct DirectGame: FloorGame {
    enum Phase: Equatable { case talk, look, coming, ready, take, seen, next, screening, over }

    /// Something to say to somebody, face to face. Nobody shouts a note across a set.
    struct Talk: Hashable, Sendable {
        enum Subject: Hashable, Sendable { case want, turn, note }

        var subject: Subject
        var part: String
        var person: String
    }

    /// A picture that is in the can.
    struct Print: Sendable {
        var setup: Tracking
        var take: ActedTake
        var slip: Slip?
    }

    /// Where somebody who has done this for years would stand with the finder.
    struct Suggestion: Sendable {
        var angle: AutoCrew.Angle
        var feet: SIMD2<Float>
        var look: SIMD2<Float>
        var lens: Int
    }

    public let task = FloorTask.named("set.direct")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.talk
    public private(set) var verdict: FloorVerdict?
    /// The scene, once the player has said that they have it.
    public private(set) var footage: FloorPrint?
    private var final: FloorVerdict?

    private var talks: [Talk] = []
    private var isAsked = false
    /// How the line is played on which the scene turns.
    private var reading = Reading()
    private var dial = 0.0
    private var level = 1
    private var suggestion: Suggestion?
    /// Places where nobody got to, and how near and when somebody was nearest to the place that is suggested now.
    private var spoiled: [SIMD2<Float>] = [], nearest: (gap: Float, at: Double) = (.infinity, 0)
    private var inHand: Tracking?
    private var isLineKnown = false

    private(set) var printed: [Print] = []
    private var setups: [(tracking: Tracking, camera: CameraState)] = []
    private var take: ActedTake?
    private var slip: Slip?
    /// What goes wrong in the next take, because of what somebody was told.
    private var next: Slip?
    private var isFirst = true
    private var options: [Slip?] = []
    /// When somebody looked in a way that nobody had written, after the last word.
    private var gift: Double?

    // What Frank writes down
    private(set) var spent = 0.0
    private var notes: [Bool] = []
    private var sights: [Bool] = []
    private var ends: [Double] = []
    private var gifts = 0

    /// Minutes that the crew has for this scene, and what everything costs of them.
    static let day = 120.0, setup = 18.0, roll = 5.0, chat = 2.0
    static let lenses = [21.0, 25, 35, 50, 65, 85, 100]
    /// How high the lens stands, in metres.
    static let levels: [(height: Float, name: String, note: String)] = [
        (1.0, "From below", "Whoever stands there gets bigger"), (1.55, "At the height of their eyes", "We are one of them"), (2.1, "From above", "Whoever stands there gets smaller"),
    ]

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: .direct), cast) }

    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { true }
    public var ownsFinder: Bool { phase == .look || phase == .take }
    private var script: ScriptScene { run.script }
    private var parts: [String] { script.marks.keys.sorted() }
    private var isAlone: Bool { parts.count < 2 }
    private var minutes: Int { max(0, Int((Self.day - spent).rounded())) }
    private var lens: Double { Self.lenses[lensIndex] }
    private var lensIndex: Int { min(Self.lenses.count - 1, max(0, Int((dial * Double(Self.lenses.count - 1)).rounded()))) }

    private func name(of person: String) -> String {
        if let crew = CrewMember.named(person) { return crew.name.said }
        return run.parts.first { $0.value == person }.map { run.story.character($0.key).said } ?? person
    }

    private func words(_ beat: Int) -> String {
        guard script.beats.indices.contains(beat), case let .line(text) = script.beats[beat].kind else { return "" }
        return text.said
    }

    private func people(_ world: FloorWorld) -> People {
        var out: People = [:]
        for (part, id) in run.parts { out[part] = world.people[id] }
        return out
    }

    /// The line on which a scene turns: where somebody does something else than before, in its second half.
    static func turn(of script: ScriptScene) -> Int? {
        var last: [String: Double] = [:], best: (beat: Int, size: Double)?
        for (i, beat) in script.beats.enumerated() {
            guard case .line = beat.kind else { continue }
            let size = abs(beat.emotion.push - (last[beat.part] ?? beat.emotion.push))
            if i * 5 >= script.beats.count * 2, size >= best?.size ?? 0.2 { best = (i, size) }
            last[beat.part] = beat.emotion.push
        }
        return best?.beat
    }

    // MARK: The time

    /// Everything on a set is paid for with minutes.
    private mutating func spend(_ cost: Double, _ world: inout FloorWorld) {
        let before = Self.day - spent, after = before - cost
        spent += cost
        for (mark, words) in [(60.0, "One hour left."), (30, "Half an hour, and then everybody goes home."), (0, "That was the day. What we have is what we have.")] where before > mark && after <= mark {
            world.perform([.line("nora", words.said)])
        }
        clock(&world)
    }

    private func clock(_ world: inout FloorWorld) {
        world.gauges = [FloorGauge("time", "The day", (Self.day - spent) / Self.day, good: 0.12 ... 1, text: say("\(minutes) min"))]
    }

    // MARK: Talking to people

    public mutating func begin(_ world: inout FloorWorld) {
        run.read(world)
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        talks = parts.map { Talk(subject: .want, part: $0, person: run.parts[$0] ?? "") }
        if let turn = Self.turn(of: script) { talks.append(Talk(subject: .turn, part: script.beats[turn].part, person: run.parts[script.beats[turn].part] ?? "")) }
        world.perform([
            .line("frank", "This one is yours. I sit here, I drink my coffee, and I say nothing. Almost nothing.".said, .amused),
            .line("frank", (isAlone ? "First the actor. Say what the character wants, and not what they feel." : "First the two of them. Tell them what they want. Not what they feel.").said, .determined),
        ])
        clock(&world)
        visit(&world)
    }

    /// Whoever has to hear something is waiting for the player.
    private mutating func visit(_ world: inout FloorWorld) {
        world.choices = []
        isAsked = false
        guard let talk = talks.first else { seek(&world); return }
        phase = .talk
        world.title = say("Talk to \(name(of: talk.person))")
        world.hint = switch talk.subject {
        case .want: "Before the first take everybody has to know what they want in this scene.".said
        case .turn: "One line turns the scene round. Decide how it is played.".said
        case .note: "Go to them. A note is for one pair of ears.".said
        }
    }

    /// A place in front of somebody where one can stand and speak softly, and where nobody else stands.
    static func front(of person: String, _ world: FloorWorld) -> SIMD2<Float>? {
        guard let there = world.floor[person] else { return nil }
        let others = world.floor.people.filter { $0.id != person && $0.id != FloorWorld.player }.map(\.place)
        var best: (place: SIMD2<Float>, cost: Float)?
        for reach in [Float(0.95), 1.25, 1.6] {
            for step in 0 ..< 13 {
                let turn = Float((step + 1) / 2) * (step.isMultiple(of: 2) ? 0.3 : -0.3), angle = there.walker.facing + turn
                let place = there.place + SIMD2(sin(angle), cos(angle)) * reach, cost: Float = abs(turn) * 0.7 + (reach - 0.95) * 1.5
                guard cost < best?.cost ?? .infinity, world.isClear(place), !others.contains(where: { simd_distance($0, place) < 0.62 }) else { continue }
                best = (place, cost)
            }
        }
        return best?.place ?? world.floor.ground.nearest(there.place)
    }

    /// Metres from a suggested place that are as good as being there.
    private static let near: Float = 0.15

    /// Near enough to speak softly, even with a desk between the two.
    private func isBeside(_ person: String, _ world: FloorWorld) -> Bool {
        world.distance(to: person) < 1.5 || world.distance(to: person) < 2.1 && world.goal.map { world.distance(to: $0.place) < 0.5 } == true
    }

    private mutating func open(_ world: inout FloorWorld) {
        guard let talk = talks.first, let there = world.floor[talk.person] else { return }
        isAsked = true
        world.goal = nil
        world.stopPerforming()
        world.floor.command(FloorWorld.player, [.look(.actor(talk.person)), .face(Walker.angle(from: world.place, to: there.place))])
        world.floor.command(talk.person, [.look(.actor(FloorWorld.player)), .face(Walker.angle(from: there.place, to: world.place))])
        switch talk.subject {
        case .want:
            let want = Staging.of(script.id).wants[talk.part] ?? "You want something from the other one, and you do not get it."
            let strongest = script.beats.filter { $0.part == talk.part }.map(\.emotion).max { abs($0.push) < abs($1.push) } ?? .sad
            world.choices = shuffled([
                FloorChoice("want.good", want.said), FloorChoice("want.feel", strongest.result.said), FloorChoice("want.past", "You were born in a small town by the sea. I have written nine pages about it.".said),
            ], &world)
        case .turn:
            guard let turn = Self.turn(of: script) else { return }
            let page = script.beats[turn].emotion, others = Emotion.allCases.filter { abs($0.push - page.push) > 0.45 && $0 != .neutral }
            let one = world.pick(others), rest = others.filter { $0 != one && abs($0.push - one.push) > 0.25 }
            world.hint = quoted(words(turn))
            world.choices = shuffled([page, one] + (rest.isEmpty ? [] : [world.pick(rest)]), &world).map { FloorChoice("turn.\($0.rawValue)", $0.direction, $0.verb) }
        case .note:
            guard let slip else { return }
            world.hint = quoted(words(slip.beat))
            let all = slip.notes(script, words: words(slip.beat))
            world.choices = shuffled([FloorChoice("note.good", all[0]), FloorChoice("note.result", all[1]), FloorChoice("note.copy", all[2])], &world)
        }
    }

    private func shuffled<T>(_ all: [T], _ world: inout FloorWorld) -> [T] {
        var out = all
        for i in out.indices.reversed() where i > 0 { out.swapAt(i, Int(world.dice.next() % UInt64(i + 1))) }
        return out
    }

    private static let yes = ["Ah. Yes. That I can play.", "Good. Let me try that.", "That helps. Thank you."]
    private static let no = ["All right. I will try.", "Hm. As you like.", "Good. And how do I play that?"]

    private mutating func answer(_ choice: FloorChoice, _ rest: String, _ world: inout FloorWorld) {
        guard let talk = talks.first else { return }
        talks.removeFirst()
        spend(Self.chat, &world)
        world.choices = []
        world.hint = ""
        world.stopPerforming()
        var steps: [FloorWorld.Step] = [.line(FloorWorld.player, choice.title.said, .warm)]
        switch talk.subject {
        case .want:
            let isGood = rest == "good"
            notes.append(isGood)
            steps.append(.line(talk.person, (rest == "past" ? "Nine pages. Good. And what do I do when I come in?" : world.pick(isGood ? Self.yes : Self.no)).said, isGood ? .warm : .neutral))
            if !isGood {
                steps.append(.line("frank", (rest == "past" ? "The nine pages are for you. They need one thing to want." : "That is what comes out of it, not what they can do. Tell them what to do to the other one.").said))
                next = Slip.all(in: script, hasPole: false).first { $0.part == talk.part && $0.kind == (rest == "past" ? .flat : .loud) } ?? next
            }
        case .turn:
            guard let turn = Self.turn(of: script), let verb = Emotion(rawValue: rest) else { break }
            steps = [.line(FloorWorld.player, say("With “\(words(turn))”: \(verb.direction.said)"), .warm)]
            let isPage = verb == script.beats[turn].emotion
            reading[turn].verb = isPage ? nil : verb
            steps.append(.line(talk.person, world.pick(Self.yes).said, .warm))
            steps.append(.line("frank", (isPage ? "That is how I read it, too. Good." : "I would not have thought of that. Now I want to see it.").said, .amused))
        case .note:
            guard let slip else { break }
            let isGood = rest == "good", isCopy = rest == "copy"
            notes.append(isGood)
            if slip.kind == .mic {
                steps.append(.line(talk.person, (isGood ? "Sorry. A hand higher." : isCopy ? "If you say so." : "That was me. I can hear you, you know.").said, isGood ? .warm : .sad))
            } else {
                steps.append(.line(talk.person, world.pick(isGood ? Self.yes : Self.no).said, isGood ? .warm : .neutral))
            }
            if !isGood { steps.append(.line("frank", slip.lesson(copying: isCopy).said)) }
            next = isGood ? nil : slip.after(copying: isCopy)
            world.perform(steps)
            again(&world)
            return
        }
        world.perform(steps)
        run.reset(&world)
        visit(&world)
    }

    // MARK: The finder

    private func has(_ part: String) -> Bool { printed.contains { $0.setup.angle.favours == part } }
    private var hasWide: Bool { printed.contains { $0.setup.angle.favours == nil } }

    /// What an editor would still ask for.
    private var missing: String {
        if printed.isEmpty { return "Walk about with the finder until you like what you see. The wheel changes the lens.".said }
        if !hasWide { return "Nobody knows yet where they are. A wide one is missing.".said }
        if let part = parts.first(where: { !has($0) }) { return say("No picture yet that belongs to \(run.story.character(part).said).") }
        return "You have every face. One more, or is that the scene?".said
    }

    private mutating func seek(_ world: inout FloorWorld) {
        phase = .look
        isAsked = false
        isLineKnown = false
        world.isInFinder = true
        world.goal = nil
        world.title = "Where does the camera stand?"
        world.hint = missing
        spoiled = []
        suggest(again: &world)
        dial = 2 / Double(Self.lenses.count - 1)
        level = 1
        world.choices = levels
        // The view begins where the scene is.
        if let first = run.opening.min(by: { $0.key < $1.key })?.value.eyes {
            let way = SIMD2(first.x - world.place.x, first.z - world.place.y)
            if simd_length(way) > 0.2 { world.happenings.append(.look(yaw: atan2(-way.x, -way.y), pitch: 0)) }
        }
    }

    private var levels: [FloorChoice] {
        Self.levels.enumerated().map { FloorChoice("level.\($0.offset)", $0.element.name, $0.element.note, isOn: $0.offset == level) } + (printed.isEmpty ? [] : [FloorChoice("done", "That is the scene.")])
    }

    /// The finder is at the eye of the player, and wherever they walk, the picture goes with them.
    private mutating func hold(_ world: inout FloorWorld) {
        dial = min(1, max(0, dial + world.turned))
        if world.wheel?.value != dial { world.wheel = FloorWheel("Lens", dial, text: say("\(lens, digits: 0) mm"), marks: Self.lenses.map { say("\($0, digits: 0) mm") }) }
        var glass = run.film.state.camera
        (glass.yaw, glass.pitch, glass.focalLength, glass.support) = (world.yaw, world.pitch, lens, .handheld)
        let flat = SIMD2(-sin(world.yaw), -cos(world.yaw)), eye = world.place + flat * 0.22, height = Self.levels[level].height
        glass.position = SIMD3(eye.x, world.floor.ground.height(at: world.place) + height, eye.y)
        // Sharp is whoever is nearest to the middle of it.
        let view = CameraGeometry(glass)
        let faces = people(world).values.compactMap { face -> (off: Double, eyes: SIMD3<Float>)? in view.project(face.eyes).map { (abs($0.frame.x - 0.5), face.eyes) } }
        if let nearest = faces.min(by: { $0.off < $1.off }) { glass.focusDistance = Operator.focusDistance(glass, to: nearest.eyes) }
        world.finder = glass
        (world.bound, world.burden) = (world.yaw + .pi, 0.7)
        world.giveWay(at: world.place)
    }

    private func letGo(_ world: inout FloorWorld) {
        (world.finder, world.wheel, world.bound, world.burden, world.isInFinder) = (nil, nil, nil, 1, false)
    }

    /// Which side of the line between the two a camera is on, and how far from it.
    private func side(_ camera: CameraState, _ people: People) -> Float? {
        guard let a = people["a"], let b = people["b"] else { return nil }
        return simd_dot(AutoCrew.across(a, b), camera.position - (a.eyes + b.eyes) / 2)
    }

    private func crosses(_ camera: CameraState, _ people: People) -> Bool {
        guard let first = setups.first.flatMap({ side($0.camera, people) }), let mine = side(camera, people), abs(mine) > 0.15 else { return false }
        return first * mine < 0
    }

    /// The same face from nearly the same place: no cut, only a jump.
    private func jumps(_ camera: CameraState, _ angle: AutoCrew.Angle, _ people: People) -> Bool {
        guard let face = people[angle.favours ?? "a"] else { return false }
        return setups.contains { old in
            guard old.tracking.angle.favours == angle.favours, let mine = face.framed(by: camera), let theirs = face.framed(by: old.camera) else { return false }
            let one = simd_normalize(camera.position - face.eyes), other = simd_normalize(old.camera.position - face.eyes)
            let size = max(mine.headHeight, theirs.headHeight) / max(min(mine.headHeight, theirs.headHeight), 1e-3)
            return simd_dot(one, other) > cos(0.42) && size < 1.45
        }
    }

    /// A wall stands between a lens and a face. Only the side without a wall lets a camera look into a room from outside.
    private func isWalled(_ lens: SIMD3<Float>, _ face: SIMD3<Float>, _ world: FloorWorld) -> Bool {
        guard let hall = world.manifest.hall else { return false }
        let low = hall.roomLow, high = hall.roomHigh
        if lens.x > low.x, lens.x < high.x, lens.z > low.z, lens.z < high.z { return false }
        guard lens.z >= high.z, face.z < high.z else { return true }
        // Where the way of the light crosses the open side.
        let share = (high.z - face.z) / max(lens.z - face.z, 1e-3), x = face.x + (lens.x - face.x) * share
        return x < low.x + 0.05 || x > high.x - 0.05
    }

    /// How the camera can stay there: on its legs, on a shoulder where there is only room for a man, or not at all.
    private func support(_ camera: CameraState, _ world: FloorWorld) -> CameraSupport? {
        var carried = camera, standing = camera
        (carried.support, standing.support) = (.handheld, .sticks)
        guard world.isClear(CameraMount(carried).post(over: 0).place, radius: 0.24) else { return nil }
        let isRoomy = world.isClear(SIMD2(camera.position.x, camera.position.z), radius: 0.28) && world.isClear(CameraMount(standing).post(over: 0).place, radius: 0.24)
        return isRoomy ? .sticks : .handheld
    }

    private mutating func place(_ world: inout FloorWorld) {
        guard var chosen = world.finder, !world.isPerforming else { return }
        let people = people(world)
        let seen = people.filter { !isWalled(chosen.position, $0.value.eyes, world) }
        guard let angle = Tracking.angle(of: chosen, seen) else {
            world.perform([.line("bruno", "There is no face in it. A wall can be a picture, too, but not in this scene.".said, .amused)])
            refuse(&world)
            return
        }
        guard let support = support(chosen, world) else {
            world.perform([.line("bruno", "There is no room for me behind it. Half a step forward.".said, .neutral)])
            refuse(&world)
            return
        }
        chosen.support = support
        if jumps(chosen, angle, people) {
            world.perform([.line("bruno", "That one we have already. In the cut it would only jump. Go round them, or go nearer.".said, .neutral)])
            refuse(&world)
            return
        }
        if crosses(chosen, people), !isLineKnown {
            isLineKnown = true
            world.choices = [FloorChoice("line.back", "Then from somewhere else."), FloorChoice("line.cross", "I know. I want it.")]
            world.perform([.line("anna", "That is the other side of the line. In the cut both of them look the same way.".said, .neutral)])
            return
        }
        settle(chosen, angle, people, &world)
    }

    /// Whoever goes by the suggestion does not try the same place twice.
    private mutating func refuse(_ world: inout FloorWorld) {
        guard let suggestion, simd_distance(world.place, suggestion.feet) < 0.4 else { return }
        spoiled.append(suggestion.feet)
        suggest(again: &world)
    }

    private mutating func settle(_ chosen: CameraState, _ angle: AutoCrew.Angle, _ people: People, _ world: inout FloorWorld) {
        letGo(&world)
        world.choices = []
        let new = Tracking(from: chosen, angle, people: people)
        inHand = new
        setups.append((new, chosen))
        run.setUp(new, number: setups.count, &world)
        phase = .coming
        world.title = "Bruno sets up"
        world.hint = "A new place for the camera costs eighteen minutes, wherever it is.".said
        let remark = switch angle {
        case .master, .insert: "Everybody and the room. Now they all know where they are."
        case .overA, .overB: "The other one stays in it. Nobody is alone in this picture."
        case .closeA, .closeB: "Close. Now nobody can hide anything."
        }
        var steps: [FloorWorld.Step] = [.line("bruno", remark.said, .warm)]
        if chosen.support == .handheld { steps.append(.line("bruno", "No room for the legs. She stays on my shoulder.".said)) }
        if level != 1 { steps.append(.line("frank", (level == 0 ? "From below. Whoever stands up there has won already. Do you want that?" : "From above. Poor little thing. Do you want that?").said, .amused)) }
        world.stopPerforming()
        world.perform(steps)
        spend(Self.setup, &world)
        stepAside(&world)
    }

    /// Whoever stands where the camera has to stand takes two steps back.
    private func stepAside(_ world: inout FloorWorld) {
        guard let chosen = setups.last?.camera, world.player?.isIdle == true, simd_length(world.lead.go) < 0.1 else { return }
        let lens = SIMD2(chosen.position.x, chosen.position.z), post = CameraMount(chosen).post(over: 0).place
        guard min(simd_distance(world.place, lens), simd_distance(world.place, post)) < 0.85 else { return }
        let frame = FilmFrame(chosen)
        var best: (place: SIMD2<Float>, cost: Float)?
        for ring in [Float(1.1), 1.5, 2] {
            for step in 0 ..< 20 {
                let angle = Float(step) / 20 * 2 * .pi, place = post + SIMD2(sin(angle), cos(angle)) * ring
                guard world.isClear(place), simd_distance(place, lens) > 0.9, world.reaches(place) else { continue }
                let cost: Float = simd_distance(place, world.place) + (world.sees(place, frame, margin: 0.05) ? 4 : 0)
                if cost < best?.cost ?? .infinity { best = (place, cost) }
            }
        }
        guard let place = best?.place else { return }
        world.floor.command(FloorWorld.player, [.go(place, pace: 0.8), .face(Walker.angle(from: place, to: lens))])
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        switch phase {
        case .talk:
            guard !isAsked, let person = talks.first?.person else { break }
            world.goal = Self.front(of: person, world).map { FloorGoal(world.over($0), radius: 0.6, name(of: person)) }
        case .look:
            hold(&world)
            guard let suggestion else { break }
            let gap = simd_distance(world.place, suggestion.feet)
            if gap < nearest.gap - 0.05 || gap < Self.near { nearest = (gap, world.time) }
            // Whatever is in the way there: somewhere else is a picture too.
            if world.time - nearest.at > 9, spoiled.count < 5 { spoiled.append(suggestion.feet); suggest(again: &world) }
        case .coming:
            guard run.isFramed(world), run.isSet(world), !world.isPerforming else { stepAside(&world); break }
            phase = .ready
            offer(&world)
        case .ready:
            if isInPicture(world) { world.goal = out(world).map { FloorGoal(world.over($0), radius: 0.5, "Out of the picture") } } else { world.goal = nil }
            let isPlaced = run.isSet(world) && !world.isPerforming
            if isPlaced, world.choices.isEmpty { offer(&world) }
        case .take: go(dt, &world)
        case .seen, .next, .screening: break
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    // MARK: A take

    private func isInPicture(_ world: FloorWorld) -> Bool { world.frames(isWholeShot: true).contains { world.sees(world.place, $0, margin: 0.06) } }

    private func out(_ world: FloorWorld) -> SIMD2<Float>? {
        let frames = world.frames(isWholeShot: true), village = world.plan.village.place
        if !frames.contains(where: { world.sees(village, $0, margin: 0.03) }) { return village }
        return world.wayOut(from: world.place, frames, taken: world.floor.people.filter { $0.id != FloorWorld.player }.map(\.place))
    }

    private func offer(_ world: inout FloorWorld) {
        world.title = "Everybody is ready"
        world.hint = "They all wait for your two words: one at the beginning and one at the end.".said
        world.choices = [FloorChoice("roll", "We shoot.", "Nora calls the roll, and you say when it begins")]
        if printed.count < setups.count, take == nil { world.choices.append(FloorChoice("move", "No. Another place for the camera.")) }
    }

    /// Something is wrong in most first takes. Later it depends on what people were told.
    private func trouble(_ world: inout FloorWorld) -> Slip? {
        if let next { return next }
        let chance: UInt64 = isFirst ? 85 : take == nil ? 45 : 22
        guard world.dice.next() % 100 < chance else { return nil }
        return world.pick(visible(world))
    }

    /// What could go wrong so that this picture shows it.
    private func visible(_ world: FloorWorld) -> [Slip] {
        let all = Slip.all(in: script, hasPole: true), face = inHand?.angle.favours
        let seen = all.filter { slip in (face == nil || slip.part == face || slip.kind == .hole || slip.kind == .rush) && slip.beat != Self.turn(of: script) }
        // One kind after the other, so that not every second take is about the microphone.
        let kinds = Slip.Kind.allCases.filter { kind in seen.contains { $0.kind == kind } }
        let kind = kinds[Int(world.time * 7) % max(1, kinds.count)]
        let mine = seen.filter { $0.kind == kind }
        return mine.isEmpty ? all : mine
    }

    private mutating func roll(_ world: inout FloorWorld) {
        guard !isInPicture(world) else {
            world.perform([.line("bruno", "You are in my picture, director.".said, .amused)])
            return
        }
        slip = trouble(&world)
        (next, isFirst, gift, take) = (nil, false, nil, nil)
        phase = .take
        world.goal = nil
        world.choices = []
        world.title = "Quiet on set"
        world.hint = "Look at one thing only: do you believe them?".said
        world.isInFinder = true
        spend(Self.roll, &world)
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        var manner = reading, waits: [Int: Double] = [:]
        if let slip {
            if let verb = slip.verb { manner[slip.beat].verb = verb }
            waits[slip.beat] = slip.wait
        }
        let turn = run.pass(dt, &world, reading: manner, waits: waits)
        if turn == .action { world.title = "" }
        if run.moment == .playing, let play = run.play {
            run.tire(slip?.kind == .mic && play.beat == slip?.beat)
            if play.isDone { leaveIt(play, &world) }
        }
        if turn == .quiet { report(&world) }
    }

    /// After the last word nobody has anything to do any more, and that is when something happens that nobody has written.
    private mutating func leaveIt(_ play: ScenePlay, _ world: inout FloorWorld) {
        guard gift == nil, play.silence(at: world.time) > 1.5 else { return }
        gift = world.time
        let last = script.beats.last { if case .line = $0.kind { true } else { false } }, listener = parts.first { $0 != last?.part } ?? parts[0]
        guard let id = run.parts[listener] else { return }
        let push = last?.emotion.push ?? 0
        world.floor.now(id, [.feel(push > 0.2 ? .tender : push < -0.3 ? .amused : .sad, 1), .look(.away)])
    }

    /// The word that ends a take belongs to nobody but the director.
    private mutating func cut(_ world: inout FloorWorld) {
        guard run.moment == .playing, let play = run.play, world.time - run.began > 1.5 else { return }
        let silence = play.silence(at: world.time)
        ends.append(play.isDone ? silence : -1)
        if let gift, world.time - gift > 0.9 { gifts += 1 } else { gift = nil }
        if play.isDone { take = run.inTheCan(of: cast, world) }
        run.tire(false)
        run.sayCut(&world)
        world.title = ""
        world.hint = ""
    }

    // MARK: After it

    private mutating func report(_ world: inout FloorWorld) {
        world.comeBack()
        run.reset(&world)
        world.isInFinder = false
        guard take != nil else {
            phase = .next
            world.title = "Too early"
            world.perform([.line("anna", "They were not finished. The end is missing, and it was the good part.".said, .sad)])
            world.choices = [FloorChoice("again", "Once more, please.")]
            return
        }
        phase = .seen
        let end = ends.last ?? 0
        if end > 9 { world.perform([.line("anna", say("We ran \(end, digits: 0) seconds after the last word. Somebody has to look at all of that."))]) }
        if gift != nil { world.perform([.line("anna", "That look after the last word is not on the page. I wrote it down.".said, .warm)]) }
        world.title = "What did you see?"
        world.hint = "Something was different from what you wanted. Or nothing was.".said
        var wrong = Slip.all(in: script, hasPole: true).filter { $0 != slip && $0.beat != Self.turn(of: script) }
        var others: [Slip] = []
        // One that is nearly the same, and one that is something else.
        if let slip {
            let near = wrong.filter { $0.kind == slip.kind && $0.kind != .mic }
            if !near.isEmpty { others.append(world.pick(near)) }
        }
        while others.count < 2, !wrong.isEmpty {
            let one = world.pick(wrong)
            wrong.removeAll { $0 == one || $0.kind == one.kind }
            if one.kind != slip?.kind, !others.contains(where: { $0.kind == one.kind }) { others.append(one) }
        }
        options = shuffled((slip.map { [$0] } ?? []) + others, &world).map { Optional($0) } + [nil]
        world.choices = options.enumerated().map { i, option in
            guard let option else { return FloorChoice("see.\(i)", "Nothing. That was the one.") }
            return FloorChoice("see.\(i)", option.seen(run.story.character(option.part).said), quoted(words(option.beat)))
        }
    }

    private mutating func see(_ i: Int, _ world: inout FloorWorld) {
        guard options.indices.contains(i) else { return }
        let isRight = options[i] == slip
        sights.append(isRight)
        world.stopPerforming()
        phase = .next
        world.title = "And now?"
        world.hint = missing
        guard let slip else {
            if isRight { world.perform([.line("anna", "I have nothing either. That was the one.".said, .warm)]); keep(&world); return }
            world.perform([.line("anna", "I saw nothing of the kind. For me it was a good one.".said, .neutral)])
            world.choices = [FloorChoice("print", "Print it."), FloorChoice("again", "Once more, please.")]
            return
        }
        let who = run.story.character(slip.part).said
        world.perform([.line("anna", isRight ? "That is what I have, too.".said : say("I have something else. \(slip.seen(who))."), isRight ? .warm : .neutral)])
        let person = slip.kind == .mic ? "leo" : run.parts[slip.part] ?? ""
        world.choices = [FloorChoice("tell", say("Talk to \(name(of: person)), and once more."), "Five minutes and two"), FloorChoice("print", "Print it. We cut round it.")]
    }

    private mutating func again(_ world: inout FloorWorld) {
        world.perform([.line("nora", "Back to one, please!".said)])
        for id in run.parts.values where world.floor[id]?.walker.isBusy == false { world.floor.now(id, [.look(.away)]) }
        run.reset(&world)
        world.choices = []
        phase = .ready
    }

    /// It is in the can.
    private mutating func keep(_ world: inout FloorWorld) {
        guard let take, let inHand else { return }
        printed.append(Print(setup: inHand, take: take, slip: slip))
        self.take = nil
        phase = .next
        world.title = "In the can"
        world.hint = missing
        world.choices = []
        let isOver = spent >= Self.day
        if !isOver { world.choices.append(FloorChoice("next", "The next picture.", say("\(minutes) min"))) }
        world.choices.append(FloorChoice("done", "That is the scene.", printed.count < 2 ? "In one single picture" : nil))
    }

    // MARK: The end

    private mutating func finish(_ world: inout FloorWorld) {
        let clean = printed.last { $0.slip == nil } ?? printed.last
        guard let clean else { return }
        letGo(&world)
        footage = FloorPrint(take: clean.take, eyes: .setups(printed.map(\.setup)))
        phase = .screening
        final = judge()
        world.stopPerforming()
        world.title = "Your scene"
        world.hint = ""
        world.perform([.line("frank", "Good. The pictures go to the cutting room. Come back in an hour.".said, .warm), .blink, .wait(0.6), .signal("cut")])
        world.happenings.append(.screening)
        world.choices = [FloorChoice("watch", "Show it to me again."), FloorChoice("keep", "That is my scene.")]
    }

    private func judge() -> FloorVerdict {
        let faces = parts.count { has($0) }, wide = hasWide ? 1.0 : 0
        let cover: Double = isAlone ? wide * 0.4 + Double(faces) * 0.6 : wide * 0.3 + Double(faces) * 0.35
        func share(_ all: [Bool]) -> Double { all.isEmpty ? 1 : Double(all.count { $0 }) / Double(all.count) }
        let crossed = zip(setups, setups.dropFirst()).contains { crosses($0.1.camera, run.opening) }
        let cuts = ends.map { $0 < 0 ? 0 : TakeSheet.near($0, 2.8, within: 2.2, gone: 9) }, isEarly = ends.count { $0 < 0.6 } * 2 >= max(1, ends.count { $0 < 0.6 || $0 > 5 })
        let over = max(0, spent - Self.day), good = share(printed.map { $0.slip == nil })
        var out = [
            SheetNote("The pictures", cover, say("\(printed.count) in the can"), weight: 2.5, good: "I can cut this. Every face is there when I need it.", bad: "In the cutting room somebody will ask for a face, and nobody has shot it."),
            SheetNote("The notes", share(notes), say("\(notes.count { $0 }) of \(notes.count) could be played"), weight: 2.5, good: "You told them what to do, and not what to feel. Everybody can play that.",
                      bad: "Sadder, louder, faster: nobody can play that. Tell them what they do to the other one."),
            SheetNote("Your eyes", share(sights), say("\(sights.count { $0 }) of \(sights.count) takes seen as they were"), weight: 2, good: "You looked at them and not at the monitor. You have eyes.", bad: "Anna saw more than you. In a take look at one thing only: do I believe them?"),
            SheetNote("“Cut!”", TakeSheet.mean(cuts), gifts > 0 ? say("\(gifts) looks that nobody had written") : say("\(TakeSheet.mean(ends.map { max(0, $0) }), digits: 1) seconds after the last word"), weight: 1.5,
                      good: "You let it run a little longer than the words. That is where it lives.", bad: isEarly ? "You said “Cut!” too early. After the last word, count to three. The best things come then." : "When it is over, it is over. Say it."),
            SheetNote("What you printed", good, say("\(printed.count { $0.slip == nil }) of \(printed.count) without a mistake"), weight: 2, good: "What is in the can is good.", bad: "You printed something that you knew was wrong. Now it is in the film for ever."),
            SheetNote("The day", over > 0 ? max(0, 1 - over / 30) : 1, say("\(Int(spent)) of \(Int(Self.day)) minutes"), weight: 1, good: "And everybody is home for dinner.", bad: "The day was longer than the plan. Shoot what you need, and not what you can think of."),
        ]
        if !isAlone, printed.count > 1 {
            out.append(SheetNote("The line", crossed ? 0.3 : 1, crossed ? "Crossed".said : "Never crossed".said, weight: 1, good: "They look at each other in every cut.", bad: "You went over the line. In the cut they both look the same way."))
        }
        return FloorVerdict(out, by: "frank")
    }

    // MARK: Hands

    public func interest(_ world: FloorWorld) -> String? { phase == .talk && isAsked ? talks.first?.person : nil }

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        switch phase {
        case .talk:
            guard !isAsked, let person = talks.first?.person, let there = world.floor[person], isBeside(person, world) else { return [] }
            return [FloorPrompt("direct.\(person)", "Talk to", name(of: person), at: world.over(there.place, 1.5))]
        case .look: return world.isPerforming ? [] : [FloorPrompt("here", "The camera stands here", at: world.over(world.place, 1.5))]
        case .take:
            guard run.moment == .playing, world.time - run.began > 1.5 else { return [] }
            return [FloorPrompt("cut", "Say", "Cut!".said, at: world.over(world.place, 1.5))]
        default: return []
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = world.choices[i], (kind, rest) = SetDay.split(choice.id)
            decide(kind, rest, choice, &world)
            return true
        case .use:
            guard let prompt else { return false }
            if prompt.id.hasPrefix("direct.") { open(&world); return true }
            if prompt.id == "here" { place(&world); return true }
            if prompt.id == "cut" { cut(&world); return true }
            return false
        case .leave: return phase == .look
        default: return false
        }
    }

    private mutating func decide(_ kind: String, _ rest: String, _ choice: FloorChoice, _ world: inout FloorWorld) {
        switch kind {
        case "want", "turn", "note": answer(choice, rest, &world)
        case "level": level = min(Self.levels.count - 1, max(0, Int(rest) ?? 1))
        case "line":
            world.choices = levels
            guard rest == "cross", var chosen = world.finder else {
                isLineKnown = false
                refuse(&world)
                return
            }
            chosen.support = support(chosen, world) ?? .handheld
            let people = people(world)
            if let angle = Tracking.angle(of: chosen, people) { settle(chosen, angle, people, &world) }
        case "roll": roll(&world)
        case "move":
            setups.removeLast()
            world.stopPerforming()
            seek(&world)
        case "see": see(Int(rest) ?? 0, &world)
        case "tell":
            guard let slip else { return }
            world.stopPerforming()
            talks = [Talk(subject: .note, part: slip.part, person: slip.kind == .mic ? "leo" : run.parts[slip.part] ?? "")]
            visit(&world)
        case "print":
            world.stopPerforming()
            world.perform([.line("frank", "It is your film.".said, .neutral)])
            keep(&world)
        case "again": world.stopPerforming(); again(&world)
        case "next": world.stopPerforming(); seek(&world)
        case "done": finish(&world)
        case "watch": world.happenings.append(.screening)
        case "keep":
            phase = .over
            world.choices = []
            world.perform([.line("frank", (final?.remark ?? "Once more, please.").said, final?.isPassed == true ? .warm : .determined)])
        default: break
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        letGo(&world)
        run.clear(&world)
    }

    // MARK: Somebody who has done it for years

    private mutating func suggest(again world: inout FloorWorld) {
        suggestion = suggest(world)
        nearest = (.infinity, world.time)
    }

    /// A place for the next picture that an editor would ask for, where a man with a finder can stand and another one behind him.
    private func suggest(_ world: FloorWorld) -> Suggestion? {
        let people = run.opening, talker = run.talker, other = parts.first { $0 != talker }
        guard !people.isEmpty else { return nil }
        var wanted: [AutoCrew.Angle] = []
        if !hasWide { wanted.append(.master) }
        for part in [talker, other].compactMap(\.self) where !has(part) { wanted += Self.faces(part) }
        if wanted.isEmpty { wanted = Self.faces(talker).reversed() }
        let side = side(people, world)
        for angle in wanted { if let there = spot(angle, side: side, people, world) { return there } }
        return nil
    }

    /// The pictures that belong to one of them.
    private static func faces(_ part: String) -> [AutoCrew.Angle] { part == "a" ? [.overA, .closeA] : [.overB, .closeB] }

    /// The side of the line on which the whole scene is shot. Before the first picture it can still be chosen, and whoever looks
    /// ahead takes the one from which every face can be seen.
    private func side(_ people: People, _ world: FloorWorld) -> Float? {
        guard let a = people["a"], let b = people["b"] else { return nil }
        if let first = setups.first.flatMap({ side($0.camera, people) }) { return first < 0 ? -1 : 1 }
        let usual = AutoCrew.side(a, b, world.manifest)
        func seen(from side: Float) -> Int { parts.count { part in Self.faces(part).contains { spot($0, side: side, people, world) != nil } } }
        return seen(from: usual) < seen(from: -usual) ? -usual : usual
    }

    /// Where a man with a finder would stand for this picture.
    private func spot(_ angle: AutoCrew.Angle, side: Float?, _ people: People, _ world: FloorWorld) -> Suggestion? {
        let ideal = AutoCrew.camera(angle, base: run.film.state.camera, people: people, manifest: world.manifest, side: side)
        let faces = angle.favours.flatMap { people[$0] }.map { [$0.eyes] } ?? people.sorted { $0.key < $1.key }.map(\.value.eyes)
        let middle: SIMD3<Float> = faces.reduce(.zero, +) / Float(faces.count), at = CameraGeometry(ideal).project(middle)?.frame ?? SIMD2(0.5, 0.38)
        let off = SIMD2(ideal.position.x - middle.x, ideal.position.z - middle.z)
        let scales: [Float] = [1, 0.85, 1.2, 1.45, 0.7, 1.8, 0.55, 2.2], turns: [Float] = [0, 0.2, -0.2, 0.4, -0.4, 0.62, -0.62, 0.85, -0.85, 1.1, -1.1, 1.4, -1.4]
        var found: [(suggestion: Suggestion, cost: Float)] = []
        for scale in scales {
            for turn in turns {
                let c = cos(turn), n = sin(turn), way: SIMD2<Float> = SIMD2(off.x * c - off.y * n, off.x * n + off.y * c) * scale
                let place = SIMD2(middle.x + way.x, middle.z + way.y), length = Double(scale) * ideal.focalLength
                guard let lens = Self.lenses.indices.min(by: { abs(log(Self.lenses[$0] / length)) < abs(log(Self.lenses[$1] / length)) }) else { continue }
                var camera = ideal
                camera.position = SIMD3(place.x, world.floor.ground.height(at: place) + Self.levels[1].height, place.y)
                camera.focalLength = Self.lenses[lens]
                Operator.compose(&camera, on: middle, at: at)
                let feet: SIMD2<Float> = place + SIMD2(sin(camera.yaw), cos(camera.yaw)) * 0.22
                guard world.isClear(feet), !spoiled.contains(where: { simd_distance($0, feet) < 0.4 }), let support = support(camera, world) else { continue }
                // Well on the right side of the line, because people never stand quite where they are thought to.
                if let side, let mine = self.side(camera, people), mine * side < 0.22 { continue }
                guard let kind = Tracking.angle(of: camera, people), kind.favours == angle.favours, !jumps(camera, kind, people), !faces.contains(where: { isWalled(camera.position, $0, world) }) else { continue }
                var cost: Float = abs(turn) + abs(log(scale)) * 1.1
                cost += Float(abs(log(Self.lenses[lens] / length))) + (support == .sticks ? 0 : 0.5)
                for eyes in faces where AutoCrew.isBlocked(from: camera.position, to: eyes, world.manifest) { cost += 1.5 }
                found.append((Suggestion(angle: kind, feet: feet, look: SIMD2(camera.yaw, camera.pitch), lens: lens), cost))
            }
        }
        return found.sorted { $0.cost < $1.cost }.prefix(12).first { world.reaches($0.suggestion.feet) }?.suggestion
    }

    public func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .talk:
            if isAsked { return FloorMove(world.choices.firstIndex { $0.id.hasSuffix(".good") }.map { .choose($0) } ?? (world.choices.isEmpty ? nil : .choose(0))) }
            guard let person = talks.first?.person else { return FloorMove() }
            if isBeside(person, world) { return FloorMove(.use, on: "direct.\(person)") }
            guard let goal = world.goal, world.player?.isIdle == true else { return FloorMove() }
            return FloorMove(.walk(SIMD2(goal.place.x, goal.place.z)))
        case .look:
            if let crossing = world.choices.firstIndex(where: { $0.id == "line.back" }) { return FloorMove(.choose(crossing)) }
            guard let suggestion else { return .press("done", world) }
            guard !world.isPerforming, run.isSet(world) else { return FloorMove() }
            let gap = simd_distance(world.place, suggestion.feet), wanted = Double(suggestion.lens) / Double(Self.lenses.count - 1), turn = wanted - dial
            let wheel = abs(turn) < 0.02 ? 0 : max(-0.02, min(0.02, turn))
            if gap > 1.1 { return world.player?.isIdle == true ? FloorMove(.walk(suggestion.feet)) : FloorMove() }
            let isThere = gap < Self.near, isAimed = abs(Walker.difference(world.yaw, suggestion.look.x)) < 0.025 && abs(world.pitch - suggestion.look.y) < 0.025
            return FloorMove(isThere && isAimed && wheel == 0 ? .use : nil, go: world.stepping(to: suggestion.feet, within: 0.08), look: suggestion.look, wheel: wheel)
        case .ready:
            if let goal = world.goal { return world.player?.isIdle == true ? FloorMove(.walk(SIMD2(goal.place.x, goal.place.z))) : FloorMove() }
            return .press("roll", world)
        case .take:
            if world.asked?.id == "action" { return FloorMove(.use) }
            guard let play = run.play, run.moment == .playing, play.isDone, play.silence(at: world.time) > 2.7 else { return FloorMove() }
            return FloorMove(.use)
        case .seen: return .press("see.\(options.firstIndex { $0 == slip } ?? 0)", world)
        case .next:
            if world.choices.contains(where: { $0.id == "tell" }) { return .press(spent > Self.day - 14 ? "print" : "tell", world) }
            if world.choices.contains(where: { $0.id == "again" }) { return .press("again", world) }
            let isCovered = hasWide && parts.allSatisfy { has($0) }
            return .press(isCovered || spent > Self.day - Self.setup - Self.roll || !world.choices.contains { $0.id == "next" } ? "done" : "next", world)
        case .screening: return .press("keep", world)
        case .coming, .over: return FloorMove()
        }
    }
}
