import FilmScience
import Foundation
import simd

/// A real room, yard or street, measured by somebody who wants to film there. The art department builds it to the
/// centimetre, so that lenses, lamps and actors can be tried in it before the first day.
///
/// The middle of the floor is zero. The back wall lies at −Z, and the front is where a camera would first be put down.
public struct Location: Codable, Hashable, Identifiable, Sendable {
    public enum Wall: String, CaseIterable, Codable, Sendable { case back, right, front, left }

    public enum Cover: String, CaseIterable, Codable, Sendable { case bare, curtains, blinds }

    /// A window or a door.
    public struct Opening: Codable, Hashable, Identifiable, Sendable {
        public var id: String
        public var isDoor: Bool
        public var wall: Wall
        /// Metres from the middle of the wall to the middle of the opening, to the right as seen from inside.
        public var offset: Float
        public var width: Float
        public var height: Float
        /// How far a window starts above the floor.
        public var sill: Float
        public var cover: Cover

        public init(id: String = UUID().uuidString, isDoor: Bool, wall: Wall, offset: Float = 0, width: Float? = nil, height: Float? = nil, sill: Float? = nil, cover: Cover = .bare) {
            self.id = id
            self.isDoor = isDoor
            self.wall = wall
            self.offset = offset
            self.width = width ?? (isDoor ? 0.9 : 1.6)
            self.height = height ?? (isDoor ? 2.05 : 1.4)
            self.sill = isDoor ? 0 : sill ?? 0.9
            self.cover = cover
        }
    }

    /// A piece of furniture, or anything else out of the prop store.
    public struct Piece: Codable, Hashable, Identifiable, Sendable {
        public var id: String
        public var prop: String
        public var x: Float
        public var z: Float
        /// Radians. 0 faces the front.
        public var turn: Float

        public init(id: String = UUID().uuidString, prop: String, x: Float, z: Float, turn: Float = 0) {
            self.id = id
            self.prop = prop
            self.x = x
            self.z = z
            self.turn = turn
        }
    }

    public enum Ground: String, CaseIterable, Codable, Sendable {
        case parquet, boards, concrete, asphalt, earth

        public var name: String {
            switch self {
            case .parquet: "Parquet"
            case .boards: "Boards"
            case .concrete: "Concrete"
            case .asphalt: "Asphalt"
            case .earth: "Earth"
            }
        }
    }

    public enum Surface: String, CaseIterable, Codable, Sendable {
        case paint, plaster, brick, concrete, wood

        public var name: String {
            switch self {
            case .paint: "Painted"
            case .plaster: "Old plaster"
            case .brick: "Brick"
            case .concrete: "Concrete|wall"
            case .wood: "Wood"
            }
        }
    }

    /// What lies behind the windows.
    public enum View: String, CaseIterable, Codable, Sendable { case street, city, nothing }

    public var key: String
    public var name: String
    public var isOutside: Bool
    /// Metres: X, Y and Z.
    public var width: Float
    public var height: Float
    public var depth: Float
    public var ground: Ground
    public var surface: Surface
    /// The colour the walls are painted now.
    public var paint: RGB
    /// Outside, the sides that a wall stands on. Inside there are always four.
    public var walls: Set<Wall>
    /// Whether the front wall can be taken out, as on a sound stage. In somebody's flat it cannot.
    public var opensUp: Bool
    public var openings: [Opening]
    public var pieces: [Piece]
    public var marks: [Mark]
    public var view: View
    /// The compass direction one looks in towards the back wall: 0 north, 90 east.
    public var facing: Double
    public var latitude: Double
    /// Day of the year on which it will be filmed.
    public var day: Int
    /// What the fuse allows, at the voltage of the house.
    public var amperes: Double

    public static let widths: ClosedRange<Float> = 1.6 ... 20, depths: ClosedRange<Float> = 1.6 ... 20, heights: ClosedRange<Float> = 2 ... 7
    public static let mostPieces = 40, mostOpenings = 6, mostMarks = 8

    /// A plain room with a door, a window, and somewhere to sit.
    public static func room(named name: String) -> Location {
        Location(
            key: UUID().uuidString, name: name, isOutside: false, width: 4.2, height: 2.7, depth: 3.6, ground: .parquet, surface: .paint, paint: .one, walls: Set(Wall.allCases), opensUp: false,
            openings: [Opening(isDoor: false, wall: .left), Opening(isDoor: true, wall: .right, offset: 0.9)],
            pieces: [Piece(prop: "sofa", x: 0, z: -1.3), Piece(prop: "coffeeTable", x: 0, z: -0.2)],
            marks: [
                Mark(id: "centre", label: "Centre of the room", position: SIMD3(0.5, 0, 0.8), facing: .pi), Mark(id: "sofa", label: "In front of the sofa", position: SIMD3(-0.6, 0, -0.75), facing: 0),
                Mark(id: "window", label: "At the window", position: SIMD3(-1.55, 0, 0.1), facing: 1.2), Mark(id: "door", label: "At the door", position: SIMD3(1.55, 0, -0.9), facing: -1.2),
            ],
            view: .street, facing: 0, latitude: 35.7, day: 100, amperes: 16
        )
    }

