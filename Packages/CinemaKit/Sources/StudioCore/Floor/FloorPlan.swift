import Foundation
import simd
import StageModel
import Wording

/// Where everybody belongs on a set before the work begins, where the equipment stands, and what one can sit on.
public struct FloorPlan: Sendable {
    public struct Post: Hashable, Sendable {
        public var place: SIMD2<Float>
        public var facing: Float

        init(_ x: Float, _ z: Float, facing: Float = .pi) { (place, self.facing) = (SIMD2(x, z), facing) }
    }

    /// A place for something small on a piece of furniture, and how far it is turned round there.
    public struct Shelf: Hashable, Sendable {
        public var at: SIMD3<Float>
        public var turn: Float

        init(_ x: Float, _ y: Float, _ z: Float, turn: Float) { (at, self.turn) = (SIMD3(x, y, z), turn) }
    }

    /// Places of the crew, by name.
    public var posts: [String: Post] = [:]
    /// What stands about. Nobody moves it during a day.
    public var equipment: [Exhibit] = []
    public var seats: [Seat] = []
    /// Where somebody comes in, and how many steps they take before they look round.
    public var door = Post(0, 0)
    public var entry: Float = 1.2
    /// Where the film camera waits for its first setup, and what it looks at.
    public var camera = SIMD3<Float>(0, 1.5, 4)
    /// In front of the monitor.
    public var village = Post(0, 0)
    /// Next to the mirror, where Helen works.
    public var mirror = Post(0, 0)
    /// Where whoever is not needed can wait, out of everybody's way.
    public var corner = Post(0, 0)
    /// Room for two folding tables with small things on them, which look at whoever stands in front, and beside them for four large ones.
    public var tables: [Post] = []
    public var stores: [SIMD2<Float>] = []
    /// Where small things can lie in the scene itself, on its furniture: two that belong there, and one that does not.
    public var shelves: [Shelf] = []
    /// How thick the cloth is that lies on the floor of a scene. Without that a letter would disappear in it.
    public var cloth: Float = 0
    /// Lanterns that burn while nobody films, where no hall has lamps of its own.
    public var work: [FilmLight] = []
    /// Where the bell hangs, and where the switches of the work lights are.
    public var bell = SIMD3<Float>(0, 2.4, 6)
    public var power = SIMD3<Float>(0, 1.2, 6)

    /// The name of the set that somebody can walk about on: with the hall round it, when it stands in one.
    public static func set(_ id: String, manifest: SetManifest) -> String { manifest.standsInHall ? id + HallBuilder.suffix : id }

    /// Walls that are not there while somebody walks about. The one on wheels stands at the side.
    public static func struck(_ manifest: SetManifest) -> Set<String> { manifest.hall == nil ? [] : ["wild wall"] }

    public init(_ manifest: SetManifest) {
        let name = manifest.id.hasSuffix(HallBuilder.suffix) ? String(manifest.id.dropLast(HallBuilder.suffix.count)) : manifest.id
        if let hall = manifest.hall {
            studio(hall)
        } else {
            switch name {
            case "alley": alley()
            case "desert": desert()
            case "yard": yard()
            case "roof": roof()
            case "florist": florist()
            case "premiere": premiere()
            default: stage()
            }
        }
        seats += Self.furniture[name] ?? []
        shelves = Self.surfaces[name] ?? []
        cloth = name == "stage" ? 0.006 : 0
    }

