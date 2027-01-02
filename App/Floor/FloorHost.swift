import FilmScience
import Foundation
import Observation
import simd
import SoundLab
import StageEngine
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A day on the set as the app shows it. It hands the player's hands to the day, moves the day on with every picture, lets
/// everybody speak from where they stand, and keeps what the screen has to say.
@Observable
final class FloorHost {
    struct Caption: Hashable {
        var person: String
        var name: String
        var text: String
    }

    /// Something that lies over the set or takes its place.
    enum Request: String {
        case gestures, mirror, screening, pause, wrap, beside
    }

    /// An instrument in the player's hands. Its value moves with every picture, so whoever draws it reads the day.
    struct Needle: Hashable, Identifiable {
        var id: String
        var label: String
        /// It matters for what is wanted right now where it stands.
        var isWanted: Bool
    }

    /// A version of a scene that somebody takes home: there is one, the crew makes a film of it, and the film is there.
    enum Keeping: Equatable { case nothing, possible, busy, done(UUID) }

    /// A job that is over, for the card with the player's face on it.
    struct Wrap: Hashable {
        var task: FloorTask
        var verdict: FloorVerdict
        /// Somebody has shown how it is done. That earns nothing.
        var isShown: Bool
        /// There is a scene that can go into a film.
        var hasPrint: Bool
    }

    // What the screen shows. It changes a few times a minute, so the views sleep in between.
    private(set) var isReady = false
    private(set) var problem: String?
    private(set) var title = ""
    private(set) var hint = ""
    private(set) var prompt: FloorPrompt?
    private(set) var choices: [FloorChoice] = []
    /// The line in the player's mouth.
    private(set) var line: String?
    private(set) var caption: Caption?
    private(set) var isRolling = false
    private(set) var isInFinder = false
    /// The player holds a finder of their own and looks for a place for the camera.
    private(set) var hasLens = false
    /// What is on offer are the parts of something that the hands hold, and not answers.
    private(set) var hasTools = false
    /// Very near to a face, with something to work on it in the hand.
    var isAtAFace: Bool { hasTools && isInFinder }
    /// The button of the finder does something right now.
    private(set) var canLook = false
    private(set) var wheel: FloorWheel?
    private(set) var needles: [Needle] = []
    /// The picture of the film camera belongs on the glass besides.
    private(set) var isFeedWanted = false
    /// The little picture is a photograph of the last take.
    private(set) var isPhotograph = false
    /// The eye has come down from the crane and is behind the player now.
    private(set) var hasLanded = false
    /// Somebody is talking to the player, or waits for an answer.
    private(set) var isTalking = false
    private(set) var task: FloorTask?
    private(set) var sheet: FloorVerdict?
    private(set) var wrap: Wrap?
    /// What lies on the desk of somebody who walks about in a scene and changes it.
    private(set) var board: InsideBoard?
    /// What has become of the version that the player has made of it.
    private(set) var keeping = Keeping.nothing
    /// What somebody in that scene says. It gives way to everybody who speaks to the player.
    private(set) var overheard: Caption?
    private(set) var isBlinking = false
    /// Somebody who knows how it is done has the hands of the player until they want them back.
    private(set) var isShown = false
    /// There is somewhere to go, and the feet can find the way alone.
    private(set) var canFollow = false
    /// What a newcomer has not done yet with their own hands.
    private(set) var lesson: FirstSteps.Step?
    var request: Request?
    /// What the player does today. Nil is for a look round.
    var job: FloorTask?
    /// Somebody has sent them here for it, so nobody asks them what they would like to do.
    let isSent: Bool

    // What is drawn over the picture sixty times a second reads the day itself.
    @ObservationIgnored private(set) var day: SetDay?
    @ObservationIgnored private(set) var eye = Companion(behind: 0)
    @ObservationIgnored private(set) var window = FrameWindow.full
    @ObservationIgnored private(set) var camera = CameraState()
    @ObservationIgnored let hands = FloorHands()
    /// A machine that plays, for tours and for whoever wants to be shown.
    @ObservationIgnored var bot: FloorBot?
    /// How many seconds of the day go by in one second, for tours.
    @ObservationIgnored var haste: Float = LaunchPlan.current.haste
    /// Where the whole view and the little picture in it lie on the glass.
    @ObservationIgnored var glass = CGRect.zero
    /// The little picture has a place on a device that stands and one on a device that lies. While it turns, both are there.
    @ObservationIgnored var panes: [Bool: CGRect] = [:]
    var pane: CGRect { panes[glass.height > glass.width] ?? .zero }
    /// What the frame of a phone takes from the glass on either side, with the cut-out for its camera in it.
    @ObservationIgnored var margin: CGFloat = 0
    /// What lies on the glass of a phone, so that no name and no arrow is written over it.
    @ObservationIgnored var papers: [String: CGRect] = [:]
    /// Where the desk of a scene stands on a large screen. No arrow and no words of the set go behind it.
    @ObservationIgnored var desk: CGRect?

