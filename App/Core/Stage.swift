#if os(iOS)
import CoreMotion
#endif
import FilmScience
import GameController
import MetalKit
import Observation
import simd
import StageEngine
import StageModel
import StudioCore
import SwiftUI

/// What is on the set right now, who is looking at it, and what the instruments read.
@Observable
final class Stage {
    // The set
    var setup = Setup(state: StageState(set: "stage"))
    var monitor = Monitor()
    /// Stands beside the film camera to look at the whole set.
    var viewer: CameraState?
    var hidesGear = false
    /// Points kept free round the picture for controls.
    var insets = EdgeInsets()
    /// The screen the picture stands on. While one screen fades into the next both are laid out, and only the new one has a say.
    @ObservationIgnored var screen: UUID?

    // What the interface reads, refreshed ten times a second
    private(set) var reading: StageReading?
    private(set) var people: People = [:]
    private(set) var manifest: SetManifest?
    private(set) var isReady = false
    private(set) var problem: String? { didSet { if let problem { LaunchPlan.log("problem \(problem)") } } }
    var isPlaying = false

    // The hand on the camera
    var stick = SIMD2<Float>.zero
    var rise: Float = 0
    var allowsCamera = true
    /// The camera follows the device in the player's hands.
    var usesMotion = false { didSet { if usesMotion != oldValue { followDevice(usesMotion) } } }
    /// The TV remote moves the camera instead of the highlight.
    var remote: Remote?

    /// What a swipe on the remote does while it holds the camera.
    enum Remote: CaseIterable { case aim, walk, lift }

    @ObservationIgnored var performance: Performance?
    @ObservationIgnored private(set) var time = 0.0
    /// Overrides the camera while a film or a follow lesson plays. Returns the camera and whether this is a cut.
    @ObservationIgnored var pilot: ((Double, People) -> (CameraState, Bool))?
    /// An outside clock, such as a playing soundtrack. Nil means the stage keeps its own time.
    @ObservationIgnored var clock: (() -> Double)?
    /// The film that stands on the stage, if it is one. Whoever leaves the stage touches nothing of the next one.
    @ObservationIgnored weak var film: FilmPlayer?
    /// How often a set has been put up. Whoever goes away looks at it before they clear anything (`Game.clear`).
    @ObservationIgnored private(set) var openings = 0
    @ObservationIgnored var onTick: ((Double, People) -> Void)?
    @ObservationIgnored private(set) var livePeople: People = [:]
    @ObservationIgnored var showsFlicker = false
    /// The microphone, when it is anywhere near the picture.
    @ObservationIgnored var microphone: StageFrame.Microphone?
    /// Equipment on show, on the turntable of the rental house.
    @ObservationIgnored var exhibits: [Exhibit] = []
    /// A set with somebody walking about on it. It goes on by the given seconds and hands over a whole frame for a view of
    /// the given size; nothing else that stands here is drawn meanwhile.
    @ObservationIgnored var world: ((Double, CGSize) -> StageFrame?)?
    /// What the light meters read in that world, a frame or two late.
    @ObservationIgnored var onMeters: (([String: MeterResult]) -> Void)?

    @ObservationIgnored private let content: StageContent
    @ObservationIgnored private let renderer: StageRenderer
    @ObservationIgnored private let company: Company
    #if os(iOS)
    @ObservationIgnored private let motion = CMMotionManager()
    #endif
    @ObservationIgnored private var troupe: Troupe?
    @ObservationIgnored private var speed = SIMD3<Float>.zero
    @ObservationIgnored private var turn = SIMD2<Float>.zero
    @ObservationIgnored private var lastTick = CACurrentMediaTime()
    @ObservationIgnored private var lastRead = 0.0
    @ObservationIgnored private var isCut = true
    @ObservationIgnored private var idleTime = 0.0
    @ObservationIgnored private var frameTimes: [Double] = []
    @ObservationIgnored private var change: Move?

    /// The player would rather have smooth movement than a cool device.
    @ObservationIgnored var isSmooth = false
    @ObservationIgnored private var climate = Climate()
    @ObservationIgnored private var lastFeel = -10.0
    @ObservationIgnored private var lastHand = -10.0
    /// The setup of the last picture.
    @ObservationIgnored private var shown: Setup?
    /// Where somebody who walks about looked from in the last picture.
    @ObservationIgnored private var seen: CameraState?
    /// Counts the pictures. Whatever is written over the picture reads it, and so it moves with the picture and never more often.
    private(set) var pictures = 0

