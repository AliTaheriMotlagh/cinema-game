import Foundation
import simd

/// Where something small can lie on a set, on its floor and on its furniture, and whether a lens sees it there. Measured on the set itself, like the
/// ground for the feet, so it fits every set that somebody builds.
public struct Surfaces: Sendable {
    /// How high the set was looked at in one piece: 64 slices of this.
    private static let slice: Float = 0.03
    /// From the height of a low wall to what a hand still reaches, and how much air has to be over it.
    private static let hand: ClosedRange<Float> = 0.2 ... 1.2
    private static let air = 9
    /// Nothing stays on these.
    private static let soft: Set<String> = ["water", "curtains", "clothes", "hanging", "fire"]

    private let origin: SIMD2<Float>, cell: Float, width: Int, depth: Int
    /// In which slices there is something over each cell.
    private var solid: [UInt64]
    /// The highest free level place over each cell, or NaN.
    private var tops: [Float]

    /// - Parameters:
    ///   - middle: Round here somebody will look for a place, and up to `reach` metres away.
    public init(_ set: BuiltSet, struck: Set<String> = [], round middle: SIMD2<Float>, reach: Float = 4.5, cell: Float = 0.025) {
        (origin, self.cell) = (middle - reach, cell)
        let count = Int((2 * reach / cell).rounded(.up))
        (width, depth) = (count, count)
        solid = [UInt64](repeating: 0, count: count * count)
        tops = [Float](repeating: .nan, count: count * count)
        measure(set, struck: struck)
    }

    private mutating func measure(_ set: BuiltSet, struck: Set<String>) {
        let manifest = set.manifest, size = MemoryLayout<Carpentry.Vertex>.stride, indexStart = manifest.vertexCount * size
        let far = Float(width) * cell, low = SIMD3(origin.x, 0.02, origin.y), high = SIMD3(origin.x + far, Self.slice * 64, origin.y + far)
        var level: [(cell: Int, height: Float)] = []
        set.data.withUnsafeBytes { bytes in
            for instance in manifest.instances where !struck.contains(instance.item) && !Plan.airy.contains(instance.item) && !Plan.floors.contains(instance.item) && !Self.soft.contains(instance.item) {
                let mesh = manifest.meshes[instance.mesh], t = instance.transform
                let x = SIMD3(t[0], t[1], t[2]), y = SIMD3(t[4], t[5], t[6]), z = SIMD3(t[8], t[9], t[10]), foot = SIMD3(t[12], t[13], t[14])
                func corner(_ n: Int) -> SIMD3<Float> {
                    let i = bytes.loadUnaligned(fromByteOffset: indexStart + (mesh.indexStart + n) * 4, as: UInt32.self), at = (mesh.vertexStart + Int(i)) * size
                    let px = bytes.loadUnaligned(fromByteOffset: at, as: Float.self), py = bytes.loadUnaligned(fromByteOffset: at + 4, as: Float.self), pz = bytes.loadUnaligned(fromByteOffset: at + 8, as: Float.self)
                    return x * px + y * py + z * pz + foot
                }
                for n in stride(from: 0, to: mesh.indexCount - 2, by: 3) {
                    let a = corner(n), b = corner(n + 1), c = corner(n + 2), least = simd_min(a, simd_min(b, c)), most = simd_max(a, simd_max(b, c))
                    if any(most .< low) || any(least .> high) { continue }
                    let isLevel = most.y - least.y < 0.004 && Self.hand.contains(most.y)
                    fill(a, b, c) { i, height in
                        solid[i] |= 1 << UInt64(min(63, max(0, height / Self.slice)))
                        if isLevel { level.append((i, height)) }
                    }
                }
            }
        }
        for (i, height) in level {
            // The slice in which it lies itself is full, and the ones over it have to be empty.
            let over = Int(height / Self.slice) + 1, mask = ((UInt64(1) << UInt64(Self.air)) - 1) << UInt64(over)
            if solid[i] & mask == 0, !(tops[i] > height) { tops[i] = height }
        }
    }

