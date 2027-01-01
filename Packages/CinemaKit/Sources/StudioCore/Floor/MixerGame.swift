import FilmScience
import Foundation
import simd
import SoundLab
import StageModel
import Wording

/// Leo's recorder in the hands of the player: small microphones under the shirts, a level for each voice, and then a whole take with one hand on the fader,
/// in which somebody whispers and somebody shouts. In the end everybody is quiet, and the room is recorded as well.
public struct MixerGame: FloorGame {
    enum Phase: Equatable { case wire, hide, cart, levels, ready, take, notes, tone, over }

    public let task = FloorTask.named("set.mixer")!
    let cast: String
    public private(set) var run: SceneRun
    private(set) var phase = Phase.wire
    public private(set) var verdict: FloorVerdict?
    private var best: FloorVerdict?
    private var final: FloorVerdict?
    private var watch = MixWatch()
    private var wrong = 0
    /// How loud each of them is by nature, in decibels next to the other one.
    private var natures: [String: Double] = [:]
    private var wired: [String] = []
    /// Where the fader has to be for each of them, as it was found at the cart.
    private var marks: [String: Double] = [:]
    private var fader = 0.5
    private var meter = MixWatch.silence
    private var good = 0.0
    private var spot: SIMD2<Float>?
    private var tone = 0.0
    private var unrest = 0.0
    private var setup = 0

    /// Seconds of nothing that every room is recorded with.
    static let silence = 10.0
    /// What the fader can do in either direction, in decibels.
    static let reach = 20.0

    init(_ film: SceneWork, story: Story, cast: String) { (run, self.cast) = (SceneRun(film, story: story, player: nil), cast) }

    public var play: ScenePlay? { run.play }
    public var isBusy: Bool { phase != .wire && phase != .notes }
    private var setups: [AutoCrew.Angle] { SceneRun.setups(run.talker, isAlone: run.script.marks.count < 2) }
    private var parts: [String] { run.parts.keys.sorted() }
    private func name(_ part: String) -> String { run.story.character(part).said }

    // MARK: The small microphones

    public mutating func begin(_ world: inout FloorWorld) {
        run.bringOnEverybody(but: cast, &world)
        run.lightScene(&world, after: 3)
        run.setUp(setups[0], &world)
        // One of them always talks softly.
        let soft = world.dice.share() < 0.5
        for (i, part) in parts.enumerated() { natures[part] = (i.isMultiple(of: 2) == soft) ? -7 : 5 }
        world.isFeedWanted = true
        world.title = "Where does the small one go?"
        world.perform([.line("leo", "Today the recorder is yours, and I hold the pole. In a wide picture I am far away, so everybody wears a small one as well.".said, .warm)])
        world.choices = [
            FloorChoice("wire.chest", "Under the shirt, on the breastbone", "A hand below the chin"),
            FloorChoice("wire.collar", "At the collar, right beside the throat", "As near as it gets"),
            FloorChoice("wire.pocket", "In the pocket", "Nobody will see it there"),
        ]
    }

    private mutating func choose(_ place: String, _ world: inout FloorWorld) {
        world.stopPerforming()
        guard place == "chest" else {
            wrong += 1
            let why = place == "collar" ? "There it hears the throat and not the mouth, and with every turn of the head the voice goes away." : "In there it hears the cloth and the keys, and somebody who speaks in the next room."
            world.perform([.line("leo", why.said, .neutral)])
            world.choices.removeAll { $0.id == "wire.\(place)" }
            return
        }
        world.choices = []
        phase = .hide
        world.title = "A microphone for everybody"
        world.hint = "Say what you do before you touch anybody. Then tape it down, so that the shirt does not rub."
        world.perform([.line("leo", "Yes. The chest sounds along with the voice, and the chin never gets in the way.".said, .warm)])
    }

    private mutating func hide(on part: String, _ world: inout FloorWorld) {
        wired.append(part)
        world.noise(.rustle)
        world.floor.now(FloorWorld.player, [.gesture("gestic_presentation_left_01", 1.4)])
        world.goal = nil
        guard wired.count == parts.count else { return }
        phase = .cart
        world.title = "To the recorder"
        world.hint = "Put on the headphones. From now on you hear what the audience will hear."
    }

    // MARK: At the cart

