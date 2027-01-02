import FilmScience
import Foundation
import Metal
import QuartzCore
import StageModel
import StageShared
import simd

/// One thing to draw.
struct Drawable {
    var vertices: MTLBuffer
    var vertexOffset = 0
    var previous: MTLBuffer
    var previousOffset = 0
    var indices: MTLBuffer
    var indexOffset = 0
    var indexCount: Int
    var material: SurfaceMaterial
    var instances: MTLBuffer
    var instanceOffset: Int
    var low: SIMD3<Float>
    var high: SIMD3<Float>
    var castsShadow = true
    /// A lamp's own housing must not block its light.
    var owner: String?
    /// Lamps, their stands and the film camera. Grips keep them out of the take, so the film never shows them.
    var isPaintedOut = false
    /// How bright a display is, in cd/m². On a set it shows what the film camera sees.
    var screen: Float?
    /// How much of it whoever walks about does not get to see, because it hangs right before their eyes. It still casts its shadow.
    var missing: Float = 0
    /// Somebody of a crowd: where they stand, which of them it is, and how restless.
    var onlooker: (stand: simd_float4x4, seed: Int, unrest: Float)?

    /// Everything that is further from an eye than this is there as a whole, and a hand's breadth away there is nothing left of it.
    static func missing(at distance: Float, whole: Float) -> Float { 1 - simd_smoothstep(whole * 0.45, whole, distance) }
}

/// The eye of somebody who walks about, and the body it walks behind, both on the floor.
private struct Following {
    var eye: SIMD2<Float>
    var body: SIMD2<Float>

    init?(_ frame: StageFrame) {
        guard let eye = frame.viewer?.position, let places = frame.followed.flatMap({ frame.poses[$0]?.positions }), !places.isEmpty else { return nil }
        let middle: SIMD3<Float> = places.reduce(.zero, +) / Float(places.count)
        self.eye = SIMD2(eye.x, eye.z)
        body = SIMD2(middle.x, middle.z)
    }

    func hidden(by place: SIMD3<Float>) -> Float { Companion.hidden(by: SIMD2(place.x, place.z), from: eye, to: body) }
}

/// Equipment that hangs between the eye of somebody who walks about and the faces they have come for.
private struct Veils {
    private let eye: SIMD3<Float>
    private let faces: [SIMD3<Float>]
    private var most: [String: Float] = [:]

    init?(_ frame: StageFrame) {
        guard let eye = frame.viewer?.position, !frame.watched.isEmpty else { return nil }
        (self.eye, faces) = (eye, frame.watched)
    }

    /// One thing with this box round it. All that belongs to the same owner goes together.
    mutating func hang(_ owner: String, _ low: SIMD3<Float>, _ high: SIMD3<Float>) {
        var least = Float.infinity
        for face in faces {
            // Up to a hand's breadth before the face, and never what is behind it.
            let way = face - eye, end = 1 - 0.3 / max(simd_length(way), 0.31)
            for i in 0 ..< 20 {
                let p = eye + way * end * (Float(i) + 0.5) / 20
                least = min(least, simd_distance(p, simd_clamp(p, low, high)))
            }
        }
        most[owner] = max(most[owner] ?? 0, 1 - simd_smoothstep(0.03, 0.3, least))
    }

    func missing(_ owner: String?) -> Float { owner.flatMap { most[$0] }.map { $0 * (owner == "camera" ? 0.6 : 0.88) } ?? 0 }
}

/// Draws the set through a film camera: real lamps, bounce light, lens and shutter, then the lab.
///
/// Not thread-safe. The app keeps one on the main actor; an export creates its own.
public final class StageRenderer {
    /// Bounce light and reflections are stored in hundredths of cd/m² so half floats hold both night and noon.
    static let storageScale: Float = 0.01

    public let device: MTLDevice
    public let content: StageContent
    public var quality: RenderQuality
    /// How often somebody wants a picture and how fine it may be. Without it every picture is as fine as the quality says.
    public var pace: Pace?
    public var adaptsResolution = false { didSet { if !adaptsResolution { fineness.startOver() } } }
    private var fineness = Fineness()
    /// When the graphics were done with the last picture, on their own clock.
    private var lastEnd = 0.0
    /// Share of the quality's lines in use, lowered to keep the device cool and when it cannot keep up.
    public var resolutionScale: Double { (pace?.share ?? 1) * fineness.share }
    /// Latest light-meter readings, a frame or two old.
    public private(set) var meters: [String: MeterResult] = [:]
    public private(set) var scope: ScopeImage?
    public private(set) var gpuTime = 0.0
    /// Times every pass, for whoever wants to know what a picture costs. The game has none.
    public var clock: PassClock?
    /// How long the last picture had to wait until the graphics had room for it.
    public private(set) var waited = 0.0

    private(set) var queue: MTLCommandQueue
    let library: ShaderLibrary
    let arena: FrameArena
    let gear: GearRoom
    private let gate = DispatchSemaphore(value: FrameArena.framesInFlight)
    /// The game lies behind another one. A phone takes the graphics away from it, so nothing is drawn until somebody is back.
    public private(set) var isResting = false
    private let results = Mailbox<Results>()

    // Fixed resources.
    let table1, table2: MTLTexture
    let white, flat, black: MTLTexture
    /// Numbers with the spread of a bell curve, for the grain of film and the noise of a sensor.
    let noise: MTLTexture
    let emptyVolume: MTLTexture
    let emptyCube: MTLTexture
    let depthWrite, depthRead: MTLDepthStencilState
    let shadowDepth: MTLDepthStencilState
    let sky: MTLTexture

    // Shadows, bounce light and reflections.
    /// Nil while nobody plays. See `rest`.
    private var shadows: (cache: MTLTexture, live: MTLTexture)?
    /// A film that is printed as finely as possible keeps the shadows it was lit with.
    private let shadowSize: Int
    private var shadowKeys: [Int: ShadowKey] = [:]
    private var shadowsWithMovers = Set<Int>()
    var probes: [MTLTexture] = []
    private var surfelRadiance: MTLBuffer?
    private let captured, filtered, captureDepth: MTLTexture
    private let filteredViews: [[MTLTexture]]
    private var captureFace = 0
    private var captureKey = 0
    private var finishedCaptureKey = 0
    private var hasCapture = false

    // Scene cache.
    private(set) var set: SetAsset?
    var setDrawables: [Drawable] = []
    /// The time of the picture before this one, for whoever moves with the clock alone.
    private var rockedAt: Double?
    /// How many of them are the set itself, before everything that stands about.
    var builtCount = 0
    /// Pieces of the set that are out of the picture, by their names. The film camera may still want them in its own.
    private(set) var struckDrawables: [String: [Drawable]] = [:]
    private var setKey = 0, setStamp = 0
    private var skyKey = 0
    private var bodies: [String: ActorBody] = [:]
    private var gearTransforms: [String: simd_float4x4] = [:]
    private var received: [String: SIMD3<Float>] = [:]

    /// What a view remembers from one picture to the next. The eye that looks at the set has a memory, and the monitor of the
    /// film camera has another.
    struct Memory {
        var targets: RenderTargets?
        var historyIndex = 0
        var hasHistory = false
        var viewProjection = matrix_identity_float4x4
        var exposure: Float = 1
        var time: Double?
        var count = 0
    }

    var memory = Memory()
    /// The monitor of the film camera, once anybody has looked at one.
    var live: LivePicture?
    private var frameIndex = 0
    /// Exposure of the walk-round view, which adapts like an eye.
    private var adaptation: Float = 0.02
    /// How bright the face of a soft lamp may be in this picture, in cd/m².
    private var brightestFace = Float.infinity
    var scopeTarget: (graded: MTLTexture, log: MTLTexture)?

    private struct ShadowKey: Equatable {
        var matrix: simd_float4x4
        var set: Int
    }

    private struct Results: Sendable {
        var meters: [String: MeterResult]
        var scope: ScopeImage?
        var gpuTime: Double
        /// When the graphics were done with it.
        var ended: Double
        var adapted: Float?
        /// Something was drawn besides that is not drawn every time, so it says nothing about how fast the device is.
        var isLonger: Bool
    }

    /// The graphics did not finish a picture. A phone takes them away from a game that somebody leaves, in the middle of the work.
    private let failures = Mailbox<String>()
    /// Why the last picture was not finished, for tests and logs.
    public private(set) var failure: String?
    /// How many pictures in a row were not finished.
    private var losses = 0
    /// For tests: the next picture is lost, as on a phone whose player answers a call.
    public var losesNext = false

    private final class ActorBody {
        let asset: ActorAsset
        let buffers: [MTLBuffer]
        var current = 0
        var previous = 0
        var isFresh = true

        init(asset: ActorAsset, device: MTLDevice) throws {
            self.asset = asset
            buffers = try (0 ... FrameArena.framesInFlight).map { _ in
                guard let b = device.makeBuffer(length: asset.manifest.vertexCount * MemoryLayout<StageVertex>.stride, options: .storageModePrivate) else {
                    throw StageError.allocationFailed("actor")
                }
                return b
            }
        }
    }

    /// Everything worked out on the CPU for one picture.
    struct Prepared {
        var frame: StageFrame
        var uniforms: FrameUniforms
        var uniformSlice: FrameArena.Slice
        var lights: FrameArena.Slice
        var plan: LightingPlan
        var solid: [Drawable]
        var movers: [Drawable]
        var glass: [Drawable]
        var viewProjection: simd_float4x4
        var jitter: SIMD2<Float>
        var exposure: Float
        var exposureRatio: Float
        var camera: CameraState
        var delta: Double
        var isMaster: Bool
        /// The looking glass, when it can be seen.
        var mirror: SetManifest.Mirror?
        /// What the displays on the set show.
        var screens: Screens?
        var haste = Haste.none
    }

    /// With a whole crew about there is more to draw. Whoever walks among them sees many pictures a second, and each of them
    /// helps the next one, so a single one needs less care; and the monitor of the film camera is small.
    enum Haste {
        case none, some, most

        var steps: Int { self == .most ? 6 : self == .some ? 8 : .max }
    }

    // MARK: Setup