    /// Measured on the furniture itself, and clear of what the sets have standing there: a projector, a lamp, papers, a vase, a tea set.
    /// The lid of the box in the alley is a little roof, so what lies on it lies along the ridge.
    static let surfaces: [String: [Shelf]] = [
        "office": [Shelf(0.84, 0.787, -1.1, turn: 0.4), Shelf(-0.27, 0.787, -0.6, turn: 0.5), Shelf(0.45, 0.787, -0.47, turn: 0.3)],
        "living": [Shelf(1.62, 0.783, 1.42, turn: 0.4), Shelf(2.2, 0.783, 1.76, turn: 1.4), Shelf(-0.3, 0.42, -0.2, turn: 0.3)],
        "alley": [Shelf(-2.63, 1.12, -0.9, turn: 1.57)],
        "cafe": [Shelf(-0.62, 1.083, -1.42, turn: 0.3), Shelf(1.72, 1.083, -1.42, turn: -0.4), Shelf(0.98, 0.747, 0.72, turn: 0.2)],
        "interview": [Shelf(0.12, 0.751, -0.62, turn: 0.35), Shelf(0.42, 0.751, -0.28, turn: -0.5), Shelf(0.02, 0.751, -0.2, turn: 0.2)],
        "ward": [Shelf(1.24, 0.425, 0.34, turn: 1.3), Shelf(1.24, 0.425, 1.58, turn: 1.9), Shelf(1.05, 0.636, -3.65, turn: 0.4)],
        "yard": [Shelf(2.3, 0.434, -1.85, turn: 0.4), Shelf(3.45, 0.434, -1.85, turn: -0.3), Shelf(1.23, 0.341, 0.4, turn: 0.2)],
        "school": [Shelf(2.52, 0.725, -0.2, turn: 1.3), Shelf(2.3, 0.725, -0.72, turn: 1.8), Shelf(-0.75, 0.884, 1.05, turn: 0.4)],
        "bureau": [Shelf(0.34, 0.785, -0.66, turn: 0.4), Shelf(-0.45, 0.785, -0.7, turn: -0.3)],
        "parlour": [Shelf(2.18, 0.926, 0.63, turn: 1.2), Shelf(-0.26, 0.744, -0.3, turn: 0.3)],
        "cinema": [Shelf(0.42, 0.903, 1.0, turn: 1.4), Shelf(0.42, 0.903, -0.7, turn: 1.7), Shelf(-0.95, 1.103, 0.5, turn: 1.5)],
        "vault": [Shelf(2.62, 1.007, 1.0, turn: 1.4), Shelf(-2.86, 1.265, -1.4, turn: 1.3), Shelf(1.74, 1.414, -0.72, turn: 1.8)],
        "castle": [Shelf(2.72, 0.787, 2.28, turn: 0.4), Shelf(3.2, 0.787, 2.45, turn: -0.5)],
        "tower": [Shelf(2.88, 0.843, 1.1, turn: -0.4), Shelf(3.06, 0.843, 0.95, turn: 0.5)],
        "roof": [Shelf(-5.62, 0.47, -0.62, turn: 0.5), Shelf(-3.3, 0.321, 0.72, turn: 0.2)],
    ]

    private mutating func bring(_ item: String, _ model: String, _ x: Float, _ z: Float, turn: Float = 0, up: Float = 0) {
        equipment.append(Exhibit(id: "floor.\(equipment.count)", item: item, model: model, position: SIMD3(x, up, z), turn: turn))
    }

    /// How much of the floor a thing takes, from its middle. Nil for what one steps over.
    public static func footprint(of thing: Exhibit) -> Float? {
        // What stands on a table is in nobody's way. The table is.
        guard thing.position.y < 0.6 else { return nil }
        return switch thing.item {
        case "prop": nil
        case "table": 0.4
        case "sandbag", "walkie", "meter", "slate", "lens", "makeup", "chart", "clamps", "applebox": thing.item == "applebox" ? 0.24 : nil
        case "monitor", "tripod", "cstand", "flags", "tube", "panel", "power", "fog": 0.22
        case "recorder": thing.model == "cart" ? 0.32 : 0.2
        case "drives": 0.4
        case "dolly": 0.6
        case "butterfly": 0.12
        case "wardrobe": 0.55
        default: 0.34
        }
    }

    /// Somebody can take it and carry it somewhere else.
    public static func isPortable(_ thing: Exhibit) -> Bool {
        ["sandbag", "applebox", "cstand", "flags", "tripod", "panel", "fresnel", "reflector", "fog", "walkie", "slate", "clamps", "tube", "makeup"].contains(thing.item)
    }

