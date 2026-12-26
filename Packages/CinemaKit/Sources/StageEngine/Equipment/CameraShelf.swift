import simd

// The camera department's shelves. Lenses look along −Z, and the mount of a camera is at the origin.

extension EquipmentModel {
    static let cameraShelf: [(item: String, models: [String])] = [
        ("camera", ["s35", "lf", "hybrid", "fast"]),
        ("lens", ["prime", "vintage", "anamorphic", "zoom", "macro"]),
        ("mattebox", ["clip", "studio"]),
        ("tripod", ["tall", "baby", "hihat"]),
        ("slate", ["clapper", "timecode"]),
        ("monitor", ["onboard", "director"]),
    ]
}

extension Bench {
    mutating func camera(_ item: String, _ model: String) -> Bool {
        switch item {
        case "camera": cinemaCamera(model)
        case "lens": lens(model)
        case "mattebox": matteBox(model)
        case "tripod": tripod(model)
        case "slate": slate(model)
        case "monitor": monitor(model)
        default: return false
        }
        return true
    }

    // MARK: Bodies

    private mutating func cinemaCamera(_ model: String) {
        let size: SIMD3<Float> = switch model { case "lf": v(0.165, 0.185, 0.3); case "hybrid": v(0.13, 0.085, 0.05); case "fast": v(0.14, 0.14, 0.24); default: v(0.125, 0.135, 0.19) }
        let w = size.x, h = size.y, l = size.z, isSmall = model == "hybrid", floor = -h / 2
        part("plate", out: v(0, -0.15, 0)) { s in
            s.block(.metal, v(0, floor - 0.011, l * 0.5), v(isSmall ? 0.07 : 0.1, 0.02, max(l * 0.8, 0.12)))
            s.block(.metal, v(0, floor - 0.029, l * 0.4), v(0.085, 0.014, max(l * 1.3, 0.2)), round: 0.003)
            for x in [Float(-0.03), 0.03] { s.bar(.steel, v(x, floor - 0.012, l * 0.5), v(x, floor - 0.012, -0.24), 0.0075) }
            s.knob(.red, v(0.05, floor - 0.011, l * 0.5), axis: v(1, 0, 0), 0.009, 0.016)
        }
        part("body", out: .zero, anchor: v(w * 0.35, h * 0.3, l * 0.6)) { s in
            if isSmall {
                s.block(.paint, v(0, 0, 0.012), v(w, h * 0.92, 0.04), round: 0.012)
                s.block(.rubber, v(w * 0.42, -0.004, 0), v(0.036, h * 0.86, 0.064), round: 0.014)
                s.block(.paint, v(0, h * 0.52, 0.018), v(0.05, 0.024, 0.044), round: 0.009)
                s.knob(.steel, v(w * 0.28, h * 0.45, 0.014), axis: v(0, 1, 0), 0.011, 0.009)
                s.knob(.red, v(w * 0.42, h * 0.43, -0.012), axis: v(0, 1, 0.2), 0.006, 0.005)
                s.block(.screen, v(-0.012, -0.004, 0.034), v(0.075, 0.052, 0.004), round: 0.002)
                // The cage that gives it somewhere to screw things on.
                for (c, q) in [(v(0, h * 0.72, 0.015), v(w + 0.034, 0.009, 0.032)), (v(0, -h * 0.55, 0.015), v(w + 0.034, 0.009, 0.044)), (v(-w * 0.56, h * 0.08, 0.015), v(0.009, h * 1.28, 0.026)), (v(w * 0.67, h * 0.08, 0.02), v(0.009, h * 1.28, 0.022))] { s.block(.grey, c, q) }
                for i in 0 ..< 6 { s.turned(.black, from: v(-0.055 + 0.022 * Float(i), h * 0.72 + 0.0046, 0.015), along: v(0, 1, 0), [(0, 0), (0, 0.0035), (0.0006, 0.0035), (0.0006, 0)], sides: 12) }
            } else {
                s.block(.paint, v(0, 0, l / 2 + 0.006), size, round: 0.009)
                s.block(.grey, v(0, 0, 0.01), v(w * 0.86, h * 0.84, 0.022), round: 0.008)
                // The assistant's side: a small screen, a ring of keys, the button that rolls.
                s.block(.readout, v(-w / 2 - 0.001, h * 0.2, l * 0.42), v(0.004, h * 0.26, l * 0.36), round: 0.002)
                for i in 0 ..< 6 { s.block(.rubber, v(-w / 2 - 0.001, h * (i < 3 ? -0.04 : -0.17), l * (0.29 + 0.13 * Float(i % 3))), v(0.005, 0.011, 0.015), round: 0.002) }
                s.knob(.red, v(-w / 2, -h * 0.1, l * 0.76), axis: v(-1, 0, 0), 0.009, 0.006)
                s.vents(v(w / 2, 0, l * 0.62), along: v(0, 1, 0), across: v(0, 0, 1), count: model == "fast" ? 13 : 8, length: h * 0.6, gap: 0.011)
                s.vents(v(0, h / 2, l * 0.7), along: v(1, 0, 0), across: v(0, 0, 1), count: model == "fast" ? 9 : 5, length: w * 0.6, gap: 0.011)
                for y in [Float(-0.3), -0.1, 0.1] { s.turned(.steel, from: v(w / 2, h * y, l * 0.2), along: v(1, 0, 0), [(0, 0), (0, 0.007), (0.006, 0.007), (0.006, 0.0045), (0.002, 0.0045), (0.002, 0)], sides: 14) }
            }
        }
        part("mount", out: v(0, 0, -0.07), anchor: v(0.03, 0.03, -0.006)) { s in
            s.turned(.steel, from: v(0, 0, 0.004), along: v(0, 0, -1), [(0, 0.026), (0, 0.037), (0.004, 0.037), (0.004, 0.041), (0.013, 0.041), (0.013, 0.031), (0.004, 0.031), (0.004, 0.026)], sides: 36)
            for i in 0 ..< 4 { s.at(v(0, 0, -0.005), turned: Float(i) * .pi / 2 + 0.78, about: v(0, 0, 1)) { $0.block(.steel, v(0, 0.044, 0), v(0.014, 0.012, 0.008), round: 0.002) } }
            // The sensor, at the bottom of the hole.
            s.block(.black, v(0, 0, 0.004), v(0.05, 0.05, 0.002), round: 0.001)
            s.block(.lens, v(0, 0, 0.0015), model == "lf" ? v(0.037, 0.0255, 0.002) : v(0.028, 0.0185, 0.002), round: 0.0004)
        }
        part("media", out: v(0.13, 0.02, 0.03)) { s in
            let z = isSmall ? 0.022 : l * 0.86
            s.block(.grey, v(w / 2 + (isSmall ? 0.012 : 0.002), -h * 0.18, z), v(0.007, 0.042, 0.03), round: 0.002)
            s.block(.blue, v(w / 2 + (isSmall ? 0.018 : 0.008), -h * 0.18, z), v(0.012, 0.03, 0.021), round: 0.002)
        }
        part("battery", out: v(0, 0, 0.17)) { s in
            let z = isSmall ? 0.13 : l + 0.016, y: Float = isSmall ? -0.02 : 0
            if isSmall { for x in [Float(-0.03), 0.03] { s.bar(.steel, v(x, floor - 0.012, 0.05), v(x, floor - 0.012, 0.15), 0.0075) } }
            s.block(.black, v(0, y, z), v(0.09, 0.12, 0.014), round: 0.003)
            s.block(.grey, v(0, y, z + 0.036), v(0.098, 0.136, 0.054), round: 0.008)
            s.block(.black, v(0, y + 0.03, z + 0.064), v(0.07, 0.04, 0.002), round: 0.001)
            for i in 0 ..< 4 { s.ball(i < 3 ? .green : .red, v(-0.021 + 0.014 * Float(i), y - 0.02, z + 0.063), 0.0028) }
        }
        part("handle", out: v(0, 0.13, 0)) { s in
            let y = h / 2 + (isSmall ? 0.032 : 0.006), a = isSmall ? Float(-0.03) : l * 0.1, b = isSmall ? Float(0.11) : l * 0.92
            s.block(.grey, v(0, y + 0.003, (a + b) / 2), v(0.026, 0.008, (b - a) * 0.9), round: 0.002)
            s.block(.grey, v(0, y + 0.022, b - 0.018), v(0.018, 0.036, 0.018))
            s.bar(.rubber, v(0, y + 0.046, a - 0.012), v(0, y + 0.046, b), 0.0125)
            s.block(.grey, v(0, y + 0.022, a + 0.014), v(0.018, 0.036, 0.018))
            for i in 0 ..< 5 { s.turned(.black, from: v(0.0131, y + 0.003, a + (b - a) * (0.2 + 0.15 * Float(i))), along: v(1, 0, 0), [(0, 0), (0, 0.0028), (0.0004, 0.0028), (0.0004, 0)], sides: 10) }
        }
        part("lens", out: v(0, 0, -0.17), anchor: v(0.03, 0.04, -0.09)) { s in s.primeLens(length: isSmall ? 0.1 : 0.115, radius: isSmall ? 0.036 : 0.043) }
        part("follow", out: v(0.15, -0.04, -0.13), anchor: v(0.1, -0.02, -0.075)) { s in
            s.block(.grey, v(0.03, floor + 0.012, -0.075), v(0.03, 0.05, 0.026))
            s.block(.grey, v(0.058, -0.02, -0.075), v(0.044, 0.04, 0.02))
            s.cog(.paint, v(0.055, -0.004, -0.066), axis: v(0, 0, 1), 0.0165, 0.012, teeth: 34)
            s.turned(.steel, from: v(0.08, -0.02, -0.075), along: v(1, 0, 0), [(0, 0.007), (0.012, 0.007), (0.012, 0.028), (0.03, 0.03), (0.031, 0.028), (0.031, 0)], sides: 32)
            s.turned(.white, from: v(0.0905, -0.02, -0.075), along: v(1, 0, 0), [(0, 0.012), (0, 0.036), (0.0014, 0.036), (0.0014, 0.012)], sides: 36)
        }
        part("matte", out: v(0, 0, -0.34), anchor: v(0.07, 0.07, -0.19)) { s in s.hood(at: isSmall ? -0.112 : -0.128, wide: isSmall ? 0.15 : 0.18, high: isSmall ? 0.11 : 0.13, deep: 0.075, hasTrays: true) }
        part("finder", out: v(-0.15, 0.05, 0.05)) { s in
            let x = -w / 2 - 0.045, y = h / 2 - 0.006, z = isSmall ? Float(0.03) : 0.06
            s.bar(.steel, v(-w * 0.2, h / 2 + 0.014, z - 0.03), v(x, h / 2 + 0.014, z - 0.03), 0.006)
            s.block(.grey, v(x, y + 0.012, z - 0.03), v(0.022, 0.03, 0.022))
            s.turned(.paint, from: v(x, y - 0.018, z - 0.055), along: v(0, 0, 1), [(0, 0), (0, 0.021), (0.07, 0.023), (0.078, 0.018), (0.1, 0.018), (0.1, 0)], sides: 26)
            s.turned(.rubber, from: v(x, y - 0.018, z + 0.043), along: v(0, 0, 1), [(0, 0.018), (0.012, 0.02), (0.03, 0.03), (0.032, 0.03), (0.014, 0.014), (0.004, 0.012)], sides: 26)
            s.pipe(.rubber, [v(x, y - 0.03, z - 0.05), v(x + 0.004, y - 0.07, z - 0.055), v(-w / 2 - 0.012, y - 0.085, z - 0.02), v(-w / 2, y - 0.08, z)], 0.0032)
        }
        part("monitor", out: v(-0.1, 0.17, -0.06)) { s in
            let top = h / 2 + (isSmall ? 0.1 : 0.075), x = -w / 2 - 0.02
            s.pipe(.steel, [v(-0.008, h / 2 + 0.05, -0.01), v(-0.05, top - 0.012, -0.03), v(x, top + 0.004, -0.02)], 0.006)
            s.at(v(x - 0.02, top + 0.045, -0.012), turned: -0.12, about: v(1, 0, 0)) { m in
                m.block(.paint, .zero, v(0.15, 0.095, 0.02), round: 0.005)
                m.block(.screen, v(0, 0.002, 0.0105), v(0.134, 0.076, 0.002), round: 0.001)
                m.sheet(.cloth, v(-0.074, 0.048, 0.01), v(0.074, 0.048, 0.01), v(0.08, 0.058, 0.07), v(-0.08, 0.058, 0.07))
                for q in [Float(-1), 1] { m.sheet(.cloth, v(0.074 * q, 0.048, 0.01), v(0.074 * q, -0.046, 0.01), v(0.08 * q, -0.02, 0.06), v(0.08 * q, 0.058, 0.07)) }
            }
        }
    }

