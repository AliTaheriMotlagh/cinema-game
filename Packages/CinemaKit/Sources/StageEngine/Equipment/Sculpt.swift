import simd
import StageShared

/// One part of a piece of equipment in the making: solids, sorted by what they are made of. Metres everywhere.
struct Sculpt {
    typealias Finish = GearPart.Finish

    private(set) var solids: [Finish: MeshBuilder] = [:]
    /// Everything that follows is built in this place and at this angle.
    var place = matrix_identity_float4x4

    private(set) var low = SIMD3<Float>(repeating: .infinity)
    private(set) var high = SIMD3<Float>(repeating: -.infinity)

    /// Builds something somewhere else, or at an angle, and comes back.
    mutating func at(_ position: SIMD3<Float>, turned angle: Float = 0, about axis: SIMD3<Float> = SIMD3(0, 1, 0), _ build: (inout Sculpt) -> Void) {
        let before = place
        place *= simd_float4x4(position: position, rotation: simd_quatf(angle: angle, axis: simd_normalize(axis)))
        build(&self)
        place = before
    }

    private mutating func add(_ finish: Finish, _ corners: [(p: SIMD3<Float>, n: SIMD3<Float>)], _ faces: [UInt32], uv: [SIMD2<Float>]? = nil) {
        let turn = simd_float3x3(SIMD3(place.columns.0.x, place.columns.0.y, place.columns.0.z), SIMD3(place.columns.1.x, place.columns.1.y, place.columns.1.z), SIMD3(place.columns.2.x, place.columns.2.y, place.columns.2.z))
        let moved = corners.map { c -> (p: SIMD3<Float>, n: SIMD3<Float>) in
            let q = place * SIMD4(c.p, 1)
            return (SIMD3(q.x, q.y, q.z), simd_normalize(turn * c.n))
        }
        for c in moved { low = simd_min(low, c.p); high = simd_max(high, c.p) }
        solids[finish, default: MeshBuilder()].add(moved, faces, uv: uv)
    }

    /// Flat shapes that somebody else has cut out.
    mutating func lay(_ finish: Finish, _ corners: [(p: SIMD3<Float>, n: SIMD3<Float>)], _ faces: [UInt32]) { if !faces.isEmpty { add(finish, corners, faces) } }