    /// Behind the recorder, with the set before one's eyes, and never in the picture.
    private func place(_ world: FloorWorld) -> SIMD2<Float> {
        let cart = world.plan.equipment.first { $0.item == "recorder" }.map { SIMD2($0.position.x, $0.position.z) } ?? world.plan.village.place
        let middle = run.opening.values.reduce(SIMD2<Float>.zero) { $0 + SIMD2($1.hips.x, $1.hips.z) } / Float(max(1, run.opening.count)), away = simd_normalize(cart - middle + SIMD2(0, 1e-4))
        let frames = world.frames(isWholeShot: true), base = atan2(away.x, away.y)
        /// Where there is room to stand, so far from the recorder.
        func around(_ distances: [Float]) -> [SIMD2<Float>] {
            distances.flatMap { far in [Float(0), 0.5, -0.5, 1, -1, 1.6, -1.6, 2.3, -2.3, .pi].map { cart + SIMD2(sin(base + $0), cos(base + $0)) * far } }.filter { world.isClear($0) && world.reaches($0) }
        }
        func isUnseen(_ place: SIMD2<Float>) -> Bool { !frames.contains { world.sees(place, $0, margin: 0.04) } }
        // In the open one picture can take in the recorder and whoever sits at it. Headphones have a long cable.
        let near = around([0.62, 0.85, 1.15])
        return near.first(where: isUnseen) ?? around([1.7, 2.3, 3, 3.8]).first(where: isUnseen) ?? near.first ?? world.floor.ground.nearest(cart)
    }

    private func isAtCart(_ world: FloorWorld) -> Bool { spot.map { simd_distance($0, world.place) < 0.7 } ?? false }

    /// What the hand does, and what the headphones tell.
    private mutating func mix(_ dt: Float, _ world: inout FloorWorld) {
        let isOn = isAtCart(world) && [.cart, .levels, .ready, .take, .notes, .tone].contains(phase)
        guard isOn else { (world.wheel, world.gauges, world.ears, world.mix) = (nil, [], nil, nil); return }
        fader = min(1, max(0, fader + world.turned))
        let gain = Self.decibels(fader)
        world.wheel = FloorWheel("Fader", fader, text: say("\(gain, digits: 0) dB"), chalk: parts.compactMap { part in marks[part].map { FloorWheel.Chalk(name(part), at: $0) } }, isFader: true)
        world.ears = world.boom?.tip
        world.mix = gain
        let now = level(world) ?? MixWatch.silence
        meter += (now - meter) * (1 - exp(-Double(dt) / (now > meter ? 0.05 : 0.3)))
        let high = -MixWatch.silence
        world.gauges = [FloorGauge("level", "Level|of a sound", (meter + high) / high, good: (MixWatch.good.lowerBound + high) / high ... (MixWatch.good.upperBound + high) / high, text: say("\(meter, digits: 0) dBFS"))]
    }

    static func decibels(_ fader: Double) -> Double { (fader * 2 - 1) * reach }
    static func share(_ decibels: Double) -> Double { min(1, max(0, (decibels / reach + 1) / 2)) }

    /// So much louder somebody plays than they have counted to three.
    static let courage = 5.0

    /// How loud somebody arrives at the recorder who says it like this, before the fader.
    private func voice(_ part: String, _ emotion: Emotion) -> Double { -18 + (natures[part] ?? 0) + (phase == .levels ? 0 : Self.courage) + FloorWorld.delivery(emotion, of: ScenePlay.actor(part)).force }

    /// Where the fader has to be for it.
    private func wanted(_ part: String, _ emotion: Emotion) -> Double { Self.share((MixWatch.good.lowerBound + MixWatch.good.upperBound) / 2 - voice(part, emotion)) }

    /// Whoever speaks now, and how.
    private func speaking(_ world: FloorWorld) -> (part: String, emotion: Emotion)? {
        guard let part = parts.first(where: { run.parts[$0].map(world.floor.isSpeaking) ?? false }) else { return nil }
        return (part, phase == .take ? run.play?.cues.last { $0.part == part }?.verb ?? .neutral : .neutral)
    }

    /// Whoever has the next line, and how they will say it: it stands in the script on the cart.
    private func next() -> (part: String, emotion: Emotion)? {
        let from = run.play?.beat ?? 0, isSaid = run.play?.isBeingSaid ?? false
        return run.script.beats.indices.first { i in
            guard i >= from, case .line = run.script.beats[i].kind else { return false }
            return !(i == from && isSaid)
        }.map { (run.script.beats[$0].part, run.script.beats[$0].emotion) }
    }