    /// An open piece of ground with one wall to lean on.
    public static func outside(named name: String) -> Location {
        Location(
            key: UUID().uuidString, name: name, isOutside: true, width: 10, height: 5, depth: 10, ground: .asphalt, surface: .brick, paint: .one, walls: [.back], opensUp: true,
            openings: [Opening(isDoor: false, wall: .back, offset: -2), Opening(isDoor: true, wall: .back, offset: 1.5)], pieces: [Piece(prop: "crate", x: -3.6, z: -4.4)],
            marks: [
                Mark(id: "centre", label: "In the middle", position: SIMD3(0.6, 0, 0), facing: .pi), Mark(id: "wall", label: "At the wall", position: SIMD3(-0.6, 0, -4.2), facing: 0),
                Mark(id: "door", label: "At the door", position: SIMD3(1.5, 0, -4.1), facing: 0), Mark(id: "far", label: "Far away", position: SIMD3(-3.5, 0, 3.5), facing: 2.2),
            ],
            view: .nothing, facing: 0, latitude: 35.7, day: 100, amperes: 0
        )
    }

    /// What a scene calls it. The first half is the set it sounds like, see `setFamily`.
    public var id: String { "\(family)~\(key)" }

    /// The set of the studio that sounds most like it. What stands about says more than the walls do: a room with a
    /// blackboard is a classroom, and one with a hospital bed is not a garage.
    private var family: String {
        func has(_ props: Set<String>) -> Bool { pieces.contains { props.contains($0.prop) } }
        if isOutside { return ground == .earth ? "desert" : has(["pool", "persimmonTree"]) ? "yard" : has(["waterTank"]) ? "roof" : "alley" }
        if has(["clock"]) { return "living" }
        // Steps sound like the floor that they fall on, so a café with parquet does not get the tiles of ours.
        let isHard = ground == .concrete
        if !isHard, has(["blackboard", "teachersDesk"]) { return "school" }
        if isHard, has(["counter", "coffeeMachine"]) { return "cafe" }
        if isHard, has(["hospitalBed", "wheelchair"]) { return "ward" }
        return isHard || width * depth > 60 ? "stage" : "office"
    }

    public var standing: Set<Wall> { isOutside ? walls : Set(Wall.allCases) }
    public var sun: SunModel { SunModel(latitude: latitude, dayOfYear: Double(day)) }

    /// How long a wall is.
    public func length(of wall: Wall) -> Float { wall == .back || wall == .front ? width : depth }

    /// Room for a camera and for people.
    public var low: SIMD3<Float> { SIMD3(-width / 2, 0.2, -depth / 2) + SIMD3(0.12, 0, 0.12) }
    public var high: SIMD3<Float> { SIMD3(width / 2 - 0.12, isOutside ? 7 : height - 0.12, depth / 2 - 0.12 + (opensUp && !isOutside ? 2.8 : 0)) }

    /// Nearest place on the floor that is inside the walls.
    public func inside(_ x: Float, _ z: Float, margin: Float = 0.3) -> SIMD2<Float> {
        let half = SIMD2(max(width / 2 - margin, 0), max(depth / 2 - margin, 0))
        return simd_clamp(SIMD2(x, z), -half, half)
    }

    /// Keeps everything where it can really be: nobody hangs a window beyond the end of a wall, or leaves a sofa in the garden of the neighbours.
    public mutating func tidy() {
        width = min(max(width, Self.widths.lowerBound), Self.widths.upperBound)
        depth = min(max(depth, Self.depths.lowerBound), Self.depths.upperBound)
        height = min(max(height, Self.heights.lowerBound), Self.heights.upperBound)
        for i in openings.indices {
            let wall = length(of: openings[i].wall)
            openings[i].width = min(max(openings[i].width, 0.4), wall - 0.2)
            openings[i].sill = openings[i].isDoor ? 0 : min(max(openings[i].sill, 0), height - 0.5)
            openings[i].height = min(max(openings[i].height, 0.4), height - openings[i].sill - 0.1)
            let reach = (wall - openings[i].width) / 2 - 0.05
            openings[i].offset = min(max(openings[i].offset, -reach), reach)
        }
        for i in pieces.indices { settle(&pieces[i]) }
        for i in marks.indices {
            let spot = inside(marks[i].position.x, marks[i].position.z)
            marks[i].position = SIMD3(spot.x, 0, spot.y)
        }
    }

    /// Things that hang go to the nearest wall and look away from it; everything else stays clear of the walls by its own size.
    public func settle(_ piece: inout Piece) {
        guard let prop = Prop.named(piece.prop) else { return }
        if prop.stands == .hanging, let (wall, along) = nearestWall(piece.x, piece.z) {
            let frame = frame(of: wall), reach = max(length(of: wall) / 2 - prop.size.x / 2, 0), p = frame.point(min(max(along, -reach), reach), 0, 0)
            (piece.x, piece.z, piece.turn) = (p.x, p.z, atan2(frame.out.x, frame.out.z))
            return
        }
        let c = abs(cos(piece.turn)), s = abs(sin(piece.turn)), half = SIMD2(prop.size.x * c + prop.size.z * s, prop.size.x * s + prop.size.z * c) / 2
        let room = SIMD2(max(width / 2 - half.x, 0), max(depth / 2 - half.y, 0)), spot = simd_clamp(SIMD2(piece.x, piece.z), -room, room)
        (piece.x, piece.z) = (spot.x, spot.y)
    }

