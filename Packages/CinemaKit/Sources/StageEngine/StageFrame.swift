import FilmScience
import Foundation
import Metal
import os
import StageModel
import StageShared
import simd

/// How much work goes into each picture.
public struct RenderQuality: Hashable, Sendable {
    /// Upper limit for the height of the rendered image; the display may be sharper.
    public var maxHeight: Int
    public var shadowSize: Int
    public var focusTaps: Int
    public var hazeSteps: Int
    public var hasReflections: Bool

    public static let light = RenderQuality(
        maxHeight: 540, shadowSize: 768, focusTaps: 32, hazeSteps: 6, hasReflections: false
    )
    public static let balanced = RenderQuality(
        maxHeight: 720, shadowSize: 1024, focusTaps: 48, hazeSteps: 8, hasReflections: true
    )
    public static let fine = RenderQuality(
        maxHeight: 900, shadowSize: 1024, focusTaps: 72, hazeSteps: 10, hasReflections: true
    )
    /// For finished films and stills, where time does not matter.
    public static let master = RenderQuality(
        maxHeight: 2160, shadowSize: 1536, focusTaps: 72, hazeSteps: 20, hasReflections: true
    )

    /// A sensible starting point; the renderer lowers its resolution if frames take too long.
    public static func suggested(for device: MTLDevice) -> RenderQuality {
        if device.supportsFamily(.apple7) { return .fine }
        if device.supportsFamily(.apple5) { return .balanced }
        #if targetEnvironment(simulator)
        return .balanced
        #else
        return .light
        #endif
    }
}

/// Everything needed to draw one picture.
public struct StageFrame: Sendable {
    public var state: StageState
    public var poses: [String: BodyPose]
    /// Seconds since the start of the scene. Drives drifting haze and noise.
    public var time: Double
    public var window = FrameWindow.full
    public var monitor = Monitor()
    public var grade = Grade.neutral
    public var key: KeySettings?
    /// Film view: lamps and boards light the set but are painted out of the picture.
    public var hidesGear = false
    /// Name of the background plate texture for composites.
    public var plate: String?
    public var meters: [MeterRequest] = []
    /// True for the first frame after a cut: nothing carries over from the last picture.
    public var isCut = false
    /// Looks at the set from here instead of through the film camera, which then shows up as an object.
    public var viewer: CameraState?
    /// The film camera stands where it looks from, for everybody who walks about to see.
    public var showsCamera = true
    /// The rails that it rolls on, when somebody pushes it.
    public var rails: Rails?
    /// Nobody wants a lamp stand before their eyes: none is drawn nearer to the viewer than this, in metres.
    public var clearance: Float = 0
    /// The one whom the viewer walks behind, by id. Whoever comes between the two of them dissolves.
    public var followed: String?
    /// Faces that the viewer has come for. A lamp, a board or a camera that gets between them and the viewer is only a shade of itself.
    public var watched: [SIMD3<Float>] = []
    /// How far the eye of somebody who walks about opens in the dark. In a studio it stops early, and the dark stays dark.
    public var darkest: Float = 4
    /// Brightness multiplier from lamps that pulse with the mains.
    public var flicker = 1.0
    /// How many times brighter than white the screen can go right now. 1 on an ordinary screen, and in every file.
    public var headroom: Float = 1
    /// The microphone on its pole. It is drawn even when the other gear is painted out: seeing it is the point.
    public var microphone: Microphone?
    /// Equipment on show. Like the microphone, it is always drawn.
    public var exhibits: [Exhibit] = []
    /// Equipment that only stands about. It is drawn like the set itself, which costs next to nothing.
    public var dressing: [Exhibit] = []
    /// The people who work here. They have poses like the cast, but no part in the scene.
    public var crew: [ActorState] = []
    /// What the film camera sees while somebody else looks at the set. It stands on every display there.
    public var feed: Feed?