    /// A change of setup on its way from one state to another.
    private struct Move {
        var from: Setup
        var to: Setup
        var start: Double
        var seconds: Double
    }

    init(content: StageContent, renderer: StageRenderer, company: Company) {
        self.content = content
        self.renderer = renderer
        self.company = company
    }

    /// Clears the stage and brings on a new setup.
    func open(_ setup: Setup, performance: Performance? = nil) {
        openings &+= 1
        isReady = false
        problem = nil
        self.setup = setup
        self.performance = performance ?? .waiting(setup.state.actors, isFemale: { CastMember.named($0).isFemale }, duration: 600)
        time = 0
        isPlaying = performance == nil
        pilot = nil
        clock = nil
        film = nil
        onTick = nil
        viewer = nil
        hidesGear = false
        allowsCamera = true
        showsFlicker = false
        microphone = nil
        exhibits = []
        world = nil
        onMeters = nil
        monitor = Monitor()
        stick = .zero
        rise = 0
        speed = .zero
        usesMotion = false
        remote = nil
        change = nil
        reading = nil
        isCut = true
        do {
            manifest = try content.manifest(setup.state.set)
            troupe = try company.troupe(setup.state.actors.map(\.cast))
            if let performance { content.bringFaces(of: performance) }
            updatePeople()
            people = livePeople
            isReady = true
        } catch {
            problem = String(describing: error)
        }
    }

    /// Recasts or moves actors without touching the rest.
    func refreshCast() {
        troupe = try? company.troupe(setup.state.actors.map(\.cast))
        if pilot == nil, clock == nil { performance = .waiting(setup.state.actors, isFemale: { CastMember.named($0).isFemale }, duration: 600) }
        updatePeople()
        people = livePeople
    }

    func seek(_ t: Double) {
        time = t
        isCut = true
        updatePeople()
        people = livePeople
    }

    func cut() { isCut = true }

    /// Moves lamps, camera and actors to another setup while everybody watches.
    func glide(to target: Setup, seconds: Double) async {
        change = Move(from: setup, to: target, start: CACurrentMediaTime(), seconds: max(seconds, 0.01))
        try? await Task.sleep(for: .seconds(seconds))
        finishMove()
    }

    private func finishMove() {
        guard let last = change else { return }
        change = nil
        let isRecast = setup.state.actors != last.to.state.actors
        setup = last.to
        if isRecast { refreshCast() }
    }

    private func continueMove() {
        guard let change else { return }
        let share = (CACurrentMediaTime() - change.start) / change.seconds
        if share >= 1 { finishMove(); return }
        let actors = setup.state.actors
        setup = change.from.mixed(with: change.to, Ease.smoother(share))
        if setup.state.actors.map(\.position) != actors.map(\.position) || setup.state.actors.map(\.facing) != actors.map(\.facing) { refreshCast() }
    }

    private func poses() -> [String: BodyPose] {
        guard let troupe, let performance else { return [:] }
        return troupe.poses(setup.state.actors, performance: performance, time: time)
    }

    private func updatePeople() {
        guard let troupe else { return }
        let poses = poses()
        var out: People = [:]
        for actor in setup.state.players { if let p = poses[actor.id], let rig = troupe.rigs[actor.cast] { out[actor.id] = rig.landmarks(p) } }
        livePeople = out
    }

    // MARK: The hand

    /// Turns the camera by a drag, as a share of the picture.
    func look(_ dx: Double, _ dy: Double) {
        guard allowsCamera else { return }
        touch()
        setup.camera.yaw += Float(dx * setup.camera.horizontalFieldOfView)
        setup.camera.pitch = min(max(setup.camera.pitch + Float(dy * setup.camera.verticalFieldOfView), -1.4), 1.4)
    }

    /// Pushes the camera along its own aim, in metres.
    func push(_ metres: Float) {
        guard allowsCamera else { return }
        touch()
        var ahead = setup.camera.forward
        ahead.y = 0
        guard simd_length(ahead) > 0.01 else { return }
        move(simd_normalize(ahead) * metres)
    }

    private func move(_ by: SIMD3<Float>) {
        guard let m = manifest else { return }
        setup.camera.position = simd_clamp(setup.camera.position + by, m.low + SIMD3(0.1, 0, 0.1), m.high - SIMD3(0.1, 0.05, 0.1))
    }

