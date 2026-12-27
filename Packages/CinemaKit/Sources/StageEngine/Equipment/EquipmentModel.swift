import os
import simd

/// How a piece of equipment is built, part by part. The words about it are in `StudioCore`, under the same names.
public struct EquipmentModel: Sendable {
    public struct Part: Identifiable, Sendable {
        public let id: String
        /// Where a label points.
        public let anchor: SIMD3<Float>
        /// How far it goes, and which way, when everything is taken apart.
        public let out: SIMD3<Float>
        public let low: SIMD3<Float>
        public let high: SIMD3<Float>
        let solids: [(finish: GearPart.Finish, mesh: MeshBuilder)]
    }

    /// Something that a hand can do with it: turn a ring, tilt a head, close a clapper. From 0 to 1.
    public struct Action: Identifiable, Sendable {
        public let id: String
        /// Where it stands as it comes out of the case.
        public let rest: Float
        let parts: Set<String>
        /// Parts that travel with a point but stay level, like the head at the end of a crane.
        let level: [String: SIMD3<Float>]
        let at: SIMD3<Float>
        let axis: SIMD3<Float>
        let angle: Float
        let slide: SIMD3<Float>

        func motion(of part: String, _ amount: Float) -> simd_float4x4? {
            let by = amount - rest
            guard by != 0 else { return nil }
            let turn = simd_quatf(angle: angle * by, axis: axis)
            if let point = level[part] { return simd_float4x4(translation: turn.act(point - at) + at - point + slide * by) }
            guard parts.contains(part) else { return nil }
            return simd_float4x4(translation: at + slide * by) * simd_float4x4(turn) * simd_float4x4(translation: -at)
        }
    }

    public let parts: [Part]
    /// What moves, the outermost first.
    public let actions: [Action]
    public let low: SIMD3<Float>
    public let high: SIMD3<Float>

    public var centre: SIMD3<Float> { (low + high) / 2 }
    /// Half of its longest diagonal.
    public var radius: Float { simd_length(high - low) / 2 }

    public func part(_ id: String) -> Part? { parts.first { $0.id == id } }

    init(_ parts: [Part], actions: [Action]) {
        self.parts = parts
        self.actions = actions
        low = parts.map(\.low).reduce(SIMD3(repeating: .infinity), simd_min)
        high = parts.map(\.high).reduce(SIMD3(repeating: -.infinity), simd_max)
    }

    /// Everything the rental house has on its shelves: each thing with its models, the plainest first.
    public static let shelves: [(item: String, models: [String])] = cameraShelf + lightShelf + gripShelf + soundShelf

    /// Things that nobody rents, but that lie about on every set.
    public static let unlisted: [(item: String, models: [String])] = [("tape", ["red", "blue", "yellow", "green", "orange"])] + propShelf

    private static let made = OSAllocatedUnfairLock<[String: EquipmentModel]>(initialState: [:])

    /// The same, but built only once. The last few are kept.
    public static func find(_ item: String, _ model: String = "") -> EquipmentModel? {
        let key = "\(item)/\(model)"
        if let known = made.withLock({ $0[key] }) { return known }
        guard let new = make(item, model) else { return nil }
        made.withLock { all in
            if all.count >= 12 { all.removeAll() }
            all[key] = new
        }
        return new
    }

    /// Things whose face looks along +Z. All the others look along −Z, like a camera.
    private static let faceUs: Set<String> = [
        "chart", "console", "drives", "edit", "foley", "grading", "lavalier", "makeup", "markers", "mat", "meter", "monitor", "power", "recorder", "slate", "walkie", "wardrobe", "prop", "table",
    ]

    /// How far a thing is turned so that we see its face, a little from the side.
    public static func facing(_ item: String) -> Float { faceUs.contains(item) ? 0.5 : .pi + 0.6 }

    /// A thing off the shelf. An unknown model is taken for the first one. What is written on it stands behind its name, each
    /// word after a bar: "clapper|The Last Reel|…".
    public static func make(_ item: String, _ model: String = "") -> EquipmentModel? {
        guard let shelf = (shelves + unlisted).first(where: { $0.item == item }) else { return nil }
        let words = model.split(separator: "|", omittingEmptySubsequences: false).map(String.init), name = words.first ?? ""
        var bench = Bench(), model = shelf.models.contains(name) ? name : shelf.models[0]
        bench.words = Array(words.dropFirst())
        if model.isEmpty { model = item }
        guard bench.camera(item, model) || bench.light(item, model) || bench.grip(item, model) || bench.sound(item, model) || bench.prop(item, model) else { return nil }
        return EquipmentModel(bench.parts, actions: bench.actions)
    }
}

/// Where parts are made, one after another, in the order in which they are put together.
struct Bench {
    private(set) var parts: [EquipmentModel.Part] = []
    private(set) var actions: [EquipmentModel.Action] = []
    /// What is written on it.
    var words: [String] = []

    mutating func action(
        _ id: String, _ parts: Set<String>, at: SIMD3<Float> = .zero, axis: SIMD3<Float> = SIMD3(0, 1, 0), angle: Float = 0, slide: SIMD3<Float> = .zero, rest: Float = 0,
        level: [String: SIMD3<Float>] = [:]
    ) {
        actions.append(.init(id: id, rest: rest, parts: parts, level: level, at: at, axis: simd_normalize(axis), angle: angle, slide: slide))
    }

    mutating func part(_ id: String, out: SIMD3<Float>, anchor: SIMD3<Float>? = nil, _ build: (inout Sculpt) -> Void) {
        var sculpt = Sculpt()
        build(&sculpt)
        // In a fixed order, or the same picture would come out a little different every time.
        let solids = GearPart.Finish.allCases.compactMap { finish in sculpt.solids[finish].map { (finish: finish, mesh: $0) } }
        parts.append(.init(id: id, anchor: anchor ?? (sculpt.low + sculpt.high) / 2, out: out, low: sculpt.low, high: sculpt.high, solids: solids))
    }
}

func v(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x, y, z) }
