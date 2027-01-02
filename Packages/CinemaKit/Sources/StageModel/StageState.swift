import FilmScience
import Foundation
import simd

/// A place an actor can be told to stand or sit.
public struct Mark: Codable, Hashable, Identifiable, Sendable {
    /// Whoever lies is on their back, with the feet at the mark and the head behind them.
    public enum Posture: String, Codable, Sendable { case stand, sit, lie }

    public var id: String
    public var label: String
    public var position: SIMD3<Float>
    /// Radians. 0 faces +Z.
    public var facing: Float
    public var posture: Posture

    public init(id: String, label: String, position: SIMD3<Float>, facing: Float, posture: Posture = .stand) {
        self.id = id
        self.label = label
        self.position = position
        self.facing = facing
        self.posture = posture
    }
}

/// A lamp that belongs to the set and may be seen on camera.
public struct Practical: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var position: SIMD3<Float>
    public var direction: SIMD3<Float>
    public var width: Double
    public var height: Double
    public var lumens: Double
    public var kelvin: Double
    /// Full beam angle in degrees; 360 glows all round.
    public var beam: Double
    public var isWindow: Bool
    public var castsShadow: Bool
    /// Whether it stands for many small flames or bulbs. Then it lights the place as they do together, and leaves no
    /// highlight of its own in a pool, where nobody could see what makes it.
    public var isMany: Bool?
}

public struct PracticalSetting: Codable, Hashable, Sendable {
    public var isOn: Bool
    public var dimmer: Double

    public init(isOn: Bool = true, dimmer: Double = 1) {
        self.isOn = isOn
        self.dimmer = dimmer
    }
}

/// A person in the scene.
public struct ActorState: Codable, Hashable, Identifiable, Sendable {
    /// The part, such as "a" or "b". Performances and lessons refer to it.
    public var id: String
    /// Which cast member plays it.
    public var cast: String
    /// Somebody in the background, with work of their own and without a part.
    public var isExtra: Bool { id.hasPrefix(Self.extra) }
    public static let extra = "extra."
    public var position: SIMD3<Float>
    public var facing: Float
    public var posture: Mark.Posture
    /// Costume department's dye: multiplies the wardrobe colour.
    public var wardrobe: RGB
    /// Powder: 0 leaves skin as it is, 1 takes all shine off.
    public var powder: Double

    public init(
        id: String, cast: String, position: SIMD3<Float>, facing: Float, posture: Mark.Posture = .stand,
        wardrobe: RGB = .one, powder: Double = 0.3
    ) {
        self.id = id
        self.cast = cast
        self.position = position
        self.facing = facing
        self.posture = posture
        self.wardrobe = wardrobe
        self.powder = powder
    }
}

/// Weather, hour and air.
public struct Atmosphere: Codable, Hashable, Sendable {
    /// Solar time, 0...24. Interiors use it for the light behind their windows.
    public var hour: Double
    public var cloud: Double
    /// Haze density, 0...1.
    public var haze: Double
    /// Water on the ground, 0...1.
    public var wetness: Double

    public init(hour: Double = 14, cloud: Double = 0.2, haze: Double = 0.15, wetness: Double = 0) {
        self.hour = hour
        self.cloud = cloud
        self.haze = haze
        self.wetness = wetness
    }
}

/// A complete, storable description of a set at one moment: enough to photograph it again exactly.
public struct StageState: Codable, Hashable, Sendable {
    public var set: String
    public var camera: CameraState
    public var lights: [FilmLight]
    public var grip: [GripPiece]
    public var actors: [ActorState]
    public var practicals: [String: PracticalSetting]
    public var atmosphere: Atmosphere
    /// Colour changes made by the art department, by paint group.
    public var paint: [String: RGB]
    /// Props the art department has struck from the set.
    public var struck: Set<String>

    public init(
        set: String, camera: CameraState = CameraState(), lights: [FilmLight] = [], grip: [GripPiece] = [],
        actors: [ActorState] = [], practicals: [String: PracticalSetting] = [:], atmosphere: Atmosphere = Atmosphere(),
        paint: [String: RGB] = [:], struck: Set<String> = []
    ) {
        self.set = set
        self.camera = camera
        self.lights = lights
        self.grip = grip
        self.actors = actors
        self.practicals = practicals
        self.atmosphere = atmosphere
        self.paint = paint
        self.struck = struck
    }

    /// Everybody with a part. Whoever only works in the background is not among them.
    public var players: [ActorState] { actors.filter { !$0.isExtra } }
    public func actor(_ id: String) -> ActorState? { actors.first { $0.id == id } }

    public mutating func updateLight(_ id: String, _ change: (inout FilmLight) -> Void) {
        guard let index = lights.firstIndex(where: { $0.id == id }) else { return }
        change(&lights[index])
    }
}