    let scene: ScriptScene
    let story: Story
    private(set) var cast: String
    @ObservationIgnored private let game: Game
    @ObservationIgnored private var turns: [String: Int] = [:]
    @ObservationIgnored private var silentAt = 0.0
    @ObservationIgnored private var steps: UInt64 = 0
    @ObservationIgnored private var rehearsed: Set<String> = []
    @ObservationIgnored private var isFresh = true
    /// The set stands and is drawn, but nobody moves: the call sheet is still being read.
    @ObservationIgnored private var isWaiting = true
    @ObservationIgnored private var arrived = 0.0
    /// Where a finger on the ring wants the wheel.
    @ObservationIgnored private var wanted: Double?
    /// Whoever has worked here before needs nobody to tell them how to walk.
    @ObservationIgnored private var first: FirstSteps?
    /// The scene, lit and rehearsed, before the player came.
    @ObservationIgnored private(set) var film: FilmProject?
    /// The last version that has been taken home, and the film that has come of it.
    @ObservationIgnored private var home: (version: Version, film: UUID?)?
    @ObservationIgnored private(set) var index = 0
    /// The way to say the next line that has been chosen before it is time.
    private(set) var chosen: Int?
    /// The voices of the scene itself, by the number of the line, for whoever walks about while it is played.
    @ObservationIgnored private var takes: [Int: VoiceBooth.Recording] = [:]

    /// - Parameter job: What the player has come for, if somebody has sent them.
    init(_ scene: ScriptScene, game: Game, job: FloorTask? = nil) {
        self.scene = scene
        self.game = game
        story = .of(scene.id)
        cast = game.progress.body ?? "theo"
        first = game.progress.knowsTheSet ? nil : FirstSteps(walks: game.progress.walks == true)
        isSent = job != nil
        self.job = job ?? Self.offered(for: scene, of: story, game.progress)
    }

    /// The job that is laid out: the next one, if it is here. Into a scene of a real film everybody wants to walk first.
    private static func offered(for scene: ScriptScene, of story: Story, _ progress: StudioCore.Progress) -> FloorTask? {
        let next = progress.nextOnSet
        if progress.knowsTheSet, next.scene.id == scene.id { return next.task }
        guard story.source != nil, CallSheet.hasBothHands else { return nil }
        return progress.isPassed("\(FloorTask.inside.id).\(scene.id)") ? nil : .inside
    }

    // MARK: In and out

    /// Lights the scene, builds the studio round it and calls everybody in.
    func open() async {
        do {
            if film == nil { (film, index) = try await game.rehearsal(of: scene.id) }
            guard let work = film?.scenes[index] else { return }
            let content = game.content, name = try StudioCore.FloorPlan.set(work.state.set, manifest: content.manifest(work.state.set)), manifest = try content.manifest(name)
            let built = try content.built(name), plan = StudioCore.FloorPlan(manifest), cast = cast
            let struck = StudioCore.FloorPlan.struck(manifest).union(work.state.struck), story = story
            let ground = await Task.detached(priority: .userInitiated) { Ground(built, struck: struck, standing: plan.footprints) }.value
            let troupe = try await game.company.gathered(SetDay.bodies(for: work.script, cast: cast))
            guard !Task.isCancelled else { return }
            var day = SetDay(film: work, story: story, cast: cast, manifest: manifest, ground: ground, troupe: troupe, seed: UInt64.random(in: 1 ... 9999))
            let heart = day.heart
            day.surfaces = await Task.detached(priority: .userInitiated) { Surfaces(built, struck: struck, round: heart) }.value
            // The crew shoots the scene from every side before anybody may walk into it, with the lamps as they hang in this room.
            let hung = day.film
            day.inside = await Task.detached(priority: .userInitiated) { InsideScene(film: hung, story: story, manifest: manifest, call: CrewCall(troupe: troupe, manifest: manifest)) }.value
            guard !Task.isCancelled else { return }
            eye = Companion(behind: day.world.player?.walker.facing ?? 0)
            self.day = day
            enter()
            isReady = true
            LaunchPlan.log("floor \(scene.id) ready")
            takes = try await game.company.record(work, manifest: content.manifest(work.state.set))
        } catch {
            problem = error.localizedDescription
        }
    }

    /// The door opens, and the day begins: with a look round, or straight at work.
    func walkIn() {
        guard isWaiting else { return }
        isWaiting = false
        arrived = 0
        if let job { begin(job) } else { day?.begin(isNew: !FloorTask.ready.contains { game.progress.attempts($0.id) > 0 }, name: game.playerName) }
    }

