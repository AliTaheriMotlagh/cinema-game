import simd

/// Something the prop store can bring to a location. The store is stocked from the studio's own sets.
public struct Prop: Hashable, Identifiable, Sendable {
    public enum Stand: Sendable { case floor, onTop, hanging, ceiling }
    public enum Shelf: String, CaseIterable, Sendable {
        case seats, tables, storage, light, things, walls, street, nature

        public var name: String {
            switch self {
            case .seats: "Seats"
            case .tables: "Tables"
            case .storage: "Cupboards"
            case .light: "Lamps in the picture"
            case .things: "Small things"
            case .walls: "On the wall"
            case .street: "Street"
            case .nature: "Nature"
            }
        }
    }

    public var id: String
    public var name: String
    public var shelf: Shelf
    public var stands: Stand
    /// Where it comes from: a set, a dressing item there, and which one of several.
    var set: String
    var item: String
    var which: Int
    /// Items that come along, like the books on a shelf.
    var extras: [String]
    /// Metres, facing the front.
    public var size: SIMD3<Float>
    /// The height at which something can be put on it.
    public var top: Float?
    /// What it gives back of the light that falls on it. Nil when it is too thin to matter.
    var albedo: SIMD3<Float>?

    private init(_ id: String, _ name: String, _ shelf: Shelf, _ set: String, _ item: String, _ which: Int = 0, with extras: [String] = [], size: SIMD3<Float>, stands: Stand = .floor, top: Float? = nil, albedo: SIMD3<Float>? = nil) {
        (self.id, self.name, self.shelf, self.set, self.item, self.which, self.extras, self.size, self.stands, self.top, self.albedo) = (id, name, shelf, set, item, which, extras, size, stands, top, albedo)
    }