    /// What the needle shows. A voice is never still, and between two words it falls.
    private func level(_ world: FloorWorld) -> Double? {
        speaking(world).map { voice($0.part, $0.emotion) + Self.decibels(fader) + sin(world.time * 9.1) * 1.1 + sin(world.time * 15.7 + 1) * 0.8 }
    }

    /// One after the other says something, and the hand looks for the place of each voice.
    private mutating func setLevels(_ dt: Float, _ world: inout FloorWorld) {
        guard let part = parts.first(where: { marks[$0] == nil }), let id = run.parts[part] else { getReady(&world); return }
        world.title = say("Set the level of \(name(part))")
        world.hint = "Turn the fader until the needle stays in the green. Too low you hear the room, too high it crackles."
        if speaking(world)?.part == part {
            good = MixWatch.good.contains(meter) ? good + Double(dt) : max(0, good - Double(dt))
            if good > 1.1 {
                marks[part] = wanted(part, .neutral)
                good = 0
                world.noise(.put)
                world.stopPerforming()
            }
        } else if !world.isPerforming, run.isSet(world) { world.perform([.line(id, "One, two, three. One, two, three. Is that loud enough?".said)]) }
    }

    private mutating func getReady(_ world: inout FloorWorld) {
        phase = .ready
        good = 0
        world.goal = nil
        world.choices = []
        world.title = "Your hand stays on the fader"
        world.hint = "Nobody counts as loudly as they play, so stay a little below the chalk. Before somebody gets loud, they breathe in: go down then, and not afterwards."
    }

    private mutating func wait(_ world: inout FloorWorld) {
        let isPlaced = run.isFramed(world) && run.isSet(world) && isAtCart(world)
        if !isPlaced { world.choices = [] } else if world.choices.isEmpty, !world.isPerforming { world.choices = [FloorChoice("roll", "Sound is ready.", "When you say so, Nora calls the roll")] }
    }

    // MARK: A take

    private mutating func roll(_ world: inout FloorWorld) {
        phase = .take
        watch = MixWatch()
        world.choices = []
        world.title = "Quiet on set"
        world.hint = ""
        run.rollForAll(&world)
    }

    private mutating func go(_ dt: Float, _ world: inout FloorWorld) {
        let turn = run.pass(dt, &world)
        if run.moment == .playing {
            if let next = next() {
                let force = FloorWorld.delivery(next.emotion, of: ScenePlay.actor(next.part)).force
                world.title = force > 1.6 ? say("Next: \(name(next.part)), loud|to speak") : force < -1.6 ? say("Next: \(name(next.part)), softly|to speak") : say("Next: \(name(next.part))|to speak")
            } else { world.title = "" }
            let now = speaking(world)
            watch.look(now == nil ? nil : isAtCart(world) ? meter : MixWatch.silence, line: run.play?.cues.count ?? 0, dt: Double(dt))
        }
        guard turn == .quiet else { return }
        judge(&world)
    }

    private mutating func judge(_ world: inout FloorWorld) {
        phase = .notes
        world.comeBack()
        run.reset(&world)
        let sheet = FloorVerdict(watch.notes(wrong: wrong), by: "leo")
        if sheet.score >= best?.score ?? 0 { best = sheet }
        world.title = "What Leo thinks"
        world.hint = ""
        world.perform([.line("leo", sheet.remark.said, sheet.isPassed ? .warm : .determined)])
        world.happenings.append(.sheet(sheet))
        world.choices = best?.isPassed == true ? [FloorChoice("keep", "Then we have it.", "Only the silence of the room is missing")] : run.goHome
        if !sheet.isPassed { world.choices.append(FloorChoice("again.same", "Once more, the same.")) }
        world.choices.append(FloorChoice("again.next", "One more, from another side.", ActingGame.name(setups[(setup + 1) % setups.count])))
    }

    private mutating func again(_ isSame: Bool, _ world: inout FloorWorld) {
        world.stopPerforming()
        world.choices = []
        world.perform([.line("nora", "Back to one, please!".said)])
        if !isSame {
            setup = (setup + 1) % setups.count
            run.setUp(setups[setup], &world)
            spot = nil
        }
        getReady(&world)
    }

    // MARK: The silence of the room

    private mutating func record(_ world: inout FloorWorld) {
        phase = .tone
        (tone, unrest) = (0, 0)
        world.stopPerforming()
        world.choices = []
        world.title = "Nobody moves"
        world.hint = "Every room has a sound of its own. Whoever cuts the film puts it between the words."
        world.perform([.line("leo", "Room tone, please! Nobody moves.".said, .determined), .red(true), .work(false), .signal("tone")])
    }