    // MARK: Lenses

    private mutating func lens(_ model: String) {
        let length: Float, r: Float, blades: Int
        switch model {
        case "vintage": (length, r, blades) = (0.085, 0.036, 7)
        case "anamorphic": (length, r, blades) = (0.17, 0.056, 9)
        case "zoom": (length, r, blades) = (0.3, 0.062, 9)
        case "macro": (length, r, blades) = (0.15, 0.046, 11)
        default: (length, r, blades) = (0.12, 0.048, 11)
        }
        let isBrass = model == "vintage", skin: Sculpt.Finish = isBrass ? .metal : .paint
        part("mount", out: v(0, 0, 0.12)) { s in
            s.turned(.steel, from: v(0, 0, 0.016), along: v(0, 0, -1), [(0, 0.02), (0, 0.027), (0.01, 0.027), (0.01, 0.035), (0.017, 0.035), (0.017, 0.02)], sides: 40)
            for i in 0 ..< 4 { s.at(v(0, 0, 0.003), turned: Float(i) * .pi / 2, about: v(0, 0, 1)) { $0.block(.steel, v(0, 0.033, 0), v(0.012, 0.007, 0.003), round: 0.001) } }
        }
        part("rear", out: v(0, 0, 0.075)) { s in
            s.turned(.black, from: v(0, 0, -0.002), along: v(0, 0, -1), [(0, 0.017), (0, 0.022), (0.012, 0.022), (0.012, 0.017)], sides: 32)
            s.turned(.lens, from: v(0, 0, 0.004), along: v(0, 0, -1), [(0, 0), (0.0015, 0.008), (0.005, 0.017), (0.012, 0.017), (0.0145, 0.009), (0.016, 0)], sides: 32)
        }
        part("iris", out: v(0, 0.02, 0.032), anchor: v(r * 0.45, r * 0.45, -length * 0.42)) { s in
            let z = -length * 0.42, opening = r * 0.32, rim = r * 0.68
            s.turned(.steel, from: v(0, 0, z + 0.003), along: v(0, 0, -1), [(0, rim * 0.97), (0, rim * 1.08), (0.006, rim * 1.08), (0.006, rim * 0.97)], sides: 40)
            // Blades that lie over one another and leave a hole in the middle.
            for i in 0 ..< blades {
                let a = Float(i) / Float(blades) * 2 * .pi, step = 2 * Float.pi / Float(blades)
                func p(_ angle: Float, _ radius: Float) -> SIMD2<Float> { SIMD2(cos(angle), sin(angle)) * radius }
                let e = opening / cos(step / 2)
                s.slab(.grey, [p(a - step / 2, e), p(a + step / 2, e), p(a + step * 0.95, rim), p(a + step * 0.2, rim), p(a - step * 0.45, rim)], thick: 0.0006, at: v(0, 0, z + 0.0008 * Float(i % 3)))
            }
        }
        part("group", out: v(0, 0, -0.03), anchor: v(0, r * 0.55, -length * 0.62)) { s in
            for (z, q, thick) in [(length * 0.56, r * 0.55, Float(0.009)), (length * 0.7, r * 0.64, 0.012)] {
                s.turned(.brass, from: v(0, 0, -z), along: v(0, 0, -1), [(0, q), (0, q * 1.07), (thick, q * 1.07), (thick, q)], sides: 36)
                s.turned(.lens, from: v(0, 0, -z + 0.003), along: v(0, 0, -1), [(0, 0), (0.0015, q * 0.5), (0.004, q), (0.004 + thick * 0.6, q), (thick + 0.004, q * 0.5), (thick + 0.006, 0)], sides: 36)
            }
        }
        part("barrel", out: v(0, r * 3.1, 0), anchor: v(r * 0.7, r * 0.7, -length * 0.2)) { s in
            s.turned(skin, from: .zero, along: v(0, 0, -1), [(0, 0.03), (0.003, r * 0.76), (length * 0.3, r * 0.8), (length * 0.32, r * 0.93), (length * 0.93, r * 0.97), (length * 0.93, r * 0.78), (0.006, r * 0.7)], sides: 48)
            s.turned(.white, from: v(0, 0, -length * 0.345), along: v(0, 0, -1), [(0, r * 0.94), (0, r * 0.955), (0.0012, r * 0.955), (0.0012, r * 0.94)], sides: 48)
            for i in 0 ..< 18 { s.at(v(0, 0, -length * 0.25), turned: Float(i) * 0.16 - 1.4, about: v(0, 0, 1)) { $0.block(.white, v(0, r * 0.795, 0), v(0.0008, 0.001, i % 3 == 0 ? 0.008 : 0.005), round: 0.0002) } }
        }
        part("irisRing", out: v(r * 2.6, 0, 0), anchor: v(r * 0.72, -r * 0.62, -length * 0.38)) { s in
            s.turned(skin, from: v(0, 0, -length * 0.355), along: v(0, 0, -1), [(0, r * 0.95), (0, r * 1.0), (0.012, r * 1.0), (0.012, r * 0.95)], sides: 48)
            s.cog(skin, v(0, 0, -length * 0.355 - 0.018), axis: v(0, 0, 1), r * 1.03, 0.0095, teeth: 88)
        }
        part("focusRing", out: v(-r * 2.6, 0, 0), anchor: v(-r * 0.72, r * 0.72, -length * 0.66)) { s in
            let from = length * 0.52, wide = length * 0.26
            s.turned(skin, from: v(0, 0, -from), along: v(0, 0, -1), [(0, r * 0.98), (0, r * 1.05), (wide, r * 1.05), (wide, r * 0.98)], sides: 48)
            s.cog(skin, v(0, 0, -from - wide * 0.3), axis: v(0, 0, 1), r * 1.09, 0.0095, teeth: 92)
            for i in 0 ..< 26 { s.at(v(0, 0, -from - wide * 0.78), turned: Float(i) * 0.19 - 2.3, about: v(0, 0, 1)) { $0.block(i % 5 == 0 ? .orange : .white, v(0, r * 1.05, 0), v(0.0009, 0.001, i % 5 == 0 ? 0.009 : 0.005), round: 0.0002) } }
        }
        if model == "zoom" {
            part("zoomRing", out: v(0, -r * 2.7, 0), anchor: v(0, -r * 1.02, -length * 0.88)) { s in
                s.turned(.rubber, from: v(0, 0, -length * 0.81), along: v(0, 0, -1), [(0, r), (0, r * 1.07), (0.026, r * 1.07), (0.026, r)], sides: 48)
                s.cog(.paint, v(0, 0, -length * 0.81 - 0.033), axis: v(0, 0, 1), r * 1.09, 0.0095, teeth: 92)
                s.bar(.steel, v(0, -r * 1.05, -length * 0.83), v(0, -r * 1.75, -length * 0.83), 0.004)
            }
        }
        part("front", out: v(0, 0, -0.1), anchor: v(0, r * 0.75, -length)) { s in
            s.turned(skin, from: v(0, 0, -length * 0.93), along: v(0, 0, -1), [(0, r * 0.8), (0, r * 1.02), (length * 0.075, r * 1.05), (length * 0.075, r * 0.95), (length * 0.03, r * 0.86)], sides: 48)
            if model == "anamorphic" {
                // The element that squeezes is a slice of a cylinder: taller than it is wide.
                s.block(.black, v(0, 0, -length * 0.95), v(r * 1.5, r * 1.74, 0.006), round: 0.003)
                s.ball(.lens, v(0, 0, -length * 0.945), r * 0.8, squash: v(0.86, 1, 0.16))
            } else {
                s.turned(.lens, from: v(0, 0, -length * 0.93), along: v(0, 0, -1), [(0, 0), (0, r * 0.84), (0.003, r * 0.84), (r * 0.16, r * 0.5), (r * 0.2, 0)], sides: 44)
            }
            if isBrass { s.ring(.brass, v(0, 0, -length * 0.995), axis: v(0, 0, 1), r * 0.99, 0.0016) }
        }
        action("focus", ["focusRing"], axis: v(0, 0, 1), angle: 4.6)
        action("iris", ["irisRing"], axis: v(0, 0, 1), angle: -1.5)
        if model == "zoom" { action("zoom", ["zoomRing"], axis: v(0, 0, 1), angle: 1.7) }
    }