    /// Reads every hand that can hold the camera: thumb stick, game controller, keyboard and TV remote.
    private func hands() -> (walk: SIMD2<Float>, lift: Float, pan: SIMD2<Float>) {
        var walk = stick, lift = rise, pan = SIMD2<Float>.zero
        func dead(_ v: Float) -> Float { abs(v) < 0.12 ? 0 : v }
        if let pad = GCController.current?.extendedGamepad {
            walk += SIMD2(dead(pad.leftThumbstick.xAxis.value), dead(pad.leftThumbstick.yAxis.value))
            pan = SIMD2(dead(pad.rightThumbstick.xAxis.value), dead(pad.rightThumbstick.yAxis.value))
            lift += pad.rightTrigger.value - pad.leftTrigger.value
        } else if let remote, let pad = GCController.current?.microGamepad {
            let swipe = SIMD2(dead(pad.dpad.xAxis.value), dead(pad.dpad.yAxis.value))
            switch remote {
            case .aim: pan = swipe
            case .walk: walk += swipe
            case .lift: lift += swipe.y
            }
        }
        if let keys = GCKeyboard.coalesced?.keyboardInput {
            func held(_ code: GCKeyCode) -> Float { keys.button(forKeyCode: code)?.isPressed == true ? 1 : 0 }
            walk += SIMD2(held(.keyD) - held(.keyA), held(.keyW) - held(.keyS))
            lift += held(.keyE) - held(.keyQ)
            pan += SIMD2(held(.rightArrow) - held(.leftArrow), held(.upArrow) - held(.downArrow)) * 0.7
        }
        return (simd_clamp(walk, -.one, .one), min(max(lift, -1), 1), simd_clamp(pan, -.one, .one))
    }

    private func steer(_ dt: Float) {
        guard allowsCamera, change == nil else { return }
        let (walk, lift, pan) = hands(), camera = setup.camera, support = camera.support
        let ahead = simd_normalize(SIMD3(camera.forward.x, 0, camera.forward.z) + SIMD3(0, 0, 1e-5)), side = simd_normalize(simd_cross(ahead, SIMD3(0, 1, 0)))
        let wanted = (ahead * walk.y + side * walk.x + SIMD3(0, lift, 0)) * max(support.topSpeed, 0.9)
        // Heavy supports are slow to start and slow to stop.
        let blend = 1 - exp(-dt / max(support.inertia, 0.03))
        speed += (wanted - speed) * blend
        if simd_length(speed) > 0.002 || simd_length(pan) > 0.01 { touch() }
        if simd_length(speed) > 0.002 { move(speed * dt) }
        turn += (pan - turn) * blend
        if simd_length(turn) > 0.002 {
            setup.camera.yaw -= turn.x * dt * Float(camera.horizontalFieldOfView) * 0.9
            setup.camera.pitch = min(max(setup.camera.pitch + turn.y * dt * Float(camera.verticalFieldOfView) * 0.9, -1.4), 1.4)
        }
        #if os(iOS)
        if usesMotion, let now = motion.deviceMotion { hold(now, dt) }
        #endif
    }

    #if os(iOS)
    static let hasMotion = CMMotionManager().isDeviceMotionAvailable