    /// The player stands in front of whoever has the job for them.
    private func begin(_ job: FloorTask) {
        // Whoever was still telling something stops when there is work.
        for person in turns.keys {
            turns[person, default: 0] += 1
            game.sound.hush(person)
        }
        caption = nil
        task = job
        day?.begin(with: job.id)
        eye = Companion(behind: day?.world.player?.walker.facing ?? 0)
        LaunchPlan.log("floor begins \(job.id)")
    }

    /// The player goes on with another body. Everybody else stays where they are for as long as it takes to blink.
    func become(_ member: String) async {
        guard member != cast else { request = nil; return }
        cast = member
        game.wear(member)
        withAnimation(.easeIn(duration: 0.2)) { isBlinking = true }
        request = nil
        game.stage.world = nil
        isWaiting = true
        await open()
        (job, isWaiting) = (nil, false)
        day?.begin(isNew: false, name: game.playerName)
        arrived = 100
        withAnimation(.easeOut(duration: 0.5)) { isBlinking = false }
    }

    /// Puts the set on the screen, at the beginning and whenever something else was there.
    func enter() {
        guard let day else { return }
        let stage = game.stage
        stage.world = { [weak self] dt, size in self?.frame(Float(dt), size) }
        stage.onMeters = { [weak self] meters in self?.day?.change { $0.meters = meters } }
        isFresh = true
        hands.drop()
        game.sound.ambience(set: day.world.manifest.hall == nil ? day.world.manifest.id : "stage", isNight: true, gain: 0.35)
        game.sound.theme(isOn: false)
        game.sound.stand(in: day.world.manifest.hall != nil ? .studio : ["alley", "yard", "florist", "premiere"].contains(day.world.manifest.id.setFamily) ? .walls : .open)
    }

    /// What goes on in the rest of the studio.
    @ObservationIgnored private var life = StudioLife(seed: Int.random(in: 1 ... 9999))

    /// The take has been on the monitor.
    @ObservationIgnored var hasScreened = false

    func closeRequest() {
        if request == .screening { enter() }
        // Whoever has watched the scene after the job comes back to the card.
        request = request == .screening && wrap != nil ? .wrap : nil
        hands.drop()
    }

    func close() {
        game.clear {
            $0.world = nil
            $0.onMeters = nil
        }
        day = nil
    }

    // MARK: The job

    /// Gives the job back and walks about again.
    func giveBack() {
        takeOver()
        day?.stopTask()
        sheet = nil
        closeRequest()
    }

    /// The card has been read.
    func stay() {
        wrap = nil
        closeRequest()
    }

    /// The same job from its beginning.
    func again(_ task: FloorTask) {
        stay()
        begin(task)
    }

    /// Whoever has done it for years shows it.
    func showHow() {
        guard let task else { return }
        bot = FloorBot(task: task.id)
        isShown = true
        closeRequest()
    }

    /// The player has their hands back.
    func takeOver() {
        guard isShown else { return }
        (bot, isShown) = (nil, false)
        hands.drop()
    }

    // MARK: One picture

    private func frame(_ dt: Float, _ size: CGSize) -> StageFrame? {
        guard day != nil else { return nil }
        let wish = hands.read(dt)
        // The call sheet, the mirror and the pause stop the clock of the set.
        if isWaiting || [.mirror, .pause, .beside].contains(request) { return photograph(size, after: dt) }
        arrived += Double(dt)
        let isAway = request == .wrap
        if isShown, wish.turn != .zero || !wish.presses.isEmpty || hands.walk != .zero { takeOver() } else if !isAway {
            eye.turn(wish.turn)
            first?.turn(radians: simd_length(wish.turn))
            for press in wish.presses { take(press) }
        }
        var wheel = isAway ? 0 : wish.wheel
        if let wanted, let now = day?.world.wheel?.value { wheel += wanted - now }
        wanted = nil
        // A slow machine takes two steps for a picture instead of one long one.
        var left = min(dt, 0.1) * haste
        while left > 0.0005 {
            let step = min(left, 1.0 / 30)
            left -= step
            advance(step, wheel: wheel, isAway: isAway)
            wheel = 0
        }
        return photograph(size, after: dt)
    }

