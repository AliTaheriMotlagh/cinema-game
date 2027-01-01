import simd

/// Something the prop store can bring to a location. The store is stocked from the studio's own sets.
public struct Prop: Hashable, Identifiable, Sendable {
    public enum Stand: Sendable { case floor, onTop, hanging, ceiling }
    public enum Shelf: String, CaseIterable, Sendable {
        case seats, tables, storage, light, things, work, walls, street, nature

        public var name: String {
            switch self {
            case .seats: "Seats"
            case .tables: "Tables"
            case .storage: "Cupboards"
            case .light: "Lamps in the picture"
            case .things: "Small things"
            case .work: "Shop, school, hospital"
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
    /// The way it looks in its set, in degrees, where it was built in place and never turned. 0 is the front.
    var looks: Float
    /// Metres, facing the front.
    public var size: SIMD3<Float>
    /// How much of its height lies in the ground, like the floor of a pool.
    public var sunk: Float
    /// How high its lower edge hangs, if that is not where a picture or a wall lamp would be.
    var hangs: Float?
    /// What its switch is called here, where another lamp of the store has the name that it goes by at home.
    var light: String?
    /// The height at which something can be put on it.
    public var top: Float?
    /// What it gives back of the light that falls on it. Nil when it is too thin to matter.
    var albedo: SIMD3<Float>?

    private init(_ id: String, _ name: String, _ shelf: Shelf, _ set: String, _ item: String, _ which: Int = 0, with extras: [String] = [], looks: Float = 0, size: SIMD3<Float>, sunk: Float = 0, stands: Stand = .floor, hangs: Float? = nil, top: Float? = nil, albedo: SIMD3<Float>? = nil, light: String? = nil) {
        (self.id, self.name, self.shelf, self.set, self.item, self.which, self.extras, self.looks) = (id, name, shelf, set, item, which, extras, looks)
        (self.size, self.sunk, self.stands, self.hangs, self.top, self.albedo, self.light) = (size, sunk, stands, hangs, top, albedo, light)
    }

    public static func named(_ id: String) -> Prop? { byID[id] }
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    public static let all: [Prop] = [
        Prop("sofa", "Sofa", .seats, "living", "sofa", with: ["sofa cushions"], size: SIMD3(1.85, 1.04, 0.78), albedo: SIMD3(0.21, 0.18, 0.15)),
        Prop("leatherSofa", "Leather sofa", .seats, "office", "sofa", size: SIMD3(1.81, 0.93, 0.82), albedo: SIMD3(0.013, 0.01, 0.01)),
        Prop("armchair", "Armchair", .seats, "living", "armchair", size: SIMD3(0.85, 1.07, 0.77), albedo: SIMD3(0.21, 0.2, 0.19)),
        Prop("loungeChair", "Reading chair", .seats, "office", "lounge chair", size: SIMD3(1.01, 1.17, 1.19), albedo: SIMD3(0.17, 0.11, 0.08)),
        Prop("officeChair", "Office chair", .seats, "office", "desk chair", size: SIMD3(0.67, 1.06, 0.66), albedo: SIMD3(0.03, 0.03, 0.02)),
        Prop("chair", "Chair", .seats, "living", "dining chairs", size: SIMD3(0.43, 0.97, 0.58), albedo: SIMD3(0.03, 0.015, 0.01)),
        Prop("cafeChair", "White café chair", .seats, "cafe", "chairs", size: SIMD3(0.43, 0.96, 0.54), albedo: SIMD3(0.46, 0.44, 0.42)),
        Prop("stool", "Bar stool", .seats, "cafe", "stools", size: SIMD3(0.47, 0.73, 0.48), albedo: SIMD3(0.1, 0.06, 0.036)),
        Prop("schoolChair", "School chair", .seats, "school", "chairs", size: SIMD3(0.54, 0.96, 0.64), albedo: SIMD3(0.1, 0.09, 0.1)),
        Prop("plasticChair", "Plastic chair", .seats, "ward", "chairs", size: SIMD3(0.6, 0.82, 0.58), albedo: SIMD3(0.42, 0.4, 0.38)),
        Prop("woodenBed", "Wooden bed with cushions", .seats, "yard", "wooden bed", with: ["rug", "cushions"], looks: -90, size: SIMD3(1.76, 0.86, 2.3), top: 0.43, albedo: SIMD3(0.13, 0.05, 0.03)),
        Prop("divan", "Divan with cushions", .seats, "parlour", "divan", with: ["cushions"], looks: 90, size: SIMD3(2.06, 0.82, 0.85), top: 0.41, albedo: SIMD3(0.12, 0.05, 0.035)),
        Prop("organBench", "Organ bench", .seats, "vault", "bench", looks: 90, size: SIMD3(0.99, 0.45, 0.45), albedo: SIMD3(0.06, 0.03, 0.025)),
        Prop("pianoStool", "Piano stool", .seats, "cinema", "piano stool", size: SIMD3(0.35, 0.52, 0.35), albedo: SIMD3(0.022, 0.018, 0.016)),

        Prop("coffeeTable", "Coffee table", .tables, "living", "coffee table", size: SIMD3(1.23, 0.42, 0.78), top: 0.415, albedo: SIMD3(0.14, 0.22, 0.18)),
        Prop("table", "Round table", .tables, "living", "table", size: SIMD3(1.09, 0.78, 1.09), top: 0.79, albedo: SIMD3(0.065, 0.027, 0.012)),
        Prop("desk", "Desk", .tables, "office", "desk", size: SIMD3(2, 0.79, 0.95), top: 0.79, albedo: SIMD3(0.14, 0.14, 0.15)),
        Prop("sideTable", "Side table", .tables, "living", "side table", size: SIMD3(0.55, 0.55, 0.45), top: 0.55, albedo: SIMD3(0.26, 0.12, 0.045)),
        Prop("tallTable", "Small high table", .tables, "office", "side table", size: SIMD3(0.38, 0.76, 0.38), top: 0.76, albedo: SIMD3(0.036, 0.011, 0.01)),
        Prop("cafeTable", "Café table", .tables, "cafe", "tables", size: SIMD3(0.8, 0.75, 0.8), top: 0.75, albedo: SIMD3(0.14, 0.12, 0.11)),
        Prop("steelTable", "Steel table", .tables, "interview", "table", size: SIMD3(1.3, 0.81, 0.76), top: 0.75, albedo: SIMD3(0.15, 0.14, 0.14)),
        Prop("schoolDesk", "School desk", .tables, "school", "desks", size: SIMD3(0.71, 0.88, 0.55), top: 0.88, albedo: SIMD3(0.12, 0.09, 0.07)),
        Prop("teachersDesk", "Teacher’s desk", .tables, "school", "teacher’s desk", size: SIMD3(1.84, 0.72, 0.87), top: 0.73, albedo: SIMD3(0.155, 0.13, 0.12)),
        Prop("counter", "Shop counter", .tables, "cafe", "counter", size: SIMD3(4.36, 1.08, 0.76), top: 1.08, albedo: SIMD3(0.135, 0.126, 0.08)),

        Prop("cabinet", "China cabinet", .storage, "living", "cabinet", size: SIMD3(1.86, 2.06, 0.62), albedo: SIMD3(0.039, 0.015, 0.01)),
        Prop("bookshelf", "Bookshelf", .storage, "office", "bookshelf", with: ["books"], size: SIMD3(1.37, 2.06, 0.58), albedo: SIMD3(0.23, 0.17, 0.14)),
        Prop("darkCabinet", "Narrow dark cabinet", .storage, "vault", "cabinet", looks: 90, size: SIMD3(0.74, 1.0, 0.47), top: 1.003, albedo: SIMD3(0.04, 0.028, 0.022)),
        Prop("drawers", "Chest of drawers", .storage, "office", "drawers", size: SIMD3(1.72, 1.09, 1.01), top: 1.09, albedo: SIMD3(0.2, 0.1, 0.034)),
        Prop("box", "Moving box", .storage, "stage", "boxes", size: SIMD3(0.39, 0.34, 0.52), top: 0.34, albedo: SIMD3(0.35, 0.27, 0.14)),
        Prop("suitcases", "Suitcases", .storage, "office", "suitcase", size: SIMD3(1.61, 0.57, 0.24), albedo: SIMD3(0.084, 0.074, 0.05)),

        Prop("lamp", "Table lamp", .light, "living", "lamp lamp", size: SIMD3(0.34, 0.48, 0.34), stands: .onTop),
        Prop("pendant", "Hanging lamp", .light, "living", "pendant", size: SIMD3(0.31, 0.95, 0.31), stands: .ceiling),
        Prop("wallLamp", "Wall lamp", .light, "alley", "wall lamp", size: SIMD3(0.36, 0.56, 0.28), stands: .hanging),
        Prop("fire", "Camp fire", .light, "desert", "fire pit", with: ["fire"], size: SIMD3(1.45, 0.39, 1.43)),
        Prop("tinLamp", "Tin hanging lamp", .light, "interview", "lamp", size: SIMD3(0.48, 1.08, 0.48), stands: .ceiling, light: "tinLamp"),
        Prop("tube", "Fluorescent tube", .light, "interview", "ceiling tube", size: SIMD3(1.32, 0.09, 0.13), stands: .ceiling, light: "tube"),
        Prop("neon", "Neon cup", .light, "cafe", "neon sign", looks: -90, size: SIMD3(0.65, 0.84, 0.06), stands: .hanging, hangs: 1.5, light: "neon"),
        Prop("oilLamp", "Oil lamp", .light, "yard", "oil lamp", size: SIMD3(0.16, 0.39, 0.16), stands: .onTop, light: "oilLamp"),
        Prop("lantern", "Lantern", .light, "yard", "lantern", looks: -90, size: SIMD3(0.16, 0.38, 0.31), stands: .hanging, light: "lantern"),
        Prop("paraffinLamp", "Hanging oil lamp", .light, "parlour", "hanging lamp", size: SIMD3(0.34, 1.7, 0.34), stands: .ceiling, light: "paraffinLamp"),
        Prop("candles", "Candles in bowls", .light, "yard", "candles", size: SIMD3(1.79, 0.11, 0.99), light: "candles"),
        Prop("candelabrum", "Candlestick with seven candles", .light, "vault", "candles", size: SIMD3(0.5, 0.89, 0.51), stands: .onTop, light: "candelabrum"),
        Prop("exitSign", "Exit sign", .light, "ward", "exit sign", size: SIMD3(0.6, 0.32, 0.09), stands: .hanging, hangs: 2.25, light: "exitSign"),

        Prop("clock", "Grandfather clock", .things, "living", "grandfather clock", size: SIMD3(0.63, 2.19, 0.43), albedo: SIMD3(0.125, 0.073, 0.044)),
        Prop("piano", "Upright piano", .things, "cinema", "piano", looks: -90, size: SIMD3(1.42, 1.25, 0.68), top: 1.25, albedo: SIMD3(0.022, 0.018, 0.016)),
        Prop("organ", "Organ with two manuals", .things, "vault", "organ", with: ["music desk", "score", "pen"], looks: -90, size: SIMD3(1.43, 1.6, 1.18), albedo: SIMD3(0.04, 0.028, 0.022)),
        Prop("musicStand", "Music stand with a violin", .things, "vault", "music stand", with: ["violin"], size: SIMD3(0.6, 1.4, 0.48), albedo: SIMD3(0.03, 0.026, 0.024)),
        Prop("urn", "Painted urn", .things, "vault", "urn", looks: 90, size: SIMD3(0.25, 0.39, 0.2), stands: .onTop),
        Prop("gramophone", "Gramophone", .things, "parlour", "gramophone", looks: -90, size: SIMD3(0.5, 0.85, 0.55), stands: .onTop),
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
        Prop("samovar", "Samovar with tea", .things, "yard", "samovar", with: ["tray", "tea"], size: SIMD3(0.77, 0.57, 0.77), stands: .onTop),
        Prop("pomegranates", "Bowl of pomegranates", .things, "yard", "pomegranates", 5, size: SIMD3(0.36, 0.22, 0.36), stands: .onTop),
        Prop("cake", "Cake", .things, "cafe", "cakes", size: SIMD3(0.28, 0.09, 0.28), stands: .onTop),
        Prop("globe", "Globe", .things, "school", "globe", size: SIMD3(0.3, 0.44, 0.31), stands: .onTop),
        Prop("microscope", "Microscope", .things, "school", "window sill", 1, size: SIMD3(0.1, 0.36, 0.16), stands: .onTop),
        Prop("tapeRecorder", "Tape recorder", .things, "interview", "tape recorder", size: SIMD3(0.14, 0.05, 0.26), stands: .onTop),
        Prop("wateringCan", "Watering can", .things, "yard", "watering can", size: SIMD3(0.23, 0.24, 0.54)),

        Prop("coffeeMachine", "Coffee machine", .work, "cafe", "coffee machine", size: SIMD3(0.62, 0.89, 0.58), stands: .onTop),
        Prop("cashRegister", "Cash register", .work, "cafe", "cash register", size: SIMD3(0.49, 0.51, 0.51), stands: .onTop),
        Prop("chalkboard", "Standing chalkboard", .work, "cafe", "chalkboard", size: SIMD3(0.66, 1.09, 0.55), albedo: SIMD3(0.13, 0.07, 0.04)),
        Prop("menuBoard", "Menu board", .work, "cafe", "menu board", size: SIMD3(1.8, 0.83, 0.05), stands: .hanging),
        Prop("blackboard", "Blackboard", .work, "school", "blackboard", looks: -90, size: SIMD3(3.36, 1.36, 0.16), stands: .hanging),
        Prop("hospitalBed", "Hospital bed", .work, "ward", "bed", size: SIMD3(0.93, 1.03, 2.04), albedo: SIMD3(0.31, 0.25, 0.2)),
        Prop("wheelchair", "Wheelchair", .work, "ward", "wheelchair", size: SIMD3(0.82, 1.1, 1.09), albedo: SIMD3(0.16, 0.15, 0.15)),
        Prop("crutches", "Crutches", .work, "ward", "crutches", size: SIMD3(0.38, 1.62, 0.4)),
        Prop("mop", "Mop and bucket", .work, "ward", "bucket", size: SIMD3(0.45, 1.42, 0.44)),
        Prop("wetFloor", "Wet floor sign", .work, "ward", "wet floor sign", size: SIMD3(0.3, 0.63, 0.36)),
        Prop("extinguisher", "Fire extinguisher", .work, "ward", "extinguisher", size: SIMD3(0.28, 0.66, 0.37)),

        Prop("mirror", "Mirror", .walls, "living", "mirror", size: SIMD3(0.58, 0.89, 0.03), stands: .hanging),
        Prop("picture", "Picture", .walls, "living", "pictures", 0, size: SIMD3(0.81, 0.63, 0.03), stands: .hanging),
        Prop("portrait", "Big picture", .walls, "living", "pictures", 1, size: SIMD3(0.66, 0.77, 0.09), stands: .hanging),
        Prop("wallClock", "Wall clock", .walls, "cafe", "clock", size: SIMD3(0.4, 0.4, 0.04), stands: .hanging, hangs: 1.9),
        Prop("payphone", "Payphone", .walls, "ward", "telephone", size: SIMD3(0.32, 0.59, 0.24), stands: .hanging, hangs: 1),
        Prop("firstAid", "First-aid box", .walls, "ward", "medicine box", looks: 180, size: SIMD3(0.47, 0.32, 0.09), stands: .hanging),

        Prop("car", "Covered car", .street, "alley", "covered car", size: SIMD3(1.79, 1.41, 4.38), albedo: SIMD3(0.046, 0.041, 0.036)),
        Prop("bins", "Rubbish bins", .street, "alley", "bins", size: SIMD3(1.78, 0.91, 0.56), albedo: SIMD3(0.15, 0.136, 0.116)),
        Prop("rubbish", "Rubbish bag", .street, "alley", "rubbish", size: SIMD3(0.53, 0.57, 0.46), albedo: SIMD3(0.01, 0.01, 0.01)),
        Prop("crate", "Wooden crate", .street, "alley", "crates", 0, size: SIMD3(0.83, 0.35, 0.41), top: 0.45, albedo: SIMD3(0.17, 0.07, 0.027)),
        Prop("barrel", "Barrel", .street, "alley", "barrels", size: SIMD3(0.56, 0.88, 0.56), albedo: SIMD3(0.2, 0.03, 0.023)),
        Prop("ladder", "Ladder", .street, "stage", "ladder", size: SIMD3(0.66, 2.13, 0.18)),
        Prop("airConditioner", "Air conditioner", .street, "roof", "air conditioner", 1, size: SIMD3(0.8, 0.93, 0.37), stands: .hanging, hangs: 2.3),
        Prop("waterTank", "Water tank", .street, "roof", "water tank", size: SIMD3(2.64, 4.57, 2.64), albedo: SIMD3(0.11, 0.075, 0.055)),

        Prop("rock", "Boulder", .nature, "desert", "boulders", 0, size: SIMD3(2.4, 1.47, 3.07), albedo: SIMD3(0.17, 0.1, 0.049)),
        Prop("smallRock", "Rock", .nature, "desert", "boulders", 2, size: SIMD3(1.37, 0.53, 0.75), albedo: SIMD3(0.38, 0.27, 0.158)),
        Prop("tree", "Tree", .nature, "desert", "trees", 0, size: SIMD3(1.77, 4.07, 1.45)),
        Prop("bush", "Bush", .nature, "desert", "scrub", 0, size: SIMD3(2.27, 0.54, 0.84)),
        Prop("trunk", "Dead trunk", .nature, "desert", "dead trunk", size: SIMD3(0.31, 1.99, 0.27)),
        Prop("persimmonTree", "Persimmon tree", .nature, "yard", "tree", with: ["persimmons"], size: SIMD3(2.97, 3.09, 2.31)),
        Prop("pool", "Courtyard pool", .nature, "yard", "pool", with: ["water"], size: SIMD3(2.72, 0.64, 2.02), sunk: 0.3, albedo: SIMD3(0.17, 0.16, 0.12)),
        Prop("clayPot", "Clay pot", .nature, "yard", "pots", size: SIMD3(0.4, 0.33, 0.4), albedo: SIMD3(0.23, 0.13, 0.07)),
    ]
}
