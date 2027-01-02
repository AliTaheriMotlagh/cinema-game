import Foundation
import simd
import StageModel
import Wording

/// The minutes before a take. Something is always wrong on a set, and whoever finds it before the camera does saves the take.
/// Then the player calls the roll, word by word, and hears what comes of everything that they have missed.
public struct CallGame: FloorGame {
    enum Phase: Equatable { case brief, search, stand, roll(Word), take, mend, notes, over }

    /// What can be wrong.
    enum Kind: String, CaseIterable, Hashable, Sendable { case cup, cable, mobile, radio, guest, mark, box, stand }

    /// The words that bring a set to a take, in their order.
    enum Word: String, CaseIterable, Hashable, Sendable {
        case looks, positions, quiet, sound, camera

        var words: String {
            switch self {
            case .looks: "Last looks, please!"
            case .positions: "First positions, please!"
            case .quiet: "Quiet on set, please!"
            case .sound: "Roll sound."
            case .camera: "Roll camera."
            }
        }

        /// Who says why another word was too early, and how.
        var objection: (who: String, words: String) {
            switch self {
            case .looks: ("helen", "Wait! I have not looked at their faces yet. Skin shines after ten minutes under the lamps.")
            case .positions: ("frank", "Too early. The actors do not stand where the scene begins yet.")
            case .quiet: ("leo", "In this noise? First everybody has to be quiet. Then the machines may run.")
            case .sound: ("bruno", "The sound comes first. My camera only rolls when Leo is ready.")
            case .camera: ("leo", "My recorder is running already. Now only the camera is missing.")
            }
        }

        var next: Word? { Self.allCases.firstIndex(of: self).flatMap { $0 + 1 < Self.allCases.count ? Self.allCases[$0 + 1] : nil } }
    }

    /// One thing that is wrong, or one that only looks as if it were.
    struct Fault: Hashable, Sendable {
        var kind: Kind?
        var at: SIMD3<Float>
        var feet: SIMD2<Float>
        /// From how far one can lay a hand on it.
        var reach: Float
        /// Whoever it is about: the one in the picture, or the actor whose mark is gone.
        var person = ""
        /// What it is, when it belongs to the scene.
        var name = ""
        var isDone = false
        var isShown = false
    }

    public let task = FloorTask.named("set.call")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.brief
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private(set) var faults: [Fault] = []
    /// Things that belong to the scene. Whoever clears them away has not read the page.
    private(set) var props: [Fault] = []
    private var round = 0
    private var limit = 100.0
    private var left = 100.0
    /// When the last thing was found.
    private var since = 0.0
    private var hasHinted = false
    private var hasBox = false
    /// Where the box can go, from the moment it is in the arms.
    private var exit: SIMD2<Float>?
    private var noises: [Kind: Double] = [:]
    /// What nobody had found when the time was over.
    private var missed: [Kind] = []
    private var wrong = 0
    private var action = 0.0
    private var isBroken = false
    /// The film camera has caught the player in this take.
    private var wasSeen = false
    private var hasComplained = false