    private func nearestWall(_ x: Float, _ z: Float) -> (Wall, Float)? {
        standing.map { wall in
            let frame = frame(of: wall), from = SIMD3(x, 0, z) - frame.origin
            return (wall, simd_dot(from, frame.right), abs(simd_dot(from, frame.out)))
        }.min { ($0.2, $0.0.rawValue) < ($1.2, $1.0.rawValue) }.map { ($0.0, $0.1) }
    }

    /// A wall as somebody sees it from inside: along it to the right, up, and out of it into the room.
    public struct Frame: Sendable {
        public var origin: SIMD3<Float>
        public var right: SIMD3<Float>
        public var out: SIMD3<Float>

        public func point(_ along: Float, _ up: Float, _ away: Float) -> SIMD3<Float> { origin + right * along + SIMD3(0, up, 0) + out * away }
    }

    public func frame(of wall: Wall) -> Frame {
        switch wall {
        case .back: Frame(origin: SIMD3(0, 0, -depth / 2), right: SIMD3(1, 0, 0), out: SIMD3(0, 0, 1))
        case .right: Frame(origin: SIMD3(width / 2, 0, 0), right: SIMD3(0, 0, 1), out: SIMD3(-1, 0, 0))
        case .front: Frame(origin: SIMD3(0, 0, depth / 2), right: SIMD3(-1, 0, 0), out: SIMD3(0, 0, -1))
        case .left: Frame(origin: SIMD3(-width / 2, 0, 0), right: SIMD3(0, 0, -1), out: SIMD3(1, 0, 0))
        }
    }

    /// The floor a piece covers, as four corners in order.
    public func corners(of piece: Piece) -> [SIMD2<Float>] {
        guard let prop = Prop.named(piece.prop) else { return [] }
        let half = SIMD2(prop.size.x, prop.size.z) / 2, c = cos(piece.turn), s = sin(piece.turn)
        return [SIMD2(-half.x, -half.y), SIMD2(half.x, -half.y), SIMD2(half.x, half.y), SIMD2(-half.x, half.y)].map { SIMD2(piece.x + $0.x * c + $0.y * s, piece.z - $0.x * s + $0.y * c) }
    }

    /// When the sun itself comes in through a window, or reaches the ground outside, in hours of its own time: at twelve it stands highest.
    public func sunlit(through opening: Opening? = nil) -> [ClosedRange<Double>] {
        let holes = opening.map { [$0] } ?? openings.filter { !$0.isDoor }
        func shines(_ hour: Double) -> Bool {
            let (altitude, azimuth) = sun.position(hour: hour)
            guard altitude > 1 else { return false }
            if isOutside, opening == nil { return true }
            let a = altitude * .pi / 180, z = (azimuth - facing) * .pi / 180, towards = SIMD3(Float(cos(a) * sin(z)), Float(sin(a)), Float(-cos(a) * cos(z)))
            // From outside, through the hole, and not so flat along the wall that the frame eats it.
            return holes.contains { simd_dot(towards, frame(of: $0.wall).out) < -0.12 }
        }
        var out: [ClosedRange<Double>] = [], start: Double?
        for step in 0 ... 24 * 12 {
            let hour = Double(step) / 12
            if shines(hour) { start = start ?? hour } else if let from = start { out.append(from ... hour); start = nil }
        }
        return out
    }

    /// Sunrise and sunset, in the sun's own time. Nil where it does not set.
    public var daylight: ClosedRange<Double>? {
        let up = (0 ... 24 * 60).map { Double($0) / 60 }.filter { sun.position(hour: $0).altitude > -0.6 }
        guard let first = up.first, let last = up.last, first > 0 else { return nil }
        return first ... last
    }

    /// Whether a point on the floor lies under a piece, with some air around it.
    public func covers(_ piece: Piece, _ x: Float, _ z: Float, air: Float = 0) -> Bool {
        guard let prop = Prop.named(piece.prop) else { return false }
        let c = cos(piece.turn), s = sin(piece.turn), dx = x - piece.x, dz = z - piece.z
        return abs(dx * c - dz * s) < prop.size.x / 2 + air && abs(dx * s + dz * c) < prop.size.z / 2 + air
    }

    /// How high the thing under a small piece is, so that a lamp stands on the table and not inside it.
    public func rest(of piece: Piece) -> Float {
        guard Prop.named(piece.prop)?.stands == .onTop else { return 0 }
        return pieces.filter { $0.id != piece.id && covers($0, piece.x, piece.z) }.compactMap { Prop.named($0.prop)?.top }.max() ?? 0
    }
}