    private func advance(_ dt: Float, wheel: Double, isAway: Bool) {
        var go = isAway ? .zero : eye.way(hands.walk), wheel = wheel, isRunning = hands.isRunning && !isAway
        if var machine = bot, let day, !isAway {
            let moves = machine.play(day, eye: SIMD2(eye.yaw, eye.pitch), dt: dt)
            bot = machine
            for act in moves.acts { if case let .choose(i) = act { decide(i) } else { send(act) } }
            eye.turn(moves.turn)
            (go, wheel, isRunning) = (moves.go, moves.wheel, false)
        }
        guard let happened = day?.step(dt, lead: Walker.Wish(go: go, isRunning: isRunning), yaw: eye.yaw, pitch: eye.pitch, turned: wheel), let world = day?.world, let me = world.player, let body = world.people[FloorWorld.player] else { return }
        let neck = SIMD3(me.place.x, body.chin.y - 0.08, me.place.y), interest = day?.partner.flatMap { world.people[$0]?.eyes }
        eye.follow(neck, velocity: me.walker.velocity, interest: interest, isLed: world.bound != nil, dt: dt, ground: world.floor.ground, ceiling: world.manifest.hall == nil ? 6 : 5, lamps: world.bulks)
        for thing in happened { hear(thing) }
        if let far = life.step(dt, world) { game.sound.play(far.noise.audio(.shared, seed: UInt64(steps + 1)), at: far.place, gain: far.gain) }
        if bot == nil, hands.walk != .zero { first?.walk(metres: simd_length(me.walker.velocity) * dt) }
        if day?.talk != nil { first?.talk() }
        if let lesson { first?.show(lesson, for: Double(dt)) }
        if first?.walks == true, game.progress.walks != true { game.change { $0.walks = true } }
    }

    private func photograph(_ size: CGSize, after dt: Float) -> StageFrame? {
        guard let day else { return nil }
        let world = day.world
        read(world)
        camera = world.isInFinder ? world.glass : seen(world)
        window = world.isInFinder ? Self.finder(camera.aspect.rawValue, in: size, isOverTools: hasTools) : Self.window(for: size)
        // Whoever wears headphones hears from the end of the pole.
        game.sound.listen(at: world.ears ?? eye.camera.position, yaw: eye.yaw)
        game.sound.mix(world.mix)
        game.sound.breathe(dt, isQuiet: world.isRolling || world.isRedLit)
        for person in world.floor.people.filter({ world.floor.isSpeaking($0.id) }).map(\.id) + (world.living?.lines.map(\.part) ?? []) { if let mouth = world.people[person]?.mouth { game.sound.move(person, to: mouth) } }
        var frame = StageFrame(state: world.state(like: day.film.state), poses: world.poses, time: world.time)
        frame.crew = world.floor.people.map(\.state)
        frame.dressing = world.shown + world.marks
        frame.exhibits = world.carried
        if let boom = world.boom { frame.microphone = .init(position: boom.tip, target: boom.target, end: boom.end) }
        frame.meters = world.meterRequests
        frame.window = window
        (frame.darkest, frame.watched) = (world.darkest, world.watched)
        frame.isCut = isFresh || wasInFinder != world.isInFinder
        frame.hidesGear = world.isInFinder
        (frame.showsCamera, frame.rails) = (!world.isCameraHidden, world.rails)
        // Whoever looks through the film camera sees what the film shows, in its colours and without anybody who works there.
        if let look = world.look, world.isInFinder || look.isEverywhere { frame.grade = look.grade }
        if world.isInFinder {
            frame.monitor.outsideDim = 0.12
            frame.crew.removeAll { world.unseen.contains($0.id) }
            frame.state.actors.removeAll { world.unseen.contains($0.id) }
        } else {
            frame.viewer = camera
            frame.monitor.outsideDim = 1
            if let eyes = world.people[FloorWorld.player]?.eyes, hasLanded { (frame.clearance, frame.followed) = (simd_distance(camera.position, eyes) + 0.1, FloorWorld.player) }
        }
        if !isWaiting, !world.isInFinder || world.isFeedBeside, let live = world.monitor(like: day.film.state) {
            var feed = StageFrame.Feed(camera: live.camera, struck: live.struck, place: isFeedWanted ? place : nil)
            (feed.grade, feed.hidden, feed.dressing) = (world.look?.grade ?? .neutral, world.unseen, world.photograph)
            frame.feed = feed
        }
        (isFresh, wasInFinder) = (false, world.isInFinder)
        return frame
    }

    @ObservationIgnored private var wasInFinder = false

    /// Where the little picture lies in the view, in shares of it.
    private var place: FrameWindow? {
        guard glass.width > 1, glass.height > 1, pane.width > 1, request == nil || request == .gestures else { return nil }
        let origin = SIMD2(Float((pane.minX - glass.minX) / glass.width), Float((pane.minY - glass.minY) / glass.height))
        return FrameWindow(origin: origin, size: SIMD2(Float(pane.width / glass.width), Float(pane.height / glass.height)))
    }

    private static let descent = 3.4