    /// Calls for every cell under a piece of a surface, with the height there. Upright pieces cover the cells on which they stand.
    private func fill(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ mark: (Int, Float) -> Void) {
        let longest = max(simd_distance(a, b), simd_distance(b, c), simd_distance(c, a)), steps = min(max(Int((longest / cell * 1.6).rounded(.up)), 1), 1200)
        let u = (b - a) / Float(steps), v = (c - a) / Float(steps)
        for i in 0 ... steps {
            for k in 0 ... steps - i {
                let p = a + u * Float(i) + v * Float(k), x = Int(((p.x - origin.x) / cell).rounded(.down)), z = Int(((p.z - origin.y) / cell).rounded(.down))
                if x >= 0, z >= 0, x < width, z < depth, p.y >= 0.02, p.y < Self.slice * 64 { mark(z * width + x, p.y) }
            }
        }
    }

    private func index(_ p: SIMD2<Float>) -> Int? {
        let q = (p - origin) / cell, x = Int(q.x.rounded(.down)), z = Int(q.y.rounded(.down))
        return x >= 0 && z >= 0 && x < width && z < depth ? z * width + x : nil
    }

    /// The height of the free level place over this point, and nil where there is none.
    public func height(at p: SIMD2<Float>) -> Float? { index(p).flatMap { tops[$0].isNaN ? nil : tops[$0] } }

    /// Something of this size lies there without hanging over an edge, and touches nothing.
    public func holds(_ p: SIMD2<Float>, radius: Float, height: Float) -> Bool {
        let rings = max(1, Int((radius / cell).rounded(.up)))
        for ring in 0 ... rings {
            let far = radius * Float(ring) / Float(rings), count = ring == 0 ? 1 : max(8, Int((far * 2 * .pi / cell).rounded(.up)))
            for step in 0 ..< count {
                let angle = Float(step) / Float(count) * 2 * .pi
                guard let there = self.height(at: p + SIMD2(sin(angle), cos(angle)) * far), abs(there - height) < 0.007 else { return false }
            }
        }
        return true
    }

    /// Nothing of the set is over this place on the floor, up to the height of something small.
    public func isOpen(_ p: SIMD2<Float>, radius: Float, over floor: Float) -> Bool {
        let from = max(0, Int(floor / Self.slice) + 1), mask = ((UInt64(1) << UInt64(Self.air)) - 1) << UInt64(from), rings = max(1, Int((radius / cell).rounded(.up)))
        for ring in 0 ... rings {
            let far = radius * Float(ring) / Float(rings), count = ring == 0 ? 1 : max(8, Int((far * 2 * .pi / cell).rounded(.up)))
            for step in 0 ..< count {
                let angle = Float(step) / Float(count) * 2 * .pi
                guard let i = index(p + SIMD2(sin(angle), cos(angle)) * far), solid[i] & mask == 0 else { return false }
            }
        }
        return true
    }

    /// Nothing of the set stands between a lens and a place.
    public func sees(_ place: SIMD3<Float>, from lens: SIMD3<Float>) -> Bool {
        let gap = place - lens, far = simd_length(gap)
        guard far > 0.4 else { return true }
        let way = gap / far
        var along: Float = 0.25
        while along < far - 0.09 {
            let p = lens + way * along
            if p.y < Self.slice * 64, let i = index(SIMD2(p.x, p.z)), solid[i] >> UInt64(max(0, p.y / Self.slice)) & 1 == 1 { return false }
            along += cell * 0.8
        }
        return true
    }

    /// Every place on a piece of furniture where something of this size could lie, a step apart from each other.
    public func places(radius: Float, step: Float = 0.1) -> [SIMD3<Float>] {
        var out: [SIMD3<Float>] = []
        let far = Float(width) * cell
        var z = step / 2
        while z < far {
            var x = step / 2
            while x < far {
                let p = origin + SIMD2(x, z)
                if let height = height(at: p), holds(p, radius: radius, height: height) { out.append(SIMD3(p.x, height, p.y)) }
                x += step
            }
            z += step
        }
        return out
    }
}
