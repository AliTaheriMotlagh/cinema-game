import Foundation
import simd

/// Where somebody can walk on a set, and what stands in the way of a look. Worked out from the geometry itself, so it
/// knows a borrowed sofa in a measured flat as well as the desk in the office.
public struct Ground: Sendable {
    /// The corner of the first cell, and the size of a cell in metres.
    public let origin: SIMD2<Float>
    public let cell: Float
    public let width: Int
    public let depth: Int
    /// Metres to the nearest thing that stops a body; below zero inside of it.
    private let bodies: [Float]
    /// The same for whatever is as high as a pair of eyes.
    private let sights: [Float]
    /// How high the floor is.
    private let floor: [Float]
    /// The stairs of the set. People go up and down on them, and things with wheels or three legs do not.
    public let treads: [Tread]

    /// How much room a person needs round their middle.
    public static let shoulder: Float = 0.24

    /// - Parameter standing: Things that somebody put there afterwards, such as a cart or a rail of clothes.
    public init(_ set: BuiltSet, struck: Set<String> = [], standing: [Walker.Obstacle] = [], cell: Float = 0.05) {
        let manifest = set.manifest
        // Somebody who walks may go a little further than a camera on its legs.
        let reach: Float = 0.35
        let least = manifest.hall?.low ?? manifest.low - reach, most = manifest.hall?.high ?? manifest.high + reach
        let low = SIMD2(least.x, least.z), high = SIMD2(most.x, most.z)
        origin = low
        self.cell = cell
        width = max(4, Int(((high.x - low.x) / cell).rounded(.up)))
        depth = max(4, Int(((high.y - low.y) / cell).rounded(.up)))
        var plan = Plan(origin: low, cell: cell, width: width, depth: depth)
        plan.draw(set, struck: struck)
        for thing in standing { plan.stand(thing) }
        plan.closeWalls()
        bodies = Self.distances(plan.bodies, width: width, depth: depth, cell: cell, closesEdge: true)
        // Round a studio stand its walls. Under the open sky one looks back at the set from wherever one likes.
        sights = Self.distances(plan.sights, width: width, depth: depth, cell: cell, closesEdge: manifest.hall != nil)
        floor = plan.settled()
        treads = manifest.treads ?? []
    }

    /// An empty floor with a few round things on it, for tests and for the bare stage.
    public init(low: SIMD2<Float>, high: SIMD2<Float>, things: [(at: SIMD2<Float>, radius: Float)] = [], cell: Float = 0.05) {
        origin = low
        self.cell = cell
        width = max(4, Int(((high.x - low.x) / cell).rounded(.up)))
        depth = max(4, Int(((high.y - low.y) / cell).rounded(.up)))
        var solid = [Bool](repeating: false, count: width * depth)
        for z in 0 ..< depth {
            for x in 0 ..< width {
                let p = low + (SIMD2(Float(x), Float(z)) + 0.5) * cell
                solid[z * width + x] = things.contains { simd_distance($0.at, p) < $0.radius }
            }
        }
        bodies = Self.distances(solid, width: width, depth: depth, cell: cell, closesEdge: true)
        sights = Self.distances(solid, width: width, depth: depth, cell: cell, closesEdge: false)
        floor = [Float](repeating: 0, count: width * depth)
        treads = []
    }

    // MARK: Asking

    /// Metres to the nearest thing that stops a body.
    public func room(at p: SIMD2<Float>) -> Float { sample(bodies, p) }
    /// Metres to the nearest thing that stops a look.
    public func view(at p: SIMD2<Float>) -> Float { sample(sights, p) }
    public func height(at p: SIMD2<Float>) -> Float { sample(floor, p) }
    public func isFree(_ p: SIMD2<Float>, radius: Float = Ground.shoulder) -> Bool { room(at: p) >= radius }

    /// Whether something can stand here on three legs or on wheels: nowhere within its reach does the floor go up or down.
    public func isLevel(_ p: SIMD2<Float>, reach: Float = 0.4) -> Bool {
        treads.isEmpty || [SIMD2(reach, 0), SIMD2(-reach, 0), SIMD2(0, reach), SIMD2(0, -reach)].allSatisfy { abs(height(at: p + $0) - height(at: p)) < 0.05 }
    }

