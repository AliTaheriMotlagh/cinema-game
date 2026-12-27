import Foundation
import simd
import StageModel
import Wording

/// The job with which everybody begins. Somebody calls for a thing, the player finds it, and brings it there. In the middle of
/// it the camera rolls, and then nobody moves. In the end there is coffee.
public struct RunGame: FloorGame {
    enum Phase: Equatable { case brief, fetch, thanks, take, tray, serve, ask(String), notes, over }
    /// What spoils a take from behind the camera.
    enum Fault: Hashable { case steps, seen }

    /// Where something lies, which way it looks, and where somebody stands who takes it.
    private struct Place {
        var at: SIMD3<Float>
        var turn: Float
        var feet: SIMD2<Float>
    }

    public let task = FloorTask.named("set.run")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.brief
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private(set) var errands: [Errand] = []
    private var turn = 0
    private var round = 0
    private var wares: [Ware] = []
    private var places: [String: Place] = [:]
    private(set) var inHand: Ware?
    /// Where and when it was taken.
    private var took: (at: SIMD2<Float>, time: Double) = (.zero, 0)

    // Whoever waits
    private var limit = 30.0
    private var left = 30.0
    private var since = 0.0
    private var reminders = 0
    /// An arrow points at the right thing, because somebody has looked for it long enough.
    private var isShown = false
    private var needed: [Double] = []

    // Takes in between
    private var hasRolled = false
    private var isWarned = false
    private var fault: Fault?
    private var takes: [Fault?] = []
    private var action = 0.0

    // The coffee
    private var guests: [(id: String, drink: Drink)] = []
    private var served: [String: Double] = [:]
    private var hasAsked: Set<String> = []