    /// The first look at the set comes from above, as from a crane, and sinks down behind the player's shoulder.
    private func seen(_ world: FloorWorld) -> CameraState {
        let end = eye.camera, length = Self.descent
        guard arrived < length else { return end }
        let hall = world.manifest.hall, share = Float(Ease.smoother(isWaiting ? 0 : arrived / length))
        var out = end
        let low = hall?.roomLow ?? world.manifest.low, high = hall?.roomHigh ?? world.manifest.high, middle = (low + high) / 2
        let from = SIMD3(middle.x + 1.6, hall == nil ? 4.6 : 4.4, min(high.z + 3.4, world.manifest.high.z + 3.4))
        // Sinks last, so that it comes over the top of the wall and not through it.
        out.position = from + (end.position - from) * SIMD3(share, share * share, share)
        var start = end
        start.position = from
        start.aim(at: SIMD3(middle.x, 1, middle.z))
        out.yaw = start.yaw + Walker.difference(start.yaw, end.yaw) * share
        out.pitch = start.pitch + (end.pitch - start.pitch) * share
        return out
    }

    /// The picture of a finder. A phone on its side has the tools right below it, so there it moves up, and nothing lies on what one looks at.
    private static func finder(_ aspect: Double, in size: CGSize, isOverTools: Bool) -> FrameWindow {
        let share = isOverTools && size.isShallow ? 0.72 : 1.0
        var out = FrameWindow.fitted(aspect: aspect, in: SIMD2(size.width, size.height * share), margin: SIMD2(0.08, share < 1 ? 0.04 : 0.1))
        (out.origin.y, out.size.y) = (out.origin.y * Float(share), out.size.y * Float(share))
        return out
    }

    /// Fills a view of any shape: a wide one by its height, a standing phone with a taller piece of the room.
    private static func window(for size: CGSize) -> FrameWindow {
        let shape = size.width / max(size.height, 1), aspect = FrameAspect.wide.rawValue
        // How far one sees to the side: about 60 degrees on glass that lies, and 40 on a phone that stands.
        let wide = 0.36 + (min(max(shape, 0.5), 1.4) - 0.5) / 0.9 * 0.22, high = 0.354
        let share = min(1, high * shape / wide), across = share * aspect / shape
        return FrameWindow(origin: SIMD2(Float(1 - across) / 2, Float(1 - share) / 2), size: SIMD2(Float(across), Float(share)))
    }

    /// Where something is on the glass, in shares of the view, and how far away. Nil behind the eye.
    func project(_ place: SIMD3<Float>) -> (point: CGPoint, depth: Double)? {
        guard let hit = CameraGeometry(camera).project(place) else { return nil }
        let x = Double(window.origin.x) + hit.frame.x * Double(window.size.x), y = Double(window.origin.y) + hit.frame.y * Double(window.size.y)
        return (CGPoint(x: x, y: y), hit.depth)
    }

    /// Tells the screen what is new. Setting only what has changed keeps the views asleep.
    private func read(_ world: FloorWorld) {
        func set<T: Equatable>(_ path: ReferenceWritableKeyPath<FloorHost, T>, _ value: T) { if self[keyPath: path] != value { self[keyPath: path] = value } }
        set(\.hasLanded, !isWaiting && arrived >= Self.descent)
        set(\.title, world.title.said)
        set(\.hint, world.hint.said)
        set(\.prompt, day?.prompt)
        set(\.choices, world.choices)
        set(\.line, world.line)
        set(\.isRolling, world.isRolling)
        set(\.isInFinder, world.isInFinder)
        set(\.hasTools, world.choices.first?.id.hasPrefix("tool.") == true)
        set(\.hasLens, world.isInFinder && world.finder != nil && !hasTools)
        set(\.canLook, day?.canLook ?? false)
        set(\.wheel, world.wheel)
        set(\.needles, world.gauges.map { Needle(id: $0.id, label: $0.label.said, isWanted: $0.good != 0 ... 1) })
        set(\.isPhotograph, world.photograph != nil)
        set(\.isFeedWanted, world.isFeedWanted && (world.isInFinder ? world.isFeedBeside : hasLanded))
        set(\.isTalking, day?.talk != nil)
        set(\.task, day?.game?.task)
        set(\.canFollow, !world.isInFinder && world.goal.map { world.distance(to: $0.place) > $0.radius } == true)
        // Nobody learns to walk in the middle of a talk or a take, or while something lies open on the desk. At work it is enough to know how to get there.
        let isFree = hasLanded && request == nil && bot == nil && world.choices.isEmpty && world.line == nil && !world.isRolling && !world.isInFinder && board?.open == nil && (day?.game is InsideGame ? caption == nil && !world.isPerforming : true)
        set(\.lesson, isFree ? first?.step.flatMap { $0 == .talk && day?.game != nil ? nil : $0 } : nil)
        if world.isTaught != (lesson != nil) { day?.change { $0.isTaught.toggle() } }
        set(\.chosen, day?.game?.play.flatMap { play in play.chosen.flatMap { play.ways.firstIndex(of: $0) } })
        // The desk is there as soon as the eye has come down to whoever stands behind it.
        set(\.board, hasLanded ? (day?.game as? InsideGame)?.board : nil)
        weigh()
        set(\.overheard, hasLanded ? day?.overheard.map { Caption(person: $0.part, name: story.character($0.part).said, text: $0.words) } : nil)
        hands.hasChoices = !world.choices.isEmpty
        hands.hasDesk = board != nil && world.choices.isEmpty
        hands.hasWheel = world.wheel != nil
        if caption != nil, world.time > silentAt { caption = nil }
        warmUp()
    }