    private mutating func matteBox(_ model: String) {
        let isBig = model == "studio", wide: Float = isBig ? 0.24 : 0.17, high: Float = isBig ? 0.18 : 0.13
        if isBig {
            part("rods", out: v(0, -0.12, 0)) { s in
                for x in [Float(-0.03), 0.03] { s.bar(.steel, v(x, -high * 0.72, 0.14), v(x, -high * 0.72, -0.1), 0.0075) }
                s.block(.grey, v(0, -high * 0.72, 0.0), v(0.09, 0.022, 0.026))
                s.block(.grey, v(0, -high * 0.56, 0.0), v(0.03, 0.06, 0.018))
            }
        }
        part("ring", out: v(0, 0, 0.12)) { s in
            s.turned(.rubber, from: v(0, 0, 0.03), along: v(0, 0, -1), [(0, 0.046), (0, 0.056), (0.022, 0.062), (0.03, 0.062), (0.03, 0.05), (0.008, 0.046)], sides: 40)
            // A small one holds on to the lens by itself: a metal clamp with a screw.
            if !isBig {
                s.turned(.grey, from: v(0, 0, 0.034), along: v(0, 0, -1), [(0, 0.056), (0, 0.064), (0.016, 0.064), (0.016, 0.056)], sides: 40)
                s.block(.grey, v(0.066, 0, 0.026), v(0.014, 0.024, 0.014), round: 0.002)
                s.knob(.red, v(0.072, 0, 0.026), axis: v(1, 0, 0), 0.007, 0.014)
            }
        }
        let trays: [String] = isBig ? ["tray", "tray2"] : ["tray"]
        for (i, name) in trays.enumerated() {
            let z = -0.012 - 0.022 * Float(i)
            part(name, out: v(0, 0.16 + 0.05 * Float(i), 0), anchor: v(0.03, high * 0.6, z)) { s in
                s.frame(.grey, v(0, 0.004, z), SIMD2(wide * 0.68, high * 0.88), 0.0045)
                s.block(i == 0 ? .lens : .blue, v(0, 0.004, z), v(wide * 0.66, high * 0.86, 0.003), round: 0.001)
                s.block(.grey, v(0, high * 0.5, z), v(0.04, 0.012, 0.009), round: 0.002)
            }
        }
        part("hood", out: v(0, 0, -0.12), anchor: v(wide * 0.45, high * 0.2, -0.08)) { s in s.hood(at: 0.004, wide: wide, high: high, deep: isBig ? 0.11 : 0.085, hasTrays: false, hasFlags: false) }
        part("flags", out: v(0, 0.1, -0.2), anchor: v(0, high * 0.62, -0.14)) { s in
            let z: Float = isBig ? -0.12 : -0.092
            s.at(v(0, high * 0.52, z), turned: 0.28, about: v(1, 0, 0)) { $0.block(.paint, v(0, 0, -0.045), v(wide * 1.02, 0.0025, 0.1), round: 0.001) }
            if isBig { for q in [Float(-1), 1] { s.at(v(wide * 0.52 * q, 0, z), turned: 0.24 * q, about: v(0, 1, 0)) { $0.block(.paint, v(0, 0, -0.035), v(0.0025, high * 0.96, 0.08), round: 0.001) } } }
        }
    }