    /// How long nobody may move.
    private static let still = 9.0
    private static let top: Float = 0.738

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story), cast) }

    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .notes }
    private var errand: Errand { errands[min(turn, errands.count - 1)] }
    private func name(_ person: String) -> String { (CrewMember.named(person)?.name ?? person).said }

    // MARK: What lies ready

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.setUp(angle(0), &world)
        run.lightScene(&world, after: 3)
        lay(&world)
        world.title = task.title
        world.hint = "Everything that the crew may need lies ready. Listen to who calls, and bring it there."
        world.goal = FloorGoal(world.over(store(world)), radius: 1.4, "The equipment")
        world.perform([
            .line("nora", "Good, somebody with quick legs! When people here need something, they call on the radio, and you bring it to them.".said, .warm),
            .line("nora", "Everything lies ready over there. And when the bell rings and the red lamp burns, you stand still like a tree.".said, .determined),
        ])
    }

    /// First the widest picture, because in that one it is hardest not to be seen.
    private func angle(_ take: Int) -> AutoCrew.Angle {
        let all = SceneRun.setups(run.talker, isAlone: run.script.marks.count < 2)
        return take == 0 ? .master : all.first { $0 != .master } ?? .master
    }

    /// In front of the two tables.
    private func store(_ world: FloorWorld) -> SIMD2<Float> {
        let feet = world.plan.tables.map { $0.place + SIMD2(sin($0.facing), cos($0.facing)) * 0.8 }
        return feet.reduce(.zero, +) / Float(max(feet.count, 1))
    }

    private mutating func lay(_ world: inout FloorWorld) {
        clearStore(&world)
        let drawn = Errand.draw(&world.dice, knows: round > 0), front = store(world)
        (errands, turn, needed, takes, places) = (drawn.errands, 0, [], [], [:])
        wares = drawn.small + drawn.large
        for (i, table) in world.plan.tables.enumerated() {
            world.things.append(Exhibit(id: "run.table.\(i)", item: "table", model: "folding", position: world.over(table.place), turn: table.facing))
            let ahead = SIMD2(sin(table.facing), cos(table.facing)), along = SIMD2(ahead.y, -ahead.x)
            for (side, ware) in zip([Float(-0.22), 0.22], drawn.small.dropFirst(i * 2)) {
                let spot = table.place + along * side
                places[ware.id] = Place(at: world.over(spot, Self.top + ware.lift), turn: table.facing, feet: world.floor.ground.nearest(spot + ahead * 0.7))
            }
        }
        for (spot, ware) in zip(world.plan.stores, drawn.large) {
            let others = world.plan.stores.filter { $0 != spot }.map { Walker.Obstacle(at: $0, radius: 0.3) }
            let feet = world.feet(at: spot, from: front, others: others), way = feet - spot
            places[ware.id] = Place(at: world.over(spot), turn: atan2(way.x, way.y), feet: feet)
        }
        for ware in wares { put(ware, &world) }
    }

    private static func id(_ ware: Ware) -> String { "run.ware.\(ware.id)" }

    /// Lays something where it belongs.
    private func put(_ ware: Ware, _ world: inout FloorWorld) {
        guard let place = places[ware.id] else { return }
        world.things.append(Exhibit(id: Self.id(ware), item: ware.item, model: ware.model, position: place.at, turn: place.turn))
    }

    private func clearStore(_ world: inout FloorWorld) { world.things.removeAll { $0.id.hasPrefix("run.") } }

    /// Whatever lies there and can be reached, the nearest first. What is straight ahead counts as nearer.
    private func reachable(_ world: FloorWorld) -> [(ware: Ware, at: SIMD3<Float>)] {
        guard let me = world.player else { return [] }
        let ahead = me.walker.ahead
        return wares.compactMap { ware -> (ware: Ware, at: SIMD3<Float>, far: Float)? in
            guard let thing = world.things.first(where: { $0.id == Self.id(ware) }) else { return nil }
            let gap = SIMD2(thing.position.x, thing.position.z) - world.place, far = simd_length(gap)
            guard far < 1.25 else { return nil }
            return (ware, thing.position, far + (1 - simd_dot(gap / max(far, 0.01), ahead)) * 0.55)
        }
        .sorted { $0.far < $1.far }.map { ($0.ware, $0.at) }
    }

    // MARK: Somebody calls

    private mutating func call(_ world: inout FloorWorld) {
        phase = .fetch
        (since, reminders, isShown, hasRolled) = (world.time, 0, false, false)
        let way = ways(world, from: world.place)
        // Whoever has to think first gets the time for it.
        limit = way + (errand.isNamed ? 16 : 22) + (turn == 0 ? 10 : 0)
        left = limit
        world.perform([.noise(.radio), .wait(0.2), .line(errand.ware.who, errand.words.said)])
        tell(&world)
    }

    /// Seconds for the way to the thing and on to whoever wants it.
    private func ways(_ world: FloorWorld, from here: SIMD2<Float>) -> Double {
        guard let feet = places[errand.ware.id]?.feet, let there = world.floor[errand.ware.who]?.place else { return 12 }
        return Double(simd_distance(here, feet) + simd_distance(feet, there)) * 1.3 / 1.2
    }

    /// What stands at the top: who waits and for what, and what is in the hands.
    private func tell(_ world: inout FloorWorld) {
        world.title = inHand.map { say("In your hands: \($0.short)") } ?? say("\(name(errand.ware.who)) needs something")
        world.hint = errand.words
    }

    private mutating func take(_ ware: Ware, _ world: inout FloorWorld) {
        if inHand != nil { layBack(&world) }
        guard let i = world.things.firstIndex(where: { $0.id == Self.id(ware) }) else { return }
        let thing = world.things.remove(at: i)
        inHand = ware
        took = (world.place, world.time)
        world.hold(FloorWorld.player, ware.held(thing))
        world.burden = ware.burden
        world.noise(.lift, at: thing.position)
        tell(&world)
    }

    private mutating func layBack(_ world: inout FloorWorld) {
        guard let ware = inHand else { return }
        letGo(&world)
        put(ware, &world)
        if let place = places[ware.id] { world.noise(.put, at: place.at) }
        tell(&world)
    }

    private mutating func letGo(_ world: inout FloorWorld) {
        inHand = nil
        world.hold(FloorWorld.player, nil)
        world.burden = 1
    }

    private mutating func give(to person: String, _ world: inout FloorWorld) {
        guard let ware = inHand else { return }
        world.stopPerforming()
        look(person, &world)
        guard person == errand.ware.who else {
            world.perform([.line(person, say("That is not for me. \(name(errand.ware.who)) has called for it."), .amused)])
            return
        }
        guard ware == errand.ware else {
            errands[turn].slips += 1
            errands[turn].isNamed = false
            isShown = true
            world.perform([.line(person, say("This is called \(quoted(ware.short)). I need something else."), .amused), .line(person, errand.words.said)])
            tell(&world)
            return
        }
        errands[turn].share = max(0, left / limit)
        needed.append(world.time - since)
        let thing = world.held[FloorWorld.player]?.exhibit
        letGo(&world)
        world.noise(.put, at: world.over(world.floor[person]?.place ?? world.place, 1))
        (phase, world.goal, world.gauges) = (.thanks, nil, [])
        // Small things stay in their hands for a moment, and what has legs stands beside them from now on.
        var steps: [FloorWorld.Step] = [.line(person, ware.why.said, .warm), .wait(0.5)]
        if let thing, person != run.who(.camera), ware.grip == .small || ware.grip == .broad {
            steps = [.hold(person, ware.held(thing))] + steps + [.hold(person, nil)]
        } else if var thing, let spot = beside(person, world) {
            (thing.id, thing.position) = ("run.brought.\(turn)", world.over(spot))
            world.things.append(thing)
        }
        world.title = say("You brought the right thing")
        world.hint = ""
        world.perform(steps)
    }

    /// Whoever gets something looks up, unless they have a camera on the shoulder.
    private func look(_ person: String, _ world: inout FloorWorld) {
        guard let there = world.floor[person] else { return }
        if person == run.who(.camera) { world.floor.now(person, [.look(.actor(FloorWorld.player))]); return }
        world.floor.command(person, [.look(.actor(FloorWorld.player)), .face(Walker.angle(from: there.place, to: world.place))])
    }

    /// Room for a stand beside somebody, where no picture shows it.
    private func beside(_ person: String, _ world: FloorWorld) -> SIMD2<Float>? {
        guard let there = world.floor[person] else { return nil }
        let frames = world.frames(isWholeShot: true)
        for reach in [Float(0.75), 1, 1.3] {
            for step in 0 ..< 12 {
                let angle = there.walker.facing + .pi / 2 + Float(step) / 12 * 2 * .pi, spot = there.place + SIMD2(sin(angle), cos(angle)) * reach
                guard world.isClear(spot, radius: 0.32), simd_distance(spot, world.place) > 0.6, !frames.contains(where: { world.sees(spot, $0, margin: 0.08) }) else { continue }
                return spot
            }
        }
        return nil
    }

    private mutating func fetch(_ dt: Float, _ world: inout FloorWorld) {
        let wanted = errand.ware, isRight = inHand == wanted
        if !world.isPerforming || inHand != nil { left -= Double(dt) }
        // They change their minds, but only when somebody is on the way already.
        if let whim = errand.whim, isRight, !world.isPerforming, simd_distance(took.at, world.place) > 1.4 {
            errands[turn].ware = whim
            errands[turn].whim = nil
            let more = ways(world, from: world.place) + 14
            (limit, left, since, isShown) = (max(limit, left + more), left + more, world.time, false)
            world.perform([.noise(.radio), .line(whim.who, "Stop, stop! I have looked again, and I was wrong.".said, .amused), .line(whim.who, whim.need.said)])
            tell(&world)
            return
        }
        if errand.meetsTake, !hasRolled, inHand != nil, !world.isPerforming, simd_distance(took.at, world.place) > 1.3 || world.time - took.time > 4, run.isFramed(world), run.isSet(world) {
            roll(&world)
            return
        }
        if !isShown, inHand == nil, world.time - since > (errand.isNamed ? 16 : 26) { isShown = true }
        point(&world, at: wanted, isRight: isRight)
        world.gauges = [FloorGauge("wait", say("\(name(wanted.who)) is waiting"), max(0, left) / limit, good: 0.3 ... 1, text: say("\(max(0, Int(left.rounded(.up)))) seconds"))]
        if !world.isPerforming, left < (reminders == 0 ? limit * 0.3 : 0), reminders < 2 {
            world.perform([.noise(.radio), .line(wanted.who, (reminders == 0 ? "Where is it? I am waiting." : "We are all waiting now. Please bring it!").said, .determined)])
            reminders += 1
        }
    }

    /// The arrow: to the store, to the thing itself when it takes too long, and to whoever has called.
    private func point(_ world: inout FloorWorld, at wanted: Ware, isRight: Bool) {
        if isRight || inHand != nil && !isShown {
            world.goal = world.floor[wanted.who].map { FloorGoal(world.over($0.place), radius: 1.2, name(wanted.who)) }
        } else if isShown, let place = places[wanted.id] {
            world.goal = FloorGoal(place.at, radius: 0.5, wanted.name)
        } else {
            let front = store(world)
            world.goal = simd_distance(front, world.place) > 2.6 ? FloorGoal(world.over(front), radius: 1.4, "The equipment") : nil
        }
    }

    // MARK: Nobody moves

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .take
        (hasRolled, isWarned, fault) = (true, false, nil)
        (world.goal, world.gauges) = (nil, [])
        world.title = "Quiet on set"
        world.hint = "The camera rolls. Stand still and wait until the bell rings again. The microphone hears every step."
        // There is something to watch while one stands still, and it shows who is in the picture.
        world.isFeedWanted = true
        // Whoever was on the way stops. If that is in the picture, they have a few seconds to get out of it.
        world.floor.command(FloorWorld.player, [])
        run.rollShort(&world)
    }

    private mutating func freeze(_ dt: Float, _ world: inout FloorWorld) {
        let step = run.pass(dt, &world)
        if step == .action {
            action = world.time
            world.title = "Do not move"
            world.goal = nil
        }
        switch run.moment {
        case .rolling: warn(&world)
        case .playing:
            let past = world.time - action, isSpoken = world.inScene.contains { world.floor.isSpeaking($0) }
            if world.intruders.contains(FloorWorld.player), past > 0.4 { spoil(.seen, &world) } else if past > 0.8, world.player?.walker.speed ?? 0 > 0.45 { spoil(.steps, &world) } else if past > Self.still, !isSpoken || past > Self.still + 5 {
                run.breakOff(&world, [.line("frank", "Cut! Thank you. That was wonderfully quiet.".said, .warm)])
            }
        case .cutting: break
        case .ready:
            guard step == .quiet else { return }
            takes.append(fault)
            world.isFeedWanted = false
            world.comeBack()
            run.reset(&world)
            if takes.count == 1 { run.setUp(angle(1), &world) }
            phase = .fetch
            since = world.time
            tell(&world)
        }
    }

    /// Before "Action!" there is still time to get out of the picture.
    private mutating func warn(_ world: inout FloorWorld) {
        let frames = world.frames(isWholeShot: true), isSeen = frames.contains { world.sees(world.place, $0) }
        if isSeen, !isWarned {
            isWarned = true
            world.hint = "You are in the picture. Get out of it quickly, and then do not move."
            world.goal = world.wayOut(from: world.place, frames).map { FloorGoal(world.over($0), radius: 0.35, "Out of the picture|a place") }
        } else if !isSeen, isWarned, world.goal != nil {
            world.goal = nil
            world.hint = "Here nobody sees you. And now do not move."
        }
    }

    /// The take is over, and everybody knows because of whom.
    private mutating func spoil(_ fault: Fault, _ world: inout FloorWorld) {
        self.fault = fault
        for person in world.floor.people where person.id != FloorWorld.player && person.id != run.who(.camera) { world.floor.now(person.id, [.look(.actor(FloorWorld.player))]) }
        switch fault {
        case .steps: run.breakOff(&world, [.line("leo", "Steps! I hear somebody walking.".said, .determined), .line("frank", "Cut! When the red lamp burns, nobody walks. Nobody!".said, .angry)])
        case .seen: run.breakOff(&world, [.line("bruno", "Who is that in my picture?".said, .suspicious), .line("frank", "Cut! Whoever is not in the script stays out of the picture, please.".said, .angry)])
        }
    }

    // MARK: Coffee

    private mutating func brew(_ world: inout FloorWorld) {
        phase = .tray
        served = [:]
        hasAsked = []
        // The table with the fewest things on it. The rest of them goes back into the cases.
        let tables = world.plan.tables.indices, small = wares.prefix(4).map(\.id)
        func lying(_ table: Int) -> [String] { small.dropFirst(table * 2).prefix(2).filter { id in world.things.contains { $0.id == "run.ware.\(id)" } } }
        guard let table = tables.min(by: { lying($0).count < lying($1).count }) else { return }
        let gone = Set(lying(table).map { "run.ware.\($0)" })
        world.things.removeAll { gone.contains($0.id) }
        let post = world.plan.tables[table], ahead = SIMD2(sin(post.facing), cos(post.facing))
        places["tray"] = Place(at: world.over(post.place, Self.top), turn: post.facing, feet: world.floor.ground.nearest(post.place + ahead * 0.7))
        world.things.append(Exhibit(id: "run.tray", item: "prop", model: "tray", position: world.over(post.place, Self.top), turn: post.facing))
        let people = ["frank"] + ["anna", "viktor", "helen", "mina"].shuffled(using: &world.dice).prefix(2)
        guests = zip(people.shuffled(using: &world.dice), Drink.allCases).map { ($0, $1) }
        world.title = "Coffee for three"
        let words = say("\(name(guests[0].id)) drinks it black, \(name(guests[1].id)) takes milk, and \(name(guests[2].id)) wants tea.")
        world.hint = words
        world.goal = FloorGoal(world.over(post.place, Self.top), radius: 0.8, "The tray")
        world.perform([.line("nora", "And now the most important thing of the whole day: the coffee. The tray stands on the table.".said, .warm), .line("nora", words)])
    }

    private mutating func lift(_ world: inout FloorWorld) {
        guard let i = world.things.firstIndex(where: { $0.id == "run.tray" }) else { return }
        let tray = world.things.remove(at: i)
        world.hold(FloorWorld.player, Held(tray, at: SIMD3(0, 1, 0.38), hands: [SIMD3(0.2, 0.02, 0), SIMD3(-0.2, 0.02, 0)]))
        world.burden = 0.7
        world.noise(.lift, at: tray.position)
        phase = .serve
        // Nobody says it twice, but everybody may be asked.
        world.title = "Who wanted what?"
        world.hint = "Go to each of the three, and give them what they drink."
        // The nearest one first, so that nothing gets cold.
        guests.sort { world.distance(to: $0.id) < world.distance(to: $1.id) }
    }

    private var next: (id: String, drink: Drink)? { guests.first { served[$0.id] == nil } }

    private mutating func serve(_ person: String, _ world: inout FloorWorld) {
        phase = .ask(person)
        look(person, &world)
        world.goal = nil
        world.title = say("What does \(name(person)) drink?")
        world.hint = ""
        offer(person, &world)
    }

    private func offer(_ person: String, _ world: inout FloorWorld) {
        world.choices = Drink.allCases.map { FloorChoice("want.\($0.rawValue)", $0.name) }
        if !hasAsked.contains(person) { world.choices.append(FloorChoice("ask", "I ask them.", "That is allowed, but it counts only half")) }
    }

    private mutating func answer(_ choice: String, for person: String, _ world: inout FloorWorld) {
        guard let drink = guests.first(where: { $0.id == person })?.drink else { return }
        world.stopPerforming()
        guard choice != "ask" else {
            hasAsked.insert(person)
            world.perform([.line(person, drink.wish.said, .warm)])
            offer(person, &world)
            return
        }
        let isRight = choice == drink.rawValue
        served[person] = isRight ? hasAsked.contains(person) ? 0.5 : 1 : 0
        world.choices = []
        world.noise(.put, at: world.over(world.place, 1))
        world.perform([.line(person, (isRight ? drink.thanks : "This is not what I drink, but it is warm. Thank you.").said, isRight ? .warm : .amused)])
        phase = .serve
        world.title = "Who wanted what?"
        if next == nil { letGo(&world) }
    }

    // MARK: What came of it

    private func notes() -> [SheetNote] {
        let right = TakeSheet.mean(errands.map { $0.slips == 0 ? 1 : $0.slips == 1 ? 0.35 : 0 }), quick = TakeSheet.mean(errands.map { min(1, $0.share / 0.3) })
        let quiet = TakeSheet.mean(takes.map { $0 == nil ? 1 : 0 }), first = takes.compactMap(\.self).first, cups = guests.map { served[$0.id] ?? 0 }
        return [
            SheetNote("The right thing", right, say("\(errands.count { $0.slips == 0 }) of \(errands.count) at once"), weight: 3, good: "You know the things by their names, and you know what they are good for. That is half of this job.",
                      bad: "You brought the wrong things. First listen to what somebody wants to do. Then look at what does it."),
            SheetNote("In time|for work", quick, say("\(TakeSheet.mean(needed), digits: 0) seconds each time"), weight: 1.5, good: "Nobody had to wait for you.", bad: "They waited too long for you. On a set forty people stand still while one of them waits."),
            SheetNote("Quiet in the take", quiet, (first == nil ? "Not a single step" : first == .steps ? "Steps on the sound" : "You were in the picture").said, weight: 2, good: "When the bell rang, you were a tree. Thank you.",
                      bad: first == .seen ? "You stood in the picture. When the bell rings, look where the camera looks, and go behind it." : "You walked while the camera was rolling. When the red lamp burns, nobody walks, whatever they carry."),
            SheetNote("The coffee", TakeSheet.mean(cups), say("\(cups.count { $0 > 0 }) of \(cups.count) right"), weight: 1, good: "And everybody has got their coffee. People remember that for years.", bad: "You mixed up the drinks. Listen once and say it to yourself on the way."),
        ]
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        let verdict = FloorVerdict(notes(), by: "nora")
        if verdict.score >= best?.score ?? 0 { best = verdict }
        world.title = "What Nora thinks"
        (world.hint, world.goal, world.gauges) = ("", nil, [])
        world.perform([.line("nora", verdict.remark.said, verdict.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(verdict))
        world.choices = best?.isPassed == true ? [FloorChoice("keep", "That was my round for today.")] : run.goHome
        world.choices.append(FloorChoice("again.next", "One more round, please.", "Other things, and nobody tells you their names"))
    }

    private mutating func again(_ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        round += 1
        lay(&world)
        run.setUp(angle(0), &world)
        phase = .brief
        world.title = task.title
        world.perform([.line("nora", "Good, here we go again. This time they only say what they want to do.".said, .warm)])
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        switch phase {
        case .brief: if !world.isPerforming { call(&world) }
        case .fetch: fetch(dt, &world)
        case .thanks:
            guard !world.isPerforming else { return }
            for member in CrewMember.all where member.id != run.who(.camera) { world.floor.sendHome(member.id) }
            turn += 1
            if turn < errands.count { call(&world) } else { brew(&world) }
        case .take: freeze(dt, &world)
        case .tray, .ask, .notes: break
        case .serve:
            if let next { world.goal = world.floor[next.id].map { FloorGoal(world.over($0.place), radius: 1.2, name(next.id)) } } else if !world.isPerforming { judge(&world) }
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        switch phase {
        case .fetch:
            var out: [FloorPrompt] = []
            if let inHand {
                // Among several people it is meant for the one who has called.
                let people = near(CrewMember.all.map(\.id), world), caller = errand.ware.who
                out += (people.contains(caller) ? [caller] : people).map { FloorPrompt("run.give.\($0)", "Give it to", name($0), at: world.over(world.floor[$0]?.place ?? world.place, 1.3)) }
                if let place = places[inHand.id], world.distance(to: place.at) < 1.25 { out.append(FloorPrompt("run.back", "Put it back|where it lay", at: place.at)) }
            }
            if let first = reachable(world).first { out.append(FloorPrompt("run.take.\(first.ware.id)", "Take:", first.ware.name, at: first.at)) }
            return out
        case .tray: return places["tray"].map { world.distance(to: $0.at) < 1.3 ? [FloorPrompt("run.tray", "Take the tray", at: $0.at)] : [] } ?? []
        case .serve: return near(guests.map(\.id).filter { served[$0] == nil }, world).map { FloorPrompt("run.serve.\($0)", "Offer something to", name($0), at: world.over(world.floor[$0]?.place ?? world.place, 1.3)) }
        default: return []
        }
    }

    private func near(_ people: [String], _ world: FloorWorld) -> [String] { people.filter { world.distance(to: $0) < 1.75 } }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "want", "ask": if case let .ask(person) = phase { answer(choice.kind == "ask" ? "ask" : choice.rest, for: person, &world) }
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("nora", (final?.isPassed == true ? "Go and drink a coffee yourself. You have earned it." : "Everybody here began like that, me too. Come back tomorrow.").said, .warm)])
            case "again": again(&world)
            default: break
            }
            return true
        case .use:
            guard let prompt, prompt.id.hasPrefix("run.") else { return false }
            let parts = prompt.id.split(separator: ".").map(String.init), rest = parts.count > 2 ? parts[2] : ""
            switch parts[1] {
            case "take": if let ware = wares.first(where: { $0.id == rest }) { take(ware, &world) }
            case "back": layBack(&world)
            case "give": give(to: rest, &world)
            case "tray": lift(&world)
            case "serve": serve(rest, &world)
            default: break
            }
            return true
        case let .walk(place): return walk(to: place, &world)
        case .gesture, .finder: return inHand != nil || phase == .serve
        default: return false
        }
    }

    /// A tap on a thing brings the feet in front of it, and the eyes on it.
    private func walk(to place: SIMD2<Float>, _ world: inout FloorWorld) -> Bool {
        guard phase == .fetch || phase == .tray, world.player?.walker.isBusy == false else { return false }
        let lying = phase == .tray ? ["tray"] : wares.filter { ware in world.things.contains { $0.id == Self.id(ware) } }.map(\.id)
        let all = lying.compactMap { places[$0] }, near = all.min { simd_distance(SIMD2($0.at.x, $0.at.z), place) < simd_distance(SIMD2($1.at.x, $1.at.z), place) }
        guard let near, simd_distance(SIMD2(near.at.x, near.at.z), place) < 0.5 else { return false }
        world.floor.command(FloorWorld.player, [.go(near.feet, pace: 0.95), .face(Walker.angle(from: near.feet, to: SIMD2(near.at.x, near.at.z)))])
        return true
    }

    public mutating func end(_ world: inout FloorWorld) {
        letGo(&world)
        clearStore(&world)
        for i in world.lamps.indices { world.lamps[i].isOn = false }
        run.clear(&world)
    }
}