    private mutating func listen(_ dt: Float, _ world: inout FloorWorld) {
        if world.signals.contains("tone") { tone = 0.001; world.isRolling = true }
        guard tone > 0 else { return }
        tone += Double(dt)
        if (world.player?.walker.speed ?? 0) > 0.1 { unrest += Double(dt) }
        world.gauges.append(FloorGauge("tone", "Silence", tone / Self.silence, good: 0.98 ... 1, text: say("\(tone, digits: 0) s")))
        guard tone >= Self.silence else { return }
        world.isRolling = false
        let share = max(0, 1 - unrest / 3)
        var last = best ?? FloorVerdict(parts: [], by: "leo", remark: "")
        last.parts.append(.init("Room tone", share, share > 0.95 ? "Nothing but the room".said : say("\(unrest, digits: 1) seconds of steps and cloth")))
        last.score = Int((Double(last.score) * 0.92 + share * 8).rounded())
        world.perform([.line("leo", "Thank you. That was the best silence of the day.".said, .warm), .bell(isLong: false), .red(false), .work(true)])
        final = last
        phase = .over
    }

    // MARK: One moment

    public mutating func step(_ dt: Float, _ world: inout FloorWorld) {
        run.step(dt, &world, isWaiting: run.moment == .ready)
        if spot == nil, phase != .wire, phase != .hide, run.isFramed(world) { spot = place(world) }
        mix(dt, &world)
        let isAway = spot != nil && !isAtCart(world)
        switch phase {
        case .wire, .notes: break
        case .hide:
            guard world.goal == nil, run.isSet(world), let part = parts.first(where: { !wired.contains($0) }), let body = run.parts[part].flatMap({ world.people[$0] }) else { break }
            world.goal = FloorGoal(body.chest, radius: 0.95, name(part))
        case .cart:
            world.goal = isAway ? spot.map { FloorGoal(world.over($0), radius: 0.5, "The recorder") } : nil
            if spot != nil, !isAway {
                phase = .levels
                let gap = (run.opening.values.first.map { SIMD2($0.hips.x, $0.hips.z) } ?? world.place) - world.place
                world.happenings.append(.look(yaw: atan2(-gap.x, -gap.y), pitch: -0.05))
            }
        case .levels:
            world.goal = isAway ? spot.map { FloorGoal(world.over($0), radius: 0.5, "The recorder") } : nil
            if !isAway { setLevels(dt, &world) }
        case .ready:
            world.goal = isAway ? spot.map { FloorGoal(world.over($0), radius: 0.5, "The recorder") } : nil
            wait(&world)
        case .take: go(dt, &world)
        case .tone: listen(dt, &world)
        case .over: if !world.isPerforming { verdict = final }
        }
    }

    // MARK: Hands

    public func prompts(_ world: FloorWorld) -> [FloorPrompt] {
        guard phase == .hide, run.isSet(world) else { return [] }
        return parts.filter { !wired.contains($0) }.compactMap { part in
            guard let at = run.parts[part].flatMap({ world.people[$0]?.chest }), simd_distance(SIMD2(at.x, at.z), world.place) < 1.3 else { return nil }
            return FloorPrompt("wire.\(part)", "Put the microphone on", name(part), at: at)
        }
    }

    public mutating func act(_ act: FloorAct, on prompt: FloorPrompt?, _ world: inout FloorWorld) -> Bool {
        switch act {
        case let .choose(i):
            guard world.choices.indices.contains(i) else { return true }
            let choice = SetDay.split(world.choices[i].id)
            switch choice.kind {
            case "wire": choose(choice.rest, &world)
            case "roll": roll(&world)
            case "keep": record(&world)
            case "again": again(choice.rest == "same", &world)
            default: break
            }
            return true
        case .use:
            guard phase == .hide, let prompt, SetDay.split(prompt.id).kind == "wire", case let part = SetDay.split(prompt.id).rest, parts.contains(part), !wired.contains(part) else { return false }
            hide(on: part, &world)
            return true
        // Nobody waves or walks away while the tape runs.
        case .gesture, .walk, .finder: return phase == .take || phase == .tone
        default: return false
        }
    }

    public mutating func end(_ world: inout FloorWorld) {
        (world.wheel, world.ears, world.mix) = (nil, nil, nil)
        run.clear(&world)
    }
}