    /// The picture of the film camera, small, about fifteen times a second.
    public struct Feed: Hashable, Sendable {
        public var camera: CameraState
        /// Pieces of the set that are out of this picture. A wall on wheels may stand in one picture and not in the other.
        public var struck: Set<String>
        public var grade = Grade.neutral
        /// Whoever is on the set and not in the film, by id: they are painted out like the lamps.
        public var hidden: Set<String> = []
        /// What stood about when it was taken, where it is a photograph and not what the camera sees now.
        public var dressing: [Exhibit]?
        /// Where it lies on the glass besides, in shares of the view from the top left.
        public var place: FrameWindow?

        public init(camera: CameraState, struck: Set<String>, place: FrameWindow? = nil) { (self.camera, self.struck, self.place) = (camera, struck, place) }
    }

    public struct Microphone: Hashable, Sendable {
        public var position: SIMD3<Float>
        /// What it points at.
        public var target: SIMD3<Float>
        /// The other end of the pole, when somebody holds it.
        public var end: SIMD3<Float>?

        public init(position: SIMD3<Float>, target: SIMD3<Float>, end: SIMD3<Float>? = nil) {
            self.position = position
            self.target = target
            self.end = end
        }
    }

    public init(state: StageState, poses: [String: BodyPose], time: Double) {
        self.state = state
        self.poses = poses
        self.time = time
    }

    /// Where the picture is seen from: the film camera, or the eyes of whoever walks about.
    public var camera: CameraState { viewer ?? state.camera }
    /// Somebody walks about among people who work, so the equipment is to look like what it is.
    var isAtWork: Bool { viewer != nil && !crew.isEmpty }
    /// Everybody with a body, in front of the camera and behind it.
    var bodies: [ActorState] { state.actors + crew }
}

/// Memory for values that change every frame. Three frames can be in flight, each with its own block.
final class FrameArena {
    struct Slice {
        let buffer: MTLBuffer
        let offset: Int
        var contents: UnsafeMutableRawPointer { buffer.contents() + offset }
    }

    static let framesInFlight = 3
    private var blocks: [MTLBuffer]
    private let device: MTLDevice
    private var block = 0
    private var used = 0

    init(device: MTLDevice, size: Int = 3 << 20) throws {
        self.device = device
        blocks = try (0 ..< Self.framesInFlight).map { i in
            guard let buffer = device.makeBuffer(length: size, options: .storageModeShared) else { throw StageError.allocationFailed("frame data") }
            buffer.label = "frame data \(i)"
            return buffer
        }
    }

    func advance() {
        block = (block + 1) % blocks.count
        used = 0
    }

    func reserve(_ length: Int) -> Slice {
        var start = (used + 255) & ~255
        if start + length > blocks[block].length, let larger = device.makeBuffer(length: max(blocks[block].length * 2, length * 2), options: .storageModeShared) {
            // More on one set than anybody thought of. What was written so far stays with whoever holds a slice of it.
            larger.label = blocks[block].label
            (blocks[block], start) = (larger, 0)
        }
        used = start + length
        return Slice(buffer: blocks[block], offset: start)
    }

    func upload<T>(_ values: [T]) -> Slice {
        let slice = reserve(max(1, values.count) * MemoryLayout<T>.stride)
        values.withUnsafeBytes { if let base = $0.baseAddress { slice.contents.copyMemory(from: base, byteCount: $0.count) } }
        return slice
    }

    func upload<T>(_ value: T) -> Slice {
        let slice = reserve(MemoryLayout<T>.stride)
        slice.contents.storeBytes(of: value, as: T.self)
        return slice
    }
}

/// Carries results from the GPU's completion thread to the next frame.
final class Mailbox<Value: Sendable>: Sendable {
    private let storage = OSAllocatedUnfairLock<Value?>(initialState: nil)

    func post(_ value: Value) { storage.withLock { $0 = value } }

    func take() -> Value? {
        storage.withLock { value in
            defer { value = nil }
            return value
        }
    }
}

/// The part of space a camera or lamp sees.
struct Frustum {
    private let planes: [SIMD4<Float>]