// MARK: Whoever has done it for years

public extension RunGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .fetch:
            let wanted = errand.ware
            if inHand == wanted { return isBeside(wanted.who, world) ? FloorMove(.use, on: "run.give.\(wanted.who)") : go(to: wanted.who, world) }
            guard let place = places[wanted.id] else { return FloorMove() }
            // Whoever has it in their back goes to it as if it were far away, and that turns them round.
            if reachable(world).first?.ware == wanted, world.effort(to: place.at) < FloorWorld.arm, world.player?.isIdle == true { return FloorMove(.use, on: "run.take.\(wanted.id)") }
            return go(to: SIMD2(place.at.x, place.at.z), world)
        case .take:
            guard run.moment == .rolling, world.player?.isIdle == true, let goal = world.goal else { return FloorMove() }
            return FloorMove(.walk(SIMD2(goal.place.x, goal.place.z)))
        case .tray:
            guard let place = places["tray"] else { return FloorMove() }
            return world.distance(to: place.at) < 1.2 && world.player?.isIdle == true ? FloorMove(.use, on: "run.tray") : go(to: SIMD2(place.at.x, place.at.z), world)
        case .serve:
            guard let next else { return FloorMove() }
            return isBeside(next.id, world) ? FloorMove(.use, on: "run.serve.\(next.id)") : go(to: next.id, world)
        case let .ask(person): return .press("want.\(guests.first { $0.id == person }?.drink.rawValue ?? "")", world)
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.next", world)
        case .brief, .thanks, .over: return FloorMove()
        }
    }

    /// As near as one gets: next to them, or a long arm away where a camera or a table leaves no room.
    private func isBeside(_ person: String, _ world: FloorWorld) -> Bool {
        if world.distance(to: person) < 1.5 { return true }
        guard world.player?.isIdle == true, let place = DirectGame.front(of: person, world) else { return false }
        return simd_distance(place, world.place) < 0.3 && world.distance(to: person) < FloorWorld.arm - 0.3
    }

    private func go(to person: String, _ world: FloorWorld) -> FloorMove {
        guard world.player?.isIdle == true, let place = DirectGame.front(of: person, world) else { return FloorMove() }
        return FloorMove(.walk(place))
    }

    private func go(to place: SIMD2<Float>, _ world: FloorWorld) -> FloorMove { FloorMove(world.player?.isIdle == true ? .walk(place) : nil) }
}