    private func sample(_ field: [Float], _ p: SIMD2<Float>) -> Float {
        let q = (p - origin) / cell - 0.5
        let x = min(max(q.x, 0), Float(width - 1)), z = min(max(q.y, 0), Float(depth - 1))
        let i = min(Int(x), width - 2), k = min(Int(z), depth - 2)
        let u = x - Float(i), v = z - Float(k)
        let row = k * width + i, next = row + width
        let near: Float = field[row] + (field[row + 1] - field[row]) * u
        let far: Float = field[next] + (field[next + 1] - field[next]) * u
        return near + (far - near) * v
    }

    /// The way out of whatever is near: the direction in which there is more room.
    private func away(_ p: SIMD2<Float>) -> SIMD2<Float> {
        let e = cell
        let x: Float = room(at: p + SIMD2(e, 0)) - room(at: p - SIMD2(e, 0))
        let z: Float = room(at: p + SIMD2(0, e)) - room(at: p - SIMD2(0, e))
        let g = SIMD2(x, z), length = simd_length(g)
        return length > 1e-5 ? g / length : SIMD2(0, 0)
    }

    /// Where somebody ends up who wants to be here: next to the wall, not in it. That is also how they slide along it.
    public func settle(_ p: SIMD2<Float>, radius: Float = Ground.shoulder) -> SIMD2<Float> {
        var p = p
        for _ in 0 ..< 6 {
            let short = radius - room(at: p)
            if short <= 0.001 { break }
            let out = away(p)
            if out == .zero { break }
            p += out * short
        }
        return p
    }

    /// The nearest place with enough room, however deep in a wall the question was.
    public func nearest(_ p: SIMD2<Float>, radius: Float = Ground.shoulder) -> SIMD2<Float> {
        let settled = settle(p, radius: radius)
        if isFree(settled, radius: radius - 0.02) { return settled }
        var best = settled, least = Float.infinity
        for z in 0 ..< depth {
            for x in 0 ..< width where bodies[z * width + x] >= radius {
                let q = centre(x, z), d = simd_distance_squared(q, p)
                if d < least { (best, least) = (q, d) }
            }
        }
        return best
    }

    private func centre(_ x: Int, _ z: Int) -> SIMD2<Float> { origin + (SIMD2(Float(x), Float(z)) + 0.5) * cell }

    /// Whether one can walk straight from here to there.
    public func isClear(from a: SIMD2<Float>, to b: SIMD2<Float>, radius: Float = Ground.shoulder) -> Bool {
        march(bodies, from: a, to: b, keep: radius) >= 0.999
    }

    /// How far one sees from here towards there before something high is in the way, as a share of the way.
    public func sight(from a: SIMD2<Float>, to b: SIMD2<Float>, margin: Float = 0.12) -> Float { march(sights, from: a, to: b, keep: margin) }

    private func march(_ field: [Float], from a: SIMD2<Float>, to b: SIMD2<Float>, keep: Float) -> Float {
        let length = simd_distance(a, b)
        guard length > 0.001 else { return 1 }
        let step = (b - a) / length
        var gone: Float = 0
        while gone < length {
            let free = sample(field, a + step * gone) - keep
            if free < 0 { return gone / length }
            // Nothing is nearer than this, so nobody has to look before that.
            gone += max(free, cell * 0.5)
        }
        return sample(field, b) - keep < -0.02 ? min(0.998, 1 - cell / length) : 1
    }

    // MARK: Finding the way

    /// A way round everything, as corners to walk to one after another. Nil when there is none.
    /// `others` are people and things that stand about just now. Whoever stands right at one of the ends is no reason to give up.
    public func path(from start: SIMD2<Float>, to goal: SIMD2<Float>, radius: Float = Ground.shoulder, round others: [Walker.Obstacle] = []) -> [SIMD2<Float>]? {
        let a = nearest(start, radius: radius), b = nearest(goal, radius: radius)
        let around = others.compactMap { other -> Walker.Obstacle? in
            let ends = min(simd_distance(other.at, a), simd_distance(other.at, b)) - 0.02, reach = min(other.radius + radius, ends)
            return reach > 0.12 ? .init(at: other.at, radius: reach) : nil
        }
        if isClear(from: a, to: b, radius: radius), Self.misses(around, a, b) { return [b] }
        let squares = Squares(self)
        guard let first = squares.opening(a, radius: radius), let last = squares.opening(b, radius: radius) else { return nil }
        let (cost, from) = squares.flood(from: first, to: last, radius: radius, round: around)
        guard cost[last] < .infinity else { return nil }
        var steps = [last]
        while let back = steps.last, from[back] >= 0 { steps.append(Int(from[back])) }
        var way = steps.reversed().map(squares.middle)
        way.append(b)
        return pulled(way, from: a, radius: radius, round: around)
    }