    // MARK: Legs

    private mutating func tripod(_ model: String) {
        let top: Float = switch model { case "baby": 0.52; case "hihat": 0.12; default: 1.32 }
        if model == "hihat" {
            part("legs", out: v(0, -0.12, 0)) { s in
                s.block(.wood, v(0, 0.012, 0), v(0.34, 0.024, 0.34), round: 0.005)
                for i in 0 ..< 3 { let a = Float(i) / 3 * 2 * .pi; s.bar(.metal, v(cos(a) * 0.12, 0.02, sin(a) * 0.12), v(cos(a) * 0.055, top - 0.01, sin(a) * 0.055), 0.011) }
                s.turned(.metal, from: v(0, top - 0.026, 0), along: v(0, 1, 0), [(0, 0.05), (0, 0.072), (0.026, 0.072), (0.026, 0.05)], sides: 40)
            }
        } else {
            part("spreader", out: v(0, -0.2, 0)) { s in
                let y: Float = 0.05, reach = top * 0.36
                s.turned(.grey, from: v(0, y - 0.012, 0), along: v(0, 1, 0), [(0, 0), (0, 0.045), (0.024, 0.045), (0.024, 0)], sides: 20)
                for i in 0 ..< 3 { let a = Float(i) / 3 * 2 * .pi + .pi / 6; s.bar(.grey, v(cos(a) * 0.04, y, sin(a) * 0.04), v(cos(a) * reach, y * 0.7, sin(a) * reach), 0.011); s.block(.rubber, v(cos(a) * reach, 0.02, sin(a) * reach), v(0.05, 0.03, 0.05), round: 0.01) }
            }
            part("legs", out: .zero, anchor: v(top * 0.2, top * 0.5, 0.05)) { s in
                for i in 0 ..< 3 {
                    let a = Float(i) / 3 * 2 * .pi + .pi / 6, foot = v(cos(a) * top * 0.37, 0.035, sin(a) * top * 0.37), hip = v(cos(a) * 0.062, top - 0.03, sin(a) * 0.062), side = v(-sin(a), 0, cos(a)) * 0.026
                    let middle = hip + (foot - hip) * 0.54
                    for q in [Float(-1), 1] { s.bar(.black, hip + side * q, middle + side * q * 0.9, 0.0105); s.bar(.steel, middle + side * q * 0.45 - (foot - hip) * 0.05, foot + side * q * 0.3, 0.008) }
                    s.block(.grey, middle, v(0.06, 0.03, 0.06), round: 0.008)
                    s.knob(.red, middle + v(cos(a), 0, sin(a)) * 0.028, axis: v(cos(a), 0, sin(a)), 0.012, 0.018)
                    s.turned(.steel, from: foot, along: v(0, -1, 0), [(0, 0), (0, 0.011), (0.02, 0.011), (0.036, 0.001), (0.036, 0)], sides: 12)
                }
                s.turned(.grey, from: v(0, top - 0.05, 0), along: v(0, 1, 0), [(0, 0.05), (0, 0.078), (0.05, 0.082), (0.05, 0.056)], sides: 40)
            }
        }
        part("bowl", out: v(0, 0.1, 0), anchor: v(0.03, top + 0.004, 0.05)) { s in
            s.ball(.steel, v(0, top, 0), 0.055, squash: v(1, 0.7, 1))
            s.bar(.steel, v(0, top - 0.03, 0), v(0, top - 0.12, 0), 0.007)
            s.knob(.black, v(0, top - 0.09, 0), axis: v(0, -1, 0), 0.026, 0.05)
        }
        part("head", out: v(0, 0.24, 0), anchor: v(0.07, top + 0.1, 0)) { s in
            s.turned(.paint, from: v(0, top + 0.026, 0), along: v(0, 1, 0), [(0, 0), (0, 0.062), (0.03, 0.062), (0.036, 0.05), (0.036, 0)], sides: 36)
            s.block(.paint, v(0, top + 0.1, 0), v(0.075, 0.09, 0.09), round: 0.012)
            for q in [Float(-1), 1] {
                s.turned(.grey, from: v(0.037 * q, top + 0.105, 0), along: v(q, 0, 0), [(0, 0), (0, 0.05), (0.026, 0.05), (0.032, 0.044), (0.032, 0)], sides: 36)
                s.turned(.white, from: v(0.0695 * q, top + 0.105, 0), along: v(q, 0, 0), [(0, 0.03), (0, 0.038), (0.0008, 0.038), (0.0008, 0.03)], sides: 30)
            }
            s.knob(.red, v(0.02, top + 0.045, 0.062), axis: v(0, 0, 1), 0.011, 0.02)
            s.knob(.red, v(-0.045, top + 0.15, 0.03), axis: v(-1, 0, 0), 0.011, 0.02)
        }
        part("quick", out: v(0, 0.36, 0)) { s in
            s.block(.grey, v(0, top + 0.158, 0), v(0.09, 0.02, 0.16), round: 0.004)
            s.block(.metal, v(0, top + 0.174, -0.01), v(0.052, 0.012, 0.13), round: 0.002)
            for z in [Float(-0.04), 0.02] { s.turned(.steel, from: v(0, top + 0.18, z), along: v(0, 1, 0), [(0, 0), (0, 0.0045), (0.009, 0.0045), (0.009, 0)], sides: 14) }
        }
        part("arm", out: v(0.16, 0.2, 0.18), anchor: v(0.06, top + 0.06, 0.32)) { s in
            s.turned(.steel, from: v(0.074, top + 0.115, 0.03), along: v(1, 0, 0), [(0, 0), (0, 0.017), (0.012, 0.017), (0.012, 0)], sides: 18)
            s.bar(.black, v(0.082, top + 0.115, 0.03), v(0.11, top - 0.05, 0.44), 0.0085)
            s.bar(.rubber, v(0.105, top - 0.018, 0.36), v(0.115, top - 0.078, 0.51), 0.0145)
        }
        action("pan", ["head", "quick", "arm"], angle: 2.6, rest: 0.5)
        action("tilt", ["quick", "arm"], at: v(0, top + 0.105, 0), axis: v(1, 0, 0), angle: 1.5, rest: 0.5)
    }