    public init(content: StageContent, quality: RenderQuality? = nil) throws {
        device = content.device
        self.content = content
        self.quality = quality ?? .suggested(for: device)
        guard let queue = device.makeCommandQueue() else { throw StageError.noGPU }
        self.queue = queue
        library = try ShaderLibrary(device: device)
        arena = try FrameArena(device: device)
        gear = GearRoom(device: device)

        let device = device
        func texture(
            _ label: String, _ type: MTLTextureType, _ format: MTLPixelFormat, _ w: Int, _ h: Int, depth: Int = 1, slices: Int = 1,
            mips: Int = 1, usage: MTLTextureUsage, storage: MTLStorageMode = .private
        ) throws -> MTLTexture {
            let d = MTLTextureDescriptor()
            (d.textureType, d.pixelFormat, d.width, d.height, d.depth, d.arrayLength, d.mipmapLevelCount) = (type, format, w, h, depth, slices, mips)
            d.usage = usage
            d.storageMode = storage
            guard let t = device.makeTexture(descriptor: d) else { throw StageError.allocationFailed(label) }
            t.label = label
            return t
        }
        func upload(_ label: String, _ format: MTLPixelFormat, _ size: Int, _ bytes: Data) throws -> MTLTexture {
            let t = try texture(label, .type2D, format, size, size, usage: .shaderRead, storage: .shared)
            bytes.withUnsafeBytes {
                t.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: $0.count / size)
            }
            return t
        }
        table1 = try upload("area light table 1", .rgba16Float, 64, ShaderLibrary.resource("ltc_1.bin"))
        table2 = try upload("area light table 2", .rgba16Float, 64, ShaderLibrary.resource("ltc_2.bin"))
        white = try upload("white", .rgba8Unorm, 1, Data([255, 255, 255, 255]))
        flat = try upload("flat normal", .rgba8Unorm, 1, Data([128, 128, 255, 128]))
        black = try upload("black", .rgba8Unorm, 1, Data([0, 0, 0, 255]))
        noise = try upload("noise", .rgba16Float, 512, Self.bellCurve(count: 512 * 512 * 4))
        emptyVolume = try texture("no probes", .type3D, .rgba16Float, 1, 1, usage: .shaderRead)
        emptyCube = try texture("no reflections", .typeCube, .rgba16Float, 1, 1, usage: .shaderRead)
        sky = try texture("sky", .type2D, .rgba16Float, 1024, 512, usage: [.shaderRead, .shaderWrite])

        func depthState(_ compare: MTLCompareFunction, write: Bool) throws -> MTLDepthStencilState {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = write
            guard let s = device.makeDepthStencilState(descriptor: d) else { throw StageError.allocationFailed("depth state") }
            return s
        }
        depthWrite = try depthState(.greaterEqual, write: true)
        depthRead = try depthState(.greater, write: false)
        shadowDepth = try depthState(.lessEqual, write: true)
        shadowSize = self.quality.shadowSize