    /// How long the way on foot is from here to each of these places, about. Nil where no way leads.
    public func walks(from start: SIMD2<Float>, to goals: [SIMD2<Float>], radius: Float = Ground.shoulder, round others: [Walker.Obstacle] = []) -> [Float?] {
        let a = nearest(start, radius: radius), squares = Squares(self)
        let around = others.compactMap { other -> Walker.Obstacle? in
            let reach = min(other.radius + radius, simd_distance(other.at, a) - 0.02)
            return reach > 0.12 ? .init(at: other.at, radius: reach) : nil
        }
        guard let first = squares.opening(a, radius: radius) else { return goals.map { _ in nil } }
        let cost = squares.flood(from: first, to: nil, radius: radius, round: around).cost
        return goals.map { goal in
            if isClear(from: a, to: goal, radius: radius), Self.misses(around, a, goal) { return simd_distance(a, goal) }
            guard let last = squares.opening(goal, radius: radius), cost[last] < .infinity else { return nil }
            return cost[last] + simd_distance(squares.middle(last), goal)
        }
    }

    /// The same floor in larger squares: about fifteen centimetres are fine enough for a doorway and quick enough for a phone.
    private struct Squares {
        let ground: Ground
        let stride: Int
        let columns: Int
        let rows: Int

        init(_ ground: Ground) {
            self.ground = ground
            stride = max(1, Int((0.15 / ground.cell).rounded()))
            (columns, rows) = ((ground.width + stride - 1) / stride, (ground.depth + stride - 1) / stride)
        }

        func middle(_ i: Int) -> SIMD2<Float> {
            let x = min((i % columns) * stride + stride / 2, ground.width - 1), z = min((i / columns) * stride + stride / 2, ground.depth - 1)
            return ground.centre(x, z)
        }

        func square(_ p: SIMD2<Float>) -> Int {
            let q = (p - ground.origin) / (ground.cell * Float(stride))
            let x = min(max(Int(q.x), 0), columns - 1), z = min(max(Int(q.y), 0), rows - 1)
            return z * columns + x
        }

        /// The square itself may touch a wall although the person in it does not.
        func opening(_ p: SIMD2<Float>, radius: Float) -> Int? {
            let own = square(p)
            var best: Int?, least = Float.infinity
            for dz in -2 ... 2 {
                for dx in -2 ... 2 {
                    let x = own % columns + dx, z = own / columns + dz
                    guard x >= 0, z >= 0, x < columns, z < rows else { continue }
                    let i = z * columns + x, q = middle(i), d = simd_distance(q, p)
                    if d < least, ground.isFree(q, radius: radius * 0.92), ground.isClear(from: p, to: q, radius: radius * 0.8) { (best, least) = (i, d) }
                }
            }
            return best
        }

        /// What it costs to walk from one square to the others, and from which one somebody comes to each. With a goal it
        /// looks in its direction first and stops there.
        func flood(from first: Int, to last: Int?, radius: Float, round around: [Walker.Obstacle]) -> (cost: [Float], from: [Int32]) {
            var cost = [Float](repeating: .infinity, count: columns * rows), from = [Int32](repeating: -1, count: columns * rows)
            var open = Heap()
            cost[first] = 0
            open.push(first, 0)
            let target = last.map(middle)
            while let i = open.pop() {
                if i == last { break }
                let x = i % columns, z = i / columns, here = cost[i]
                for (dx, dz) in Ground.neighbours {
                    let nx = x + dx, nz = z + dz
                    guard nx >= 0, nz >= 0, nx < columns, nz < rows else { continue }
                    let n = nz * columns + nx, q = middle(n), free = ground.room(at: q)
                    // Somebody who stands next to the goal does not close it.
                    guard free >= radius * 0.92, n == last || !around.contains(where: { simd_distance_squared($0.at, q) < $0.radius * $0.radius }) else { continue }
                    let length: Float = (dx != 0 && dz != 0 ? 1.4142 : 1) * ground.cell * Float(stride)
                    // People do not brush along furniture when there is room to walk.
                    let brush: Float = 1 + 0.8 * max(0, 1 - (free - radius) / 0.25)
                    let total = here + length * brush
                    if total < cost[n] {
                        cost[n] = total
                        from[n] = Int32(i)
                        open.push(n, total + (target.map { simd_distance(q, $0) } ?? 0))
                    }
                }
            }
            return (cost, from)
        }
    }