    /// What stands where it stands all day, as round things on the floor. Everybody's way is planned round them.
    public var footprints: [Walker.Obstacle] {
        equipment.filter { !Self.isPortable($0) }.compactMap { thing in
            Self.footprint(of: thing).map { .init(at: SIMD2(thing.position.x, thing.position.z), radius: $0) }
        }
    }

    // MARK: A room in a studio

    private mutating func studio(_ hall: SetManifest.Hall) {
        let f = hall.roomHigh.z, r = hall.high.x + 0.35, floor: Float = -0.03
        posts = [
            "bruno": Post(-0.45, f + 1.75), "mina": Post(-1.55, f + 1.35, facing: 2.8), "frank": Post(2.35, f + 3.25), "anna": Post(3.35, f + 3.3, facing: -2.9), "nora": Post(1.2, f + 2.5, facing: -2.9),
            "leo": Post(-3.1, f + 1.75, facing: 2.7), "viktor": Post(4.0, f + 0.75, facing: -2.2), "helen": Post(4.75, f + 6.9, facing: 0.7),
        ]
        camera = SIMD3(0.35, 1.5, f + 0.75)
        door = Post((hall.low.x + hall.high.x) / 2 + 3.4, hall.high.z - 0.95)
        entry = 1.9
        village = Post(2.6, f + 3.15)
        mirror = Post(5.45, f + 7.35, facing: 0)
        corner = Post(3.0, f + 5.6)
        bell = SIMD3(door.place.x - 0.9, 2.3, hall.high.z)
        power = SIMD3(r - 0.7, 0.8, f + 7.95)

        bring("monitor", "director", 2.55, f + 2.2, up: floor)
        bring("recorder", "cart", -3.35, f + 2.75, up: floor)
        bring("drives", "cart", 0.35, f + 5.5, turn: 0.15, up: floor)
        bring("wardrobe", "rail", 0.75, hall.high.z - 0.25, turn: .pi, up: floor)
        bring("power", "box", r - 0.7, f + 7.95, turn: -0.9, up: floor)
        bring("cstand", "forty", -5.3, f + 0.45, turn: 0.7, up: floor)
        bring("flags", "flag", -4.7, f + 0.1, turn: -0.4, up: floor)
        bring("flags", "silk", -5.75, f + 1.15, turn: 0.3, up: floor)
        bring("sandbag", "bag", -4.25, f + 0.75, turn: 0.4, up: floor)
        bring("sandbag", "bag", -4.35, f + 1.2, turn: 1.1, up: floor)
        bring("applebox", "set", 4.45, f + 2.05, turn: 0.2, up: floor)
        bring("fresnel", "2k", 5.35, f + 2.75, turn: 0.9, up: floor)
        bring("panel", "2x1", 5.9, f + 3.75, turn: 1.2, up: floor)
        bring("dolly", "platform", -2.3, f + 6.1, turn: 0.5, up: floor)
        bring("tripod", "baby", -1.0, f + 4.5, turn: 0.3, up: floor)
        bring("makeup", "kit", 5.2, hall.high.z - 0.1, turn: .pi, up: floor + 0.76)
        let wall: Float = -5.8
        tables = [Post(wall, f + 4.6, facing: .pi / 2), Post(wall, f + 5.6, facing: .pi / 2)]
        stores = [SIMD2(wall, f + 6.7), SIMD2(wall, f + 7.6), SIMD2(-4.5, f + 8), SIMD2(-3.7, f + 7.4)]
        // Folding chairs beside the monitor and at the mirror. The hall has them; see HallBuilder.
        seats = [
            Seat("village.1", SIMD3(3.95, floor, f + 4.35), facing: -2.75), Seat("village.2", SIMD3(3.05, floor, f + 4.6), facing: -3.0), Seat("mirror", SIMD3(5.45, floor, f + 7.55), facing: 0),
        ]
    }

    // MARK: Outside, and on the bare stage

    private mutating func lantern(_ x: Float, _ z: Float, height: Float = 2.7, dimmer: Double = 1) {
        work.append(FilmLight(id: "work.\(work.count)", name: "Work light".said, fixture: "lantern", position: SIMD3(x, height, z), target: SIMD3(x, 0, z), dimmer: dimmer, kelvin: 4300))
    }