    // MARK: Small things

    private mutating func slate(_ model: String) {
        let wide: Float = 0.28, high: Float = 0.22, isSmart = model == "timecode", words = words
        part("board", out: .zero, anchor: v(-0.07, 0.07, 0.004)) { s in
            s.block(isSmart ? .black : .white, v(0, high / 2, 0), v(wide, high, 0.008), round: 0.003)
            for y in [Float(0.3), 0.56, 0.78] { s.block(isSmart ? .grey : .black, v(0, high * y, 0.0042), v(wide * 0.96, 0.0016, 0.0008), round: 0.0002) }
            for x in [Float(-0.17), 0.17] { s.block(isSmart ? .grey : .black, v(wide * x, high * 0.67, 0.0042), v(0.0016, high * 0.22, 0.0008), round: 0.0002) }
        }
        part("fields", out: v(0, 0, 0.09)) { s in
            // What is written on it: roll, scene, take, and the names.
            guard words.count < 11 else { Self.write(&s, words, wide: wide, high: high, isSmart: isSmart); return }
            func bars(_ x: Float, _ y: Float, _ n: Int, _ tall: Float) { for i in 0 ..< n { s.block(isSmart ? .white : .black, v(x + Float(i) * tall * 0.72, y, 0.0052), v(tall * 0.42, tall, 0.0008), round: 0.0003) } }
            bars(-0.108, high * 0.655, 3, 0.03); bars(-0.012, high * 0.655, 2, 0.03); bars(0.085, high * 0.655, 1, 0.03)
            bars(-0.11, high * 0.42, 9, 0.012); bars(-0.11, high * 0.16, 7, 0.012)
        }
        if isSmart {
            part("clock", out: v(0, 0, 0.16), anchor: v(0.06, high * 0.88, 0.012)) { s in
                s.block(.black, v(0, high * 0.88, 0.006), v(wide * 0.94, 0.04, 0.012), round: 0.002)
                for i in 0 ..< 8 { s.block(.glow, v(-0.108 + 0.0285 * Float(i) + Float(i / 2) * 0.005, high * 0.88, 0.0125), v(0.014, 0.025, 0.0008), round: 0.0003) }
                s.block(.grey, v(0, high * 0.5, -0.016), v(0.16, 0.11, 0.024), round: 0.005)
            }
        }
        part("lower", out: v(0, 0.07, 0), anchor: v(0.09, high + 0.012, 0)) { s in s.stick(at: v(0, high + 0.012, 0), wide: wide, flips: false) }
        part("upper", out: v(0, 0.13, 0), anchor: v(0.05, high + 0.09, 0)) { s in s.at(v(-wide / 2 + 0.012, high + 0.024, 0), turned: 0.42, about: v(0, 0, 1)) { $0.stick(at: v(wide / 2 - 0.012, 0.012, 0), wide: wide, flips: true) } }
        part("hinge", out: v(-0.09, 0.09, 0)) { s in
            s.turned(.steel, from: v(-wide / 2 + 0.014, high + 0.022, -0.012), along: v(0, 0, 1), [(0, 0), (0, 0.01), (0.024, 0.01), (0.024, 0)], sides: 22)
            s.block(.steel, v(-wide / 2 + 0.014, high + 0.008, 0.008), v(0.016, 0.03, 0.002), round: 0.0008)
        }
        action("clap", ["upper"], at: v(-wide / 2 + 0.012, high + 0.024, 0), axis: v(0, 0, 1), angle: -0.415)
    }