    /// A straight line that passes everybody at their distance.
    private static func misses(_ others: [Walker.Obstacle], _ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool {
        let way = b - a, long = simd_length_squared(way)
        return others.allSatisfy { other in
            let share: Float = long > 1e-8 ? min(1, max(0, simd_dot(other.at - a, way) / long)) : 0
            return simd_distance_squared(a + way * share, other.at) >= other.radius * other.radius * 0.98
        }
    }

    /// Takes out every corner that nobody would walk to.
    private func pulled(_ way: [SIMD2<Float>], from start: SIMD2<Float>, radius: Float, round others: [Walker.Obstacle]) -> [SIMD2<Float>] {
        var out: [SIMD2<Float>] = [], here = start, i = 0
        while i < way.count {
            var far = i
            for k in stride(from: way.count - 1, to: i, by: -1) where isClear(from: here, to: way[k], radius: radius * 0.9) && Self.misses(others, here, way[k]) { far = k; break }
            here = way[far]
            out.append(here)
            i = far + 1
        }
        return out
    }

    private static let neighbours = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]

    /// Cells in the order in which they are worth looking at.
    private struct Heap {
        private var items: [(cell: Int, cost: Float)] = []

        mutating func push(_ cell: Int, _ cost: Float) {
            items.append((cell, cost))
            var i = items.count - 1
            while i > 0, items[(i - 1) / 2].cost > items[i].cost {
                items.swapAt(i, (i - 1) / 2)
                i = (i - 1) / 2
            }
        }

        mutating func pop() -> Int? {
            guard let top = items.first else { return nil }
            let last = items.removeLast()
            guard !items.isEmpty else { return top.cell }
            items[0] = last
            var i = 0
            while true {
                var least = i
                for child in [2 * i + 1, 2 * i + 2] where child < items.count && items[child].cost < items[least].cost { least = child }
                if least == i { return top.cell }
                items.swapAt(i, least)
                i = least
            }
        }
    }

    // MARK: Measuring

    /// Exact distances from every cell to the nearest solid one, and out of solid ones to the nearest free one.
    private static func distances(_ solid: [Bool], width: Int, depth: Int, cell: Float, closesEdge: Bool) -> [Float] {
        let outside = squared(solid, width: width, depth: depth), inside = squared(solid.map { !$0 }, width: width, depth: depth)
        var out = [Float](repeating: 0, count: width * depth)
        for z in 0 ..< depth {
            for x in 0 ..< width {
                let i = z * width + x
                var d: Float = solid[i] ? -(inside[i].squareRoot() - 0.5) : outside[i].squareRoot() - 0.5
                if closesEdge {
                    // Nobody walks off the plan.
                    let edge = Float(min(min(x, width - 1 - x), min(z, depth - 1 - z))) + 0.5
                    d = min(d, edge)
                }
                out[i] = min(d, 400) * cell
            }
        }
        return out
    }

    /// Squared distance to the nearest marked cell, one direction after the other.
    private static func squared(_ marked: [Bool], width: Int, depth: Int) -> [Float] {
        let far: Float = 1e9
        var field = marked.map { $0 ? Float(0) : far }
        var line = [Float](repeating: 0, count: max(width, depth))
        for x in 0 ..< width {
            for z in 0 ..< depth { line[z] = field[z * width + x] }
            sweep(&line, count: depth)
            for z in 0 ..< depth { field[z * width + x] = line[z] }
        }
        for z in 0 ..< depth {
            for x in 0 ..< width { line[x] = field[z * width + x] }
            sweep(&line, count: width)
            for x in 0 ..< width { field[z * width + x] = line[x] }
        }
        return field
    }