    public static func named(_ id: String) -> Prop? { byID[id] }
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static let all: [Prop] = [
        Prop("sofa", "Sofa", .seats, "living", "sofa", size: SIMD3(1.85, 1.04, 0.78), albedo: SIMD3(0.21, 0.18, 0.15)),
        Prop("leatherSofa", "Leather sofa", .seats, "office", "sofa", size: SIMD3(1.81, 0.93, 0.82), albedo: SIMD3(0.013, 0.01, 0.01)),
        Prop("armchair", "Armchair", .seats, "living", "armchair", size: SIMD3(0.85, 1.07, 0.77), albedo: SIMD3(0.21, 0.2, 0.19)),
        Prop("loungeChair", "Reading chair", .seats, "office", "lounge chair", size: SIMD3(1.01, 1.17, 1.19), albedo: SIMD3(0.17, 0.11, 0.08)),
        Prop("officeChair", "Office chair", .seats, "office", "desk chair", size: SIMD3(0.67, 1.06, 0.66), albedo: SIMD3(0.03, 0.03, 0.02)),
        Prop("chair", "Chair", .seats, "living", "dining chairs", size: SIMD3(0.43, 0.97, 0.58), albedo: SIMD3(0.03, 0.015, 0.01)),

        Prop("coffeeTable", "Coffee table", .tables, "living", "coffee table", size: SIMD3(1.23, 0.42, 0.78), top: 0.415, albedo: SIMD3(0.14, 0.22, 0.18)),
        Prop("table", "Round table", .tables, "living", "table", size: SIMD3(1.09, 0.78, 1.09), top: 0.79, albedo: SIMD3(0.065, 0.027, 0.012)),
        Prop("desk", "Desk", .tables, "office", "desk", size: SIMD3(2, 0.79, 0.95), top: 0.79, albedo: SIMD3(0.14, 0.14, 0.15)),
        Prop("sideTable", "Side table", .tables, "living", "side table", size: SIMD3(0.55, 0.55, 0.45), top: 0.55, albedo: SIMD3(0.26, 0.12, 0.045)),
        Prop("tallTable", "Small high table", .tables, "office", "side table", size: SIMD3(0.38, 0.76, 0.38), top: 0.76, albedo: SIMD3(0.036, 0.011, 0.01)),

        Prop("cabinet", "China cabinet", .storage, "living", "cabinet", size: SIMD3(1.86, 2.06, 0.62), albedo: SIMD3(0.039, 0.015, 0.01)),
        Prop("bookshelf", "Bookshelf", .storage, "office", "bookshelf", with: ["books"], size: SIMD3(1.37, 2.06, 0.58), albedo: SIMD3(0.23, 0.17, 0.14)),
        Prop("drawers", "Chest of drawers", .storage, "office", "drawers", size: SIMD3(1.72, 1.09, 1.01), top: 1.09, albedo: SIMD3(0.2, 0.1, 0.034)),
        Prop("box", "Moving box", .storage, "stage", "boxes", size: SIMD3(0.39, 0.34, 0.52), top: 0.34, albedo: SIMD3(0.35, 0.27, 0.14)),
        Prop("suitcases", "Suitcases", .storage, "office", "suitcase", size: SIMD3(1.61, 0.57, 0.24), albedo: SIMD3(0.084, 0.074, 0.05)),

        Prop("lamp", "Table lamp", .light, "living", "lamp lamp", size: SIMD3(0.34, 0.48, 0.34), stands: .onTop),
        Prop("pendant", "Hanging lamp", .light, "living", "pendant", size: SIMD3(0.31, 0.95, 0.31), stands: .ceiling),
        Prop("wallLamp", "Wall lamp", .light, "alley", "wall lamp", size: SIMD3(0.36, 0.56, 0.28), stands: .hanging),
        Prop("fire", "Camp fire", .light, "desert", "fire pit", with: ["fire"], size: SIMD3(1.45, 0.39, 1.43)),

        Prop("clock", "Grandfather clock", .things, "living", "grandfather clock", size: SIMD3(0.63, 2.19, 0.43), albedo: SIMD3(0.125, 0.073, 0.044)),
        Prop("television", "Television", .things, "living", "television", size: SIMD3(0.65, 0.96, 0.58), albedo: SIMD3(0.2, 0.12, 0.08)),
        Prop("teaSet", "Tea set", .things, "living", "tea set", size: SIMD3(0.69, 0.12, 0.36), stands: .onTop),
        Prop("vase", "Vase", .things, "living", "vase", size: SIMD3(0.16, 0.32, 0.16), stands: .onTop),
        Prop("bottles", "Bottles", .things, "office", "bottles", size: SIMD3(0.68, 0.33, 0.08), stands: .onTop),
        Prop("radio", "Boombox", .things, "living", "boombox", size: SIMD3(0.51, 0.33, 0.13), stands: .onTop),
        Prop("projector", "Film projector", .things, "office", "projector", size: SIMD3(0.25, 0.35, 0.6), stands: .onTop),
        Prop("bust", "Marble bust", .things, "living", "bust", size: SIMD3(0.27, 0.52, 0.3), stands: .onTop),
        Prop("plant", "House plant", .things, "living", "plants", 0, size: SIMD3(0.59, 1.35, 0.63)),
        Prop("smallPlant", "Small plant", .things, "living", "plants", 1, size: SIMD3(0.56, 0.67, 0.53), stands: .onTop),
        Prop("rug", "Rug", .things, "living", "rug", size: SIMD3(3.3, 0.01, 2.3)),

        Prop("mirror", "Mirror", .walls, "living", "mirror", size: SIMD3(0.58, 0.89, 0.03), stands: .hanging),
        Prop("picture", "Picture", .walls, "living", "pictures", 0, size: SIMD3(0.81, 0.63, 0.03), stands: .hanging),
        Prop("portrait", "Big picture", .walls, "living", "pictures", 1, size: SIMD3(0.66, 0.77, 0.09), stands: .hanging),

        Prop("car", "Covered car", .street, "alley", "covered car", size: SIMD3(1.79, 1.41, 4.38), albedo: SIMD3(0.046, 0.041, 0.036)),
        Prop("bins", "Rubbish bins", .street, "alley", "bins", size: SIMD3(1.78, 0.91, 0.56), albedo: SIMD3(0.15, 0.136, 0.116)),
        Prop("rubbish", "Rubbish bag", .street, "alley", "rubbish", size: SIMD3(0.53, 0.57, 0.46), albedo: SIMD3(0.01, 0.01, 0.01)),
        Prop("crate", "Wooden crate", .street, "alley", "crates", 0, size: SIMD3(0.83, 0.35, 0.41), top: 0.45, albedo: SIMD3(0.17, 0.07, 0.027)),
        Prop("barrel", "Barrel", .street, "alley", "barrels", size: SIMD3(0.56, 0.88, 0.56), albedo: SIMD3(0.2, 0.03, 0.023)),
        Prop("ladder", "Ladder", .street, "stage", "ladder", size: SIMD3(0.66, 2.13, 0.18)),

        Prop("rock", "Boulder", .nature, "desert", "boulders", 0, size: SIMD3(2.4, 1.47, 3.07), albedo: SIMD3(0.17, 0.1, 0.049)),
        Prop("smallRock", "Rock", .nature, "desert", "boulders", 2, size: SIMD3(1.37, 0.53, 0.75), albedo: SIMD3(0.38, 0.27, 0.158)),
        Prop("tree", "Tree", .nature, "desert", "trees", 0, size: SIMD3(1.77, 4.07, 1.45)),
        Prop("bush", "Bush", .nature, "desert", "scrub", 0, size: SIMD3(2.27, 0.54, 0.84)),
        Prop("trunk", "Dead trunk", .nature, "desert", "dead trunk", size: SIMD3(0.31, 1.99, 0.27)),
    ]
}