    private mutating func alley() {
        posts = [
            "bruno": Post(0.35, 3.5), "mina": Post(-0.35, 2.95, facing: 2.7), "frank": Post(1.65, 5.35), "anna": Post(0.75, 5.6, facing: 2.9), "nora": Post(-0.3, 4.4, facing: 2.9),
            "leo": Post(2.25, 1.35, facing: -2.7), "viktor": Post(-2.25, 0.35, facing: 2.3), "helen": Post(2.2, 6.55, facing: -2.8),
        ]
        camera = SIMD3(0.75, 1.5, 2.2)
        door = Post(0.25, 7.2)
        village = Post(1.95, 5.25)
        mirror = Post(2.2, 6.0)
        corner = Post(0.1, 6.5)
        (bell, power) = (SIMD3(-0.3, 1.5, 4.4), SIMD3(2.45, 0.6, 7.3))
        lantern(-2.2, 4.9)
        tables = [Post(-2, 7.35), Post(-0.95, 7.35)]
        stores = [SIMD2(-0.2, 5.3), SIMD2(-0.2, 6), SIMD2(1.7, 7.35), SIMD2(2.4, 3.5)]
        bring("monitor", "director", 1.95, 4.35)
        bring("recorder", "bag", 2.35, 2.55, turn: 0.6)
        bring("power", "generator", 2.45, 7.3, turn: -0.4)
        bring("applebox", "set", 1.15, 6.95, turn: 0.5)
        bring("sandbag", "bag", -2.45, 1.0, turn: 1.2)
        bring("fog", "fogger", -2.25, -2.3, turn: 2.4)
        bring("cstand", "forty", 2.35, 0.55, turn: 2.2)
    }

    private mutating func desert() {
        posts = [
            "bruno": Post(0.15, 5.4), "mina": Post(-0.75, 5.0, facing: 2.9), "frank": Post(3.0, 7.0, facing: -2.9), "anna": Post(3.9, 7.0, facing: -2.7), "nora": Post(1.6, 6.3, facing: -3.0),
            "leo": Post(-2.6, 4.7, facing: 2.6), "viktor": Post(-4.9, 3.3, facing: 2.0), "helen": Post(5.4, 8.3, facing: -2.6),
        ]
        camera = SIMD3(0.8, 1.5, 4.6)
        door = Post(0.4, 10.4)
        village = Post(3.2, 6.9)
        mirror = Post(6.2, 8.6, facing: 0)
        corner = Post(4.5, 9.4)
        (bell, power) = (SIMD3(1.6, 1.5, 6.3), SIMD3(-7.4, 0.6, 9.7))
        lantern(2.1, 8.1, height: 3)
        tables = [Post(-1.5, 8.6), Post(-0.4, 8.6)]
        stores = [SIMD2(-2.8, 8.5), SIMD2(-3.7, 8.1), SIMD2(0.7, 8.8), SIMD2(1.6, 9)]
        bring("monitor", "director", 3.2, 6.0, turn: -0.2)
        bring("recorder", "cart", -3.1, 5.7, turn: 0.3)
        bring("butterfly", "twelve", 5.4, 8.7, turn: 0.2)
        bring("wardrobe", "rail", 6.7, 9.9, turn: 2.8)
        bring("power", "generator", -7.4, 9.7, turn: 0.8)
        bring("daylight", "4k", -5.6, 4.4, turn: -2.3)
        bring("reflector", "round", -4.3, 5.1, turn: -2.5)
        bring("applebox", "set", 4.75, 5.7, turn: 0.3)
        bring("cstand", "forty", -6.2, 6.0, turn: 0.4)
        bring("sandbag", "bag", -5.3, 5.2, turn: 0.4)
        bring("wind", "drum", -7.2, 1.2, turn: -1.4)
        bring("makeup", "kit", 6.2, 9.15, turn: .pi, up: 0.2)
        bring("applebox", "full", 6.2, 9.15, turn: .pi)
    }