    /// A box with its edges broken, the way everything is that people carry about.
    mutating func block(_ finish: Finish, _ centre: SIMD3<Float>, _ size: SIMD3<Float>, round: Float = 0.004) {
        let h = simd_abs(size) / 2, r = min(round, h.min() * 0.98)
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        let axes: [SIMD3<Float>] = [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)]
        /// The corner of the face that looks along one axis.
        func corner(_ sign: SIMD3<Float>, facing axis: Int) -> UInt32 {
            var p = (h - r) * sign
            p[axis] = h[axis] * sign[axis]
            corners.append((centre + p, axes[axis] * sign[axis]))
            return UInt32(corners.count - 1)
        }
        func side(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) {
            let p = [a, b, c, d].map { corners[Int($0)] }
            // Whichever way round looks outward.
            let out = simd_dot(simd_cross(p[1].p - p[0].p, p[2].p - p[0].p), p[0].n + p[2].n) >= 0
            faces += out ? [a, b, c, a, c, d] : [a, c, b, a, d, c]
        }
        for axis in 0 ..< 3 {
            let u = (axis + 1) % 3, v = (axis + 2) % 3
            for s in [Float(-1), 1] {
                func at(_ x: Float, _ y: Float) -> UInt32 { var k = SIMD3<Float>(repeating: 1); k[axis] = s; k[u] = x; k[v] = y; return corner(k, facing: axis) }
                side(at(-1, -1), at(1, -1), at(1, 1), at(-1, 1))
            }
            // Four bevels run along this axis. Each takes its light from the two faces it joins, so it looks rounded.
            for su in [Float(-1), 1] {
                for sv in [Float(-1), 1] {
                    func at(_ along: Float, _ facing: Int) -> UInt32 { var k = SIMD3<Float>(repeating: 1); k[axis] = along; k[u] = su; k[v] = sv; return corner(k, facing: facing) }
                    side(at(-1, u), at(1, u), at(1, v), at(-1, v))
                }
            }
        }
        for sx in [Float(-1), 1] {
            for sy in [Float(-1), 1] {
                for sz in [Float(-1), 1] {
                    let k = SIMD3(sx, sy, sz), a = corner(k, facing: 0), b = corner(k, facing: 1), c = corner(k, facing: 2)
                    let out = simd_dot(simd_cross(corners[Int(b)].p - corners[Int(a)].p, corners[Int(c)].p - corners[Int(a)].p), k) >= 0
                    faces += out ? [a, b, c] : [a, c, b]
                }
            }
        }
        guard finish == .screen || finish == .readout else { return add(finish, corners, faces) }
        // A picture fills the face of the screen, whichever way that looks. A low display has room only for the figures at the top.
        let (u, v) = h.x < h.z && h.x < h.y ? (2, 1) : h.y < h.z ? (0, 2) : (0, 1)
        let tall = finish == .readout ? min(max(h[v] / h[u], 0.5), 1) : 1
        add(finish, corners, faces, uv: corners.map { c in
            let q = (c.p - centre) / (2 * h) + 0.5
            return SIMD2(q[u], (v == 2 ? q[v] : 1 - q[v]) * tall)
        })
    }

    /// A filled bag: square from above, thin at the seam, thick in the middle.
    mutating func cushion(_ finish: Finish, _ centre: SIMD3<Float>, _ size: SIMD3<Float>, seam: Finish? = nil) {
        let n = 20, h = size / 2
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        func surface(_ a: Float, _ b: Float, _ side: Float) -> SIMD3<Float> {
            // The outline is a square with its corners pulled in a little; sand settles, so the top is flatter than a ball.
            let pull = 1 - 0.07 * a * a * b * b, rise = pow(max((1 - pow(abs(a), 3.2)) * (1 - pow(abs(b), 3.2)), 0), 0.55)
            return centre + SIMD3(a * h.x * pull, side * h.y * rise, b * h.z * pull)
        }
        for side in [Float(1), -1] {
            let base = UInt32(corners.count)
            for i in 0 ... n {
                for j in 0 ... n {
                    let a = Float(i) / Float(n) * 2 - 1, b = Float(j) / Float(n) * 2 - 1, e: Float = 0.04
                    let da = surface(min(a + e, 1), b, side) - surface(max(a - e, -1), b, side), db = surface(a, min(b + e, 1), side) - surface(a, max(b - e, -1), side)
                    let c = simd_cross(db, da) * side
                    corners.append((surface(a, b, side), simd_length(c) > 1e-9 ? simd_normalize(c) : SIMD3(0, side, 0)))
                }
            }
            let row = UInt32(n + 1)
            for i in 0 ..< UInt32(n) { for j in 0 ..< UInt32(n) { let k = base + i * row + j; faces += side > 0 ? [k, k + 1, k + row + 1, k, k + row + 1, k + row] : [k, k + row + 1, k + 1, k, k + row, k + row + 1] } }
        }
        add(finish, corners, faces)
        guard let seam else { return }
        let edge = [(-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1)].map { surface(Float($0.0), Float($0.1), 1) }
        pipe(seam, edge, size.y * 0.035, sides: 8, isSmooth: false)
    }

    /// Something turned on a lathe: how far along the axis, and how thick there. Shallow bends come out smooth, sharp ones stay sharp.
    mutating func turned(_ finish: Finish, from start: SIMD3<Float>, along axis: SIMD3<Float>, _ profile: [(Float, Float)], sides: Int = 28) {
        guard profile.count > 1 else { return }
        let z = simd_normalize(axis), helper: SIMD3<Float> = abs(z.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let x = simd_normalize(simd_cross(helper, z)), y = simd_cross(z, x)
        // The normal of each stretch, as a share along the axis and a share outward.
        let slopes = zip(profile, profile.dropFirst()).map { a, b -> SIMD2<Float> in
            let d = SIMD2(b.0 - a.0, b.1 - a.1), n = SIMD2(-d.y, d.x), length = simd_length(n)
            return length > 1e-7 ? n / length : SIMD2(0, 1)
        }
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        for i in slopes.indices {
            func normal(_ other: Int) -> SIMD2<Float> {
                guard slopes.indices.contains(other), simd_dot(slopes[i], slopes[other]) > 0.76 else { return slopes[i] }
                return simd_normalize(slopes[i] + slopes[other])
            }
            let ends = [(profile[i], normal(i - 1)), (profile[i + 1], normal(i + 1))], base = UInt32(corners.count)
            for s in 0 ... sides {
                let a = Float(s) / Float(sides) * 2 * .pi, out = x * cos(a) + y * sin(a)
                for (point, n) in ends { corners.append((start + z * point.0 + out * point.1, z * n.x + out * n.y)) }
            }
            for s in 0 ..< UInt32(sides) {
                let k = base + s * 2
                faces += [k, k + 2, k + 3, k, k + 3, k + 1]
            }
        }
        add(finish, corners, faces)
    }

    /// A round bar with its ends closed and their edges broken.
    mutating func bar(_ finish: Finish, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ radius: Float, sides: Int = 18) {
        let length = simd_length(b - a), r = min(radius * 0.18, length * 0.2)
        turned(finish, from: a, along: b - a, [(0, 0), (0, radius - r), (r, radius), (length - r, radius), (length, radius - r), (length, 0)], sides: sides)
    }

    /// A pipe that bends through some points: cables, yokes, tubes, springs.
    mutating func pipe(_ finish: Finish, _ points: [SIMD3<Float>], _ radius: Float, sides: Int = 10, isSmooth: Bool = true) {
        guard points.count > 1 else { return }
        var path = points
        if isSmooth, points.count > 2 {
            path = []
            for i in 0 ..< points.count - 1 {
                let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
                for k in 0 ..< 6 {
                    let t = Float(k) / 6
                    // One step at a time: older compilers lose their way in a longer sum.
                    var point: SIMD3<Float> = 3 * (p1 - p2)
                    point = (point + p3 - p0) * t
                    point += 2 * p0 - 5 * p1
                    point = (point + 4 * p2 - p3) * t
                    point = (point + p2 - p0) * t
                    path.append(point / 2 + p1)
                }
            }
            path.append(points[points.count - 1])
        }
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        var x = SIMD3<Float>.zero
        for i in path.indices {
            let ahead = path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)], z = simd_length(ahead) > 1e-7 ? simd_normalize(ahead) : SIMD3(0, 0, 1)
            if i == 0 { let helper: SIMD3<Float> = abs(z.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0); x = simd_normalize(simd_cross(helper, z)) } else { x = simd_normalize(x - z * simd_dot(x, z)) }
            let y = simd_cross(z, x)
            for s in 0 ... sides {
                let a = Float(s) / Float(sides) * 2 * .pi, n = x * cos(a) + y * sin(a)
                corners.append((path[i] + n * radius, n))
            }
        }
        let row = UInt32(sides + 1)
        for i in 0 ..< UInt32(path.count - 1) {
            for s in 0 ..< UInt32(sides) {
                let k = i * row + s
                faces += [k, k + 1, k + row + 1, k, k + row + 1, k + row]
            }
        }
        // The ends are closed.
        for (i, sign) in [(0, Float(-1)), (path.count - 1, 1)] {
            let next = path[min(i + 1, path.count - 1)] - path[max(i - 1, 0)], n = simd_normalize(next) * sign, base = UInt32(corners.count), from = i * (sides + 1)
            corners.append((path[i], n))
            for s in 0 ... sides { corners.append((corners[from + s].p, n)) }
            for s in 1 ... UInt32(sides) { faces += sign > 0 ? [base, base + s, base + s + 1] : [base, base + s + 1, base + s] }
        }
        add(finish, corners, faces)
    }

    /// A ring of round stuff.
    mutating func ring(_ finish: Finish, _ centre: SIMD3<Float>, axis: SIMD3<Float>, _ radius: Float, _ thick: Float, sides: Int = 36) {
        let z = simd_normalize(axis), helper: SIMD3<Float> = abs(z.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let x = simd_normalize(simd_cross(helper, z)), y = simd_cross(z, x)
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        for i in 0 ... sides {
            let a = Float(i) / Float(sides) * 2 * .pi, out = x * cos(a) + y * sin(a)
            for k in 0 ... 10 {
                let b = Float(k) / 10 * 2 * .pi, n = out * cos(b) + z * sin(b)
                corners.append((centre + out * radius + n * thick, n))
            }
        }
        for i in 0 ..< UInt32(sides) { for k in 0 ..< UInt32(10) { let q = i * 11 + k; faces += [q, q + 11, q + 12, q, q + 12, q + 1] } }
        add(finish, corners, faces)
    }

    /// A toothed ring, as on a lens or a follow focus.
    mutating func cog(_ finish: Finish, _ centre: SIMD3<Float>, axis: SIMD3<Float>, _ radius: Float, _ width: Float, teeth: Int = 72) {
        let z = simd_normalize(axis), helper: SIMD3<Float> = abs(z.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let x = simd_normalize(simd_cross(helper, z)), y = simd_cross(z, x), deep = radius * 2 * .pi / Float(teeth) * 0.55
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        func out(_ a: Float) -> SIMD3<Float> { x * cos(a) + y * sin(a) }
        let step = 2 * Float.pi / Float(teeth)
        let shape: [(Float, Float)] = [(0, -deep), (0.22, 0), (0.5, 0), (0.72, -deep), (1, -deep)]
        for t in 0 ..< teeth {
            for (a, b) in zip(shape, shape.dropFirst()) {
                let pa = out((Float(t) + a.0) * step) * (radius + a.1), pb = out((Float(t) + b.0) * step) * (radius + b.1)
                let n = simd_normalize(simd_cross(pb - pa, z)), base = UInt32(corners.count)
                for p in [pa, pb] { for s in [Float(-0.5), 0.5] { corners.append((centre + p + z * width * s, n)) } }
                faces += [base, base + 2, base + 3, base, base + 3, base + 1]
                for s in [Float(-0.5), 0.5] {
                    let k = UInt32(corners.count), inner = radius - deep * 2.4
                    for p in [pa, pb, simd_normalize(pb) * inner, simd_normalize(pa) * inner] { corners.append((centre + p + z * width * s, z * (s > 0 ? 1 : -1))) }
                    faces += s > 0 ? [k, k + 1, k + 2, k, k + 2, k + 3] : [k, k + 2, k + 1, k, k + 3, k + 2]
                }
            }
        }
        add(finish, corners, faces)
    }

    /// A flat outline with a thickness, standing in the plane of two directions. The outline has to be convex.
    mutating func slab(_ finish: Finish, _ outline: [SIMD2<Float>], thick: Float, at centre: SIMD3<Float> = .zero, right: SIMD3<Float> = SIMD3(1, 0, 0), up: SIMD3<Float> = SIMD3(0, 1, 0)) {
        let u = simd_normalize(right), v = simd_normalize(up), n = simd_normalize(simd_cross(u, v)) * thick / 2, middle = outline.reduce(.zero, +) / Float(outline.count)
        func point(_ p: SIMD2<Float>) -> SIMD3<Float> { centre + u * p.x + v * p.y }
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        for s in [Float(1), -1] {
            let base = UInt32(corners.count)
            corners.append((point(middle) + n * s, n * s))
            for p in outline { corners.append((point(p) + n * s, n * s)) }
            for i in 0 ..< UInt32(outline.count) {
                let a = base + 1 + i, b = base + 1 + (i + 1) % UInt32(outline.count)
                faces += s > 0 ? [base, a, b] : [base, b, a]
            }
        }
        for i in outline.indices {
            let a = point(outline[i]), b = point(outline[(i + 1) % outline.count]), out = simd_normalize(simd_cross(b - a, n)), base = UInt32(corners.count)
            corners += [(a - n, out), (b - n, out), (b + n, out), (a + n, out)]
            faces += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        guard finish == .face else { return add(finish, corners, faces) }
        // Light spreads over the whole face, from its middle.
        let low = outline.reduce(outline[0], simd_min), high = outline.reduce(outline[0], simd_max)
        add(finish, corners, faces, uv: corners.map { c in (SIMD2(simd_dot(c.p - centre, u), simd_dot(c.p - centre, v)) - low) / (high - low) })
    }

    /// Cloth, paper or a sheet of anything thin, seen from both sides.
    mutating func sheet(_ finish: Finish, _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>) {
        let n = simd_normalize(simd_cross(b - a, d - a))
        add(finish, [(a, n), (b, n), (c, n), (d, n), (a, -n), (b, -n), (c, -n), (d, -n)], [0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6])
    }

    mutating func ball(_ finish: Finish, _ centre: SIMD3<Float>, _ radius: Float, squash: SIMD3<Float> = .one) {
        let rings = 14, sides = 24
        var corners: [(p: SIMD3<Float>, n: SIMD3<Float>)] = [], faces: [UInt32] = []
        for r in 0 ... rings {
            let phi = Float(r) / Float(rings) * .pi
            for s in 0 ... sides {
                let theta = Float(s) / Float(sides) * 2 * .pi, n = SIMD3<Float>(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
                corners.append((centre + n * radius * squash, simd_normalize(n / squash)))
            }
        }
        let row = UInt32(sides + 1)
        for r in 0 ..< UInt32(rings) { for s in 0 ..< UInt32(sides) { let k = r * row + s; faces += [k, k + 1, k + row + 1, k, k + row + 1, k + row] } }
        add(finish, corners, faces)
    }

    // MARK: Small things that turn up everywhere

    /// A knob to turn by hand.
    mutating func knob(_ finish: Finish, _ base: SIMD3<Float>, axis: SIMD3<Float>, _ radius: Float, _ height: Float) {
        turned(finish, from: base, along: axis, [(0, 0), (0, radius * 0.62), (height * 0.3, radius * 0.62), (height * 0.3, radius), (height * 0.94, radius), (height, radius * 0.9), (height, 0)], sides: 14)
    }

    /// Cooling slots cut into a side.
    mutating func vents(_ centre: SIMD3<Float>, along: SIMD3<Float>, across: SIMD3<Float>, count: Int, length: Float, gap: Float) {
        for i in 0 ..< count {
            let p = centre + across * (Float(i) - Float(count - 1) / 2) * gap
            block(.black, p, simd_abs(along) * length + simd_abs(across) * gap * 0.45 + SIMD3(repeating: 0.0025), round: 0.001)
        }
    }

    /// A frame of tube round an opening, in the plane that looks along −Z.
    mutating func frame(_ finish: Finish, _ centre: SIMD3<Float>, _ size: SIMD2<Float>, _ radius: Float) {
        let x = size.x / 2, y = size.y / 2, c = [SIMD3(-x, -y, 0), SIMD3(x, -y, 0), SIMD3(x, y, 0), SIMD3(-x, y, 0)].map { centre + $0 }
        for i in 0 ..< 4 { bar(finish, c[i], c[(i + 1) % 4], radius, sides: 10) }
    }
}

extension MeshBuilder {
    mutating func add(_ corners: [(p: SIMD3<Float>, n: SIMD3<Float>)], _ faces: [UInt32], uv: [SIMD2<Float>]? = nil) {
        let base = UInt32(vertices.count)
        for (i, c) in corners.enumerated() {
            let helper: SIMD3<Float> = abs(c.n.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0), t = simd_normalize(simd_cross(helper, c.n))
            let at = uv?[i] ?? SIMD2(simd_dot(c.p, t), simd_dot(c.p, simd_cross(c.n, t))) * 4
            append(StageVertex(px: c.p.x, py: c.p.y, pz: c.p.z, normal: Self.pack(c.n), tangent: Self.pack(t), u: at.x, v: at.y))
        }
        append(faces.map { $0 + base })
    }
}