        captured = try texture("reflection capture", .typeCube, .rgba16Float, 128, 128, mips: 8, usage: [.renderTarget, .shaderRead])
        captureDepth = try texture("capture depth", .type2D, .depth32Float, 128, 128, usage: .renderTarget)
        let filtered = try texture("reflections", .typeCube, .rgba16Float, 128, 128, mips: Int(STAGE_REFLECTION_MIPS), usage: [.shaderRead, .shaderWrite, .pixelFormatView])
        self.filtered = filtered
        filteredViews = try (0 ..< Int(STAGE_REFLECTION_MIPS)).map { mip in
            try (0 ..< 6).map { face in
                guard let view = filtered.makeTextureView(pixelFormat: .rgba16Float, textureType: .type2D, levels: mip ..< mip + 1, slices: face ..< face + 1) else {
                    throw StageError.allocationFailed("reflection view")
                }
                return view
            }
        }
    }

    /// Random numbers round zero, most of them small, the same ones every time.
    private static func bellCurve(count: Int) -> Data {
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Float {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return Float(state >> 40) / Float(1 << 24)
        }
        var out: [Float16] = []
        out.reserveCapacity(count)
        while out.count < count {
            let far: Float = (-2 * log(max(next(), 1e-6))).squareRoot(), way: Float = 2 * .pi * next()
            out.append(Float16(far * cos(way)))
            out.append(Float16(far * sin(way)))
        }
        return out.withUnsafeBytes { Data($0) }
    }

    // MARK: Drawing

    /// Draws one picture for the screen. `finish` runs just before the work is sent, to present a drawable.
    public func draw(_ frame: StageFrame, to target: MTLTexture, finish: (MTLCommandBuffer) -> Void = { _ in }) throws {
        guard let commands = try begin(label: "live") else { return }
        try holdingSlot {
            let size = internalSize(for: target)
            let targets = try self.targets(size.width, size.height)
            let prepared = try prepare(frame, targets: targets, lensSample: nil, isMaster: false)
            let meterSlice = try encodeScene(prepared, targets: targets, commands: commands, iterations: frame.isCut ? 4 : 1)
            let isLonger = try encodeLive(beside: prepared, to: target, commands: commands)
            try encodeResolve(prepared, targets: targets, commands: commands)
            let picture = try encodeLens(prepared, targets: targets, commands: commands)
            try encodeLab(prepared, picture: picture, targets: targets, output: target, commands: commands)
            let scopes = try encodeScopes(prepared, picture: picture, targets: targets, commands: commands)
            finish(commands)
            submit(commands, prepared: prepared, meters: meterSlice, scopes: scopes, isLonger: isLonger)
        }
    }

    /// Averages many pictures taken across the shutter time and the lens opening. Slow, and close to what a real
    /// camera would record. Every entry is one moment; they share camera settings.
    public func master(_ moments: [StageFrame], to target: MTLTexture, finish: (MTLCommandBuffer) -> Void = { _ in }) throws {
        guard let last = moments.last else { return }
        let targets = try targets(target.width, target.height)
        let count = moments.count
        for (i, moment) in moments.enumerated() {
            guard let commands = try begin(label: "master \(i)") else { return }
            try holdingSlot {
                let sample = LensSample(index: i, count: count)
                let prepared = try prepare(moment, targets: targets, lensSample: sample, isMaster: true)
                let meterSlice = try encodeScene(prepared, targets: targets, commands: commands, iterations: moment.isCut && i == 0 ? 8 : 1)
                var weight = Float(1) / Float(count)
                try pass("accumulate", to: targets.sum, commands: commands, load: i == 0 ? .clear : .load, blend: .add) { encoder in
                    encoder.setFragmentBytes(&weight, length: 4, index: 0)
                    encoder.setFragmentTexture(targets.color, index: 0)
                }
                // Reflections on the floor look up the last picture.
                try pass("copy", to: targets.history[memory.historyIndex], commands: commands) { $0.setFragmentTexture(targets.color, index: 0) }
                memory.hasHistory = true
                guard i == count - 1 else {
                    submit(commands, prepared: prepared, meters: meterSlice, scopes: nil)
                    return
                }
                var closing = prepared
                closing.frame = last
                try encodeGlow(closing, source: targets.sum, targets: targets, commands: commands)
                try encodeLab(closing, picture: targets.sum, targets: targets, output: target, commands: commands)
                let scopes = try encodeScopes(closing, picture: targets.sum, targets: targets, commands: commands)
                finish(commands)
                submit(commands, prepared: closing, meters: meterSlice, scopes: scopes)
            }
        }
    }

    /// Blocks until everything sent so far has been drawn, and collects its measurements.
    public func waitUntilIdle() {
        for _ in 0 ..< FrameArena.framesInFlight { gate.wait() }
        for _ in 0 ..< FrameArena.framesInFlight { gate.signal() }
        collect()
    }

    /// Lets go of everything that can be made again, and draws nothing until `wake`. A phone closes the games that hold the most
    /// memory first when it needs some for whatever its owner does next, and without this the game held most of a gigabyte.
    public func rest() {
        guard !isResting else { return }
        waitUntilIdle()
        isResting = true
        (shadows, scopeTarget, scope) = (nil, nil, nil)
        (set, setDrawables, struckDrawables, setKey, setStamp) = (nil, [], [:], 0, 0)
        (probes, surfelRadiance, bodies) = ([], nil, [:])
        startOver()
        content.rest()
    }

    public func wake() { isResting = false }

    /// The maps that the shadows of the lamps are drawn into.
    private func shadowMaps() throws -> (cache: MTLTexture, live: MTLTexture) {
        if let shadows { return shadows }
        func map(_ label: String) throws -> MTLTexture {
            let d = MTLTextureDescriptor()
            (d.textureType, d.pixelFormat, d.width, d.height, d.arrayLength) = (.type2DArray, .depth32Float, shadowSize, shadowSize, Int(STAGE_MAX_SHADOWS))
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            guard let texture = device.makeTexture(descriptor: d) else { throw StageError.allocationFailed(label) }
            texture.label = label
            return texture
        }
        let made = try (map("shadow cache"), map("shadows"))
        shadows = made
        return made
    }

    private func begin(label: String) throws -> MTLCommandBuffer? {
        guard !isResting else { throw StageError.resting }
        let start = CACurrentMediaTime()
        gate.wait()
        waited = CACurrentMediaTime() - start
        collect()
        arena.advance()
        guard let commands = queue.makeCommandBuffer() else {
            gate.signal()
            return nil
        }
        commands.label = label
        return commands
    }

    /// A picture that fails before it is sent gives its place back. Otherwise a few failures would stop every later one.
    private func holdingSlot(_ encode: () throws -> Void) rethrows {
        do { try encode() } catch {
            gate.signal()
            throw error
        }
    }

    private func collect() {
        if let failure = failures.take() {
            self.failure = failure
            _ = results.take()
            losses += 1
            // Whoever fails too often is no longer listened to. A new line to the graphics starts with a clean sheet.
            if losses > 3, let new = device.makeCommandQueue() { queue = new }
            startOver()
            return
        }
        guard let r = results.take() else { return }
        losses = 0
        meters = r.meters
        if let s = r.scope { scope = s }
        if let a = r.adapted { adaptation = a }
        gpuTime = r.gpuTime
        for (id, m) in r.meters where id.hasPrefix(Self.boardPrefix) {
            received[String(id.dropFirst(Self.boardPrefix.count))] = SIMD3<Float>(m.colour)
        }
        let since = r.ended - lastEnd
        lastEnd = r.ended
        guard adaptsResolution, !r.isLonger else { return }
        fineness.follow(gpuTime, since: since, rate: pace?.rate ?? 60)
    }

    /// Forgets everything that is drawn once and then kept: shadows, sky, bounce light, reflections and the last picture. Some of
    /// it was to be in a picture that never came about, and without this it would be missing for good: a room without its sky, or a
    /// lamp that has everything in its shadow.
    public func startOver() {
        shadowKeys = [:]
        shadowsWithMovers = []
        skyKey = 0
        (hasCapture, captureFace, captureKey, finishedCaptureKey) = (false, 0, 0, 0)
        received = [:]
        meters = [:]
        (memory, live) = (Memory(), nil)
        adaptation = 0.02
        needsClearing = true
    }

    /// Bounce light goes on from what was there before, so after an accident it has to begin with darkness.
    private var needsClearing = false

    private static let boardPrefix = "board:"

    private struct GPUResults: @unchecked Sendable {
        let meters: UnsafePointer<MeterReading>?
        let scopes: MTLBuffer?
    }

    private func submit(_ commands: MTLCommandBuffer, prepared: Prepared, meters: FrameArena.Slice?, scopes: MTLBuffer?, isLonger: Bool = false) {
        let raw = GPUResults(meters: meters.map { UnsafePointer($0.contents.assumingMemoryBound(to: MeterReading.self)) }, scopes: scopes)
        let requests = meterRequests(prepared.frame).map(\.id), lightIDs = prepared.plan.ids
        let height = scopeTarget?.graded.height ?? 0
        let adapting = prepared.frame.viewer != nil, exposure = prepared.exposure, limit = prepared.frame.darkest, focus = Self.focus(prepared.frame), outside = prepared.plan.outside
        commands.addCompletedHandler { [gate, results, failures] buffer in
            guard buffer.status == .completed else {
                failures.post(buffer.error.map { String(describing: $0) } ?? "not finished")
                gate.signal()
                return
            }
            var readings: [String: MeterResult] = [:]
            if let pointer = raw.meters {
                for (i, id) in requests.enumerated() {
                    var r = pointer[i]
                    let perLight = withUnsafeBytes(of: &r.perLight) { Array($0.bindMemory(to: Float.self)) }
                    readings[id] = MeterResult(
                        direct: RGB(SIMD3(r.direct.x, r.direct.y, r.direct.z)), bounce: RGB(SIMD3(r.bounce.x, r.bounce.y, r.bounce.z)),
                        perLight: Dictionary(zip(lightIDs, perLight.map(Double.init)), uniquingKeysWith: +)
                    )
                }
            }
            var scope: ScopeImage?, adapted: Float?
            if let buffer = raw.scopes, height > 0 {
                let size = ScopeImage.width * height * 4, base = buffer.contents().assumingMemoryBound(to: UInt8.self)
                let image = ScopeImage(
                    height: height, log: Array(UnsafeBufferPointer(start: base, count: size)), graded: Array(UnsafeBufferPointer(start: base + size, count: size))
                )
                scope = image
                if adapting { adapted = image.adapted(exposure, limit: limit, focus: focus, outside: outside) }
            }
            results.post(Results(meters: readings, scope: scope, gpuTime: buffer.gpuEndTime - buffer.gpuStartTime, ended: buffer.gpuEndTime, adapted: adapted, isLonger: isLonger))
            gate.signal()
        }
        if losesNext {
            losesNext = false
            failures.post("lost on purpose")
            gate.signal()
            return
        }
        commands.commit()
    }

    /// Where somebody looks who has come for these faces, in shares of the picture. A bright window at the side does not close their eyes.
    private static func focus(_ frame: StageFrame) -> (low: SIMD2<Double>, high: SIMD2<Double>)? {
        guard let viewer = frame.viewer else { return nil }
        let lens = CameraGeometry(viewer), seen = frame.watched.compactMap { lens.project($0)?.frame }.filter { (0 ... 1).contains($0.x) && (0 ... 1).contains($0.y) }
        guard let first = seen.first else { return nil }
        let low = seen.reduce(first) { SIMD2(min($0.x, $1.x), min($0.y, $1.y)) }, high = seen.reduce(first) { SIMD2(max($0.x, $1.x), max($0.y, $1.y)) }
        return (SIMD2(low.x - 0.13, low.y - 0.2), SIMD2(high.x + 0.13, high.y + 0.26))
    }

    private func internalSize(for target: MTLTexture) -> (width: Int, height: Int) {
        // A small picture is drawn as it is. Only what is stretched over a screen saves lines.
        let height = min(Double(target.height), Double(quality.maxHeight) * resolutionScale)
        let width = height * Double(target.width) / Double(target.height)
        return (Int(width / 8) * 8, Int(height / 8) * 8)
    }

    func targets(_ width: Int, _ height: Int) throws -> RenderTargets {
        if let t = memory.targets, t.width == width, t.height == height { return t }
        memory.targets = nil
        let t = try RenderTargets(device: device, width: width, height: height)
        memory.targets = t
        memory.hasHistory = false
        return t
    }

    // MARK: Scene preparation

    struct LensSample {
        var index: Int
        var count: Int
    }

    private static func halton(_ index: Int, _ base: Int) -> Float {
        var f: Float = 1, r: Float = 0, i = index
        while i > 0 {
            f /= Float(base)
            r += f * Float(i % base)
            i /= base
        }
        return r
    }

    private func meterRequests(_ frame: StageFrame) -> [MeterRequest] {
        let boards = frame.state.grip.filter { $0.kind != .flag }.map {
            MeterRequest(id: Self.boardPrefix + $0.id, position: $0.position + $0.normal * 0.04, normal: $0.normal)
        }
        return Array((boards + frame.meters).prefix(Int(STAGE_MAX_METERS)))
    }

    private func prepare(_ frame: StageFrame, targets: RenderTargets, lensSample: LensSample?, isMaster: Bool) throws -> Prepared {
        frameIndex += 1
        try load(frame.state, dressing: frame.dressing)
        let exposure = frame.viewer == nil ? Float(frame.camera.exposure.luminanceScale) : adaptation, plan = try lighting(frame, exposure: exposure)
        let (movers, moverGlass) = try gatherMovers(frame, plan: plan)
        let solid = rock(setDrawables.filter { !$0.material.isGlass }, in: frame), glass = setDrawables.filter(\.material.isGlass) + moverGlass
        return try see(frame, plan: plan, exposure: exposure, solid: solid, movers: movers, glass: glass, targets: targets, lensSample: lensSample, isMaster: isMaster)
    }

    /// A crowd is a part of the set, and still nobody in it stands like a post. Their shadows stay where they are.
    private func rock(_ things: [Drawable], in frame: StageFrame) -> [Drawable] {
        let before = frame.isCut ? frame.time : rockedAt ?? frame.time
        rockedAt = frame.time
        return things.map { thing in
            guard let one = thing.onlooker else { return thing }
            func place(_ time: Double) -> simd_float4x4 { Onlookers.rock(one.stand, seed: one.seed, unrest: one.unrest, at: time) }
            let slice = arena.upload(InstanceUniforms(model: place(frame.time), previousModel: place(before), tint: SIMD4(repeating: 1)))
            var moved = thing
            (moved.instances, moved.instanceOffset) = (slice.buffer, slice.offset)
            return moved
        }
    }

    /// Every lamp that burns, as bright as a camera with this exposure sees it.
    func lighting(_ frame: StageFrame, exposure: Float) throws -> LightingPlan {
        let state = frame.state
        guard let set else { throw StageError.missingAsset(state.set) }
        let interest = state.actors.isEmpty
            ? (set.manifest.low + set.manifest.high) / 2
            : state.actors.reduce(SIMD3<Float>.zero) { $0 + (frame.poses[$1.id]?.positions.first ?? $1.position) } / Float(state.actors.count)
        let flames = try state.actors.compactMap { actor -> Flame? in
            guard let pose = frame.poses[actor.id] else { return nil }
            let manifest = try content.actor(pose.cast ?? actor.cast).manifest
            guard let place = manifest.flame(in: pose) else { return nil }
            return Flame(id: "flame.\(actor.id)", position: place, lumens: manifest.carries?.lumens ?? 0)
        }
        return LightingBuilder(state: state, manifest: set.manifest, exposure: exposure, interest: interest, received: received, flames: flames).build()
    }

    /// A view of things that are in their places already.
    func see(
        _ frame: StageFrame, plan: LightingPlan, exposure: Float, solid: [Drawable], movers: [Drawable], glass: [Drawable],
        targets: RenderTargets, lensSample: LensSample? = nil, isMaster: Bool = false, isLive: Bool = false
    ) throws -> Prepared {
        let state = frame.state, camera = frame.camera, haste: Haste = frame.crew.isEmpty || isMaster ? .none : frame.viewer == nil && !isLive ? .some : .most
        guard let set else { throw StageError.missingAsset(state.set) }
        memory.count += 1
        let geometry = CameraGeometry(camera)
        var lens = SIMD2<Float>.zero, jitter = SIMD2<Float>.zero
        if let sample = lensSample {
            let radius = Float(camera.focalLength / 1000 / (2 * camera.exposure.tStop))
            let r = ((Float(sample.index) + 0.5) / Float(sample.count)).squareRoot() * radius
            let angle = Float(sample.index) * 2.39996323
            lens = SIMD2(r * cos(angle) / Float(camera.family.squeeze), r * sin(angle))
            let i = sample.index * 7 % max(sample.count, 1)
            jitter = (SIMD2(Self.halton(i + 1, 2), Self.halton(i + 1, 3)) - 0.5) * 1.3
        } else {
            jitter = SIMD2(Self.halton(memory.count % 16 + 1, 2), Self.halton(memory.count % 16 + 1, 3)) - 0.5
        }
        let steady = geometry.projection(window: frame.window, lens: lens, focus: Float(camera.focusDistance))
        var projection = steady
        let texel = SIMD2<Float>(1 / Float(targets.width), 1 / Float(targets.height))
        projection.columns.2.x -= jitter.x * 2 * texel.x
        projection.columns.2.y += jitter.y * 2 * texel.y
        // The lens sample moves the eye in the camera's own space.
        let view = simd_float4x4(translation: SIMD3(-lens.x, -lens.y, 0)) * geometry.view
        let viewProjection = projection * view, steadyViewProjection = steady * view

        let time = frame.time
        let delta = memory.time.map { time - $0 } ?? 0
        var u = FrameUniforms()
        u.view = view
        u.viewProjection = viewProjection
        u.inverseViewProjection = viewProjection.inverse
        u.steadyViewProjection = steadyViewProjection
        u.previousViewProjection = memory.hasHistory && !frame.isCut ? memory.viewProjection : steadyViewProjection
        let eye = view.inverse.translation
        u.cameraPosition = SIMD4(eye, Float(time.truncatingRemainder(dividingBy: 3600)))
        u.cameraForward = SIMD4(camera.forward, geometry.nearPlane)
        if let p = set.manifest.probes {
            u.probeOrigin = SIMD4(p.origin, 1 / p.spacing)
            u.probeCount = SIMD4(Float(p.count.x), Float(p.count.y), Float(p.count.z), exposure / Self.storageScale)
            u.flags |= FRAME_HAS_PROBES
        } else {
            u.probeCount = SIMD4(1, 1, 1, exposure / Self.storageScale)
        }
        u.reflectionCentre = SIMD4(set.manifest.reflectionCentre, exposure / Self.storageScale)
        let reach: Float = set.manifest.isExterior ? 200 : 0.3
        u.reflectionMin = SIMD4(set.manifest.low - reach, 0)
        u.reflectionMax = SIMD4(set.manifest.high + reach, 0)
        if hasCapture { u.flags |= FRAME_HAS_REFLECTIONS }
        // Whoever walks about in it has the haze all round them. A lens looks at it from further away and through less of it.
        let haze = Float(state.atmosphere.haze), share: Float = frame.isAtWork ? 0.45 : 1
        u.haze = SIMD4(1, 1, 1, haze * haze * (set.manifest.isExterior ? 0.03 : 0.055) * share)
        u.hazeAnisotropy = 0.55
        u.hazeHeight = set.manifest.isExterior ? 0.12 : 0
        u.sunDirection = SIMD4(plan.sunDirection, exposure * 1000)
        u.beyond = plan.beyond(exposure: exposure)
        u.flags |= FRAME_HAS_SKY
        if let hall = set.manifest.hall {
            u.roomLow = SIMD4(hall.roomLow, 1)
            u.roomHigh = SIMD4(hall.roomHigh, 0)
            u.hallLight = SIMD4(Self.light(of: hall, in: set.manifest, state: state) * exposure, 0)
        }
        let mirror = !isLive ? visibleMirror(state, eye: eye, frustum: Frustum(steadyViewProjection, isBounded: false)) : nil
        if mirror != nil { u.flags |= FRAME_HAS_MIRROR }
        u.resolution = SIMD2(Float(targets.width), Float(targets.height))
        u.exposure = exposure
        u.frameIndex = Float(frameIndex % 4096)
        u.wetness = Float(state.atmosphere.wetness)
        u.lightCount = Int32(plan.lights.count)
        u.mipBias = isMaster ? -0.4 : -0.6
        u.skinScatter = 1

        let ratio = memory.hasHistory ? exposure / max(memory.exposure, 1e-9) : 1
        let prepared = Prepared(
            frame: frame, uniforms: u, uniformSlice: arena.upload(u), lights: arena.upload(plan.lights.isEmpty ? [LightUniforms()] : plan.lights),
            plan: plan, solid: solid, movers: movers, glass: glass, viewProjection: viewProjection, jitter: jitter, exposure: exposure,
            exposureRatio: ratio, camera: camera, delta: delta, isMaster: isMaster, mirror: mirror, screens: screens(for: frame, exposure: exposure), haste: haste
        )
        (memory.viewProjection, memory.exposure, memory.time) = (steadyViewProjection, exposure, time)
        if frame.isCut { memory.hasHistory = false }
        return prepared
    }

    /// What the walls of a studio hall give back of its work lights, in cd/m², the same everywhere.
    private static func light(of hall: SetManifest.Hall, in manifest: SetManifest, state: StageState) -> SIMD3<Float> {
        var colour = SIMD3<Float>(0.05, 0.05, 0.055)  // never quite dark: somebody always left a lamp on
        let size = hall.high - hall.low, walls = 2 * size.x * size.z + 2 * (size.x + size.z) * size.y, grey: Float = 0.2
        for lamp in manifest.practicals where hall.work.contains(lamp.id) {
            let setting = state.practicals[lamp.id] ?? PracticalSetting()
            guard setting.isOn else { continue }
            colour += SIMD3<Float>(ColorScience.lampColor(kelvin: lamp.kelvin)) * Float(lamp.lumens * setting.dimmer) * grey / (walls * (1 - grey) * .pi)
        }
        return colour
    }

    /// Loads the set if it changed and refreshes colours, switches, struck items and what stands about.
    private func load(_ state: StageState, dressing: [Exhibit]) throws {
        if set?.manifest.id != state.set || setStamp != content.stamp(of: state.set) {
            let asset = try content.set(state.set)
            set = asset
            setStamp = content.stamp(of: state.set)
            setKey = 0
            probes = []
            surfelRadiance = nil
            hasCapture = false
            finishedCaptureKey = 0
            received = [:]
            memory.hasHistory = false
            if let p = asset.manifest.probes {
                let d = MTLTextureDescriptor()
                d.textureType = .type3D
                d.pixelFormat = .rgba16Float
                (d.width, d.height, d.depth) = (Int(p.count.x), Int(p.count.y), Int(p.count.z))
                d.usage = [.shaderRead, .shaderWrite]
                d.storageMode = .private
                probes = try (0 ..< 3).map { _ in
                    guard let t = device.makeTexture(descriptor: d) else { throw StageError.allocationFailed("probes") }
                    return t
                }
                guard let buffer = device.makeBuffer(length: p.surfelCount * 16, options: .storageModePrivate) else { throw StageError.allocationFailed("bounce light") }
                surfelRadiance = buffer
                try clear(buffer, probes)
            }
        }
        if needsClearing, let surfelRadiance {
            try clear(surfelRadiance, probes)
            needsClearing = false
        }
        var hasher = Hasher()
        hasher.combine(state.set)
        hasher.combine(state.paint)
        hasher.combine(state.struck)
        hasher.combine(state.practicals)
        hasher.combine(dressing)
        let key = hasher.finalize()
        if key != setKey, let set {
            setKey = key
            let built = try buildSet(set, state: state)
            setDrawables = try built + dress(dressing)
            builtCount = built.count
        }
    }

    private func clear(_ buffer: MTLBuffer, _ textures: [MTLTexture]) throws {
        guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder() else { throw StageError.noGPU }
        blit.fill(buffer: buffer, range: 0 ..< buffer.length, value: 0)
        if let first = textures.first,
           let zero = device.makeBuffer(length: first.width * first.height * first.depth * 8, options: .storageModeShared) {
            for t in textures {
                blit.copy(
                    from: zero, sourceOffset: 0, sourceBytesPerRow: t.width * 8, sourceBytesPerImage: t.width * t.height * 8,
                    sourceSize: MTLSize(width: t.width, height: t.height, depth: t.depth), to: t, destinationSlice: 0, destinationLevel: 0,
                    destinationOrigin: MTLOrigin()
                )
            }
        }
        blit.endEncoding()
        commands.commit()
    }

    private func buildSet(_ set: SetAsset, state: StageState) throws -> [Drawable] {
        let manifest = set.manifest
        var uniforms: [InstanceUniforms] = []
        uniforms.reserveCapacity(manifest.instances.count)
        for (i, instance) in manifest.instances.enumerated() {
            let material = set.materials[manifest.meshes[instance.mesh].material]
            let colour = material.paint.flatMap { state.paint[$0] } ?? .one
            var glow: Float = 1
            if let id = material.practical {
                let setting = state.practicals[id] ?? PracticalSetting()
                glow = setting.isOn ? Float(setting.dimmer) : 0
            }
            uniforms.append(InstanceUniforms(model: set.transforms[i], previousModel: set.transforms[i], tint: SIMD4(SIMD3<Float>(colour), glow)))
        }
        let buffer = try uniforms.withUnsafeBytes { try content.buffer($0, label: "set instances") }
        var drawables: [Drawable] = [], away: [String: [Drawable]] = [:]
        for (i, instance) in manifest.instances.enumerated() {
            let mesh = manifest.meshes[instance.mesh]
            let (low, high) = Self.bounds(mesh.low, mesh.high, set.transforms[i])
            var drawable = Drawable(
                vertices: set.vertices, vertexOffset: mesh.vertexStart * MemoryLayout<StageVertex>.stride,
                previous: set.vertices, previousOffset: mesh.vertexStart * MemoryLayout<StageVertex>.stride,
                indices: set.indices, indexOffset: mesh.indexStart * 4, indexCount: mesh.indexCount, material: set.materials[mesh.material],
                instances: buffer, instanceOffset: i * MemoryLayout<InstanceUniforms>.stride, low: low, high: high,
                castsShadow: instance.castsShadow ?? true
            )
            if let unrest = Onlookers.unrest(of: instance.item) { drawable.onlooker = (set.transforms[i], i, unrest) }
            if state.struck.contains(instance.item) { away[instance.item, default: []].append(drawable) } else { drawables.append(drawable) }
        }
        struckDrawables = away
        // Cut-out materials go last: they switch off the GPU's early depth test.
        return drawables.filter { !$0.material.isAlphaTested } + drawables.filter(\.material.isAlphaTested)
    }

    /// Equipment that stands about, as part of the set.
    func dress(_ exhibits: [Exhibit]) throws -> [Drawable] {
        guard !exhibits.isEmpty else { return [] }
        gear.dress(content)
        let parts = exhibits.flatMap { self.pieces(of: $0, brightness: 60) }
        let uniforms = parts.map { InstanceUniforms(model: $0.transform, previousModel: $0.transform, tint: $0.tint) }
        guard !uniforms.isEmpty else { return [] }
        let buffer = try uniforms.withUnsafeBytes { try content.buffer($0, label: "dressing") }
        return parts.enumerated().map { i, piece in
            Drawable(
                vertices: piece.solid.vertices, previous: piece.solid.vertices, indices: piece.solid.indices, indexCount: piece.solid.indexCount, material: piece.material,
                instances: buffer, instanceOffset: i * MemoryLayout<InstanceUniforms>.stride, low: piece.low, high: piece.high, castsShadow: piece.casts, screen: piece.screen
            )
        }
    }

    private static func bounds(_ low: SIMD3<Float>, _ high: SIMD3<Float>, _ m: simd_float4x4) -> (SIMD3<Float>, SIMD3<Float>) {
        let c = (low + high) / 2, e = (high - low) / 2
        let centre = m * SIMD4(c, 1)
        let extent = simd_abs(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z)) * e.x
            + simd_abs(SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z)) * e.y
            + simd_abs(SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z)) * e.z
        let p = SIMD3(centre.x, centre.y, centre.z)
        return (p - extent, p + extent)
    }

    /// Actors and equipment: everything that can move between two pictures.
    private func gatherMovers(_ frame: StageFrame, plan: LightingPlan) throws -> (solid: [Drawable], glass: [Drawable]) {
        var solid: [Drawable] = []
        var bodies: [String: ActorBody] = [:]
        let follows = Following(frame)
        for actor in frame.bodies {
            guard let pose = frame.poses[actor.id] else { continue }
            let cast = pose.cast ?? actor.cast, key = "\(actor.id)-\(cast)"
            let body = try self.bodies[key] ?? ActorBody(asset: content.actor(cast), device: device)
            bodies[key] = body
            body.previous = body.current
            body.current = (body.current + 1) % body.buffers.count
            if body.isFresh || frame.isCut { body.previous = body.current }
            body.isFresh = false

            let low = pose.positions.reduce(SIMD3(repeating: .infinity), simd_min) - 0.28
            let high = pose.positions.reduce(SIMD3(repeating: -.infinity), simd_max) + 0.28
            let dye = SIMD3<Float>(actor.wardrobe), powder = Float(actor.powder)
            func instance(_ tint: SIMD3<Float>) -> FrameArena.Slice {
                arena.upload(InstanceUniforms(model: matrix_identity_float4x4, previousModel: matrix_identity_float4x4, tint: SIMD4(tint, 1)))
            }
            let plain = instance(.one), dyed = instance(dye)
            // Nobody wants the back of a head before their eyes, or somebody between them and the body they walk about in.
            let near = frame.viewer.map { eye in pose.positions.reduce(Float.infinity) { min($0, simd_distance_squared($1, eye.position)) }.squareRoot() } ?? .infinity
            let missing = max(Drawable.missing(at: near, whole: 0.75), actor.id == frame.followed ? 0 : follows?.hidden(by: (low + high) / 2) ?? 0)
            for (i, part) in body.asset.manifest.submeshes.enumerated() {
                var material = body.asset.materials[i]
                if part.model == "skin" {
                    // Powder takes the shine off skin.
                    material.uniforms.specular *= max(0.3, 1.65 - 2 * powder)
                    material.uniforms.roughness *= 0.76 + 0.5 * powder
                }
                let slice = material.paint == nil ? plain : dyed
                solid.append(Drawable(
                    vertices: body.buffers[body.current], previous: body.buffers[body.previous], indices: body.asset.indices,
                    indexOffset: part.indexStart * 4, indexCount: part.indexCount, material: material, instances: slice.buffer,
                    instanceOffset: slice.offset, low: low, high: high, owner: actor.id, missing: missing
                ))
            }
        }
        self.bodies = bodies
        gatherGear(frame, plan: plan, into: &solid)
        return (solid.filter { !$0.material.isAlphaTested } + solid.filter(\.material.isAlphaTested), [])
    }

    private func gatherGear(_ frame: StageFrame, plan: LightingPlan, into list: inout [Drawable]) {
        var transforms: [String: simd_float4x4] = [:], veils = Veils(frame)
        let first = list.count
        defer {
            gearTransforms = transforms
            // What somebody carries past the eye goes the same way as they do. Boards as large as a wall stay.
            if frame.isAtWork, let eye = frame.viewer?.position {
                let follows = Following(frame)
                for i in first ..< list.count where simd_distance(list[i].low, list[i].high) < 1.7 {
                    let near: Float = simd_distance(eye, simd_clamp(eye, list[i].low, list[i].high)), between: Float = follows?.hidden(by: (list[i].low + list[i].high) / 2) ?? 0
                    list[i].missing = max(Drawable.missing(at: near, whole: 0.62), between)
                }
                if let veils { for i in first ..< list.count { list[i].missing = max(list[i].missing, veils.missing(list[i].owner)) } }
            }
        }
        brightestFace = frame.viewer == nil ? .infinity : 2.6 / max(adaptation, 1e-6)
        func add(_ parts: [GearPart], _ transform: simd_float4x4, id: String, radius: Float, owner: String? = nil, glow: SIMD4<Float> = .zero) {
            transforms[id] = transform
            let before = frame.isCut ? transform : gearTransforms[id] ?? transform
            for part in parts {
                guard let material = gear.materials[part.finish] else { continue }
                let tint = part.finish == .glow ? glow : part.finish == .face ? soft(glow) : SIMD4<Float>(repeating: 1)
                let slice = arena.upload(InstanceUniforms(model: transform, previousModel: before, tint: tint))
                let p = transform.translation
                list.append(Drawable(
                    vertices: part.vertices, previous: part.vertices, indices: part.indices, indexCount: part.indexCount, material: material,
                    instances: slice.buffer, instanceOffset: slice.offset, low: p - radius, high: p + radius,
                    castsShadow: !part.finish.isLight, owner: owner
                ))
            }
        }
        func stand(under position: SIMD3<Float>, id: String, owner: String, from base: SIMD3<Float>? = nil) {
            // The take never shows stands: grips hide them. Lamps and boards themselves can still end up in shot.
            guard frame.viewer != nil, position.y > 0.45 || base != nil else { return }
            if let base {
                // It falls, or it has fallen.
                let way = position - base, long = max(simd_length(way), 0.1)
                add(gear.lightStand(height: long), simd_float4x4(position: base, rotation: simd_quatf(from: SIMD3(0, 1, 0), to: way / long)), id: "\(id)-stand", radius: max(long, 0.6), owner: owner)
                return
            }
            let foot = SIMD3(position.x, floor(under: position), position.z), height = position.y - foot.y
            if frame.isAtWork, simd_distance(SIMD2(foot.x, foot.z), SIMD2(frame.camera.position.x, frame.camera.position.z)) < frame.clearance { return }
            add(frame.isAtWork ? gear.lightStand(height: height) : gear.stand(height: height - 0.05), simd_float4x4(translation: foot), id: "\(id)-stand", radius: max(height, 0.6), owner: owner)
        }
        /// A cloth or a wide face, wherever it is turned to.
        func hang(_ owner: String, at middle: SIMD3<Float>, _ turn: simd_quatf, _ width: Float, _ height: Float) {
            let corners = [SIMD2<Float>(-1, -1), SIMD2(1, -1), SIMD2(-1, 1), SIMD2(1, 1)].map { middle + turn.act(SIMD3($0.x * width / 2, $0.y * height / 2, 0)) }
            veils?.hang(owner, corners.reduce(corners[0], simd_min), corners.reduce(corners[0], simd_max))
        }
        if !frame.exhibits.isEmpty || frame.isAtWork { gear.dress(content) }
        for exhibit in frame.exhibits { gather(exhibit, of: frame, moved: &transforms, into: &list) }
        if let microphone = frame.microphone {
            // Hangs from the far end of the room, so the pole leaves the picture at the top.
            let away = simd_normalize(SIMD3(microphone.position.x - frame.camera.position.x, 0, microphone.position.z - frame.camera.position.z) + SIMD3(0, 0, 1e-4))
            let down = simd_normalize(microphone.target - microphone.position), side = simd_normalize(simd_cross(down, away) + SIMD3(1e-4, 0, 0)), up = simd_cross(side, down)
            let turn = simd_quatf(simd_float3x3(simd_cross(up, -down), up, -down))
            if let end = microphone.end {
                // Somebody holds it: the pole goes to their hands, however long it has to be.
                let way = end - microphone.position, length = max(simd_length(way), 0.1)
                add(gear.capsule(), simd_float4x4(position: microphone.position, rotation: turn), id: "microphone", radius: 0.3)
                add(gear.pole(), simd_float4x4(position: microphone.position, rotation: simd_quatf(from: SIMD3(0, 0, 1), to: way / length)) * simd_float4x4(diagonal: SIMD4(1, 1, length, 1)), id: "pole", radius: length)
            } else {
                add(gear.boom(), simd_float4x4(position: microphone.position, rotation: turn), id: "microphone", radius: 2.8)
            }
        }
        if frame.hidesGear, frame.viewer == nil { return }
        let shown = list.count
        defer { for i in shown ..< list.count { list[i].isPaintedOut = true } }
        for lamp in frame.state.lights {
            let rotation = lamp.orientation
            let area = lamp.faceSize.x * lamp.faceSize.y * (lamp.kind.shape == .lantern ? .pi / 4 : 1)
            let glow = SIMD4(SIMD3<Float>(lamp.colour), Float(lamp.candela / area))
            let size = Float(max(lamp.kind.width, lamp.kind.height, lamp.diffusion.frameSize))
            if frame.isAtWork, let (head, foot) = gear.head(of: lamp, glow: glow) {
                let start = list.count
                gather(head, of: frame, moved: &transforms, into: &list)
                for one in list[start...] { veils?.hang(lamp.id, one.low, one.high) }
                if lamp.kind.shape == .spot, lamp.diffusion != .none {
                    let side = Float(lamp.diffusion.frameSize)
                    hang(lamp.id, at: lamp.position + lamp.direction * side * 0.5, rotation, side, side)
                    add(gear.diffusion(lamp), simd_float4x4(position: lamp.position, rotation: rotation), id: "\(lamp.id)-frame", radius: size + 0.3, owner: lamp.id, glow: glow)
                }
                stand(under: foot, id: lamp.id, owner: lamp.id, from: lamp.foot)
                continue
            }
            hang(lamp.id, at: lamp.position, rotation, size, size)
            add(gear.head(lamp), simd_float4x4(position: lamp.position, rotation: rotation), id: lamp.id, radius: size * 0.75 + 0.6, owner: lamp.id, glow: glow)
            if lamp.kind.shape != .lantern, !lamp.id.hasPrefix("hand.") { stand(under: lamp.position - lamp.direction * 0.12, id: lamp.id, owner: lamp.id, from: lamp.foot) }
        }
        for piece in frame.state.grip {
            hang(piece.id, at: piece.position, piece.orientation, piece.width, piece.height)
            add(gear.board(piece), simd_float4x4(position: piece.position, rotation: piece.orientation), id: piece.id,
                radius: max(piece.width, piece.height), owner: piece.id)
            if piece.kind != .silk { stand(under: piece.position - SIMD3(0, piece.height * 0.5, 0), id: piece.id, owner: piece.id) }
        }
        if frame.viewer != nil, frame.showsCamera {
            let camera = frame.state.camera
            if frame.isAtWork {
                let start = list.count
                for thing in gear.camera(camera, floor: floor(under: camera.position), rails: frame.rails) { gather(thing, of: frame, moved: &transforms, into: &list) }
                for one in list[start...] { veils?.hang("camera", one.low, one.high) }
                return
            }
            add(gear.camera(), simd_float4x4(position: camera.position, rotation: camera.orientation), id: "camera", radius: 0.9)
            if ![.drone, .handheld].contains(camera.support) { stand(under: camera.position - SIMD3(0, 0.1, 0) - camera.forward * 0.24, id: "camera", owner: "camera") }
        }
    }

    /// One solid of a piece of equipment, where it is now and how it looks.
    private struct Piece {
        var id: String
        var solid: GearPart
        var material: SurfaceMaterial
        var transform: simd_float4x4
        var tint: SIMD4<Float>
        var low: SIMD3<Float>
        var high: SIMD3<Float>
        var casts: Bool
        var owner: String?
        var screen: Float?
    }

    /// A studio hall lies a little lower than the platform with the room on it.
    private func floor(under place: SIMD3<Float>) -> Float {
        guard let hall = set?.manifest.hall else { return 0 }
        let isInside = place.x > hall.roomLow.x && place.x < hall.roomHigh.x && place.z > hall.roomLow.z && place.z < hall.roomHigh.z
        return isInside ? 0 : hall.low.y
    }

    /// An eye that has got used to a set looks into a soft lamp and still sees that it is cloth. A film camera sees how bright it is.
    private func soft(_ glow: SIMD4<Float>) -> SIMD4<Float> { SIMD4(glow.x, glow.y, glow.z, min(glow.w, brightestFace)) }

    /// Equipment on show, part by part, so that it can be taken apart and a single part can be pointed out.
    private func pieces(of exhibit: Exhibit, brightness: Float, at work: WorkingGear? = nil) -> [Piece] {
        let (parts, actions) = gear.equipment(exhibit.item, exhibit.model)
        var out: [Piece] = []
        for (part, solids) in parts where !exhibit.missing.contains(part.id) {
            var transform = exhibit.transform
            if let work {
                guard let place = work.place(part.id) else { continue }
                transform = place
            } else {
                transform *= simd_float4x4(translation: part.out * exhibit.distance(of: part.id))
                for action in actions { if let motion = action.motion(of: part.id, exhibit.moves[action.id] ?? action.rest) { transform *= motion } }
            }
            let isPicked = exhibit.picked == part.id, (low, high) = Self.bounds(part.low, part.high, transform)
            for solid in solids {
                guard var material = gear.materials[solid.finish] else { continue }
                var tint = SIMD4<Float>(repeating: 1)
                if solid.finish.isLight {
                    tint = exhibit.glow.map { SIMD4($0.x, $0.y, $0.z, $0.w * brightness) } ?? SIMD4(1, 1, 1, 0.02 * brightness)
                    if solid.finish == .face, work != nil { tint = soft(tint) }
                } else if solid.finish == .screen || solid.finish == .readout {
                    tint.w = brightness * (!exhibit.isOn ? 0.004 : solid.finish == .screen ? 0.55 : 1.1)
                } else if solid.finish == .silk {
                    // Thin cloth: the light behind it comes through.
                    tint = exhibit.glow.map { SIMD4($0.x, $0.y, $0.z, $0.w * brightness * 0.2) } ?? SIMD4(1, 1, 1, brightness * 0.3)
                } else if solid.finish == .lens || solid.finish == .silver, let glow = exhibit.glow {
                    // The glass in front of a burning lamp is all light, and its mirror nearly so.
                    material.uniforms.emissive = SIMD4(glow.x, glow.y, glow.z, 0)
                    tint.w = brightness * glow.w * (solid.finish == .lens ? 0.5 : 0.09)
                } else if isPicked {
                    material.uniforms.emissive = SIMD4(0.5, 0.26, 0.05, 0)
                    tint.w = brightness * 0.5
                } else if exhibit.picked != nil {
                    tint = SIMD4(0.35, 0.35, 0.35, 1)
                }
                let casts = !solid.finish.isLight && !(solid.finish == .silk && exhibit.glow != nil) && (work == nil || WorkingGear.casting.contains(part.id))
                out.append(Piece(id: "\(exhibit.id)-\(exhibit.item)-\(part.id)", solid: solid, material: material, transform: transform, tint: tint, low: low, high: high, casts: casts, owner: work?.owner, screen: solid.finish == .screen && exhibit.isOn ? tint.w : nil))
            }
        }
        return out
    }

    private func gather(_ exhibit: Exhibit, of frame: StageFrame, moved transforms: inout [String: simd_float4x4], into list: inout [Drawable]) {
        gather(pieces(of: exhibit, brightness: Float(1 / max(frame.camera.exposure.luminanceScale, 1e-9))), of: frame, moved: &transforms, into: &list)
    }

    private func gather(_ work: WorkingGear, of frame: StageFrame, moved transforms: inout [String: simd_float4x4], into list: inout [Drawable]) {
        var exhibit = Exhibit(id: work.id, item: work.item, model: work.model)
        exhibit.glow = work.glow
        // A lamp is as bright as it is. A screen is as bright as somebody has set it.
        let brightness = work.glow == nil ? Float(1 / max(frame.camera.exposure.luminanceScale, 1e-9)) : 1
        gather(pieces(of: exhibit, brightness: brightness, at: work), of: frame, moved: &transforms, into: &list)
    }

    private func gather(_ pieces: [Piece], of frame: StageFrame, moved transforms: inout [String: simd_float4x4], into list: inout [Drawable]) {
        for piece in pieces {
            transforms[piece.id] = piece.transform
            let before = frame.isCut ? piece.transform : gearTransforms[piece.id] ?? piece.transform
            let slice = arena.upload(InstanceUniforms(model: piece.transform, previousModel: before, tint: piece.tint))
            list.append(Drawable(
                vertices: piece.solid.vertices, previous: piece.solid.vertices, indices: piece.solid.indices, indexCount: piece.solid.indexCount, material: piece.material,
                instances: slice.buffer, instanceOffset: slice.offset, low: piece.low, high: piece.high, castsShadow: piece.casts, owner: piece.owner, screen: piece.screen
            ))
        }
    }

    // MARK: Scene encoding

    /// Everything up to a lit, hazy picture in `targets.color`. Returns where the meters will write.
    private func encodeScene(_ p: Prepared, targets: RenderTargets, commands: MTLCommandBuffer, iterations: Int) throws -> FrameArena.Slice? {
        note(p.plan)
        try encodeBodies(p, commands: commands)
        try encodeShadows(p, commands: commands)
        let meterSlice = try encodeBounce(p, commands: commands, iterations: iterations)
        try encodeCapture(p, commands: commands, all: iterations > 1)
        let mirror = try encodeMirror(p, targets: targets, commands: commands)
        try encodeSurfaces(p, targets: targets, mirror: mirror, commands: commands)
        try encodeScreenEffects(p, targets: targets, commands: commands)
        return meterSlice
    }

    private func dispatch(_ encoder: MTLComputeCommandEncoder, _ state: MTLComputePipelineState, count: Int) {
        // Whole groups only: some GPUs cannot run partial ones. Kernels ignore ids past the end.
        let width = min(64, state.maxTotalThreadsPerThreadgroup)
        encoder.dispatchThreadgroups(MTLSize(width: (count + width - 1) / width, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
    }

    private func dispatch(_ encoder: MTLComputeCommandEncoder, width: Int, height: Int) {
        encoder.dispatchThreadgroups(MTLSize(width: (width + 7) / 8, height: (height + 7) / 8, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
    }

    private func encodeBodies(_ p: Prepared, commands: MTLCommandBuffer) throws {
        guard let encoder = computing(commands, "bodies and sky") else { return }
        let skin = try library.kernel("skinVertices")
        encoder.setComputePipelineState(skin)
        for actor in p.frame.bodies {
            guard let pose = p.frame.poses[actor.id], let body = bodies["\(actor.id)-\(pose.cast ?? actor.cast)"] else { continue }
            let manifest = body.asset.manifest
            let rig = try rig(for: pose.cast ?? actor.cast)
            let bones = arena.upload(rig.skinning(pose))
            let morphs = arena.reserve(max(1, manifest.morphCount) * 12)
            body.asset.writeMorphs(pose.morphs, to: morphs.contents.assumingMemoryBound(to: Float.self))
            var uniforms = SkinUniforms(vertexCount: UInt32(manifest.vertexCount), morphStart: 0, morphCount: UInt32(manifest.morphCount), padding: 0)
            encoder.setBuffer(body.asset.source, offset: 0, index: 0)
            encoder.setBuffer(body.buffers[body.current], offset: 0, index: 1)
            encoder.setBuffer(bones.buffer, offset: bones.offset, index: 2)
            encoder.setBuffer(morphs.buffer, offset: morphs.offset, index: 3)
            encoder.setBytes(&uniforms, length: MemoryLayout<SkinUniforms>.stride, index: 4)
            dispatch(encoder, skin, count: manifest.vertexCount)
        }
        var skyUniforms = SkyUniforms(sun: SIMD4(p.plan.sunDirection, p.plan.skySun), night: p.plan.night)
        var hasher = Hasher()
        hasher.combine(skyUniforms.sun)
        hasher.combine(skyUniforms.night)
        let key = hasher.finalize()
        if key != skyKey {
            skyKey = key
            try encoder.setComputePipelineState(library.kernel("paintSky"))
            encoder.setBytes(&skyUniforms, length: MemoryLayout<SkyUniforms>.stride, index: 0)
            encoder.setTexture(sky, index: 0)
            dispatch(encoder, width: sky.width, height: sky.height)
        }
        encoder.endEncoding()
    }

    private var rigs: [String: ActorRig] = [:]

    private func rig(for cast: String) throws -> ActorRig {
        if let rig = rigs[cast] { return rig }
        let rig = try ActorRig(manifest: content.actor(cast).manifest, clipBones: [])
        rigs[cast] = rig
        return rig
    }

    private func encodeShadows(_ p: Prepared, commands: MTLCommandBuffer) throws {
        let shadows = try shadowMaps()
        for (index, light) in p.plan.lights.enumerated() where light.shadow.x >= 0 {
            let slice = Int(light.shadow.x), id = p.plan.ids[index]
            let frustum = Frustum(light.shadowMatrix, isBounded: true)
            let movers = p.movers.filter { $0.castsShadow && $0.owner != id && frustum.sees($0.low, $0.high) }
            let key = ShadowKey(matrix: light.shadowMatrix, set: setKey)
            let isStale = shadowKeys[slice] != key
            if isStale {
                shadowKeys[slice] = key
                let still = p.solid.filter { $0.castsShadow && frustum.sees($0.low, $0.high) }
                try encodeShadow(still, matrix: light.shadowMatrix, into: shadows.cache, slice: slice, load: .clear, commands: commands)
            }
            if !isStale, movers.isEmpty, !shadowsWithMovers.contains(slice) { continue }
            // With a whole crew about, every lamp gets new shadows in every second picture. Nobody sees the difference.
            if !isStale, p.frame.isAtWork, !p.frame.isCut, (slice + frameIndex) % 2 == 1 { continue }
            if let blit = commands.makeBlitCommandEncoder() {
                blit.label = "shadow copy"
                let size = MTLSize(width: shadows.cache.width, height: shadows.cache.height, depth: 1)
                blit.copy(from: shadows.cache, sourceSlice: slice, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: size,
                          to: shadows.live, destinationSlice: slice, destinationLevel: 0, destinationOrigin: MTLOrigin())
                blit.endEncoding()
            }
            if movers.isEmpty {
                shadowsWithMovers.remove(slice)
            } else {
                shadowsWithMovers.insert(slice)
                try encodeShadow(movers, matrix: light.shadowMatrix, into: shadows.live, slice: slice, load: .load, commands: commands)
            }
        }
    }

    private func encodeShadow(
        _ items: [Drawable], matrix: simd_float4x4, into texture: MTLTexture, slice: Int, load: MTLLoadAction, commands: MTLCommandBuffer
    ) throws {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = texture
        pass.depthAttachment.slice = slice
        pass.depthAttachment.loadAction = load
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .store
        guard let encoder = rendering(commands, pass, "shadow \(slice)") else { return }
        encoder.setDepthStencilState(shadowDepth)
        encoder.setCullMode(.none)
        var matrix = matrix
        encoder.setVertexBytes(&matrix, length: MemoryLayout<simd_float4x4>.stride, index: 3)
        for tested in [false, true] {
            let group = items.filter { $0.material.isAlphaTested == tested }
            guard !group.isEmpty else { continue }
            try encoder.setRenderPipelineState(library.shadow(alphaTested: tested))
            for item in group {
                encoder.setVertexBuffer(item.vertices, offset: item.vertexOffset, index: 0)
                encoder.setVertexBuffer(item.instances, offset: item.instanceOffset, index: 2)
                if tested {
                    var material = item.material.uniforms
                    encoder.setFragmentBytes(&material, length: MemoryLayout<MaterialUniforms>.stride, index: 5)
                    encoder.setFragmentTexture(item.material.base ?? white, index: 0)
                }
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: item.indexCount, indexType: .uint32, indexBuffer: item.indices, indexBufferOffset: item.indexOffset)
            }
        }
        encoder.endEncoding()
    }

    private func bindLight(_ p: Prepared, to encoder: MTLComputeCommandEncoder) {
        encoder.setBuffer(p.uniformSlice.buffer, offset: p.uniformSlice.offset, index: 3)
        encoder.setBuffer(p.lights.buffer, offset: p.lights.offset, index: 4)
        encoder.setTexture(table2, index: 4)
        encoder.setTexture(shadows?.live, index: 5)
        for i in 0 ..< 3 { encoder.setTexture(probes.isEmpty ? emptyVolume : probes[i], index: 6 + i) }
    }

    /// Lights the patches, gathers them into probes, and reads the meters.
    private func encodeBounce(_ p: Prepared, commands: MTLCommandBuffer, iterations: Int) throws -> FrameArena.Slice? {
        guard let encoder = computing(commands, "bounce light and meters") else { return nil }
        if let info = set?.manifest.probes, let surfels = set?.surfels, let hits = set?.hits, let surfelRadiance {
            var u = RadiosityUniforms()
            u.surfelCount = UInt32(info.surfelCount)
            u.probeCount = UInt32(info.count.x * info.count.y * info.count.z)
            u.raysPerProbe = UInt32(info.rays)
            u.skyColor = SIMD4(p.plan.skyColor * Self.storageScale, 1)
            u.groundColor = SIMD4(p.plan.groundColor * Self.storageScale, 0)
            let light = try library.kernel("lightSurfels"), gather = try library.kernel("gatherProbes")
            for _ in 0 ..< iterations {
                encoder.setComputePipelineState(light)
                bindLight(p, to: encoder)
                encoder.setBuffer(surfels, offset: 0, index: 0)
                encoder.setBuffer(surfelRadiance, offset: 0, index: 1)
                encoder.setBytes(&u, length: MemoryLayout<RadiosityUniforms>.stride, index: 2)
                dispatch(encoder, light, count: info.surfelCount)
                encoder.setComputePipelineState(gather)
                encoder.setBuffer(hits, offset: 0, index: 0)
                for i in 0 ..< 3 { encoder.setTexture(probes[i], index: i) }
                dispatch(encoder, gather, count: Int(u.probeCount))
            }
        }
        let requests = meterRequests(p.frame)
        var slice: FrameArena.Slice?
        if !requests.isEmpty {
            let points = arena.upload(requests.map { MeterPoint(position: SIMD4($0.position, 1), normal: SIMD4($0.normal, 0)) })
            let readings = arena.reserve(requests.count * MemoryLayout<MeterReading>.stride)
            let kernel = try library.kernel("readMeters")
            encoder.setComputePipelineState(kernel)
            bindLight(p, to: encoder)
            encoder.setBuffer(points.buffer, offset: points.offset, index: 0)
            encoder.setBuffer(readings.buffer, offset: readings.offset, index: 1)
            var count = UInt32(requests.count)
            encoder.setBytes(&count, length: 4, index: 2)
            dispatch(encoder, kernel, count: requests.count)
            slice = readings
        }
        encoder.endEncoding()
        return slice
    }

    // MARK: Reflections of the room

    private static let faces: [(forward: SIMD3<Float>, right: SIMD3<Float>, up: SIMD3<Float>)] = [
        (SIMD3(1, 0, 0), SIMD3(0, 0, -1), SIMD3(0, 1, 0)), (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)),
        (SIMD3(0, 1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, -1)), (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
        (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(0, 0, -1), SIMD3(-1, 0, 0), SIMD3(0, 1, 0)),
    ]

    private func encodeCapture(_ p: Prepared, commands: MTLCommandBuffer, all: Bool) throws {
        guard quality.hasReflections || !hasCapture else { return }
        var hasher = Hasher()
        hasher.combine(setKey)
        hasher.combine(p.frame.state.lights)
        hasher.combine(p.frame.state.atmosphere)
        hasher.combine(skyKey)
        let key = hasher.finalize()
        if key != captureKey { captureKey = key }
        guard finishedCaptureKey != captureKey || captureFace != 0 else { return }
        let faces = all || !hasCapture ? Array(0 ..< 6) : [captureFace]
        for face in faces { try encodeCapture(face: face, p, commands: commands) }
        captureFace = (faces.last! + 1) % 6
        guard captureFace == 0 else { return }
        finishedCaptureKey = captureKey
        if let blit = commands.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: captured)
            blit.endEncoding()
        }
        guard let encoder = computing(commands, "blur reflections") else { return }
        try encoder.setComputePipelineState(library.kernel("prefilterReflections"))
        encoder.setTexture(captured, index: 0)
        for (mip, views) in filteredViews.enumerated() {
            let size = 128 >> mip, r = Float(mip) / Float(STAGE_REFLECTION_MIPS - 1)
            for (face, view) in views.enumerated() {
                var u = PrefilterUniforms(face: UInt32(face), roughness: r * r, samples: mip == 0 ? 1 : 32, size: UInt32(size))
                encoder.setBytes(&u, length: MemoryLayout<PrefilterUniforms>.stride, index: 0)
                encoder.setTexture(view, index: 1)
                dispatch(encoder, width: size, height: size)
            }
        }
        encoder.endEncoding()
        hasCapture = true
    }

    private func encodeCapture(face: Int, _ p: Prepared, commands: MTLCommandBuffer) throws {
        guard let set else { return }
        let axes = Self.faces[face], eye = set.manifest.reflectionCentre
        // Cube faces are mirror images of an ordinary view, so the winding flips too.
        let z = -axes.forward
        let view = simd_float4x4(rows: [
            SIMD4(axes.right, -simd_dot(axes.right, eye)), SIMD4(axes.up, -simd_dot(axes.up, eye)), SIMD4(z, -simd_dot(z, eye)), SIMD4(0, 0, 0, 1),
        ])
        let viewProjection = simd_float4x4.reversedPerspective(tanX: 1, tanY: 1, near: 0.05) * view
        var u = p.uniforms
        u.viewProjection = viewProjection
        u.inverseViewProjection = viewProjection.inverse
        u.steadyViewProjection = viewProjection
        u.previousViewProjection = viewProjection
        u.cameraPosition = SIMD4(eye, u.cameraPosition.w)
        u.reflectionCentre.w = Self.storageScale / p.exposure
        u.flags = (u.flags | FRAME_CAPTURE) & ~FRAME_HAS_REFLECTIONS
        let slice = arena.upload(u)

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = captured
        pass.colorAttachments[0].slice = face
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = captureDepth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = rendering(commands, pass, "reflection face \(face)") else { return }
        try encoder.setRenderPipelineState(library.screen("captureSkyFragment", format: .rgba16Float, depth: .depth32Float))
        encoder.setFragmentBuffer(slice.buffer, offset: slice.offset, index: 3)
        encoder.setFragmentTexture(sky, index: 7)
        encoder.setDepthStencilState(alwaysPass)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        encoder.setDepthStencilState(depthWrite)
        encoder.setFrontFacing(.clockwise)
        bindSurfaces(p, frame: slice, to: encoder)
        try draw(p.solid, of: p, frustum: Frustum(viewProjection, isBounded: false), variant: .init(capture: true), colors: [.rgba16Float], screens: p.screens, with: encoder)
        encoder.endEncoding()
    }

    // MARK: The looking glass

    private func visibleMirror(_ state: StageState, eye: SIMD3<Float>, frustum: Frustum) -> SetManifest.Mirror? {
        guard quality.hasReflections, let mirror = set?.manifest.mirror, !state.struck.contains(mirror.item), simd_dot(eye - mirror.centre, mirror.normal) > 0.05, frustum.sees(mirror.centre - mirror.radius, mirror.centre + mirror.radius) else { return nil }
        return mirror
    }

    /// Draws the room as it looks from behind the glass. A point of the glass sits at the same place in both pictures, so the
    /// surface can read what it reflects straight from here.
    private func encodeMirror(_ p: Prepared, targets: RenderTargets, commands: MTLCommandBuffer) throws -> MTLTexture? {
        guard let mirror = p.mirror else { return nil }
        let n = mirror.normal, distance = simd_dot(n, mirror.centre)
        func row(_ axis: SIMD3<Float>) -> SIMD4<Float> { SIMD4(axis - 2 * simd_dot(axis, n) * n, 2 * distance * simd_dot(axis, n)) }
        let flip = simd_float4x4(rows: [row(SIMD3(1, 0, 0)), row(SIMD3(0, 1, 0)), row(SIMD3(0, 0, 1)), SIMD4(0, 0, 0, 1)])
        let viewProjection = p.uniforms.steadyViewProjection * flip
        var u = p.uniforms
        u.viewProjection = viewProjection
        u.inverseViewProjection = viewProjection.inverse
        u.steadyViewProjection = viewProjection
        u.previousViewProjection = viewProjection
        let eye = flip * SIMD4(SIMD3(u.cameraPosition.x, u.cameraPosition.y, u.cameraPosition.z), 1)
        u.cameraPosition = SIMD4(eye.x, eye.y, eye.z, u.cameraPosition.w)
        u.reflectionCentre.w = 1
        u.mirrorPlane = SIMD4(n, -distance - 0.004)
        u.flags = (u.flags | FRAME_CAPTURE) & ~(FRAME_HAS_REFLECTIONS | FRAME_HAS_MIRROR)
        let slice = arena.upload(u), target = try targets.mirror(divide: p.isMaster ? 1 : 2)

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target.colour
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        pass.depthAttachment.texture = target.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .dontCare
        guard let encoder = rendering(commands, pass, "looking glass") else { return nil }
        try encoder.setRenderPipelineState(library.screen("captureSkyFragment", format: .rgba16Float, depth: .depth32Float))
        encoder.setFragmentBuffer(slice.buffer, offset: slice.offset, index: 3)
        encoder.setFragmentTexture(sky, index: 7)
        encoder.setDepthStencilState(alwaysPass)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        encoder.setDepthStencilState(depthWrite)
        encoder.setFrontFacing(.clockwise)
        bindSurfaces(p, frame: slice, to: encoder)
        let frustum = Frustum(viewProjection, isBounded: false)
        try draw(p.movers, of: p, frustum: frustum, variant: .init(capture: true), colors: [.rgba16Float], screens: p.screens, with: encoder)
        try draw(p.solid, of: p, frustum: frustum, variant: .init(capture: true), colors: [.rgba16Float], screens: p.screens, with: encoder)
        encoder.endEncoding()
        return target.colour
    }

    private lazy var alwaysPass: MTLDepthStencilState? = {
        let d = MTLDepthStencilDescriptor()
        d.depthCompareFunction = .always
        d.isDepthWriteEnabled = false
        return device.makeDepthStencilState(descriptor: d)
    }()

    // MARK: Surfaces

    private func bindSurfaces(_ p: Prepared, frame: FrameArena.Slice, mirror: MTLTexture? = nil, to encoder: MTLRenderCommandEncoder) {
        encoder.setVertexBuffer(frame.buffer, offset: frame.offset, index: 3)
        encoder.setFragmentBuffer(frame.buffer, offset: frame.offset, index: 3)
        encoder.setFragmentBuffer(p.lights.buffer, offset: p.lights.offset, index: 4)
        encoder.setFragmentTexture(table1, index: 3)
        encoder.setFragmentTexture(table2, index: 4)
        encoder.setFragmentTexture(shadows?.live, index: 5)
        for i in 0 ..< 3 { encoder.setFragmentTexture(probes.isEmpty ? emptyVolume : probes[i], index: 6 + i) }
        encoder.setFragmentTexture(hasCapture ? filtered : emptyCube, index: 9)
        encoder.setFragmentTexture(mirror ?? emptyColor, index: 10)
    }

    /// - Parameter tested: only what has holes in it, or only what has none. Without it everything.
    private func draw(
        _ items: [Drawable], of p: Prepared, frustum: Frustum, variant: ShaderLibrary.SurfaceVariant, colors: [MTLPixelFormat], screens: Screens?, fades: Bool = false, tested: Bool? = nil, with encoder: MTLRenderCommandEncoder
    ) throws {
        var bound: ShaderLibrary.SurfaceVariant?
        let reaches = p.plan.lights.map(LightReach.init)
        for item in items where frustum.sees(item.low, item.high) {
            let missing = fades ? item.missing : 0
            guard missing < 0.99 else { continue }
            var v = variant
            v.alphaTested = item.material.isAlphaTested || missing > 0
            if let tested, tested != v.alphaTested { continue }
            v.isBody = item.material.isBody
            if v != bound {
                try encoder.setRenderPipelineState(library.surface(v, colors: colors))
                bound = v
            }
            encoder.setCullMode(item.material.isDoubleSided || variant.glass ? .none : .back)
            encoder.setVertexBuffer(item.vertices, offset: item.vertexOffset, index: 0)
            encoder.setVertexBuffer(item.previous, offset: item.previousOffset, index: 1)
            encoder.setVertexBuffer(item.instances, offset: item.instanceOffset, index: 2)
            var material = item.material.uniforms, base = item.material.base ?? white
            if let screens, let light = item.screen {
                material.emissive = SIMD4(repeating: screens.light / max(light, 1e-6))
                base = screens.picture
            }
            material.missing = missing
            material.lights = 0
            for (i, reach) in reaches.enumerated() where reach.meets(item.low, item.high) {
                material.lights |= 1 << UInt32(i)
                clock?.asked[i] += 1
            }
            encoder.setFragmentBytes(&material, length: MemoryLayout<MaterialUniforms>.stride, index: 5)
            encoder.setFragmentTexture(base, index: 0)
            encoder.setFragmentTexture(item.material.normal ?? flat, index: 1)
            encoder.setFragmentTexture(item.material.surface ?? white, index: 2)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: item.indexCount, indexType: .uint32, indexBuffer: item.indices, indexBufferOffset: item.indexOffset)
        }
    }

    func encodeSurfaces(_ p: Prepared, targets t: RenderTargets, mirror: MTLTexture?, commands: MTLCommandBuffer) throws {
        let pass = MTLRenderPassDescriptor()
        for (i, texture) in [t.direct, t.ambient, t.normals, t.velocity].enumerated() {
            pass.colorAttachments[i].texture = texture
            pass.colorAttachments[i].loadAction = .clear
            pass.colorAttachments[i].storeAction = .store
        }
        pass.depthAttachment.texture = t.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 0
        pass.depthAttachment.storeAction = .store
        guard let encoder = rendering(commands, pass, "surfaces") else { return }
        encoder.setDepthStencilState(depthWrite)
        encoder.setFrontFacing(.counterClockwise)
        bindSurfaces(p, frame: p.uniformSlice, mirror: mirror, to: encoder)
        let frustum = Frustum(p.viewProjection, isBounded: false)
        let formats: [MTLPixelFormat] = [.rgba16Float, .rg11b10Float, .rgb10a2Unorm, .rg16Float]
        // Whatever has no holes comes first. The graphics then know what is hidden behind it, and do not work it out at all.
        for tested in [false, true] {
            try draw(p.movers, of: p, frustum: frustum, variant: .init(isCareful: p.isMaster), colors: formats, screens: p.screens, fades: p.frame.viewer != nil, tested: tested, with: encoder)
            try draw(p.solid, of: p, frustum: frustum, variant: .init(isCareful: p.isMaster), colors: formats, screens: p.screens, tested: tested, with: encoder)
        }
        encoder.endEncoding()
    }

    func screenUniforms(_ p: Prepared, targets t: RenderTargets) -> ScreenUniforms {
        var s = ScreenUniforms()
        s.reprojection = p.uniforms.previousViewProjection * p.uniforms.inverseViewProjection
        s.resolution = SIMD2(Float(t.width), Float(t.height))
        s.texel = 1 / s.resolution
        s.jitter = p.jitter
        s.exposureRatio = p.exposureRatio
        s.nearPlane = p.uniforms.cameraForward.w
        s.frameIndex = p.uniforms.frameIndex
        return s
    }

    func encodeScreenEffects(_ p: Prepared, targets t: RenderTargets, commands: MTLCommandBuffer) throws {
        let tangent = CameraGeometry(p.camera).tangent.x / p.frame.window.size.x
        var occlusion = screenUniforms(p, targets: t)
        occlusion.radius = 0.35
        occlusion.strength = 0.5 / tangent
        try pass("occlusionFragment", to: t.occlusion, commands: commands) { encoder in
            encoder.setFragmentBytes(&occlusion, length: MemoryLayout<ScreenUniforms>.stride, index: 0)
            encoder.setFragmentBuffer(p.uniformSlice.buffer, offset: p.uniformSlice.offset, index: 3)
            encoder.setFragmentTexture(t.normals, index: 0)
            encoder.setFragmentTexture(t.depth, index: 1)
        }
        var mirror = screenUniforms(p, targets: t)
        if quality.hasReflections, memory.hasHistory {
            try pass("reflectionFragment", to: t.reflected, commands: commands) { encoder in
                encoder.setFragmentBytes(&mirror, length: MemoryLayout<ScreenUniforms>.stride, index: 0)
                encoder.setFragmentBuffer(p.uniformSlice.buffer, offset: p.uniformSlice.offset, index: 3)
                encoder.setFragmentTexture(t.normals, index: 0)
                encoder.setFragmentTexture(t.depth, index: 1)
                encoder.setFragmentTexture(t.history[memory.historyIndex], index: 2)
            }
        }
        var haze = screenUniforms(p, targets: t)
        haze.radius = set?.manifest.isExterior == true ? 60 : 18
        haze.strength = Float(min(quality.hazeSteps, p.haste.steps))
        if p.uniforms.haze.w > 0 {
            try pass("hazeFragment", to: t.haze, commands: commands) { encoder in
                encoder.setFragmentBytes(&haze, length: MemoryLayout<ScreenUniforms>.stride, index: 0)
                encoder.setFragmentBuffer(p.uniformSlice.buffer, offset: p.uniformSlice.offset, index: 3)
                encoder.setFragmentBuffer(p.lights.buffer, offset: p.lights.offset, index: 4)
                encoder.setFragmentTexture(t.depth, index: 1)
                encoder.setFragmentTexture(shadows?.live, index: 5)
                for i in 0 ..< 3 { encoder.setFragmentTexture(probes.isEmpty ? emptyVolume : probes[i], index: 6 + i) }
            }
        }
        let showsMirror = quality.hasReflections && memory.hasHistory
        try pass("compositeFragment", to: t.color, commands: commands) { encoder in
            encoder.setFragmentBytes(&mirror, length: MemoryLayout<ScreenUniforms>.stride, index: 0)
            encoder.setFragmentBuffer(p.uniformSlice.buffer, offset: p.uniformSlice.offset, index: 3)
            for (i, texture) in [t.direct, t.ambient, t.normals, t.depth, t.occlusion, showsMirror ? t.reflected : emptyColor, t.haze, sky].enumerated() {
                encoder.setFragmentTexture(texture, index: i)
            }
            encoder.setFragmentTexture(hasCapture ? filtered : emptyCube, index: 9)
        }
        guard !p.glass.isEmpty else { return }
        let glass = MTLRenderPassDescriptor()
        glass.colorAttachments[0].texture = t.color
        glass.colorAttachments[0].loadAction = .load
        glass.colorAttachments[0].storeAction = .store
        glass.depthAttachment.texture = t.depth
        glass.depthAttachment.loadAction = .load
        glass.depthAttachment.storeAction = .store
        guard let encoder = rendering(commands, glass, "glass") else { return }
        encoder.setDepthStencilState(depthRead)
        encoder.setFrontFacing(.counterClockwise)
        bindSurfaces(p, frame: p.uniformSlice, to: encoder)
        try draw(p.glass, of: p, frustum: Frustum(p.viewProjection, isBounded: false), variant: .init(glass: true), colors: [.rgba16Float], screens: nil, with: encoder)
        encoder.endEncoding()
    }

    /// Transparent black, for passes that expect a picture where there is none.
    lazy var emptyColor: MTLTexture = {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false)
        d.storageMode = .shared
        let t = device.makeTexture(descriptor: d)!
        t.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: [0, 0, 0, 0] as [UInt8], bytesPerRow: 4)
        return t
    }()

    // MARK: Helpers

    /// Runs a fragment shader over a whole image.
    func pass(
        _ fragment: String, to target: MTLTexture, commands: MTLCommandBuffer, load: MTLLoadAction = .dontCare, blend: ShaderLibrary.Blend? = nil,
        blendAmount: Float = 1, configure: (MTLRenderCommandEncoder) -> Void, then more: (MTLRenderCommandEncoder) throws -> Void = { _ in }
    ) throws {
        let name = fragment.hasSuffix("Fragment") ? fragment : "\(fragment)Fragment"
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = target
        descriptor.colorAttachments[0].loadAction = load
        descriptor.colorAttachments[0].storeAction = .store
        guard let encoder = rendering(commands, descriptor, name) else { return }
        try encoder.setRenderPipelineState(library.screen(name, format: target.pixelFormat, blend: blend))
        encoder.setBlendColor(red: blendAmount, green: blendAmount, blue: blendAmount, alpha: blendAmount)
        configure(encoder)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        try more(encoder)
        encoder.endEncoding()
    }
}