    static let count = 5
    private static let top: Float = 0.738
    private static let still = 9.0

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story), cast) }

    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .notes }
    /// How many of them the player has found so far.
    var found: Int { faults.count(where: \.isDone) }
    var isSearching: Bool { phase == .search }
    private func name(_ person: String) -> String { (CrewMember.named(person)?.name ?? person).said }

    // MARK: What is wrong today

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.setUp(.master, &world)
        run.lightScene(&world, after: 1)
        lay(&world)
        world.title = task.title
        world.hint = rule
        world.perform([
            .line("nora", say("In a moment we shoot. But \(Self.count) things are still wrong on this set. Find them before the camera does."), .determined),
            .line("nora", rule),
        ])
    }

    /// What may stay, because it stands in the script.
    private var rule: String { props.count == 2 ? say("Only leave these two where they are, they belong to the scene: \(props[0].name.said) and \(props[1].name.said).") : "" }

    private mutating func lay(_ world: inout FloorWorld) {
        clear(&world)
        (faults, props, noises, missed, wrong, isBroken, hasComplained) = ([], [], [:], [], 0, false, false)
        for (i, table) in world.plan.tables.enumerated() {
            world.things.append(Exhibit(id: "call.table.\(i)", item: "table", model: "folding", position: world.over(table.place), turn: table.facing))
        }
        layProps(&world)
        // Something for the ears is always among them, because half of this work is listening.
        let loud: Kind = world.pick([.mobile, .radio])
        let others = Kind.allCases.filter { $0 != loud }.shuffled(using: &world.dice)
        for kind in [loud] + others where faults.count < Self.count { if let fault = make(kind, &world) { faults.append(fault) } }
        limit = round == 0 ? 110 : 85
        left = limit
    }

    private mutating func layProps(_ world: inout FloorWorld) {
        let shelves = world.plan.shelves, names = Self.belongings[world.manifest.id.replacingOccurrences(of: HallBuilder.suffix, with: "")] ?? []
        for (i, prop) in names.enumerated() {
            var place = SIMD3<Float>.zero, turn: Float = 0.4 + Float(i)
            if shelves.indices.contains(i) { (place, turn) = (shelves[i].at, shelves[i].turn) } else if let spot = spot(&world, isSeen: true) { place = Self.ground(spot, world) } else { continue }
            var fault = Fault(kind: nil, at: place, feet: .zero, reach: 1.2, name: prop.name)
            stand(&fault, world)
            props.append(fault)
            world.things.append(Exhibit(id: "call.prop.\(i)", item: "prop", model: prop.model, position: place, turn: turn))
        }
    }

    private static let belongings: [String: [(model: String, name: String)]] = [
        "office": [("reel", "the film reel"), ("phone", "the telephone")], "alley": [("umbrella", "the umbrella"), ("torch", "the torch")], "living": [("book", "the book"), ("vase", "the vase")],
        "desert": [("canteen", "the canteen"), ("hat", "the hat")], "stage": [("candle", "the candle"), ("letter", "the letter")],
        "cafe": [("news", "the newspaper"), ("tray", "the tray")], "interview": [("phone", "the telephone"), ("photo", "the photograph")], "ward": [("hat", "the hat"), ("news", "the newspaper")],
        "yard": [("book", "the book"), ("candle", "the candle")], "school": [("letter", "the letter"), ("book", "the book")], "roof": [("torch", "the torch"), ("hat", "the hat")], "bureau": [("letter", "the letter"), ("reel", "the film reel")],
        "parlour": [("book", "the book"), ("candle", "the candle")], "cinema": [("hat", "the hat"), ("news", "the newspaper")], "vault": [("letter", "the letter"), ("candle", "the candle")], "castle": [("candle", "the candle"), ("letter", "the letter")],
        "tower": [("bottle", "the bottle"), ("letter", "the letter")], "premiere": [("letter", "the letter"), ("hat", "the hat")], "florist": [("news", "the newspaper"), ("vase", "the vase")],
    ]

    /// On the floor of the scene, or on the cloth that lies there.
    private static func ground(_ place: SIMD2<Float>, _ world: FloorWorld) -> SIMD3<Float> { world.over(place, world.plan.cloth) }

    /// Where it is now. Things stay where they are, and people walk about.
    private func place(of fault: Fault, _ world: FloorWorld) -> SIMD3<Float> {
        guard fault.kind == .guest, let person = world.floor[fault.person] else { return fault.at }
        return world.over(person.place, 1.3)
    }

    /// The film camera is in the way too, although it is no piece of furniture, and it may still be on its way to where it will stand.
    private static func cameras(_ frames: [FilmFrame]) -> [Walker.Obstacle] {
        frames.map { Walker.Obstacle(at: SIMD2<Float>($0.camera.position.x, $0.camera.position.z), radius: 0.3) }
    }

    /// Where somebody stands to reach it, beside everybody who stands there already.
    private func stand(_ fault: inout Fault, _ world: FloorWorld) {
        let place = SIMD2<Float>(fault.at.x, fault.at.z)
        let people: [Walker.Obstacle] = world.floor.people.filter { $0.id != FloorWorld.player && simd_distance($0.place, place) < 2 }.map { Walker.Obstacle(at: $0.place, radius: 0.24) }
        fault.feet = world.feet(at: place, from: world.place, others: people + Self.cameras(world.frames(isWholeShot: true)))
        fault.reach = max(1.2, simd_distance(fault.feet, place) + 0.4)
    }

    private mutating func make(_ kind: Kind, _ world: inout FloorWorld) -> Fault? {
        var fault = Fault(kind: kind, at: .zero, feet: .zero, reach: 1.2)
        let marks = world.tape.filter { $0.id.hasPrefix("mark.") }, table = world.plan.tables.first.map { world.over($0.place, Self.top) }, other = world.plan.tables.last.map { world.over($0.place, Self.top) }
        switch kind {
        case .cup:
            if world.plan.shelves.count > 2 { fault.at = world.plan.shelves[2].at } else if let place = spot(&world, isSeen: true) { fault.at = Self.ground(place, world) } else { return nil }
            add("cup", "prop", "cup", fault.at, &world)
        case .cable:
            guard let place = spot(&world, isSeen: nil) else { return nil }
            fault.at = Self.ground(place, world)
            add("cable", "prop", "cable", fault.at, turn: 0.7, &world)
        case .mobile:
            guard let table else { return nil }
            fault.at = table
            add("mobile", "prop", "mobile", table, &world)
        case .radio:
            guard let other else { return nil }
            fault.at = other
            add("radio", "prop", "radio", other, turn: world.plan.tables.last?.facing ?? 0, &world)
        case .guest:
            guard let place = spot(&world, isSeen: true, radius: 0.34) else { return nil }
            fault.person = world.pick(["helen", "viktor", "mina"])
            fault.at = world.over(place, 1.3)
            let middle: SIMD2<Float> = Self.middle(marks.map(\.place))
            world.floor.command(fault.person, [.go(place, pace: 0.9), .face(Walker.angle(from: place, to: middle))])
        case .mark:
            // Whoever has no mark stands somewhere, and not in the light. Behind a table there may be only one way to the mark, and
            // nobody may stand in that.
            let copy = world
            func stray(_ mark: TapeMark) -> SIMD2<Float>? {
                let others: [SIMD2<Float>] = marks.filter { $0.id != mark.id }.map(\.place), still = others.map { Walker.Obstacle(at: $0, radius: 0.24) } + Self.cameras(copy.frames(isWholeShot: true))
                return (0 ..< 12).lazy.map { step -> SIMD2<Float> in
                    let angle = Float(step) / 12 * 2 * .pi
                    return mark.place + SIMD2<Float>(sin(angle), cos(angle)) * 0.95
                }
                .first { place in
                    copy.isClear(place) && !others.contains { simd_distance($0, place) < 0.8 } && copy.reaches(mark.place, others: still + [Walker.Obstacle(at: place, radius: 0.24)])
                }
            }
            guard let (mark, place) = marks.shuffled(using: &world.dice).lazy.compactMap({ mark in stray(mark).map { (mark, $0) } }).first else { return nil }
            let part = String(mark.id.dropFirst(5))
            fault.person = run.parts[part] ?? ""
            fault.at = world.over(mark.place)
            world.tape.removeAll { $0.id == mark.id }
            world.floor.tell(fault.person, [.go(place, pace: 0.75)])
        case .box:
            // The tape of an actor who has lost it is gone already, so every mark that is left may be the one with a box on its way.
            guard let mark = marks.first, let place = spot(&world, isSeen: nil, near: mark.place) else { return nil }
            fault.at = world.over(place)
            add("box", "applebox", "full", fault.at, turn: 0.5, &world)
        case .stand:
            guard let place = spot(&world, isSeen: false, radius: 0.36) else { return nil }
            fault.at = world.over(place)
            add("stand", "cstand", "forty", fault.at, turn: 0.6, &world)
            // All the others on the set have theirs, and that is how one sees it.
            world.things[world.things.count - 1].missing = ["bag"]
        }
        stand(&fault, world)
        return fault
    }

    private func add(_ id: String, _ item: String, _ model: String, _ place: SIMD3<Float>, turn: Float = 0.3, _ world: inout FloorWorld) {
        world.things.append(Exhibit(id: "call.\(id)", item: item, model: model, position: place, turn: turn))
    }

    /// A free place round the scene, where somebody can get to. `isSeen` asks for one in the picture, or for one outside of it.
    private func spot(_ world: inout FloorWorld, isSeen: Bool?, radius: Float = 0.3, near: SIMD2<Float>? = nil) -> SIMD2<Float>? {
        var marks: [SIMD2<Float>] = []
        for part in run.parts.keys.sorted() {
            if let mark = run.script.mark(part, in: world.manifest) { marks.append(SIMD2<Float>(mark.position.x, mark.position.z)) }
        }
        let middle: SIMD2<Float> = near ?? Self.middle(marks), frames = world.frames(isWholeShot: false)
        let reaches: [Float] = near == nil ? [1.2, 1.7, 2.2, 2.7, 3.2, 3.8] : [0.75, 0.95]
        var all: [SIMD2<Float>] = []
        for reach in reaches {
            for step in 0 ..< 18 {
                let angle = Float(step) / 18 * 2 * .pi
                let way = SIMD2<Float>(sin(angle), cos(angle))
                all.append(middle + way * reach)
            }
        }
        all.shuffle(using: &world.dice)
        let copy = world, cameras = Self.cameras(world.frames(isWholeShot: true))
        // In a narrow room the actors on their marks may stand in the only way there.
        let cast: [Walker.Obstacle] = marks.map { Walker.Obstacle(at: $0, radius: 0.24) }
        func suits(_ place: SIMD2<Float>, _ width: Float) -> Bool {
            guard copy.isClear(place, radius: radius), !isTaken(place, marks) else { return false }
            if let isSeen {
                // Behind a wall of the set nobody is in the picture, whatever the angle says.
                let isInPicture: Bool = frames.contains { frame in
                    let lens = SIMD2<Float>(frame.camera.position.x, frame.camera.position.z)
                    return copy.sees(place, frame) && (!isSeen || copy.floor.ground.sight(from: lens, to: place) > 0.96)
                }
                if isInPicture != isSeen { return false }
            }
            return !cameras.contains { simd_distance($0.at, place) < 0.8 } && copy.reaches(place, others: cameras + cast, radius: width)
        }
        // Where the way is as narrow as the shoulders one could get stuck, so such a place comes last.
        return all.first { suits($0, 0.29) } ?? all.first { suits($0, Ground.shoulder) }
    }

    private static func middle(_ places: [SIMD2<Float>]) -> SIMD2<Float> {
        guard !places.isEmpty else { return .zero }
        var sum = SIMD2<Float>.zero
        for place in places { sum += place }
        return sum / Float(places.count)
    }

    /// Whether an actor stands there, or something that the hands would mix up with a new thing.
    private func isTaken(_ place: SIMD2<Float>, _ marks: [SIMD2<Float>]) -> Bool {
        for mark in marks where simd_distance(mark, place) < 0.7 { return true }
        for other in faults + props {
            let room: Float = other.kind == nil ? 1.25 : 0.9
            if simd_distance(SIMD2<Float>(other.at.x, other.at.z), place) < room { return true }
        }
        return false
    }

    private func clear(_ world: inout FloorWorld) { world.things.removeAll { $0.id.hasPrefix("call.") } }

    // MARK: Looking

    private mutating func search(_ dt: Float, _ world: inout FloorWorld) {
        left -= Double(dt)
        world.title = say("Found: \(found) of \(faults.count)")
        world.gauges = [FloorGauge("time", "Until the first take".said, max(0, left) / limit, good: 0.25 ... 1, text: say("\(max(0, Int(left.rounded(.up)))) seconds"))]
        sound(&world)
        help(&world)
        if found == faults.count {
            finish(&world, [.line("nora", "That was everything. The set is ready. And now you call the roll.".said, .warm)])
        } else if left <= 0 {
            missed = faults.filter { !$0.isDone }.compactMap(\.kind)
            finish(&world, [.line("nora", "The time is over, we have to shoot. Let us hope that nobody sees the rest. Call the roll.".said, .determined)])
        }
    }

    private mutating func finish(_ world: inout FloorWorld, _ steps: [FloorWorld.Step]) {
        drop(&world)
        phase = .stand
        (world.gauges, world.goal, world.hint) = ([], nil, "")
        world.perform(steps)
    }

    /// What is wrong can often be heard.
    private mutating func sound(_ world: inout FloorWorld) {
        for fault in faults where !fault.isDone {
            guard let kind = fault.kind, world.time >= noises[kind] ?? 0 else { continue }
            switch kind {
            case .mobile: world.noise(.ring, at: fault.at); noises[kind] = world.time + 4.5
            case .radio: world.noise(.tune, at: fault.at); noises[kind] = world.time + 3.2
            case .stand: world.noise(.creak, at: fault.at); noises[kind] = world.time + 7
            default: break
            }
        }
        // An actor without a mark says so.
        if !hasComplained, limit - left > 9, !world.isPerforming, let lost = faults.first(where: { $0.kind == .mark && !$0.isDone }) {
            hasComplained = true
            world.perform([.line(lost.person, "Where do I have to stand? There was tape here this morning.".said, .suspicious)])
        }
    }

    /// Whoever finds nothing for a while hears where to look, and later sees it.
    private mutating func help(_ world: inout FloorWorld) {
        if hasBox { world.goal = exit.map { FloorGoal(world.over($0), radius: 0.5, "Out of the picture|a place") }; return }
        let past = world.time - since
        guard past > 20, let i = nearest(world) else { return }
        if !hasHinted, let kind = faults[i].kind {
            hasHinted = true
            world.hint = Self.clue(kind).said
            if !world.isPerforming { world.perform([.noise(.radio), .line("nora", Self.clue(kind).said)]) }
        }
        guard past > 38 else { return }
        faults[i].isShown = true
        let aim = faults.indices.first { faults[$0].isShown && !faults[$0].isDone } ?? i
        world.goal = FloorGoal(place(of: faults[aim], world), radius: 0.5, "Look here")
    }

    private func nearest(_ world: FloorWorld) -> Int? {
        faults.indices.filter { !faults[$0].isDone }.min { world.distance(to: place(of: faults[$0], world)) < world.distance(to: place(of: faults[$1], world)) }
    }

    private static func clue(_ kind: Kind) -> String {
        switch kind {
        case .cup: "Look at the picture. Somebody has left something to drink in it."
        case .cable: "Look at the floor. Somebody will fall over that."
        case .mobile: "Listen. Something rings, over at the tables."
        case .radio: "Listen. Somewhere music is playing."
        case .guest: "Count the people in the picture. One of them is not in the script."
        case .mark: "Look at the feet of the actors. Every one of them needs a mark."
        case .box: "The actors have to walk here. Is their way free?"
        case .stand: "Look at the stands round the set. What does every one of them need?"
        }
    }

    /// What a hand does with it, and with what.
    private func deed(_ fault: Fault) -> (verb: String, name: String) {
        switch fault.kind {
        case .cup: ("Take it away|a cup", "Paper cup")
        case .cable: ("Tape it down", "Loose cable")
        case .mobile: ("Switch it off", "Mobile phone")
        case .radio: ("Switch it off", "Radio|music")
        case .guest: ("Ask to step aside", name(fault.person))
        case .mark: ("Put a mark down", "Tape for the actor")
        case .box: ("Carry it away", "Apple box")
        case .stand: ("Put a sandbag on it", "Stand|of a lamp")
        case nil: ("Take it away|a cup", fault.name)
        }
    }

    /// Whoever is glad that it was found, and what they know about it.
    private func thanks(_ fault: Fault) -> (who: String, words: String) {
        switch fault.kind {
        case .cup: ("anna", "Good eyes! Once a paper cup is in the film, nobody looks at the actors any more.")
        case .cable: ("viktor", "Thank you. Actors look at each other and never at the floor.")
        case .mobile: ("leo", "Thank you. That tone sits on every word, and nobody gets it out again.")
        case .radio: ("leo", "At last. With music behind the words we could not cut the scene.")
        case .guest: (fault.person, "Oh! Am I in the picture? I am gone.")
        case .mark: (fault.person, "Thank you. The lamps and the focus are set for this place, and not for the one beside it.")
        case .box: ("nora", "Good. Now nobody breaks a leg.")
        case .stand: ("viktor", "Right! Every stand gets a sandbag. Without one a lamp falls sooner or later.")
        case nil: ("anna", "")
        }
    }

    private mutating func mend(_ i: Int, _ world: inout FloorWorld) {
        let fault = faults[i]
        let id = "call.\(fault.kind?.rawValue ?? "")"
        switch fault.kind {
        case .cup:
            world.things.removeAll { $0.id == id }
            world.noise(.lift, at: fault.at)
        case .cable:
            if let k = world.things.firstIndex(where: { $0.id == id }) { world.things[k].model = "taped" }
            world.noise(.tape, at: fault.at)
        case .mobile, .radio: world.noise(.breaker, at: fault.at)
        case .guest: world.floor.sendHome(fault.person)
        case .mark:
            if let part = run.parts.first(where: { $0.value == fault.person })?.key, let mark = run.script.mark(part, in: world.manifest) {
                world.tape.append(TapeMark("mark.\(part)", at: SIMD2(fault.at.x, fault.at.z), facing: mark.facing, colour: "yellow"))
            }
            world.noise(.tape, at: fault.at)
            run.reset(&world)
        case .box:
            guard hasBox else { return lift(&world) }
        case .stand:
            if let k = world.things.firstIndex(where: { $0.id == id }) { world.things[k].missing = [] }
            world.noise(.put, at: fault.at)
        case nil: return
        }
        faults[i].isDone = true
        (since, hasHinted) = (world.time, false)
        (world.goal, world.hint) = (nil, rule)
        let glad = thanks(fault)
        world.stopPerforming()
        world.perform([.line(glad.who, glad.words.said, .warm)])
    }

    private mutating func lift(_ world: inout FloorWorld) {
        guard let k = world.things.firstIndex(where: { $0.id == "call.box" }) else { return }
        let box = world.things.remove(at: k)
        hasBox = true
        world.hold(FloorWorld.player, Held(box, at: SIMD3(0, 0.88, 0.42), hands: [SIMD3(0.25, 0.07, 0), SIMD3(-0.25, 0.07, 0)]))
        world.burden = 0.78
        world.noise(.lift, at: box.position)
        world.hint = "Carry it to where no camera sees it."
        exit = Self.exit(world)
    }

    /// Where the box would come down now, and nil where it would only be in the way again.
    private func landing(_ world: FloorWorld) -> SIMD2<Float>? {
        guard hasBox, let me = world.player else { return nil }
        return Self.landing(from: world.place, ahead: me.walker.ahead, world.frames(isWholeShot: true), world)
    }

    /// Straight ahead if there is room, otherwise to one side, and behind one's back in the end.
    private static func landing(from here: SIMD2<Float>, ahead: SIMD2<Float>, _ frames: [FilmFrame], _ world: FloorWorld, spare: Float = 0) -> SIMD2<Float>? {
        let turns: [Float] = [0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.6, -2.6, .pi]
        for turn in turns {
            let c: Float = cos(turn), s: Float = sin(turn)
            let way = SIMD2<Float>(ahead.x * c + ahead.y * s, ahead.y * c - ahead.x * s)
            let place: SIMD2<Float> = here + way * 0.55
            if world.isClear(place, radius: 0.24 + spare), !frames.contains(where: { world.sees(place, $0, margin: Double(spare)) }) { return place }
        }
        return nil
    }

    /// The nearest place out of the picture where somebody has room for their feet and for a box.
    private static func exit(_ world: FloorWorld) -> SIMD2<Float>? {
        let frames = world.frames(isWholeShot: true), cameras = Self.cameras(frames)
        for ring in 0 ..< 32 {
            for step in 0 ..< (ring == 0 ? 1 : 16) {
                let angle = Float(step) / 16 * 2 * .pi, way = SIMD2<Float>(sin(angle), cos(angle))
                let place: SIMD2<Float> = world.place + way * (Float(ring) * 0.5)
                guard world.isClear(place, radius: 0.28), !frames.contains(where: { world.sees(place, $0) }) else { continue }
                if landing(from: place, ahead: way, frames, world, spare: 0.03) != nil, world.reaches(place, others: cameras) { return place }
            }
        }
        return nil
    }

    private mutating func putDown(_ world: inout FloorWorld) {
        guard let place = landing(world), let i = faults.firstIndex(where: { $0.kind == .box }) else { return }
        world.things.append(Exhibit(id: "call.box", item: "applebox", model: "full", position: world.over(place), turn: 0.2))
        world.noise(.put, at: world.over(place))
        world.floor.command(FloorWorld.player, [.face(Walker.angle(from: world.place, to: place))])
        mend(i, &world)
        drop(&world)
    }

    private mutating func drop(_ world: inout FloorWorld) {
        guard hasBox else { return }
        (hasBox, exit) = (false, nil)
        world.hold(FloorWorld.player, nil)
        world.burden = 1
        // Time is over with the box in the arms: it stands where it stood.
        if let box = faults.first(where: { $0.kind == .box && !$0.isDone }) { add("box", "applebox", "full", box.at, turn: 0.5, &world) }
    }

    /// That one belongs there.
    private mutating func touch(_ i: Int, _ world: inout FloorWorld) {
        props[i].isDone = true
        world.stopPerforming()
        world.perform([.line("anna", say("Stop! Leave it there. It belongs to the scene: \(props[i].name.said)."), .determined)])
    }

    // MARK: The roll

    private mutating func stand(_ world: inout FloorWorld) {
        guard !world.isPerforming else { return }
        let frames = world.frames(isWholeShot: true)
        // A little further than the edge, because the operator follows the actors.
        if frames.contains(where: { world.sees(world.place, $0, margin: 0.08) }) {
            world.title = "You are in the picture"
            world.hint = "Whoever calls the roll stands beside the camera."
            if world.goal == nil { world.goal = world.wayOut(from: world.place, frames).map { FloorGoal(world.over($0), radius: 0.4, "Out of the picture|a place") } }
            return
        }
        world.goal = nil
        guard isBroken else { return ask(.looks, &world) }
        // The roll was called before. Now only what was spoilt is shot again.
        phase = .take
        world.isFeedWanted = true
        world.title = "Quiet on set"
        world.hint = ""
        run.rollShort(&world)
    }

    private mutating func ask(_ word: Word, _ world: inout FloorWorld) {
        phase = .roll(word)
        world.title = "Call the roll"
        world.hint = "Which word comes now?"
        let others = Word.allCases.filter { $0 != word }.shuffled(using: &world.dice).prefix(2)
        world.choices = ([word] + others).shuffled(using: &world.dice).map { FloorChoice("word.\($0.rawValue)", $0.words) }
    }

    private mutating func call(_ said: Word, for word: Word, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.floor.now(FloorWorld.player, [.say(said.words.said)])
        guard said == word else {
            wrong += 1
            world.perform([.wait(1.4), .line(word.objection.who, word.objection.words.said, .amused)])
            return
        }
        world.choices = []
        world.hint = ""
        switch word {
        case .looks: world.perform([.wait(1.4), .line("helen", "One moment… There. They look good.".said, .warm)])
        case .positions:
            run.reset(&world)
            world.perform([.wait(1.4), .line("frank", "Good. Everybody stands where the scene begins.".said)])
        case .quiet: world.perform([.wait(1.4), .bell(isLong: true), .work(false), .red(true), .wait(1.2)])
        case .sound: world.perform([.wait(1.2), .line("leo", "Speed.".said)])
        case .camera:
            phase = .take
            world.isFeedWanted = true
            world.title = "Quiet on set"
            run.rollCalled(&world)
        }
    }

    // MARK: The take

    private mutating func film(_ dt: Float, _ world: inout FloorWorld) {
        let step = run.pass(dt, &world)
        if step == .action { (action, wasSeen) = (world.time, false) }
        switch run.moment {
        case .rolling: break
        case .playing:
            let past = world.time - action, isSpoken = world.inScene.contains { world.floor.isSpeaking($0) }
            if world.intruders.contains(FloorWorld.player) { wasSeen = true }
            if let i = faults.firstIndex(where: { !$0.isDone }) { if past > 2.6 { spoil(faults[i], &world) } } else if past > Self.still, !isSpoken || past > Self.still + 5 {
                let praise = wasSeen ? "Cut! Very good. Only you were in the picture for a moment. Next time stay beside the camera." : "Cut! Nothing fell down, and nobody ran through the picture. That is how I like it!"
                run.breakOff(&world, [.line("frank", praise.said, .warm)])
            }
        case .cutting: break
        case .ready:
            guard step == .quiet else { return }
            world.isFeedWanted = false
            world.comeBack()
            run.reset(&world)
            if faults.contains(where: { !$0.isDone }) {
                phase = .mend
                world.title = "Repair what spoiled the take"
                world.hint = ""
            } else { judge(&world) }
        }
    }

    /// What nobody has found is found by the camera, in the middle of the scene.
    private mutating func spoil(_ fault: Fault, _ world: inout FloorWorld) {
        isBroken = true
        var steps: [FloorWorld.Step] = switch fault.kind {
        case .cup: [.line("bruno", "Stop. A paper cup is standing in my picture.".said, .suspicious)]
        case .cable: [.noise(.crash), .line("mina", "Ouch! Who has left that cable lying there?".said, .angry)]
        case .mobile: [.noise(.ring), .line("leo", "A mobile phone! In the middle of a sentence!".said, .angry)]
        case .radio: [.noise(.tune), .line("leo", "I hear music. Somebody has left a radio on.".said, .determined)]
        case .guest: [.line("bruno", "Somebody is standing in my picture who does not play in this scene.".said, .suspicious)]
        case .mark: [.line(fault.person, "Sorry, I am standing in the dark. I do not have a mark.".said, .sad)]
        case .box: [.noise(.crash), .line(run.parts["a"] ?? "frank", "Ouch! There is a box in my way.".said, .angry)]
        case .stand: [.noise(.creak), .wait(0.5), .noise(.crash), .line("viktor", "The stand has fallen over! Nobody has put a sandbag on it.".said, .angry)]
        case nil: []
        }
        steps.append(.line("frank", "Cut! One of you should have seen that before.".said, .determined))
        run.breakOff(&world, steps)
    }

    private mutating func repair(_ world: inout FloorWorld) {
        if hasBox { help(&world); return }
        guard let i = nearest(world) else {
            guard !world.isPerforming else { return }
            world.goal = nil
            phase = .stand
            return
        }
        world.goal = FloorGoal(place(of: faults[i], world), radius: 0.5, "Look here")
    }

    // MARK: What came of it

    /// What a fault is worth. Whoever was led to it has found half of it.
    private func share(_ fault: Fault) -> Double {
        if let kind = fault.kind, missed.contains(kind) { return 0 }
        return fault.isShown ? 0.5 : 1
    }

    private func notes() -> [SheetNote] {
        let shares: [Double] = faults.map(share), touched: Int = props.count(where: \.isDone)
        let early: Double = missed.isEmpty ? min(1, 0.6 + left / limit) : 0.2
        let alone: Double = props.isEmpty ? 1 : 1 - Double(touched) / Double(props.count)
        let roll: Double = max(0, 1 - Double(wrong) * 0.25)
        return [
            SheetNote("Found in time", TakeSheet.mean(shares), say("\(faults.count - missed.count) of \(faults.count)"), weight: 3, good: "You see what is wrong before the camera sees it. Half of a shooting day hangs on that.",
                      bad: "The camera found what you did not see. Walk round the set slowly: first the floor, then the picture, and in the end only listen."),
            SheetNote("What belongs there", alone, (touched == 0 ? "Nothing touched" : "Touched what belongs to the scene").said, weight: 1.5, good: "And you left alone what stands in the script.",
                      bad: "You wanted to clear away things that belong to the scene. First read the page, then tidy up."),
            SheetNote("The roll", roll, (wrong == 0 ? "Every word in its place" : "Some words came too early").said, weight: 2, good: "Your roll was right: faces, places, quiet, sound, camera.",
                      bad: "The order of the roll is always the same: last looks, first positions, quiet, sound, camera."),
            SheetNote("In time|for work", early, missed.isEmpty ? say("\(Int(max(0, left))) seconds left") : "Time ran out".said, weight: 1, good: "And there was time left for a deep breath.", bad: "The time was over before you had been everywhere. Listen first where something makes a noise."),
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
        // A round of this is long. Nobody has to do a second one before they may go home.
        world.choices = [best?.isPassed == true ? FloorChoice("keep", "That was my round for today.") : FloorChoice("keep", "Enough for today.", "Tomorrow it goes better")]
        world.choices.append(FloorChoice("again.next", "One more round, please.", "Other things are wrong, and there is less time"))
    }

    private mutating func again(_ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        round += 1
        restore(&world)
        lay(&world)
        phase = .brief
        (world.title, world.hint) = (task.title, rule)
        world.perform([.line("nora", say("New day, new mistakes. Again there are \(Self.count) of them, and now you have less time."), .warm), .line("nora", rule)])
    }

    /// Both marks lie where they belong, before the next thing goes wrong.
    private func restore(_ world: inout FloorWorld) {
        for (i, part) in run.parts.keys.sorted().enumerated() where run.seat(part, world) == nil && !world.tape.contains(where: { $0.id == "mark.\(part)" }) {
            guard let mark = run.script.mark(part, in: world.manifest) else { continue }
            world.tape.append(TapeMark("mark.\(part)", at: SIMD2(mark.position.x, mark.position.z), facing: mark.facing, colour: ["red", "blue"][i % 2]))
        }
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        switch phase {
        case .brief:
            sound(&world)
            if !world.isPerforming { (phase, since, hasHinted) = (.search, world.time, false) }
        case .search: search(dt, &world)
        case .stand: stand(&world)
        case let .roll(word): if world.choices.isEmpty, !world.isPerforming, let next = word.next { ask(next, &world) }
        case .take: film(dt, &world)
        case .mend: repair(&world)
        case .notes: break
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard phase == .search || phase == .mend || phase == .brief else { return [] }
        if hasBox { return landing(world).map { [FloorPrompt("fix.down", "Put it down|a box", at: world.over($0, 0.2))] } ?? [] }
        // What is wrong comes first. Something that belongs to the scene never stands in front of it.
        if let i = reachable(faults, world) { return [prompt("mend", i, faults[i], world)] }
        if phase != .mend, let i = reachable(props, world) { return [prompt("prop", i, props[i], world)] }
        return []
    }

    private func prompt(_ group: String, _ i: Int, _ fault: Fault, _ world: FloorWorld) -> FloorPrompt {
        let deed = deed(fault)
        return FloorPrompt("fix.\(group).\(i)", deed.verb, deed.name, at: place(of: fault, world))
    }

    /// The one that is nearest to the hands of the player, if there is any.
    private func reachable(_ all: [Fault], _ world: FloorWorld) -> Int? {
        var best: Int?, least = FloorWorld.arm
        for (i, fault) in all.enumerated() where !fault.isDone {
            let at = place(of: fault, world), effort = world.effort(to: at)
            guard world.distance(to: at) < (fault.kind == .guest ? 1.75 : fault.reach), effort < least else { continue }
            (best, least) = (i, effort)
        }
        return best
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "word": if case let .roll(word) = phase, let said = Word(rawValue: choice.rest) { call(said, for: word, &world) }
            case "keep":
                phase = .over
                final = best
                world.choices = []
                world.stopPerforming()
                world.perform([.line("nora", (final?.isPassed == true ? "If I am ever ill, you do my work." : "You learn to see that. Come back tomorrow, there will be new mistakes.").said, .warm)])
            case "again": again(&world)
            default: break
            }
            return true
        case .use:
            guard let prompt, prompt.id.hasPrefix("fix.") else { return false }
            let parts = prompt.id.split(separator: ".").map(String.init), i = parts.count > 2 ? Int(parts[2]) ?? 0 : 0
            switch parts[1] {
            case "mend": if faults.indices.contains(i) { mend(i, &world) }
            case "prop": if props.indices.contains(i) { touch(i, &world) }
            case "down": putDown(&world)
            default: break
            }
            return true
        case let .walk(place): return walk(to: place, &world)
        case .gesture, .finder: return hasBox
        default: return false
        }
    }

    /// A tap on a thing brings the feet in front of it, and the eyes on it.
    private mutating func walk(to place: SIMD2<Float>, _ world: inout FloorWorld) -> Bool {
        guard phase == .search || phase == .mend, !hasBox, world.player?.walker.isBusy == false else { return false }
        func far(_ fault: Fault) -> Float { fault.isDone || fault.kind == .guest ? .infinity : simd_distance(SIMD2<Float>(fault.at.x, fault.at.z), place) }
        let i = faults.indices.min { far(faults[$0]) < far(faults[$1]) }, k = props.indices.min { far(props[$0]) < far(props[$1]) }
        // Somebody may stand there by now, so the feet look for a place when they set off, and not before.
        let near: Fault
        if let i, far(faults[i]) < 0.45 {
            stand(&faults[i], world)
            near = faults[i]
        } else if let k, far(props[k]) < 0.45 {
            stand(&props[k], world)
            near = props[k]
        } else { return false }
        world.floor.command(FloorWorld.player, [.go(near.feet, pace: 0.95), .face(Walker.angle(from: near.feet, to: SIMD2(near.at.x, near.at.z)))])
        return true
    }

    public mutating func end(_ world: inout FloorWorld) {
        hasBox = false
        world.hold(FloorWorld.player, nil)
        world.burden = 1
        clear(&world)
        for i in world.lamps.indices { world.lamps[i].isOn = false }
        run.clear(&world)
    }
}

// MARK: Whoever has done it for years

public extension CallGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        switch phase {
        case .search, .mend:
            if hasBox {
                if landing(world) != nil, world.player?.isIdle == true { return FloorMove(.use) }
                return walk(world)
            }
            guard let i = nearest(world), world.player?.isIdle == true else { return FloorMove() }
            if prompts(world).first?.id.hasPrefix("fix.mend.") == true { return FloorMove(.use, on: "fix.mend.") }
            if faults[i].kind == .guest { return FloorMove(DirectGame.front(of: faults[i].person, world).map { .walk($0) }) }
            return FloorMove(.walk(SIMD2(faults[i].at.x, faults[i].at.z)))
        case .stand: return walk(world)
        case let .roll(word): return .press("word.\(word.rawValue)", world)
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.next", world)
        case .brief, .take, .over: return FloorMove()
        }
    }

    private func walk(_ world: FloorWorld) -> FloorMove {
        guard world.player?.isIdle == true, let goal = world.goal else { return FloorMove() }
        return FloorMove(.walk(SIMD2(goal.place.x, goal.place.z)))
    }
}