    /// The courtyard is as wide as a room, and as long as two. The front half of it belongs to the crew.
    private mutating func yard() {
        posts = [
            "bruno": Post(0.15, 4.7), "mina": Post(-0.75, 4.3, facing: 2.9), "frank": Post(2.3, 6.3, facing: -2.9), "anna": Post(3.2, 6.3, facing: -2.7), "nora": Post(1.25, 5.6, facing: -3.0),
            "leo": Post(-2.5, 4.0, facing: 2.6), "viktor": Post(-3.6, 2.3, facing: 2.1), "helen": Post(3.0, 8.3, facing: -2.6),
        ]
        camera = SIMD3(0.75, 1.5, 3.4)
        door = Post(0.3, 9.3)
        village = Post(2.5, 6.2)
        mirror = Post(3.75, 8.5, facing: 0)
        corner = Post(1.6, 8.3)
        (bell, power) = (SIMD3(1.25, 1.5, 5.6), SIMD3(-3.9, 0.6, 9.1))
        lantern(1.5, 7.3, height: 3)
        tables = [Post(-1.5, 9.35), Post(-2.6, 9.35)]
        stores = [SIMD2(-3.9, 7.9), SIMD2(-3.9, 6.9), SIMD2(1.5, 9.4), SIMD2(2.5, 9.4)]
        bring("monitor", "director", 2.5, 5.3, turn: -0.2)
        bring("recorder", "cart", -2.9, 5.0, turn: 0.3)
        bring("wardrobe", "rail", 4.05, 6.9, turn: -.pi / 2)
        bring("power", "generator", -3.9, 9.1, turn: 0.8)
        bring("daylight", "4k", -3.9, 3.35, turn: -2.4)
        bring("reflector", "round", -3.1, 3.1, turn: -2.5)
        bring("applebox", "set", 3.95, 4.7, turn: 0.3)
        bring("cstand", "forty", 4.0, 3.6, turn: -2.4)
        bring("sandbag", "bag", 3.6, 3.4, turn: 0.4)
        bring("makeup", "kit", 3.75, 9.1, turn: .pi, up: 0.2)
        bring("applebox", "full", 3.75, 9.1, turn: .pi)
    }

    /// The corner with the flower shop: the scene plays along the front of the house, and the whole street behind the camera belongs to the crew.
    private mutating func florist() {
        posts = [
            "bruno": Post(0.15, 4.5), "mina": Post(-0.75, 4.1, facing: 2.9), "frank": Post(2.6, 6.1, facing: -2.9), "anna": Post(3.5, 6.1, facing: -2.7), "nora": Post(1.35, 5.4, facing: -3.0),
            "leo": Post(-2.6, 3.8, facing: 2.6), "viktor": Post(-4.0, 2.5, facing: 2.1), "helen": Post(4.5, 7.6, facing: -2.6),
        ]
        camera = SIMD3(0.75, 1.5, 3.4)
        door = Post(0.3, 9.0)
        village = Post(2.8, 6.0)
        mirror = Post(5.3, 7.9, facing: 0)
        corner = Post(3.2, 8.2)
        (bell, power) = (SIMD3(1.35, 1.5, 5.4), SIMD3(-4.9, 0.6, 8.7))
        lantern(1.8, 7.1, height: 3)
        tables = [Post(-1.5, 8.9), Post(-2.6, 8.9)]
        stores = [SIMD2(-4.3, 7.5), SIMD2(-4.3, 6.5), SIMD2(1.6, 9.0), SIMD2(2.6, 9.0)]
        bring("monitor", "director", 2.8, 5.1, turn: -0.2)
        bring("recorder", "cart", -3.0, 4.9, turn: 0.3)
        bring("butterfly", "twelve", 5.4, 5.9, turn: -0.3)
        bring("wardrobe", "rail", 5.9, 7.0, turn: -.pi / 2)
        bring("power", "generator", -4.9, 8.7, turn: 0.8)
        bring("daylight", "4k", -4.8, 3.7, turn: -2.4)
        bring("reflector", "round", -3.4, 3.0, turn: -2.5)
        bring("applebox", "set", 4.5, 4.5, turn: 0.3)
        bring("cstand", "forty", 4.9, 3.5, turn: -2.4)
        bring("sandbag", "bag", 4.3, 3.2, turn: 0.4)
        bring("makeup", "kit", 5.3, 8.5, turn: .pi, up: 0.2)
        bring("applebox", "full", 5.3, 8.5, turn: .pi)
    }