    init(_ matrix: simd_float4x4, isBounded: Bool) {
        let rows = matrix.transpose
        let (x, y, z, w) = rows.columns
        planes = [w + x, w - x, w + y, w - y] + (isBounded ? [z, w - z] : [])
    }

    func sees(_ low: SIMD3<Float>, _ high: SIMD3<Float>) -> Bool {
        for plane in planes {
            let normal = SIMD3(plane.x, plane.y, plane.z)
            let corner = low.replacing(with: high, where: normal .>= 0)
            if simd_dot(normal, corner) + plane.w < 0 { return false }
        }
        return true
    }
}

/// Images the renderer works in, for one picture size.
final class RenderTargets {
    let width: Int
    let height: Int
    let direct, ambient, normals, velocity, depth: MTLTexture
    let occlusion, reflected, haze: MTLTexture
    let color: MTLTexture
    let history: [MTLTexture]
    let prepared, focusTiles, focusSpread, gathered, filled, focused: MTLTexture
    let motionTiles, motionSpread, moved: MTLTexture
    let bloom: [MTLTexture]
    let flare: MTLTexture
    let sum: MTLTexture
    private let device: MTLDevice
    private var glass: [Int: (colour: MTLTexture, depth: MTLTexture)] = [:]

    /// Where the room seen in a looking glass is drawn. Most sets have none, so it is made when the first one shows.
    func mirror(divide: Int) throws -> (colour: MTLTexture, depth: MTLTexture) {
        if let glass = glass[divide] { return glass }
        func make(_ format: MTLPixelFormat, _ usage: MTLTextureUsage) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, width / divide), height: max(1, height / divide), mipmapped: false)
            d.usage = usage
            d.storageMode = .private
            guard let texture = device.makeTexture(descriptor: d) else { throw StageError.allocationFailed("mirror") }
            texture.label = "mirror"
            return texture
        }
        let made = try (make(.rgba16Float, [.renderTarget, .shaderRead]), make(.depth32Float, .renderTarget))
        glass[divide] = made
        return made
    }

    init(device: MTLDevice, width: Int, height: Int) throws {
        self.device = device
        self.width = width
        self.height = height
        func make(_ label: String, _ format: MTLPixelFormat, divide: Int = 1, mips: Int = 1) throws -> MTLTexture {
            let d = MTLTextureDescriptor()
            d.pixelFormat = format
            d.width = max(1, (width + divide - 1) / divide)
            d.height = max(1, (height + divide - 1) / divide)
            d.mipmapLevelCount = mips
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            guard let texture = device.makeTexture(descriptor: d) else { throw StageError.allocationFailed(label) }
            texture.label = label
            return texture
        }
        direct = try make("direct light", .rgba16Float)
        ambient = try make("ambient light", .rg11b10Float)
        normals = try make("normals", .rgb10a2Unorm)
        velocity = try make("velocity", .rg16Float)
        depth = try make("depth", .depth32Float)
        occlusion = try make("occlusion", .r8Unorm, divide: 2)
        reflected = try make("reflections", .rgba16Float, divide: 2)
        haze = try make("haze", .rgba16Float, divide: 2)
        color = try make("colour", .rgba16Float)
        history = try [make("history a", .rgba16Float), make("history b", .rgba16Float)]
        prepared = try make("focus source", .rgba16Float, divide: 2, mips: 3)
        focusTiles = try make("focus tiles", .rg16Float, divide: 32)
        focusSpread = try make("focus reach", .rg16Float, divide: 32)
        gathered = try make("focus blur", .rgba16Float, divide: 2)
        filled = try make("focus blur filled", .rgba16Float, divide: 2)
        focused = try make("focused", .rgba16Float)
        motionTiles = try make("motion tiles", .rg16Float, divide: 20)
        motionSpread = try make("motion reach", .rg16Float, divide: 20)
        moved = try make("motion blurred", .rgba16Float)
        bloom = try (1 ... 6).map { try make("bloom \($0)", .rgba16Float, divide: 1 << $0) }
        flare = try make("flare", .rg11b10Float, divide: 4)
        sum = try make("master sum", .rgba16Float)
    }
}