    /// The film, then scene, shot and take in large figures, and who directs and who has the camera. Each word stands behind its label.
    /// Somebody who writes from the right begins on the right.
    private static func write(_ s: inout Sculpt, _ words: [String], wide: Float, high: Float, isSmart: Bool) {
        let ink: GearPart.Finish = isSmart ? .white : .black, z: Float = 0.0053, isFromRight = Lettering.isFromRight(words[1]), side: Float = isFromRight ? -1 : 1
        s.write(ink, words[0], at: v(0, high * 0.83, z), tall: high * 0.1, wide: wide * 0.86, along: 0.5, .marker)
        for i in 0 ..< 3 {
            let middle = side * wide * 0.32 * Float(i - 1)
            s.write(ink, words[1 + i * 2], at: v(middle - side * wide * 0.135, high * 0.715, z), tall: high * 0.032, wide: wide * 0.2, along: isFromRight ? 1 : 0)
            s.write(ink, words[2 + i * 2], at: v(middle + side * wide * 0.04, high * 0.583, z), tall: high * 0.125, wide: wide * 0.2, along: 0.5, .marker)
        }
        for i in 0 ..< 2 {
            let y = high * (i == 0 ? 0.4 : 0.13)
            s.write(ink, words[7 + i * 2], at: v(-side * wide * 0.455, y, z), tall: high * 0.036, wide: wide * 0.24, along: isFromRight ? 1 : 0)
            s.write(ink, words[8 + i * 2], at: v(-side * wide * 0.16, y - high * 0.012, z), tall: high * 0.075, wide: wide * 0.56, along: isFromRight ? 1 : 0, .marker)
        }
    }