    /// The lower edge of many parabolas, one standing on every cell of a line.
    private static func sweep(_ f: inout [Float], count: Int) {
        var places = [Int](repeating: 0, count: count), borders = [Float](repeating: 0, count: count + 1)
        var k = 0
        borders[0] = -.infinity
        borders[1] = .infinity
        for q in 1 ..< count {
            let own: Float = f[q] + Float(q * q)
            while true {
                let p = places[k]
                let other: Float = f[p] + Float(p * p)
                let s: Float = (own - other) / Float(2 * (q - p))
                if s <= borders[k], k > 0 { k -= 1; continue }
                k += 1
                places[k] = q
                borders[k] = s
                borders[k + 1] = .infinity
                break
            }
        }
        let old = f
        k = 0
        for q in 0 ..< count {
            while borders[k + 1] < Float(q) { k += 1 }
            let p = places[k], d = Float(q - p)
            f[q] = min(d * d + old[p], 1e9)
        }
    }
}

/// The set seen from above while it is being measured.
struct Plan {
    /// Squares on the floor, and how a triangle falls on them.
    struct Grid {
        let origin: SIMD2<Float>
        let cell: Float
        let width: Int
        let depth: Int
    }

    let grid: Grid
    var bodies: [Bool]
    var sights: [Bool]
    var floor: [Float]
    /// How high the step is on which somebody stands there, and nought on the floor.
    private var level: [Float]
    /// How high the next step is, near its edge. Whatever is lower is a step, and nothing to stumble over.
    private var edge: [Float]
    private var treads: [Tread] = []

    /// What a shin hits, and what is over everybody's head.
    static let body: ClosedRange<Float> = 0.14 ... 1.78
    static let eyes: ClosedRange<Float> = 1.3 ... 2.1
    /// The floor itself is never in the way, however uneven it is.
    static let floors: Set<String> = ["ground", "floor", "rug", "kerb", "manhole", "tiers"]
    /// Nobody is stopped by a cobweb, least of all Count Dracula.
    static let airy: Set<String> = ["ceiling", "window light", "view", "city", "mountains", "sky", "web", "small webs", "spider"]

    init(origin: SIMD2<Float>, cell: Float, width: Int, depth: Int) {
        grid = Grid(origin: origin, cell: cell, width: width, depth: depth)
        bodies = [Bool](repeating: false, count: width * depth)
        sights = bodies
        floor = [Float](repeating: -.infinity, count: width * depth)
        level = [Float](repeating: 0, count: width * depth)
        edge = level
    }

    /// A wall with niches in it stands on the edge of the plan with its piers, and between them the plan ends before the wall does. Nobody sees
    /// through there all the same.
    mutating func closeWalls() {
        let w = grid.width, d = grid.depth, most = Int(3 / grid.cell)
        let sides: [(count: Int, cell: (Int, Int) -> Int)] = [(d, { $0 * w + $1 }), (d, { $0 * w + w - 1 - $1 }), (w, { $1 * w + $0 }), (w, { (d - 1 - $1) * w + $0 })]
        for side in sides {
            let piers = (0 ..< side.count).filter { i in (0 ..< 3).contains { sights[side.cell(i, $0)] } }
            guard let first = piers.first, let last = piers.last, first < most, side.count - last < most, zip(piers, piers.dropFirst()).allSatisfy({ $1 - $0 < most }) else { continue }
            for i in 0 ..< side.count { sights[side.cell(i, 0)] = true }
        }
    }