    // MARK: Hands

    func take(_ press: FloorHands.Press) {
        switch press {
        case .use: act(.use)
        case .release: break
        case let .choose(i): if choices.isEmpty, let board { if let id = board.pick(at: i) { pick(id) } } else { choose(i) }
        case let .desk(move):
            // Where one reads from the right, the next key lies on the left.
            let isTurned = game.language.isRightToLeft && [.next, .back].contains(move)
            if let id = board?.pick(isTurned ? move == .next ? .back : .next : move) { pick(id) }
        case .gestures: request = request == .gestures ? nil : .gestures
        case .finder: act(.finder)
        case .leave: leave()
        case .follow: follow()
        case let .away(isAway): act(.lookAway(isAway))
        }
    }

    /// One step back: closes what is open, ends a talk, or takes a break.
    func leave() {
        if request == .wrap { stay() } else if request != nil { closeRequest() } else if isTalking || isInFinder && canLook { act(.leave) } else if board?.open != nil { pick("close") } else { request = .pause }
    }

    /// The version that the player has made of the scene becomes a film of their own. They stay where they are meanwhile.
    func keep() {
        guard keeping == .possible, let mine = day?.keepsake else { return }
        takeOver()
        home = (mine.version, nil)
        weigh()
        Task {
            let film = await game.takeHome(mine, of: self)
            home = film == nil ? nil : (mine.version, film)
            weigh()
            if film != nil { Haptics.success() }
        }
    }

    /// Time stands still on the set while somebody looks at both of them.
    func layBeside() {
        guard day?.beside != nil else { return }
        takeOver()
        Haptics.click()
        request = .beside
    }

    /// Whether there is something to take home, or it is there already.
    private func weigh() {
        let mine = day?.keepsake?.version
        let now: Keeping = if let home, home.version == mine { home.film.map(Keeping.done) ?? .busy } else { mine == nil ? .nothing : .possible }
        if keeping != now { keeping = now }
    }

    /// Pulls the scene to another moment, by its share of the whole.
    func wind(to share: Double) {
        takeOver()
        send(.pick("reel.at.\(min(1, max(0, share)))"))
    }

    /// Touches something on the desk, by its name.
    func pick(_ id: String) {
        takeOver()
        Haptics.click()
        send(.pick(id))
    }

    func act(_ act: FloorAct) {
        takeOver()
        send(act)
    }

    private func send(_ act: FloorAct) {
        guard request == nil || request == .gestures else { return }
        day?.act(act)
    }

    func choose(_ i: Int) {
        takeOver()
        decide(i)
    }

    private func decide(_ i: Int) {
        guard choices.indices.contains(i), request == nil || request == .gestures else { return }
        Haptics.click()
        if choices[i].id != "watch" { sheet = nil }
        send(.choose(i))
    }

    /// Turns the ring under the finger to a place on it.
    func turn(to value: Double) {
        takeOver()
        wanted = value
    }

    /// Goes over to somebody who works here.
    func go(to person: String) {
        guard let world = day?.world, let there = world.floor[person] else { return }
        let gap = world.place - there.place, far = simd_length(gap)
        act(.walk(there.place + (far > 0.01 ? gap / far : SIMD2(0, 1)) * 1.15))
    }

    /// Walks to the arrow.
    func follow() {
        guard canFollow, let goal = day?.world.goal else { return }
        first?.walk(metres: 1)
        act(.walk(SIMD2(goal.place.x, goal.place.z)))
    }

    /// Where the arrow over the goal is drawn: above it, or at the edge of the glass where one has to turn to. Nil when the
    /// player is there.
    func arrow(in size: CGSize) -> CGPoint? {
        guard let world = day?.world, let goal = world.goal else { return nil }
        let inset = px(54), side = max(inset, margin + px(16)), low = min(size.height - inset, ((papers["lower"] ?? desk).map { $0.minY - glass.minY - px(12) }) ?? .infinity)
        var at = CGPoint(x: size.width / 2, y: low), isSeen = false
        if let hit = project(goal.place + SIMD3(0, 0.35, 0)) {
            at = CGPoint(x: hit.point.x * size.width, y: hit.point.y * size.height)
            isSeen = at.x > side && at.x < size.width - side && at.y > inset && at.y < low
        } else {
            let gap = SIMD2(goal.place.x, goal.place.z) - SIMD2(camera.position.x, camera.position.z), right = SIMD2(cos(eye.yaw), -sin(eye.yaw))
            at = CGPoint(x: simd_dot(gap, right) > 0 ? size.width - side : side, y: size.height * 0.6)
        }
        guard world.distance(to: goal.place) > goal.radius || !isSeen else { return nil }
        return CGPoint(x: min(max(at.x, side), size.width - side), y: min(max(at.y, inset), low))
    }