    private mutating func monitor(_ model: String) {
        let isBig = model == "director", wide: Float = isBig ? 0.42 : 0.178, high = wide * 0.6, y: Float = isBig ? 0.86 : 0.19
        if isBig {
            part("stand", out: v(0, -0.18, 0)) { s in s.lightStand(top: y - high / 2, foot: 0.42) }
        } else {
            part("stand", out: v(0, -0.09, 0)) { s in
                s.block(.grey, v(0, 0.012, 0), v(0.05, 0.022, 0.05))
                s.ball(.steel, v(0, 0.034, 0), 0.013); s.bar(.black, v(0, 0.04, 0), v(0.02, 0.085, 0), 0.009); s.knob(.red, v(0.01, 0.06, 0.008), axis: v(0, 0, 1), 0.013, 0.018); s.bar(.black, v(0.02, 0.085, 0), v(0, y - high / 2 - 0.006, 0), 0.009)
            }
        }
        part("housing", out: .zero, anchor: v(wide * 0.45, y - high * 0.44, 0)) { s in
            s.block(.paint, v(0, y, 0), v(wide, high, wide * 0.11), round: 0.006)
            for i in 0 ..< 5 { s.block(.grey, v(-wide * 0.3 + wide * 0.15 * Float(i), y - high * 0.455, wide * 0.056), v(wide * 0.05, high * 0.035, 0.003), round: 0.001) }
        }
        part("panel", out: v(0, 0, 0.14), anchor: v(-wide * 0.2, y + high * 0.1, wide * 0.06)) { s in s.block(.screen, v(0, y + high * 0.03, wide * 0.056), v(wide * 0.92, high * 0.8, 0.004), round: 0.0015) }
        part("battery", out: v(0, 0, -0.13)) { s in s.block(.grey, v(0, y, -wide * 0.055 - (isBig ? 0.03 : 0.013)), isBig ? v(0.1, 0.14, 0.055) : v(0.07, 0.04, 0.024), round: 0.005) }
        part("hood", out: v(0, 0.13, 0.1), anchor: v(0, y + high * 0.58, wide * 0.25)) { s in
            let a = wide / 2, b = high / 2, z = wide * 0.055, d = wide * 0.42
            s.sheet(.cloth, v(-a, y + b, z), v(a, y + b, z), v(a * 1.06, y + b * 1.18, d), v(-a * 1.06, y + b * 1.18, d))
            for q in [Float(-1), 1] { s.sheet(.cloth, v(a * q, y + b, z), v(a * q, y - b, z), v(a * 1.06 * q, y - b * 0.5, d * 0.7), v(a * 1.06 * q, y + b * 1.18, d)) }
        }
        part("feed", out: v(0.12, 0, -0.05)) { s in
            let a = v(wide * 0.36, y - high * 0.2, -wide * 0.055)
            s.turned(.steel, from: a, along: v(0, 0, -1), [(0, 0), (0, 0.0065), (0.018, 0.0065), (0.018, 0)], sides: 14)
            s.pipe(.rubber, [a + v(0, 0, -0.016), a + v(0.01, -0.01, -0.05), a + v(0.04, -0.09, -0.05), a + v(0.05, -0.16, -0.01)], 0.0032)
        }
    }
}