    mutating func draw(_ set: BuiltSet, struck: Set<String>) {
        let manifest = set.manifest, grid = grid
        climb(manifest.treads ?? [])
        let low = SIMD3(grid.origin.x, -1, grid.origin.y), high = SIMD3(grid.origin.x + Float(grid.width) * grid.cell, 3 + (treads.map(\.height).max() ?? 0), grid.origin.y + Float(grid.depth) * grid.cell)
        let size = MemoryLayout<Carpentry.Vertex>.stride, indexStart = manifest.vertexCount * size
        set.data.withUnsafeBytes { bytes in
            for instance in manifest.instances where !struck.contains(instance.item) && !Self.airy.contains(instance.item) {
                let mesh = manifest.meshes[instance.mesh], t = instance.transform
                let x = SIMD3(t[0], t[1], t[2]), y = SIMD3(t[4], t[5], t[6]), z = SIMD3(t[8], t[9], t[10]), foot = SIMD3(t[12], t[13], t[14])
                let isFloor = Self.floors.contains(instance.item)
                // Every corner once, in the place where it stands.
                var corners: [SIMD3<Float>] = []
                corners.reserveCapacity(mesh.indexCount)
                for n in 0 ..< mesh.indexCount {
                    let i = bytes.loadUnaligned(fromByteOffset: indexStart + (mesh.indexStart + n) * 4, as: UInt32.self)
                    let at = (mesh.vertexStart + Int(i)) * size
                    let px = bytes.loadUnaligned(fromByteOffset: at, as: Float.self), py = bytes.loadUnaligned(fromByteOffset: at + 4, as: Float.self), pz = bytes.loadUnaligned(fromByteOffset: at + 8, as: Float.self)
                    corners.append(x * px + y * py + z * pz + foot)
                }
                for n in stride(from: 0, to: corners.count - 2, by: 3) {
                    let a = corners[n], b = corners[n + 1], c = corners[n + 2]
                    let least = simd_min(a, simd_min(b, c)), most = simd_max(a, simd_max(b, c))
                    if any(most .< low) || any(least .> high) { continue }
                    if isFloor {
                        grid.fill(a, b, c) { i, y in if y < 1.2, y > floor[i] { floor[i] = y } }
                        continue
                    }
                    if most.y > Self.body.lowerBound, least.y < Self.body.upperBound { Self.stamp([a, b, c], least.y, most.y, Self.body, grid) { i, y in if level[i] == 0, edge[i] == 0 || y > edge[i] { bodies[i] = true } } }
                    if most.y > Self.eyes.lowerBound, least.y < Self.eyes.upperBound { Self.stamp([a, b, c], least.y, most.y, Self.eyes, grid) { i, _ in if level[i] == 0 { sights[i] = true } } }
                    // On a step, a shin and a pair of eyes are higher up.
                    for tread in treads where least.x <= tread.high.x && most.x >= tread.low.x && least.z <= tread.high.y && most.z >= tread.low.y {
                        let at = tread.height, body = Self.body.lowerBound + at ... Self.body.upperBound + at, look = Self.eyes.lowerBound + at ... Self.eyes.upperBound + at
                        if most.y > body.lowerBound, least.y < body.upperBound { Self.stamp([a, b, c], least.y, most.y, body, grid) { i, y in if level[i] == at, y > edge[i] { bodies[i] = true } } }
                        if most.y > look.lowerBound, least.y < look.upperBound { Self.stamp([a, b, c], least.y, most.y, look, grid) { i, _ in if level[i] == at { sights[i] = true } } }
                    }
                }
            }
        }
    }

    /// The stairs: how high they are, and where nobody can step up or down because it is more than a step.
    private mutating func climb(_ treads: [Tread]) {
        guard !treads.isEmpty else { return }
        self.treads = treads
        let w = grid.width
        for i in level.indices { level[i] = treads.height(at: grid.origin + (SIMD2(Float(i % w), Float(i / w)) + 0.5) * grid.cell) }
        let near = Int((0.1 / grid.cell).rounded(.up))
        for z in 0 ..< grid.depth {
            for x in 0 ..< w {
                let i = z * w + x
                var top = level[i]
                for v in max(0, z - near) ... min(grid.depth - 1, z + near) {
                    for u in max(0, x - near) ... min(w - 1, x + near) where level[v * w + u] - level[i] < 0.25 { top = max(top, level[v * w + u]) }
                }
                edge[i] = top > 0 ? top + 0.02 : 0
            }
        }
        for i in level.indices {
            for next in [i + 1, i + w] where next < level.count && (next != i + 1 || next % w > 0) && abs(level[next] - level[i]) > 0.25 { bodies[level[next] < level[i] ? next : i] = true }
        }
    }

    /// Something round on the floor that nobody walks through, although they can see over it.
    mutating func stand(_ thing: Walker.Obstacle) {
        let middle = (thing.at - grid.origin) / grid.cell, reach = thing.radius / grid.cell
        let left = max(0, Int(middle.x - reach)), right = min(grid.width - 1, Int(middle.x + reach)), near = max(0, Int(middle.y - reach)), far = min(grid.depth - 1, Int(middle.y + reach))
        guard left <= right, near <= far else { return }
        for z in near ... far {
            for x in left ... right where simd_distance(SIMD2(Float(x) + 0.5, Float(z) + 0.5), middle) <= reach { bodies[z * grid.width + x] = true }
        }
    }

