import Foundation
import simd

/// Works out which patches of a room each light probe can see, so that a lamp turned at the wall lights the room.
///
/// The studio's own sets were measured triangle by triangle. Here the furniture counts as boxes, which is finished in
/// the blink of an eye and cannot be told from the real thing in a light that soft.
enum Bounce {
    static let rays = 144
    private static let sky: UInt32 = 0xFFFF_FFFF, black: UInt32 = 0xFFFF_FFFE

    /// A piece of furniture as light sees it.
    struct Block {
        var centre: SIMD3<Float>
        var half: SIMD3<Float>
        var turn: Float
        var albedo: SIMD3<Float>
    }

    struct Map {
        var origin: SIMD3<Float>
        var spacing: Float
        var count: SIMD3<Int32>
        /// Twelve numbers for each patch: position and area, normal and glow, colour.
        var surfels: [Float]
        var hits: [UInt32]
    }

    private struct Hit {
        var distance = Float.infinity
        var normal = SIMD3<Float>.zero
        var albedo = SIMD3<Float>.zero
        /// Which surface it belongs to, so that a wall never mixes with the sofa in front of it.
        var owner = 0
        var isHole = false
    }

    private struct Key: Hashable {
        var x, y, z: Int32
        var side: Int8
        var owner: Int16
    }