    func wave(_ motion: String) {
        request = nil
        act(.gesture(motion))
    }

    /// Somebody in the picture, and where they stand on the glass.
    struct Sight: Identifiable {
        var id: String
        var frame: CGRect
        var depth: Double
    }

    /// Everybody whom one can see and speak to, the nearest one first.
    func sights(in size: CGSize) -> [Sight] {
        guard let world = day?.world, !world.isInFinder, hasLanded else { return [] }
        var out: [Sight] = []
        for person in world.floor.people where person.id != FloorWorld.player {
            guard let body = world.people[person.id], let head = project(body.headTop), let feet = project(SIMD3(body.chest.x, person.walker.position.y, body.chest.z)), head.depth > 0.5, head.depth < 14 else { continue }
            let top = head.point.y * size.height, high = feet.point.y * size.height - top, middle = (head.point.x + feet.point.x) / 2 * size.width
            guard high > 1, middle > 0, middle < size.width else { continue }
            out.append(Sight(id: person.id, frame: CGRect(x: middle - high * 0.24, y: top - high * 0.08, width: high * 0.48, height: high * 1.13), depth: head.depth))
        }
        return out.sorted { $0.depth < $1.depth }
    }

    /// Does with somebody whatever there is to do with them right now, and otherwise speaks to them. Whoever is far away is gone over to first.
    func approach(_ person: String) { if day?.prompt?.id.hasSuffix(".\(person)") == true { act(.use) } else { act(.talk(person)) } }

    /// A tap on the picture: a person is spoken to, the floor is walked to, and the arrow is followed.
    func tap(_ place: CGPoint, in size: CGSize) {
        guard !isShown else { takeOver(); return }
        guard let world = day?.world, !world.isInFinder, request == nil else { return }
        if let arrow = arrow(in: size), hypot(arrow.x - place.x, arrow.y - px(12) - place.y) < px(34) { follow(); return }
        if let one = sights(in: size).first(where: { $0.frame.contains(place) }) { approach(one.id); return }
        let point = CGPoint(x: place.x / size.width, y: place.y / size.height)
        if let place = floor(at: point) {
            first?.walk(metres: 1)
            act(.walk(place))
        }
    }

    /// The place on the floor that lies under a point of the glass.
    private func floor(at point: CGPoint) -> SIMD2<Float>? {
        let x = (point.x - Double(window.origin.x)) / Double(window.size.x), y = (point.y - Double(window.origin.y)) / Double(window.size.y), tangent = CameraGeometry(camera).tangent
        let ray = camera.orientation.act(SIMD3((Float(x) * 2 - 1) * tangent.x, (1 - Float(y) * 2) * tangent.y, -1))
        guard ray.y < -0.02 else { return nil }
        let hit = camera.position + ray * (camera.position.y / -ray.y)
        return simd_distance(SIMD2(hit.x, hit.z), SIMD2(camera.position.x, camera.position.z)) < 18 ? SIMD2(hit.x, hit.z) : nil
    }

    // MARK: What happens

    private func hear(_ thing: FloorWorld.Happening) {
        guard let world = day?.world else { return }
        let kit = SoundKit.shared, sound = game.sound
        switch thing {
        case let .footstep(place, isRunning, isPlayer):
            steps += 1
            sound.play(kit.footstep(world.surface(at: place), seed: steps), at: place, gain: isPlayer ? (isRunning ? 0.34 : 0.2) : 0.16)
        case let .speech(person, text, emotion, _): utter(person, text, emotion)
        case let .line(part, beat, from):
            // Whoever comes in the middle of a line hears the rest of it.
            guard let take = takes[beat]?.audio, let place = world.people[part]?.mouth else { return }
            let gone = min(take.count, max(0, Int(from * Audio.rate)))
            // Whoever plays it bigger speaks up, too.
            if gone < take.count { sound.speak(Audio(left: Array(take.left[gone...]), right: Array(take.right[gone...])).scaled((day?.game as? InsideGame)?.loudness ?? 1), by: part, at: place) }
        case let .hush(part): sound.hush(part)
        case let .noise(noise, place):
            sound.play(noise.audio(kit, seed: steps), at: place ?? world.over(world.place, 1.2), gain: [.bell, .bells, .crash].contains(noise) ? 1 : 0.7)
            if noise == .clap || noise == .crash { Haptics.thump() }
        case .blink:
            withAnimation(.easeIn(duration: 0.18)) { isBlinking = true }
            Task {
                try? await Task.sleep(for: .milliseconds(420))
                withAnimation(.easeOut(duration: 0.4)) { isBlinking = false }
            }
        case .screening: if day?.footage != nil { request = .screening }
        case let .sheet(verdict):
            withAnimation(.snappy(duration: 0.35)) { sheet = verdict }
            sound.play(.page(Int(steps % 5)), gain: 0.5)
            Haptics.verdict(verdict.isPassed)
        case let .verdict(verdict, id): finish(verdict, id)
        case let .request(name): if name == "door" { if !game.path.isEmpty { game.path.removeLast() } } else { request = Request(rawValue: name) }
        case let .look(yaw, pitch): (eye.yaw, eye.pitch) = (yaw, pitch)
        }
    }