public extension MixerGame {
    func expert(_ world: FloorWorld) -> FloorMove {
        func walk(_ place: SIMD2<Float>) -> FloorMove { world.player?.isIdle == true ? FloorMove(.walk(place)) : FloorMove() }
        switch phase {
        case .wire: return .press("wire.chest", world)
        case .hide:
            if let near = prompts(world).first { return FloorMove(.use, on: near.id) }
            guard let goal = world.goal else { return FloorMove() }
            return walk(world.feet(at: SIMD2(goal.place.x, goal.place.z), from: world.place, reach: 0.8))
        case .cart: return spot.map(walk) ?? FloorMove()
        case .levels:
            guard isAtCart(world) else { return spot.map(walk) ?? FloorMove() }
            return FloorMove(wheel: parts.first { marks[$0] == nil }.map { wheel(to: wanted($0, .neutral)) } ?? 0)
        case .ready:
            guard isAtCart(world) else { return spot.map(walk) ?? FloorMove() }
            var out = FloorMove.press("roll", world)
            out.wheel = next().map { wheel(to: wanted($0.part, $0.emotion)) } ?? 0
            return out
        case .take: return FloorMove(wheel: (speaking(world) ?? next()).map { wheel(to: wanted($0.part, $0.emotion)) } ?? 0)
        case .notes: return .press(world.choices.contains { $0.id == "keep" } ? "keep" : "again.same", world)
        case .tone, .over: return FloorMove()
        }
    }

    /// As fast as a hand pushes a fader.
    private func wheel(to share: Double) -> Double {
        let gap = share - fader
        return abs(gap) < 0.002 ? 0 : max(-0.045, min(0.045, gap * 0.6))
    }
}

/// What the recorder has written down of a take.
struct MixWatch: Sendable {
    /// Where words belong, in decibels below the loudest that there is.
    static let good = -17.0 ... -8.0
    static let silence = -40.0
    /// Nearer to the top than this it crackles.
    static let top = -3.0

    private(set) var right = 0.0
    private(set) var all = 0.0
    private(set) var clips = 0
    private(set) var low = 0.0
    /// For every line whether its first word was right.
    private(set) var starts: [Bool] = []
    private var line = -1
    private var since = 0.0
    private var hasStarted = false
    private var isHot = false

    /// A moment of it. `level` is nil while nobody speaks.
    mutating func look(_ level: Double?, line: Int, dt: Double) {
        guard let level else { (isHot, since) = (false, 0); return }
        if line != self.line { (self.line, since, hasStarted) = (line, 0, false) }
        since += dt
        // Nobody can hear what comes before the first syllable.
        guard since > 0.25 else { return }
        if !hasStarted { hasStarted = true; starts.append(Self.good.contains(level)) }
        all += dt
        right += dt * Composition.falloff(level, inside: Self.good, softness: 4)
        if level < -28 { low += dt }
        if level > Self.top { if !isHot { clips += 1 }; isHot = true } else if level < Self.top - 2 { isHot = false }
    }

    func notes(wrong: Int) -> [SheetNote] {
        let share = all > 0 ? right / all : 0, early = starts.count { $0 }
        return [
            SheetNote(
                "The voices", TakeSheet.near(1 - share, 0, within: 0.05, gone: 0.55), say("\(share * 100, digits: 0)% of the words in the green"), weight: 3,
                good: "Every word was there, the soft ones and the loud ones. That is riding a fader.", bad: "You went after them. Look at their faces: before somebody gets loud, they breathe in."
            ),
            SheetNote(
                "Nothing crackles", TakeSheet.near(Double(clips), 0, within: 0.2, gone: 4), clips == 0 ? "Not once too loud".said : clips == 1 ? "Once too loud".said : say("\(clips) times too loud"), weight: 1.5,
                good: "Nothing crackled. That is the one thing that nobody can repair.", bad: "It crackled. What is too soft can be made louder, and what has crackled is gone. Stay a little lower."
            ),
            SheetNote(
                "The first word", starts.isEmpty ? 0 : TakeSheet.near(1 - Double(early) / Double(starts.count), 0, within: 0.04, gone: 0.8), say("\(early) of \(starts.count) lines right from the beginning"), weight: 1.5,
                good: "Your hand was there before they spoke. You had read the script.", bad: "The script lies on your cart. Look who is next, and go there while the other one still speaks."
            ),
            SheetNote(
                "The small microphone", wrong == 0 ? 1 : wrong == 1 ? 0.5 : 0, wrong == 0 ? "The right place at once".said : "Found in the end".said, weight: 0.75,
                good: "And nobody saw the microphones.", bad: "A small microphone belongs on the breastbone, a hand below the chin."
            ),
        ]
    }
}