    static func bake(_ place: Location, floor: SIMD3<Float>, wall: SIMD3<Float>, blocks: [Block]) -> Map {
        let size = SIMD3(place.width, place.isOutside ? 5 : place.height, place.depth)
        let spacing = max(place.isOutside ? 1 : 0.6, max(size.x, size.z) / 13), origin = SIMD3(-size.x / 2 + 0.1, 0.2, -size.z / 2 + 0.1)
        let reach = SIMD3(size.x - 0.2, size.y - 0.35, size.z - 0.2) / spacing
        let count = SIMD3<Int32>(max(Int32(reach.x.rounded(.up)) + 1, 2), max(Int32(reach.y.rounded(.up)) + 1, 2), max(Int32(reach.z.rounded(.up)) + 1, 2))
        let cell: Float = place.isOutside ? 0.8 : 0.34
        let directions = (0 ..< rays).map { i -> SIMD3<Float> in
            let y = 1 - (2 * Float(i) + 1) / Float(rays), r = (1 - y * y).squareRoot(), a = Float(i) * 2.39996323
            return SIMD3(r * cos(a), y, r * sin(a))
        }
        let walls = Location.Wall.allCases.filter { place.standing.contains($0) }.map { side in
            (frame: place.frame(of: side), half: place.length(of: side) / 2, holes: place.openings.filter { $0.wall == side && !$0.isDoor })
        }
        let turns = blocks.map { (c: cos($0.turn), s: sin($0.turn)) }

        func cast(_ start: SIMD3<Float>, _ way: SIMD3<Float>) -> Hit {
            var hit = Hit()
            if way.y < -1e-4 {
                let t = -start.y / way.y
                // The ground far away counts as horizon.
                if t < 25 { hit = Hit(distance: t, normal: SIMD3(0, 1, 0), albedo: floor, owner: 0) }
            } else if way.y > 1e-4, !place.isOutside {
                hit = Hit(distance: (place.height - start.y) / way.y, normal: SIMD3(0, -1, 0), albedo: SIMD3(0.8, 0.79, 0.76), owner: 1)
            }
            for (i, side) in walls.enumerated() {
                let towards = simd_dot(way, side.frame.out)
                guard towards < -1e-4 else { continue }
                let t = simd_dot(side.frame.origin - start, side.frame.out) / towards
                guard t > 0, t < hit.distance else { continue }
                let p = start + way * t, along = simd_dot(p - side.frame.origin, side.frame.right)
                guard abs(along) <= side.half, p.y <= place.height else { continue }
                let isHole = side.holes.contains { abs(along - $0.offset) < $0.width / 2 && p.y > $0.sill && p.y < $0.sill + $0.height }
                hit = Hit(distance: t, normal: side.frame.out, albedo: wall, owner: 2 + i, isHole: isHole)
            }
            for (i, block) in blocks.enumerated() {
                let (c, s) = turns[i], from = start - block.centre
                let a = SIMD3(from.x * c - from.z * s, from.y, from.x * s + from.z * c), d = SIMD3(way.x * c - way.z * s, way.y, way.x * s + way.z * c)
                let one = (-block.half - a) / d, two = (block.half - a) / d, near = simd_min(one, two), far = simd_max(one, two)
                let enter = max(near.x, near.y, near.z), leave = min(far.x, far.y, far.z)
                guard enter < leave, leave > 0, enter < hit.distance else { continue }
                if enter < 0 { return Hit(distance: 0, owner: -1) }
                var n = SIMD3<Float>.zero
                if enter == near.x { n.x = d.x > 0 ? -1 : 1 } else if enter == near.y { n.y = d.y > 0 ? -1 : 1 } else { n.z = d.z > 0 ? -1 : 1 }
                hit = Hit(distance: enter, normal: SIMD3(n.x * c + n.z * s, n.y, -n.x * s + n.z * c), albedo: block.albedo, owner: 8 + i)
            }
            return hit
        }

        let probes = Int(count.x) * Int(count.y) * Int(count.z)
        var hits = [UInt32](repeating: place.isOutside ? sky : black, count: probes * rays), buried = [Bool](repeating: false, count: probes)
        var patches: [Key: UInt32] = [:], sums: [(place: SIMD3<Float>, normal: SIMD3<Float>, albedo: SIMD3<Float>, count: Float)] = []
        func spot(_ p: Int) -> SIMD3<Float> {
            let x = Int(count.x), y = Int(count.y)
            return origin + SIMD3(Float(p % x), Float(p / x % y), Float(p / (x * y))) * spacing
        }
        for p in 0 ..< probes {
            let start = simd_min(spot(p), SIMD3(place.width / 2 - 0.02, .infinity, place.depth / 2 - 0.02))
            for (k, way) in directions.enumerated() {
                let hit = cast(start, way)
                if hit.owner < 0 { buried[p] = true; break }
                guard hit.distance < .infinity else { continue }
                // Behind a window lies a street that is brighter than any wall, and the window itself shines for it.
                if hit.isHole { hits[p * rays + k] = black; continue }
                let at = start + way * hit.distance, cells = (at / cell).rounded(.down), n = hit.normal
                let axis: Int8 = abs(n.x) > abs(n.y) && abs(n.x) > abs(n.z) ? 0 : abs(n.y) > abs(n.z) ? 1 : 2, isPositive = axis == 0 ? n.x > 0 : axis == 1 ? n.y > 0 : n.z > 0
                let key = Key(x: Int32(cells.x), y: Int32(cells.y), z: Int32(cells.z), side: isPositive ? axis + 3 : axis, owner: Int16(hit.owner))
                if let known = patches[key] {
                    sums[Int(known)].place += at
                    sums[Int(known)].normal += n
                    sums[Int(known)].count += 1
                    hits[p * rays + k] = known
                } else {
                    patches[key] = UInt32(sums.count)
                    hits[p * rays + k] = UInt32(sums.count)
                    sums.append((at, n, hit.albedo, 1))
                }
            }
        }
        // A probe inside a cupboard borrows from the nearest one that can see.
        let open = (0 ..< probes).filter { !buried[$0] }
        for p in 0 ..< probes where buried[p] {
            guard let friend = open.min(by: { simd_distance(spot($0), spot(p)) < simd_distance(spot($1), spot(p)) }) else { continue }
            for k in 0 ..< rays { hits[p * rays + k] = hits[friend * rays + k] }
        }
        if sums.isEmpty { sums.append((.zero, SIMD3(0, 1, 0), floor, 1)) }
        let surfels = sums.flatMap { sum -> [Float] in
            let at = sum.place / sum.count, n = simd_normalize(sum.normal)
            return [at.x, at.y, at.z, cell * cell, n.x, n.y, n.z, 0, sum.albedo.x, sum.albedo.y, sum.albedo.z, 0]
        }
        return Map(origin: origin, spacing: spacing, count: count, surfels: surfels, hits: hits)
    }
}