    /// Marks what a triangle covers between two heights.
    private static func stamp(_ corners: [SIMD3<Float>], _ least: Float, _ most: Float, _ range: ClosedRange<Float>, _ grid: Grid, _ mark: (Int, Float) -> Void) {
        var shape = corners
        if least < range.lowerBound { shape = cut(shape, at: range.lowerBound, keepsAbove: true) }
        if most > range.upperBound { shape = cut(shape, at: range.upperBound, keepsAbove: false) }
        guard shape.count > 2 else { return }
        for i in 1 ..< shape.count - 1 { grid.fill(shape[0], shape[i], shape[i + 1], mark) }
    }

    private static func cut(_ shape: [SIMD3<Float>], at height: Float, keepsAbove: Bool) -> [SIMD3<Float>] {
        var out: [SIMD3<Float>] = []
        for (i, a) in shape.enumerated() {
            let b = shape[(i + 1) % shape.count]
            let isIn = keepsAbove ? a.y >= height : a.y <= height, isNextIn = keepsAbove ? b.y >= height : b.y <= height
            if isIn { out.append(a) }
            if isIn != isNextIn { out.append(a + (b - a) * ((height - a.y) / (b.y - a.y))) }
        }
        return out
    }

    /// The floor without holes: where nothing was measured it is level.
    func settled() -> [Float] { zip(floor, level).map { max($0.isFinite ? $0 : 0, $1) } }
}

private extension Plan.Grid {
    /// Calls for every cell under a triangle, with the height there. A wall on its edge still covers the cells it stands on.
    func fill(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ mark: (Int, Float) -> Void) {
        func flat(_ p: SIMD3<Float>) -> SIMD2<Float> { (SIMD2(p.x, p.z) - origin) / cell }
        let p = flat(a), q = flat(b), r = flat(c)
        let longest = max(simd_distance(p, q), simd_distance(q, r), simd_distance(r, p))
        // Two samples a cell leave no holes.
        let steps = min(max(Int((longest * 1.7).rounded(.up)), 1), 4000)
        let u = (q - p) / Float(steps), v = (r - p) / Float(steps)
        let area = abs(u.x * v.y - u.y * v.x) * Float(steps * steps)
        // A flat triangle that is far larger than its cells is quicker to fill row by row.
        if steps > 40, area > longest * 2 { fillRows(p, q, r, SIMD3(a.y, b.y, c.y), mark); return }
        let hu = (b.y - a.y) / Float(steps), hv = (c.y - a.y) / Float(steps)
        for i in 0 ... steps {
            for k in 0 ... steps - i {
                let s = p + u * Float(i) + v * Float(k)
                let x = Int(s.x.rounded(.down)), z = Int(s.y.rounded(.down))
                if x >= 0, z >= 0, x < width, z < depth { mark(z * width + x, a.y + hu * Float(i) + hv * Float(k)) }
            }
        }
    }

    private func fillRows(_ p: SIMD2<Float>, _ q: SIMD2<Float>, _ r: SIMD2<Float>, _ y: SIMD3<Float>, _ mark: (Int, Float) -> Void) {
        let low = simd_max(simd_min(p, simd_min(q, r)), SIMD2(0, 0)), high = simd_min(simd_max(p, simd_max(q, r)), SIMD2(Float(width) - 0.001, Float(depth) - 0.001))
        guard low.x <= high.x, low.y <= high.y else { return }
        let side = q - p, other = r - p
        let whole: Float = side.x * other.y - side.y * other.x
        guard abs(whole) > 1e-6 else { return }
        let longest = max(simd_length(side), simd_length(other), simd_distance(q, r))
        // Half a cell on every side, so that neighbours meet.
        let slack: Float = 0.7 * longest / abs(whole)
        for z in Int(low.y) ... Int(high.y) {
            for x in Int(low.x) ... Int(high.x) {
                let s = SIMD2(Float(x) + 0.5, Float(z) + 0.5) - p
                let v: Float = (side.x * s.y - side.y * s.x) / whole
                let u: Float = (s.x * other.y - s.y * other.x) / whole
                if u >= -slack, v >= -slack, u + v <= 1 + slack { mark(z * width + x, y.x + (y.y - y.x) * u + (y.z - y.x) * v) }
            }
        }
    }
}