    /// Before the theatre: the awning comes from the street, and the yard beside it, where no camera of the film looks, belongs to the crew.
    private mutating func premiere() {
        let west: Float = -.pi / 2
        posts = [
            "bruno": Post(4.7, 1.5, facing: west), "mina": Post(4.4, 2.9, facing: west - 0.3), "frank": Post(6.6, -0.7, facing: west + 0.2), "anna": Post(5.95, -1.05, facing: west + 0.3), "nora": Post(5.6, 0.7, facing: west),
            "leo": Post(4.3, 3.9, facing: west - 0.5), "viktor": Post(3.0, 4.2, facing: west - 1), "helen": Post(8.4, -0.7, facing: west + 0.4),
        ]
        camera = SIMD3(3.4, 1.5, 1.9)
        door = Post(10.2, 1.4, facing: west)
        village = Post(6.5, 0.0, facing: west)
        mirror = Post(8.1, -1.0, facing: .pi)
        corner = Post(8.9, 0.4, facing: west)
        (bell, power) = (SIMD3(5.6, 1.5, 0.7), SIMD3(8.3, 0.6, 4.7))
        lantern(7.2, 1.3, height: 3)
        tables = [Post(10.0, 2.7, facing: west), Post(10.0, 3.9, facing: west)]
        stores = [SIMD2(6.2, 4.9), SIMD2(7.1, 4.9), SIMD2(10.1, -0.4), SIMD2(10.1, -1.4)]
        bring("monitor", "director", 5.6, 0.0, turn: 1.4)
        bring("recorder", "cart", 5.1, 4.5, turn: 1.9)
        bring("wardrobe", "rail", 7.0, -1.75)
        bring("power", "generator", 8.3, 4.7, turn: 2.4)
        bring("daylight", "4k", 4.3, 4.9, turn: -2.6)
        bring("applebox", "set", 5.1, -1.6, turn: 0.3)
        bring("cstand", "forty", 4.5, -1.5, turn: -0.8)
        bring("sandbag", "bag", 5.6, -1.6, turn: 0.4)
        bring("makeup", "kit", 8.1, -1.65, up: 0.2)
        bring("applebox", "full", 8.1, -1.65)
    }

    private mutating func roof() {
        posts = [
            "bruno": Post(0.15, 4.6), "mina": Post(-0.75, 4.2, facing: 2.9), "frank": Post(2.9, 6.4, facing: -2.9), "anna": Post(3.8, 6.4, facing: -2.7), "nora": Post(1.5, 5.7, facing: -3.0),
            "leo": Post(-2.7, 3.9, facing: 2.6), "viktor": Post(-4.4, 2.7, facing: 2.1), "helen": Post(4.9, 8.2, facing: -2.6),
        ]
        camera = SIMD3(0.8, 1.5, 3.7)
        door = Post(0.3, 10.2)
        village = Post(3.1, 6.3)
        mirror = Post(5.7, 8.5, facing: 0)
        corner = Post(3.6, 9.0)
        (bell, power) = (SIMD3(1.5, 1.5, 5.7), SIMD3(-5.8, 0.6, 9.4))
        lantern(2.1, 7.8, height: 3)
        tables = [Post(-1.6, 10.2), Post(-2.75, 10.2)]
        stores = [SIMD2(-4.2, 9.9), SIMD2(-5.8, 7.6), SIMD2(1.7, 10.2), SIMD2(2.7, 10.2)]
        bring("monitor", "director", 3.1, 5.4, turn: -0.2)
        bring("recorder", "cart", -3.2, 5.1, turn: 0.3)
        bring("butterfly", "twelve", 5.6, 6.8, turn: -0.3)
        bring("wardrobe", "rail", 5.9, 10.2, turn: 2.6)
        bring("power", "generator", -5.8, 9.4, turn: 0.8)
        bring("daylight", "4k", -5.4, 4.1, turn: -2.4)
        bring("applebox", "set", 4.9, 4.9, turn: 0.3)
        bring("cstand", "forty", -5.8, 5.6, turn: 0.4)
        bring("sandbag", "bag", -5.0, 5.0, turn: 0.4)
        bring("wind", "drum", 5.7, 3.6, turn: 2.2)
        bring("makeup", "kit", 5.7, 9.1, turn: .pi, up: 0.2)
        bring("applebox", "full", 5.7, 9.1, turn: .pi)
    }