extension Sculpt {
    /// A lens as it sits on a camera, seen from outside.
    mutating func primeLens(length l: Float, radius r: Float) {
        turned(.steel, from: v(0, 0, -0.006), along: v(0, 0, -1), [(0, 0.028), (0, 0.034), (0.006, 0.034), (0.006, 0.028)], sides: 36)
        turned(.paint, from: v(0, 0, -0.01), along: v(0, 0, -1), [(0, 0.03), (0.002, r * 0.8), (l * 0.3, r * 0.82), (l * 0.32, r * 0.95), (l * 0.86, r * 0.98), (l * 0.88, r * 1.03), (l, r * 1.05), (l, r * 0.95), (l * 0.95, r * 0.86)], sides: 44)
        cog(.paint, v(0, 0, -l * 0.42), axis: v(0, 0, 1), r * 1.03, 0.0095, teeth: 84)
        cog(.paint, v(0, 0, -l * 0.62), axis: v(0, 0, 1), r * 1.06, 0.0095, teeth: 88)
        for i in 0 ..< 22 { at(v(0, 0, -l * 0.76), turned: Float(i) * 0.2 - 2.1, about: v(0, 0, 1)) { $0.block(i % 5 == 0 ? .orange : .white, v(0, r * 0.978, 0), v(0.0009, 0.001, i % 5 == 0 ? 0.009 : 0.005), round: 0.0002) } }
        turned(.lens, from: v(0, 0, -l * 0.95), along: v(0, 0, -1), [(0, 0), (0, r * 0.86), (0.002, r * 0.86), (r * 0.12, r * 0.45), (r * 0.15, 0)], sides: 40)
    }

    /// The flared shade in front of a lens.
    mutating func hood(at z: Float, wide: Float, high: Float, deep: Float, hasTrays: Bool, hasFlags: Bool = true) {
        let a = SIMD2<Float>(wide * 0.36, high * 0.42), b = SIMD2<Float>(wide * 0.5, high * 0.5), front = z - deep, t: Float = 0.0025
        // Four walls, each with an inside.
        for (p, q) in [(SIMD2<Float>(-1, 1), SIMD2<Float>(1, 1)), (SIMD2(1, -1), SIMD2(-1, -1)), (SIMD2(1, 1), SIMD2(1, -1)), (SIMD2(-1, -1), SIMD2(-1, 1))] {
            sheet(.paint, v(a.x * p.x, a.y * p.y, z - 0.016), v(a.x * q.x, a.y * q.y, z - 0.016), v(b.x * q.x, b.y * q.y, front), v(b.x * p.x, b.y * p.y, front))
        }
        for (c, s) in [(v(0, b.y, front), v(wide + 0.004, 0.005, 0.006)), (v(0, -b.y, front), v(wide + 0.004, 0.005, 0.006)), (v(b.x, 0, front), v(0.005, high + 0.004, 0.006)), (v(-b.x, 0, front), v(0.005, high + 0.004, 0.006))] { block(.paint, c, s, round: 0.0018) }
        turned(.paint, from: v(0, 0, z + 0.004), along: v(0, 0, -1), [(0, 0.05), (0, min(a.x, a.y) * 0.98), (0.012, min(a.x, a.y)), (0.012, 0.05)], sides: 40)
        for (c, s) in [(v(0, a.y * 0.97, z - 0.012), v(a.x * 2, 0.009, 0.02)), (v(0, -a.y * 0.97, z - 0.012), v(a.x * 2, 0.009, 0.02)), (v(a.x * 0.98, 0, z - 0.012), v(0.007, a.y * 2, 0.02)), (v(-a.x * 0.98, 0, z - 0.012), v(0.007, a.y * 2, 0.02))] { block(.grey, c, s, round: t) }
        if hasTrays { block(.metal, v(0, a.y + 0.014, z - 0.012), v(0.05, 0.022, 0.006), round: 0.002) }
        if hasFlags { at(v(0, b.y + 0.002, front), turned: 0.3, about: v(1, 0, 0)) { $0.block(.paint, v(0, 0, -0.034), v(wide * 0.98, 0.0022, 0.07), round: 0.0008) } }
    }

    /// One of the two sticks of a slate, with its stripes.
    fileprivate mutating func stick(at centre: SIMD3<Float>, wide: Float, flips: Bool) {
        block(.white, centre, v(wide, 0.022, 0.011), round: 0.002)
        let n = 6, step = wide / Float(n), lean: Float = flips ? -0.009 : 0.009
        for i in 0 ..< n {
            let x = -wide / 2 + step * (Float(i) + 0.3)
            for z in [Float(0.0057), -0.0057] {
                slab(.black, [SIMD2(x - lean, -0.0108), SIMD2(x - lean + step * 0.5, -0.0108), SIMD2(x + lean + step * 0.5, 0.0108), SIMD2(x + lean, 0.0108)].map { SIMD2(min(max($0.x, -wide / 2 + 0.001), wide / 2 - 0.001), $0.y) }, thick: 0.0006, at: centre + v(0, 0, z))
            }
        }
    }

    /// A folding stand with a stem that slides out.
    mutating func lightStand(top: Float, foot: Float, finish: Finish = .black) {
        bar(finish, v(0, 0.1, 0), v(0, top * 0.55, 0), 0.0155)
        bar(.steel, v(0, top * 0.5, 0), v(0, top, 0), 0.011)
        turned(.grey, from: v(0, top * 0.55 - 0.02, 0), along: v(0, 1, 0), [(0, 0.016), (0, 0.022), (0.04, 0.022), (0.04, 0.012)], sides: 18)
        knob(.black, v(0.02, top * 0.55, 0), axis: v(1, 0, 0), 0.015, 0.022)
        for i in 0 ..< 3 {
            let a = Float(i) / 3 * 2 * .pi + 0.5, d = v(cos(a), 0, sin(a))
            bar(finish, v(0, min(0.42, top * 0.4), 0) + d * 0.018, d * foot + v(0, 0.02, 0), 0.0085, sides: 12)
            bar(finish, v(0, 0.12, 0) + d * 0.018, d * foot * 0.55 + v(0, min(0.42, top * 0.4) * 0.45 + 0.01, 0), 0.0065, sides: 10)
            ball(.rubber, d * foot + v(0, 0.014, 0), 0.0135)
        }
        turned(.grey, from: v(0, 0.1, 0), along: v(0, 1, 0), [(0, 0), (0, 0.022), (0.035, 0.022), (0.035, 0)], sides: 18)
    }
}