    private func finish(_ verdict: FloorVerdict, _ id: String) {
        guard let task = FloorTask.named(id) else { return }
        LaunchPlan.log("floor verdict \(verdict.score)")
        let done = Wrap(task: task, verdict: verdict, isShown: isShown, hasPrint: day?.kept != nil)
        if !isShown {
            game.record(id, score: verdict.score)
            game.record("\(id).\(scene.id)", score: verdict.score)
        }
        takeOver()
        withAnimation(.snappy(duration: 0.4)) { (sheet, wrap, request) = (nil, done, .wrap) }
        Task { [sound = game.sound, isGood = verdict.isPassed] in
            let tune = await Task.detached(priority: .userInitiated) { SoundKit.shared.close(isGood: isGood) }.value
            sound.play(tune, gain: 0.6)
        }
        hands.drop()
        Haptics.success()
    }

    // MARK: Voices

    func name(of person: String) -> String {
        if person == FloorWorld.player { return part.map { story.character($0).said } ?? game.playerName }
        return day?.called(person) ?? (CrewMember.named(person)?.name ?? person).said
    }

    /// The part the player has in the scene.
    private var part: String? { (day?.game as? ActingGame)?.part }

    private func timbre(of person: String) -> Timbre { .named(day?.world.floor[person]?.cast ?? person) }

    /// The words are there at once, and the mouth waits for the voice, which takes a tenth of a second to think.
    private func utter(_ person: String, _ text: String, _ emotion: Emotion) {
        let turn = turns[person, default: 0] + 1, request = VoiceRequest(text, as: timbre(of: person), FloorWorld.delivery(emotion, of: person))
        turns[person] = turn
        caption = Caption(person: person, name: name(of: person), text: text)
        silentAt = (day?.world.time ?? 0) + LipSync.estimatedDuration(text) + 1
        Task { [weak self, booth = game.voices.booth] in
            guard let take = await booth.record(request), let self, turns[person] == turn, let day else { return }
            let keys = take.mouth.isEmpty ? nil : LipSync.keys(for: take.mouth)
            self.day?.change { $0.floor.voice(person, duration: take.audio.duration, visemes: keys) }
            game.sound.speak(take.audio, by: person, at: day.world.people[person]?.mouth ?? day.world.over(day.world.place, 1.6))
            if caption?.person == person { silentAt = day.world.time + take.audio.duration + 0.35 }
        }
    }

    /// Has the lines recorded that may come next, so that nobody waits for a voice in the middle of a scene.
    private func warmUp() {
        guard let play = day?.game?.play, play.state == .playing else {
            if !rehearsed.isEmpty, day?.game == nil { rehearsed = [] }
            return
        }
        var wanted: [(String, String, Emotion)] = []
        if let line { wanted += play.ways.map { (FloorWorld.player, line, $0) } }
        // The line in hand and the one after it, whoever has them.
        let next = play.scene.beats.indices.filter { i in
            guard i >= play.beat, case .line = play.scene.beats[i].kind else { return false }
            return play.scene.beats[i].part != play.part
        }
        for i in next.prefix(2) { wanted.append((play.who(play.scene.beats[i].part), play.words(i), play.reading[i].verb ?? play.scene.beats[i].emotion)) }
        let new = wanted.filter { rehearsed.insert("\($0.0)|\($0.1)|\($0.2.rawValue)").inserted }
        guard !new.isEmpty else { return }
        let requests = new.map { VoiceRequest($0.1, as: timbre(of: $0.0), FloorWorld.delivery($0.2, of: $0.0)) }
        Task { [booth = game.voices.booth] in for request in requests { _ = await booth.record(request) } }
    }

    /// How long nobody has spoken, and how long the page wants it to be, while everybody waits for the player.
    var silence: (now: Double, wanted: Double)? {
        guard let world = day?.world, let play = day?.game?.play, play.part != nil, play.isMyCue(at: world.time) else { return nil }
        return (play.silence(at: world.time), play.pause)
    }
}