/// What the art department built: read from the cooked set's manifest.
public struct SetManifest: Codable, Sendable {
    public struct Material: Codable, Sendable {
        public var name: String
        public var model: String
        public var base: String?
        public var normal: String?
        public var surface: String?
        public var tint: [Float]
        public var emissive: [Float]?
        public var roughness: Float
        public var metallic: Float
        public var specular: Float?
        public var opacity: Float?
        public var cutoff: Float?
        public var doubleSided: Bool?
        public var wet: Float?
        public var normalScale: Float?
        /// Paint group the production designer can recolour.
        public var paint: String?
        /// Practical whose switch also controls this material's glow.
        public var practical: String?

        public init(name: String, model: String, tint: [Float], roughness: Float, metallic: Float = 0, specular: Float? = nil) {
            self.name = name
            self.model = model
            self.tint = tint
            self.roughness = roughness
            self.metallic = metallic
            self.specular = specular
        }
    }

    public struct Mesh: Codable, Sendable {
        public var material: Int
        public var vertexStart: Int
        public var indexStart: Int
        public var indexCount: Int
        public var low: SIMD3<Float>
        public var high: SIMD3<Float>

        public init(material: Int, vertexStart: Int, indexStart: Int, indexCount: Int, low: SIMD3<Float>, high: SIMD3<Float>) {
            self.material = material
            self.vertexStart = vertexStart
            self.indexStart = indexStart
            self.indexCount = indexCount
            self.low = low
            self.high = high
        }
    }

    public struct Instance: Codable, Sendable {
        public var mesh: Int
        public var transform: [Float]
        /// Set-dressing item this belongs to, such as "sofa".
        public var item: String
        public var castsShadow: Bool?

        public init(mesh: Int, transform: [Float], item: String, castsShadow: Bool? = nil) {
            self.mesh = mesh
            self.transform = transform
            self.item = item
            self.castsShadow = castsShadow
        }
    }

    public struct Probes: Codable, Sendable {
        public var origin: SIMD3<Float>
        public var spacing: Float
        public var count: SIMD3<Int32>
        public var rays: Int
        public var surfelCount: Int
        public var surfelOffset: Int
        public var hitOffset: Int
    }

    /// A looking glass: it shows the room and whoever stands in it.
    public struct Mirror: Codable, Sendable {
        public var item: String
        public var centre: SIMD3<Float>
        public var normal: SIMD3<Float>
        public var radius: Float
    }

    /// A big dark room with a small lit one in it.
    public struct Hall: Codable, Sendable {
        /// How far one can walk.
        public var low: SIMD3<Float>
        public var high: SIMD3<Float>
        /// The set inside, from wall to wall. Sunlight and bounce light belong there.
        public var roomLow: SIMD3<Float>
        public var roomHigh: SIMD3<Float>
        /// Switches of the lamps under the roof. They go out when the camera rolls.
        public var work: [String]
        /// The switch of the red lamp over the door. It burns when the camera rolls.
        public var red: String
    }

    public var id: String
    public var name: String
    public var note: String
    public var isExterior: Bool
    /// Space the camera and crew can use.
    public var low: SIMD3<Float>
    public var high: SIMD3<Float>
    public var reflectionCentre: SIMD3<Float>
    public var materials: [Material]
    public var meshes: [Mesh]
    public var instances: [Instance]
    public var marks: [Mark]
    public var practicals: [Practical]
    public var probes: Probes?
    public var mirror: Mirror?
    /// Where on earth, and on which day. The studio's own sets stand somewhere warm in spring.
    public var sun: SunModel?
    /// The compass direction one looks in towards the back wall: 0 north, 90 east.
    public var facing: Double?
    /// The studio round the set, when somebody walks about in it.
    public var hall: Hall?
    /// Its stairs, step by step.
    public var treads: [Tread]?
    public var vertexCount: Int
    public var indexCount: Int

    public init(
        id: String, name: String, note: String, isExterior: Bool, low: SIMD3<Float>, high: SIMD3<Float>, reflectionCentre: SIMD3<Float>,
        materials: [Material], meshes: [Mesh], instances: [Instance], marks: [Mark], practicals: [Practical] = [], probes: Probes? = nil,
        vertexCount: Int, indexCount: Int
    ) {
        self.id = id
        self.name = name
        self.note = note
        self.isExterior = isExterior
        self.low = low
        self.high = high
        self.reflectionCentre = reflectionCentre
        self.materials = materials
        self.meshes = meshes
        self.instances = instances
        self.marks = marks
        self.practicals = practicals
        self.probes = probes
        self.vertexCount = vertexCount
        self.indexCount = indexCount
    }

    public func mark(_ id: String) -> Mark? { marks.first { $0.id == id } }

    /// The lamps that still belong to the set when these things are gone. Whoever carries out the last thing that a lamp
    /// shines in takes its light along. A window, and a street lamp that nobody sees, stay.
    public func practicals(without struck: Set<String>) -> [Practical] {
        guard !struck.isEmpty else { return practicals }
        var gone: Set<String> = [], left: Set<String> = []
        for instance in instances {
            guard let lamp = materials[meshes[instance.mesh].material].practical else { continue }
            if struck.contains(instance.item) { gone.insert(lamp) } else { left.insert(lamp) }
        }
        gone.subtract(left)
        return gone.isEmpty ? practicals : practicals.filter { !gone.contains($0.id) }
    }
}