    private func followDevice(_ isOn: Bool) {
        guard isOn, motion.isDeviceMotionAvailable else { motion.stopDeviceMotionUpdates(); return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates()
    }

    /// Moves the camera with the device, whichever way up it is held.
    private func hold(_ m: CMDeviceMotion, _ dt: Float) {
        let g = m.gravity, r = m.rotationRate
        let up, across, slope: Double
        if abs(g.x) > abs(g.y) {
            let sign: Double = g.x < 0 ? 1 : -1
            (up, across, slope) = (r.x * sign, -r.y * sign, atan2(g.y * sign, abs(g.x)))
        } else {
            let sign: Double = g.y < 0 ? 1 : -1
            (up, across, slope) = (r.y * sign, r.x * sign, atan2(-g.x * sign, abs(g.y)))
        }
        setup.camera.yaw += Float(up) * dt
        setup.camera.pitch = min(max(setup.camera.pitch + Float(across) * dt, -1.4), 1.4)
        setup.camera.roll += (Float(slope) * 0.6 - setup.camera.roll) * min(1, dt * 6)
    }
    #else
    private func followDevice(_: Bool) {}
    #endif

    // MARK: Pictures

    /// Somebody has a hand on the camera, so for a moment there are more pictures.
    func touch() { lastHand = CACurrentMediaTime() }

    /// How often there is to be a picture just now, and how fine it may be.
    func pace(isCovered: Bool, screenRate: Int) -> Pace {
        let now = CACurrentMediaTime()
        if now - lastFeel > 1 || climate.screenRate != screenRate {
            lastFeel = now
            climate = Device.climate(screenRate: screenRate)
        }
        let isLively = change != nil || usesMotion || now - lastHand < 1.5
        let new = Pace(isCovered ? .behind : isLively ? .lively : .calm, in: climate, isSmooth: isSmooth)
        renderer.pace = new
        return new
    }

    /// Advances the set by one display frame and draws it.
    func draw(in view: MTKView) {
        guard !renderer.isResting else { return }
        let now = CACurrentMediaTime(), dt = min(now - lastTick, 0.1)
        lastTick = now
        guard view.drawableSize.width > 8 else { return }
        if let world {
            guard let frame = world(dt, view.bounds.size) else { return }
            if let seen, frame.camera.hasMoved(since: seen, in: dt) { touch() }
            seen = frame.camera
            spent.world += CACurrentMediaTime() - now
            guard present(frame, in: view, at: now) else { return }
            onMeters?(renderer.meters)
            return
        }
        guard isReady else { return }
        continueMove()
        steer(Float(dt))
        idleTime += dt
        if let clock { time = clock() } else if isPlaying { time += dt }
        if let performance, clock == nil, time > performance.duration { time = performance.duration }
        // Whatever a player changes, they want to see it move.
        if setup != shown { touch() }
        updatePeople()
        var cutNow = isCut
        if let pilot {
            let (camera, isCutHere) = pilot(time, livePeople)
            setup.camera = camera
            cutNow = cutNow || isCutHere
        }
        onTick?(time, livePeople)
        shown = setup

        var frame = StageFrame(state: setup.state, poses: poses(), time: clock == nil && !isPlaying ? idleTime : time)
        // Handheld and stabilised cameras are never quite still.
        if pilot == nil { frame.state.camera = setup.camera.swayed(at: idleTime) }
        frame.grade = setup.grade
        frame.key = setup.key
        frame.plate = setup.plate
        frame.monitor = monitor
        frame.hidesGear = hidesGear
        frame.meters = StageReading.meterRequests(livePeople)
        frame.isCut = cutNow
        frame.viewer = viewer
        frame.microphone = microphone
        frame.exhibits = exhibits
        if showsFlicker {
            let e = setup.camera.exposure, depth = Exposure.flicker(shutterAngle: e.shutterAngle, frameRate: e.frameRate, mains: 50, lampDepth: 0.9)
            frame.flicker = 1 + depth * 2.2 * sin(idleTime * 2 * .pi * 3.4)
        }
        if viewer == nil {
            let size = view.bounds.size, picture = pictureFrame(in: size)
            frame.window = FrameWindow(
                origin: SIMD2(Float(picture.minX / size.width), Float(picture.minY / size.height)), size: SIMD2(Float(picture.width / size.width), Float(picture.height / size.height))
            )
        }
        guard present(frame, in: view, at: now) else { return }
        isCut = false
        if now - lastRead > 0.1 {
            lastRead = now
            people = livePeople
            var r = StageReading(state: setup.state, people: livePeople, meters: renderer.meters, scope: renderer.scope)
            r.grade = setup.grade
            r.key = setup.key
            r.practicals = manifest?.practicals ?? []
            reading = r
        }
    }

    /// Draws a frame and puts it on the screen.
    private func present(_ frame: StageFrame, in view: MTKView, at now: Double) -> Bool {
        guard let drawable = view.currentDrawable else { return false }
        var frame = frame
        frame.headroom = view.headroom
        countFrame(at: now)
        do {
            let start = CACurrentMediaTime()
            try renderer.draw(frame, to: drawable.texture) { $0.present(drawable) }
            pictures &+= 1
            // Whatever it was, it is over.
            if problem != nil { problem = nil }
            spent.drawing += CACurrentMediaTime() - start - renderer.waited
            spent.gpu += renderer.gpuTime
            return true
        } catch {
            problem = String(describing: error)
            return false
        }
    }

    /// Says how fast the pictures come and what they take, for tests.
    private func countFrame(at now: Double) {
        guard LaunchPlan.current.logs else { return }
        frameTimes.append(now)
        guard let first = frameTimes.first, now - first >= 2 else { return }
        let gaps = zip(frameTimes.dropFirst(), frameTimes).map { $0 - $1 }.sorted()
        let slow = gaps.isEmpty ? 0 : gaps[gaps.count * 19 / 20]
        let share = 1000 / Double(max(gaps.count, 1))
        let speed = String(format: "frames %.0f a second, slowest twentieth %.0f ms, %d MB of pictures", Double(gaps.count) / (now - first), slow * 1000, renderer.device.currentAllocatedSize >> 20)
        let cost = String(format: "one takes %.1f ms for the set, %.1f to prepare, %.1f to draw at %.0f %%, %d wanted, heat %d", spent.world * share, spent.drawing * share, spent.gpu * share, renderer.resolutionScale * 100, renderer.pace?.rate ?? 0, climate.heat.rawValue)
        LaunchPlan.log("\(speed); \(cost)")
        (frameTimes, spent) = ([], (0, 0, 0))
    }

    /// Seconds since the last word about it: for what happens on the set, for getting a picture ready, and for the graphics.
    @ObservationIgnored private var spent = (world: 0.0, drawing: 0.0, gpu: 0.0)

    /// Where the recorded picture sits in a view of this size.
    func pictureFrame(in size: CGSize) -> CGRect {
        let room = CGSize(width: max(size.width - insets.leading - insets.trailing, 40), height: max(size.height - insets.top - insets.bottom, 30)), aspect = setup.camera.aspect.rawValue
        let width = min(room.width, room.height * aspect), height = width / aspect
        return CGRect(x: insets.leading + (room.width - width) / 2, y: insets.top + (room.height - height) / 2, width: width, height: height)
    }

    /// A finished picture of a setup, off screen.
    func photograph(_ setup: Setup, frame prepare: (@Sendable (inout Setup, People) -> Void)? = nil, emotion: Emotion = .neutral, performance: Performance? = nil, time: Double = 2, width: Int = 640, samples: Int = 1, cut shape: Double? = nil) -> CGImage? {
        guard !renderer.isResting, let troupe = try? company.troupe(setup.state.actors.map(\.cast)) else { return nil }
        var setup = setup
        let play = performance ?? .waiting(setup.state.actors, isFemale: { CastMember.named($0).isFemale }, emotion: emotion)
        let poses = troupe.poses(setup.state.actors, performance: play, time: time)
        var people: People = [:]
        for actor in setup.state.players { if let p = poses[actor.id], let rig = troupe.rigs[actor.cast] { people[actor.id] = rig.landmarks(p) } }
        prepare?(&setup, people)
        var frame = StageFrame(state: setup.state, poses: poses, time: time)
        frame.grade = setup.grade
        frame.key = setup.key
        frame.plate = setup.plate
        frame.hidesGear = true
        frame.meters = StageReading.meterRequests(people)
        defer { isCut = true }
        guard let picture = try? renderer.still(frame, width: width, height: Int((Double(width) / setup.camera.aspect.rawValue / 2).rounded()) * 2, samples: samples) else { return nil }
        guard let shape else { return picture }
        // Whoever the focus puller holds is who the picture is about.
        let geometry = CameraGeometry(setup.camera), focus = setup.camera.focusDistance
        var middle = 0.5, nearest = Double.infinity
        for face in people.values.compactMap({ geometry.project($0.eyes) }) where face.frame.x > 0 && face.frame.x < 1 && abs(face.depth - focus) < nearest {
            (middle, nearest) = (face.frame.x, abs(face.depth - focus))
        }
        let wide = min(Double(picture.width), Double(picture.height) * shape)
        let left = min(max(middle * Double(picture.width) - wide / 2, 0), Double(picture.width) - wide)
        return picture.cropping(to: CGRect(x: left.rounded(), y: 0, width: wide.rounded(), height: Double(picture.height)))
    }

    /// Reads the meters of a setup without showing it.
    func meter(_ setup: Setup, _ poses: [String: BodyPose], _ people: People) -> [String: MeterResult] {
        var frame = StageFrame(state: setup.state, poses: poses, time: 1)
        frame.meters = StageReading.meterRequests(people)
        _ = try? renderer.still(frame, width: 192, height: 80)
        isCut = true
        return renderer.meters
    }
}