    private mutating func stage() {
        posts = [
            "bruno": Post(-0.5, 4.9), "mina": Post(-1.3, 4.4, facing: 2.8), "frank": Post(2.6, 5.3), "anna": Post(3.5, 5.3, facing: -2.9), "nora": Post(1.3, 5.0, facing: -2.9),
            "leo": Post(-2.9, 3.5, facing: 2.5), "viktor": Post(4.4, 2.2, facing: -1.9), "helen": Post(4.8, 6.0, facing: -2.6),
        ]
        camera = SIMD3(0.4, 1.5, 4.1)
        door = Post(-4.7, 6.2, facing: 2.6)
        village = Post(2.8, 5.2)
        mirror = Post(5.0, 5.4)
        corner = Post(0.3, 6.1)
        (bell, power) = (SIMD3(-5.3, 2.3, 6.2), SIMD3(-5.3, 1.2, 5.6))
        lantern(-2.2, 5.4)
        lantern(4.6, 4.4)
        tables = [Post(2.75, 6.5), Post(3.75, 6.5)]
        stores = [SIMD2(-3, 6.4), SIMD2(-5.2, 5), SIMD2(5.35, 4.9), SIMD2(5.35, 4)]
        bring("monitor", "director", 2.8, 4.3)
        bring("recorder", "cart", -3.6, 4.5, turn: 0.2)
        bring("wardrobe", "rail", 1.4, 6.6, turn: .pi)
        bring("cstand", "forty", -4.7, 3.1, turn: 0.9)
        bring("applebox", "set", 4.9, 3.4, turn: 0.2)
        bring("drives", "cart", -1.6, 6.5, turn: .pi)
        bring("tripod", "baby", -0.4, 6.5, turn: 0.4)
        bring("sandbag", "bag", -4.6, 3.8, turn: 0.5)
    }

