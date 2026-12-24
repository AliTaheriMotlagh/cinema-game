import CoreMotion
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

    // What the interface reads, refreshed ten times a second
    private(set) var reading: StageReading?
    private(set) var people: People = [:]
    private(set) var manifest: SetManifest?
    private(set) var isReady = false
    private(set) var problem: String?
    var isPlaying = false

    // The hand on the camera
    var stick = SIMD2<Float>.zero
    var rise: Float = 0
    var allowsCamera = true
    var usesMotion = false { didSet { usesMotion ? startMotion() : motion.stopDeviceMotionUpdates() } }

    @ObservationIgnored var performance: Performance?
    @ObservationIgnored private(set) var time = 0.0
    /// Overrides the camera while a film or a follow lesson plays. Returns the camera and whether this is a cut.
    @ObservationIgnored var pilot: ((Double, People) -> (CameraState, Bool))?
    /// An outside clock, such as a playing soundtrack. Nil means the stage keeps its own time.
    @ObservationIgnored var clock: (() -> Double)?
    @ObservationIgnored var onTick: ((Double, People) -> Void)?
    @ObservationIgnored private(set) var livePeople: People = [:]
    @ObservationIgnored var showsFlicker = false

    @ObservationIgnored private let content: StageContent
    @ObservationIgnored private let renderer: StageRenderer
    @ObservationIgnored private let company: Company
    @ObservationIgnored private let motion = CMMotionManager()
    @ObservationIgnored private var troupe: Troupe?
    @ObservationIgnored private var speed = SIMD3<Float>.zero
    @ObservationIgnored private var turn = SIMD2<Float>.zero
    @ObservationIgnored private var lastTick = CACurrentMediaTime()
    @ObservationIgnored private var lastRead = 0.0
    @ObservationIgnored private var isCut = true
    @ObservationIgnored private var idleTime = 0.0

    init(content: StageContent, renderer: StageRenderer, company: Company) {
        self.content = content
        self.renderer = renderer
        self.company = company
    }

    /// Clears the stage and brings on a new setup.
    func open(_ setup: Setup, performance: Performance? = nil) {
        isReady = false
        problem = nil
        self.setup = setup
        self.performance = performance ?? .waiting(setup.state.actors, isFemale: { CastMember.named($0).isFemale }, duration: 600)
        time = 0
        isPlaying = performance == nil
        pilot = nil
        clock = nil
        onTick = nil
        viewer = nil
        hidesGear = false
        allowsCamera = true
        showsFlicker = false
        insets = EdgeInsets()
        monitor = Monitor()
        stick = .zero
        rise = 0
        speed = .zero
        usesMotion = false
        reading = nil
        isCut = true
        do {
            manifest = try content.manifest(setup.state.set)
            troupe = try company.troupe(setup.state.actors.map(\.cast))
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

    private func poses() -> [String: BodyPose] {
        guard let troupe, let performance else { return [:] }
        return troupe.poses(setup.state.actors, performance: performance, time: time)
    }

    private func updatePeople() {
        guard let troupe else { return }
        let poses = poses()
        var out: People = [:]
        for actor in setup.state.actors { if let p = poses[actor.id], let rig = troupe.rigs[actor.cast] { out[actor.id] = rig.landmarks(p) } }
        livePeople = out
    }

    // MARK: The hand

    /// Turns the camera by a drag, as a share of the picture.
    func look(_ dx: Double, _ dy: Double) {
        guard allowsCamera else { return }
        setup.camera.yaw += Float(dx * setup.camera.horizontalFieldOfView)
        setup.camera.pitch = min(max(setup.camera.pitch + Float(dy * setup.camera.verticalFieldOfView), -1.4), 1.4)
    }

    /// Pushes the camera along its own aim, in metres.
    func push(_ metres: Float) {
        guard allowsCamera else { return }
        var ahead = setup.camera.forward
        ahead.y = 0
        guard simd_length(ahead) > 0.01 else { return }
        move(simd_normalize(ahead) * metres)
    }

    private func move(_ by: SIMD3<Float>) {
        guard let m = manifest else { return }
        setup.camera.position = simd_clamp(setup.camera.position + by, m.low + SIMD3(0.1, 0, 0.1), m.high - SIMD3(0.1, 0.05, 0.1))
    }

    private func steer(_ dt: Float) {
        var walk = stick, lift = rise, pan = SIMD2<Float>.zero
        if let pad = GCController.current?.extendedGamepad {
            func dead(_ v: Float) -> Float { abs(v) < 0.12 ? 0 : v }
            walk += SIMD2(dead(pad.leftThumbstick.xAxis.value), dead(pad.leftThumbstick.yAxis.value))
            pan = SIMD2(dead(pad.rightThumbstick.xAxis.value), dead(pad.rightThumbstick.yAxis.value))
            lift += pad.rightTrigger.value - pad.leftTrigger.value
        }
        guard allowsCamera else { return }
        let camera = setup.camera, support = camera.support
        let ahead = simd_normalize(SIMD3(camera.forward.x, 0, camera.forward.z) + SIMD3(0, 0, 1e-5)), side = simd_normalize(simd_cross(ahead, SIMD3(0, 1, 0)))
        let wanted = (ahead * walk.y + side * walk.x + SIMD3(0, lift, 0)) * max(support.topSpeed, 0.9)
        // Heavy supports are slow to start and slow to stop.
        let blend = 1 - exp(-dt / max(support.inertia, 0.03))
        speed += (wanted - speed) * blend
        if simd_length(speed) > 0.002 { move(speed * dt) }
        turn += (pan - turn) * blend
        if simd_length(turn) > 0.002 {
            setup.camera.yaw -= turn.x * dt * Float(camera.horizontalFieldOfView) * 0.9
            setup.camera.pitch = min(max(setup.camera.pitch + turn.y * dt * Float(camera.verticalFieldOfView) * 0.9, -1.4), 1.4)
        }
        if usesMotion, let now = motion.deviceMotion { hold(now, dt) }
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

    private func startMotion() {
        guard motion.isDeviceMotionAvailable else { return }
        motion.deviceMotionUpdateInterval = 1 / 60
        motion.startDeviceMotionUpdates()
    }

    static var hasMotion: Bool { CMMotionManager().isDeviceMotionAvailable }

    // MARK: Pictures

    /// Advances the set by one display frame and draws it.
    func draw(in view: MTKView) {
        let now = CACurrentMediaTime(), dt = min(now - lastTick, 0.1)
        lastTick = now
        guard isReady, view.drawableSize.width > 8 else { return }
        steer(Float(dt))
        idleTime += dt
        if let clock { time = clock() } else if isPlaying { time += dt }
        if let performance, clock == nil, time > performance.duration { time = performance.duration }
        updatePeople()
        var cutNow = isCut
        if let pilot {
            let (camera, isCutHere) = pilot(time, livePeople)
            setup.camera = camera
            cutNow = cutNow || isCutHere
        }
        onTick?(time, livePeople)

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
        if showsFlicker {
            let e = setup.camera.exposure, depth = Exposure.flicker(shutterAngle: e.shutterAngle, frameRate: e.frameRate, mains: 50, lampDepth: 0.9)
            frame.flicker = 1 + depth * 2.2 * sin(idleTime * 2 * .pi * 3.4)
        }
        if viewer == nil {
            let size = view.bounds.size, picture = pictureFrame(in: size)
            frame.window = FrameWindow(
                origin: SIMD2(Float(picture.minX / size.width), Float(picture.minY / size.height)), size: SIMD2(Float(picture.width / size.width), Float(picture.height / size.height)))
        }
        guard let drawable = view.currentDrawable else { return }
        do {
            try renderer.draw(frame, to: drawable.texture) { $0.present(drawable) }
            isCut = false
        } catch {
            problem = String(describing: error)
        }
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

    /// Where the recorded picture sits in a view of this size.
    func pictureFrame(in size: CGSize) -> CGRect {
        let room = CGSize(width: max(size.width - insets.leading - insets.trailing, 40), height: max(size.height - insets.top - insets.bottom, 30)), aspect = setup.camera.aspect.rawValue
        let width = min(room.width, room.height * aspect), height = width / aspect
        return CGRect(x: insets.leading + (room.width - width) / 2, y: insets.top + (room.height - height) / 2, width: width, height: height)
    }

    /// A finished picture of a setup, off screen.
    func photograph(_ setup: Setup, frame prepare: (@Sendable (inout Setup, People) -> Void)? = nil, performance: Performance? = nil, time: Double = 2, width: Int = 640) -> CGImage? {
        guard let troupe = try? company.troupe(setup.state.actors.map(\.cast)) else { return nil }
        var setup = setup
        let play = performance ?? .waiting(setup.state.actors, isFemale: { CastMember.named($0).isFemale })
        let poses = troupe.poses(setup.state.actors, performance: play, time: time)
        var people: People = [:]
        for actor in setup.state.actors { if let p = poses[actor.id], let rig = troupe.rigs[actor.cast] { people[actor.id] = rig.landmarks(p) } }
        prepare?(&setup, people)
        var frame = StageFrame(state: setup.state, poses: poses, time: time)
        frame.grade = setup.grade
        frame.key = setup.key
        frame.plate = setup.plate
        frame.hidesGear = true
        frame.meters = StageReading.meterRequests(people)
        defer { isCut = true }
        return try? renderer.still(frame, width: width, height: Int((Double(width) / setup.camera.aspect.rawValue / 2).rounded()) * 2)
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

/// The monitor itself.
struct StageView: UIViewRepresentable {
    @Environment(Stage.self) private var stage

    func makeCoordinator() -> Coordinator { Coordinator(stage: stage) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .invalid
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 60
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        view.delegate = context.coordinator
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        return view
    }

    func updateUIView(_: MTKView, context _: Context) {}

    static func dismantleUIView(_ view: MTKView, coordinator _: Coordinator) {
        view.isPaused = true
        view.delegate = nil
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        let stage: Stage
        init(stage: Stage) { self.stage = stage }
        func mtkView(_: MTKView, drawableSizeWillChange _: CGSize) {}
        func draw(in view: MTKView) { stage.draw(in: view) }
    }
}