    /// Chairs that belong to the sets themselves.
    static let furniture: [String: [Seat]] = [
        "office": [
            Seat("lounge", SIMD3(-1.62, -0.05, 1.12), facing: 2.3), Seat("sofa", SIMD3(2.72, -0.03, 1.35), facing: -.pi / 2), Seat("sofa.window", SIMD3(2.72, -0.03, 0.55), facing: -.pi / 2),
            Seat("chair", SIMD3(1.32, 0, -1.95), facing: -0.35),
        ],
        "living": [
            Seat("armchair", SIMD3(-1.72, -0.04, 0.93), facing: 1.05), Seat("sofa.left", SIMD3(0, -0.03, -2.3), facing: 0), Seat("sofa.right", SIMD3(0.72, -0.03, -2.3), facing: 0),
            Seat("dining.1", SIMD3(1.05, 0, 1.45), facing: 1.45), Seat("dining.2", SIMD3(2.85, 0, 1.85), facing: -1.8),
        ],
        "stage": [Seat("chair", SIMD3(-3.94, 0, 2.62), facing: 2.6)],
        "cafe": [
            Seat("table", SIMD3(-2.8, 0, -0.2), facing: .pi / 2, from: SIMD2(-2.62, 0.5)), Seat("across", SIMD3(-1.56, 0, -0.2), facing: -.pi / 2, from: SIMD2(-1.45, 0.42)),
            Seat("middle", SIMD3(1.46, 0, 0.62), facing: -1.05, from: SIMD2(1.62, 0.1)), Seat("wall", SIMD3(2.75, 0, 0.84), facing: .pi, from: SIMD2(2.15, 0.85)),
        ],
        "interview": [
            Seat("left", SIMD3(-0.98, 0, -0.45), facing: .pi / 2, from: SIMD2(-1.05, 0.2)), Seat("right", SIMD3(0.98, 0, -0.45), facing: -.pi / 2, from: SIMD2(1.05, 0.2)),
            Seat("spare", SIMD3(-1.98, 0, 1.77), facing: 1.05),
        ],
        "ward": [Seat("wait", SIMD3(1.27, -0.02, 0.95), facing: -.pi / 2)],
        "yard": [Seat("bench", SIMD3(2.06, -0.02, -2.3), facing: -.pi / 2), Seat("front", SIMD3(2.75, -0.02, -1.78), facing: 0)],
        "school": [
            Seat("pupil", SIMD3(0.2, 0.01, -0.35), facing: .pi / 2, from: SIMD2(0.12, 0.28)), Seat("teacher", SIMD3(3.26, -0.01, 0.73), facing: -2.1, from: SIMD2(2.8, 1.12)), Seat("last", SIMD3(-1.31, 0.01, 1.05), facing: .pi / 2, from: SIMD2(-1.38, 0.4)),
        ],
        "bureau": [
            Seat("desk", SIMD3(-0.26, 0, -1.22), facing: 0.24, from: SIMD2(-0.3, -1.72)), Seat("guest", SIMD3(0.30, 0, -1.22), facing: -0.24, from: SIMD2(0.30, -1.72)), Seat("typist", SIMD3(-1.87, 0, -0.72), facing: .pi, from: SIMD2(-1.35, -0.55)),
        ],
        "parlour": [
            Seat("left", SIMD3(-0.86, 0, -0.28), facing: 1.36, from: SIMD2(-0.9, 0.42)), Seat("right", SIMD3(0.34, 0, -0.28), facing: -1.36, from: SIMD2(0.4, 0.42)), Seat("divan", SIMD3(-2.05, -0.03, 0.75), facing: .pi / 2),
        ],
        "cinema": [
            Seat("box", SIMD3(-0.45, 0, 0.5), facing: .pi / 2, from: SIMD2(0.07, 0.5)), Seat("beside", SIMD3(-0.45, 0, -0.22), facing: .pi / 2, from: SIMD2(0.07, -0.22)), Seat("flowers", SIMD3(-0.45, 0, -0.94), facing: .pi / 2, from: SIMD2(0.07, -0.94)),
            Seat("behind", SIMD3(-1.78, 0.24, 0.14), facing: .pi / 2, from: SIMD2(-1.28, 0.14)), Seat("second", SIMD3(-1.78, 0.24, -0.58), facing: .pi / 2, from: SIMD2(-1.28, -0.58)), Seat("left", SIMD3(-1.78, 0.24, 0.86), facing: .pi / 2, from: SIMD2(-1.28, 0.86)),
            Seat("last", SIMD3(-3.16, 0.48, -0.94), facing: .pi / 2, from: SIMD2(-2.65, -0.94)),
        ],
        "vault": [Seat("organ", SIMD3(0.5, 0.26, -1.3), facing: .pi / 2, from: SIMD2(-0.06, -1.3))],
        "castle": [Seat("chair", SIMD3(3.35, 0, 1.25), facing: -2.06, from: SIMD2(2.85, 0.85))],
        "tower": [Seat("bench", SIMD3(-2.98, 0, 1.35), facing: 1.9548, from: SIMD2(-2.45, 1.2)), Seat("bench2", SIMD3(-2.98, 0, 2.05), facing: 2.0595, from: SIMD2(-2.45, 1.95))],
        "roof": [Seat("chair.left", SIMD3(2.33, -0.01, 0.92), facing: -2.62), Seat("chair.right", SIMD3(3.5, -0.01, 0.75), facing: -0.35)],
    ]
}
