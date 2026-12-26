import simd

// What holds, moves, cuts and bounces. The floor is at zero.

extension EquipmentModel {
    static let gripShelf: [(item: String, models: [String])] = [
        ("cstand", ["forty", "twenty", "combo"]),
        ("flags", ["flag", "net", "silk", "cookie"]),
        ("butterfly", ["six", "twelve"]),
        ("reflector", ["round", "poly", "mirror"]),
        ("clamps", ["super", "cardellini", "spring"]),
        ("applebox", ["set", "full"]),
        ("sandbag", ["bag", "shot"]),
        ("dolly", ["track", "platform", "slider"]),
        ("crane", ["jib", "telescopic"]),
        ("stabiliser", ["vest", "gimbal", "shoulder"]),
    ]
}

extension Bench {
    mutating func grip(_ item: String, _ model: String) -> Bool {
        switch item {
        case "cstand": cStand(model)
        case "flags": flags(model)
        case "butterfly": butterfly(model)
        case "reflector": reflector(model)
        case "clamps": clamps(model)
        case "applebox": appleBoxes(model)
        case "sandbag": sandbag(model)
        case "dolly": dolly(model)
        case "crane": crane(model)
        case "stabiliser": stabiliser(model)
        case "tape": tape(model)
        default: return false
        }
        return true
    }

    /// Two strips on the floor: the toes go to the long one.
    private mutating func tape(_ colour: String) {
        let finish: Sculpt.Finish = switch colour { case "blue": .blue; case "yellow": .yellow; case "green": .green; case "orange": .orange; default: .red }
        part("tape", out: .zero, anchor: .zero) { s in
            s.block(finish, v(0, 0.0015, 0.2), v(0.3, 0.002, 0.05), round: 0.0005)
            s.block(finish, v(0, 0.0015, 0.08), v(0.05, 0.002, 0.2), round: 0.0005)
        }
    }

    private mutating func cStand(_ model: String) {
        let tall: Float = switch model { case "twenty": 0.75; case "combo": 1.05; default: 1.15 }
        let base: Float = model == "twenty" ? 0.36 : 0.46, isCombo = model == "combo", legs: Sculpt.Finish = isCombo ? .black : .steel
        part("base", out: v(0, -0.16, 0), anchor: v(base * 0.6, 0.1, base * 0.3)) { s in
            for i in 0 ..< 3 {
                // Three legs at three heights, so that the stands nest.
                let a = Float(i) / 3 * 2 * .pi + 0.9, d = v(cos(a), 0, sin(a)), h = 0.14 + 0.045 * Float(i)
                s.pipe(legs, [v(0, h, 0) + d * 0.018, v(0, h, 0) + d * base * 0.24, v(0, h * 0.75, 0) + d * base * 0.36, v(0, 0.045, 0) + d * base * 0.62, v(0, 0.02, 0) + d * base * 0.8, d * base + v(0, 0.014, 0)], isCombo ? 0.014 : 0.0115, sides: 14)
                s.ball(.rubber, d * base + v(0, 0.014, 0), 0.0165)
                s.turned(legs, from: v(0, h - 0.018, 0), along: v(0, 1, 0), [(0, 0.012), (0, 0.022), (0.036, 0.022), (0.036, 0.012)], sides: 22)
            }
        }
        part("column", out: .zero, anchor: v(0.014, tall * 0.5, 0)) { s in
            let top = tall * 0.72
            s.bar(legs, v(0, 0.08, 0), v(0, top * 0.62, 0), 0.0155, sides: 22)
            s.bar(.steel, v(0, top * 0.55, 0), v(0, top, 0), 0.0125, sides: 20)
            for (y, r) in [(top * 0.62, Float(0.021)), (top, 0.018)] { s.turned(.grey, from: v(0, y - 0.022, 0), along: v(0, 1, 0), [(0, r * 0.7), (0, r), (0.044, r), (0.044, r * 0.6)], sides: 20); s.tee(v(r, y, 0), axis: v(1, 0, 0), 0.026) }
        }
        part("riser", out: v(0, 0.2, 0), anchor: v(0.01, tall * 0.88, 0)) { s in s.bar(.steel, v(0, tall * 0.7, 0), v(0, tall, 0), 0.008, sides: 18); s.turned(.steel, from: v(0, tall, 0), along: v(0, 1, 0), [(0, 0.0065), (0.012, 0.0065), (0.012, 0.008), (0.03, 0.008), (0.03, 0)], sides: 18) }
        part("head", out: v(0.12, 0.3, 0.08), anchor: v(0.03, tall + 0.03, 0.05)) { s in s.gripHead(at: v(0, tall - 0.01, 0)) }
        part("arm", out: v(0.32, 0.34, 0.1), anchor: v(0.45, tall + 0.16, 0.032)) { s in
            let a = v(-0.14, tall - 0.03, 0.032), b = v(0.78, tall + 0.3, 0.032)
            s.bar(.steel, a, b, 0.008, sides: 18)
            s.gripHead(at: b - simd_normalize(b - a) * 0.02)
        }
        part("flag", out: v(0.5, 0.5, 0), anchor: v(1.05, tall + 0.34, 0.03)) { s in
            let c = v(1.12, tall + 0.32, 0.03)
            s.bar(.steel, v(0.76, tall + 0.32, 0.03), v(0.86, tall + 0.32, 0.03), 0.005)
            s.frame(.steel, c, SIMD2(0.5, 0.62), 0.005)
            s.block(.cloth, c, v(0.49, 0.61, 0.004), round: 0.001)
        }
        part("bag", out: v(0.12, -0.02, 0.36), anchor: v(cos(0.9) * base * 0.5 + 0.02, 0.12, sin(0.9) * base * 0.5 + 0.05)) { s in s.saddleBag(at: v(cos(0.9) * base * 0.46, 0.14, sin(0.9) * base * 0.46), along: v(cos(0.9), 0, sin(0.9)), 0.8) }
    }

    private mutating func flags(_ model: String) {
        let w: Float = 0.6, h: Float = 0.9, c = v(0, 1.3, 0)
        part("stand", out: v(0, -0.2, 0), anchor: v(-0.52, 0.6, 0)) { s in s.at(v(-0.52, 0, 0)) { $0.lightStand(top: 1.28, foot: 0.42, finish: .steel) } }
        part("head", out: v(-0.16, 0.08, 0.06), anchor: v(-0.5, 1.33, 0.03)) { s in s.gripHead(at: v(-0.52, 1.28, 0)) }
        part("pin", out: v(-0.1, 0.02, 0)) { s in s.bar(.steel, c + v(-w / 2, 0, 0), v(-0.56, 1.3, 0.03), 0.0048) }
        part("frame", out: v(0, 0, 0.12), anchor: c + v(0, h / 2, 0)) { s in
            if model == "net" || model == "silk" { let q = [c + v(-w / 2, -h / 2, 0), c + v(-w / 2, h / 2, 0), c + v(w / 2, h / 2, 0), c + v(-w / 2, -h / 2, 0)]; s.bar(.steel, q[0], q[1], 0.005); s.bar(.steel, q[1], q[2], 0.005); s.bar(.steel, c + v(-w / 2, -h / 2, 0), c + v(w / 2, -h / 2, 0), 0.005) } else { s.frame(.steel, c, SIMD2(w, h), 0.005) }
        }
        part("cloth", out: v(0, 0, -0.14), anchor: c + v(w * 0.2, h * 0.2, 0)) { s in
            switch model {
            case "net":
                for i in 0 ... 40 { s.bar(.black, c + v(w * (Float(i) / 40 - 0.5), -h / 2, 0), c + v(w * (Float(i) / 40 - 0.5), h / 2, 0), 0.0007, sides: 4) }
                for i in 0 ... 60 { s.bar(.black, c + v(-w / 2, h * (Float(i) / 60 - 0.5), 0), c + v(w / 2, h * (Float(i) / 60 - 0.5), 0), 0.0007, sides: 4) }
                s.block(.green, c + v(-w / 2, 0, 0), v(0.014, h, 0.012), round: 0.004)
            case "silk": s.block(.silk, c, v(w, h, 0.002), round: 0.0008); s.block(.yellow, c + v(-w / 2, 0, 0), v(0.014, h, 0.012), round: 0.004)
            case "cookie":
                // A board with holes in it: what is left between them.
                for i in 0 ..< 7 { let a = Float(i) * 1.31 + 0.4, p = v(w * 0.36 * sin(a * 2.1), h * (Float(i) / 6 - 0.5) * 0.92, 0); s.at(c + p, turned: a, about: v(0, 0, 1)) { $0.block(.wood, .zero, v(0.34, 0.052, 0.005), round: 0.002) } }
                for i in 0 ..< 4 { let x = w * (Float(i) / 3 - 0.5) * 0.9; s.at(c + v(x, 0, 0), turned: 0.12 * Float(i) - 0.2, about: v(0, 0, 1)) { $0.block(.wood, .zero, v(0.04, h * 0.98, 0.005), round: 0.002) } }
            default: s.block(.cloth, c, v(w * 0.99, h * 0.99, 0.006), round: 0.002); s.block(.red, c + v(-w / 2, -h * 0.42, 0), v(0.014, 0.05, 0.013), round: 0.004)
            }
        }
    }

    private mutating func butterfly(_ model: String) {
        let side: Float = model == "twelve" ? 3.6 : 1.8, y: Float = model == "twelve" ? 3.1 : 2.3
        part("stands", out: v(0, -0.3, 0), anchor: v(-side / 2 - 0.1, y * 0.4, 0)) { s in for q in [Float(-1), 1] { s.at(v((side / 2 + 0.08) * q, 0, 0)) { $0.lightStand(top: y, foot: 0.62, finish: .steel) } } }
        part("ears", out: v(0, 0.12, 0.2), anchor: v(side / 2 + 0.06, y + 0.02, 0.02)) { s in for q in [Float(-1), 1] { s.gripHead(at: v((side / 2 + 0.08) * q, y, 0)) } }
        part("frame", out: .zero, anchor: v(side * 0.3, y, -side * 0.5)) { s in
            s.at(v(0, y + 0.03, 0), turned: -1.2, about: v(1, 0, 0)) { f in
                f.frame(.metal, .zero, SIMD2(side, side), 0.0145)
                for (x, z) in [(-1, -1), (1, -1), (1, 1), (-1, 1)] as [(Float, Float)] { f.block(.steel, v(side / 2 * x, side / 2 * z, 0), v(0.06, 0.06, 0.034), round: 0.005) }
            }
        }
        part("silk", out: v(0, 0.42, 0), anchor: v(-side * 0.2, y + 0.1, 0.1)) { s in s.at(v(0, y + 0.03, 0), turned: -1.2, about: v(1, 0, 0)) { $0.block(.silk, .zero, v(side * 0.965, side * 0.965, 0.003), round: 0.001) } }
        part("ties", out: v(0, 0.2, 0.1), anchor: v(side * 0.48, y + 0.2, 0.3)) { s in
            s.at(v(0, y + 0.03, 0), turned: -1.2, about: v(1, 0, 0)) { f in
                for i in 0 ..< 7 { let t = side * (Float(i) / 6 - 0.5) * 0.92; for q in [Float(-1), 1] { f.ring(.white, v(t, side / 2 * q, 0), axis: v(1, 0, 0), 0.021, 0.0025, sides: 14); f.ring(.white, v(side / 2 * q, t, 0), axis: v(0, 1, 0), 0.021, 0.0025, sides: 14) } }
            }
        }
        part("ropes", out: v(0, 0, 0.35), anchor: v(side * 0.62, y * 0.5, 0.7)) { s in for q in [Float(-1), 1] { s.bar(.yellow, v(side / 2 * q, y + 0.2, 0.3), v((side / 2 + 0.55) * q, 0.03, 1.25), 0.004, sides: 8); s.saddleBag(at: v((side / 2 + 0.55) * q, 0.09, 1.25), along: v(1, 0, 0), 0.8) } }
    }

    private mutating func reflector(_ model: String) {
        if model == "round" {
            let c = v(0, 1.0, 0)
            part("hoop", out: v(0, 0, 0.16), anchor: c + v(0.36, 0.36, 0)) { s in s.ring(.black, c, axis: v(0, 0, 1), 0.52, 0.0065, sides: 60) }
            part("face", out: .zero, anchor: c + v(-0.2, 0.2, 0)) { s in s.turned(.silver, from: c + v(0, 0, 0.001), along: v(0, 0, -1), [(0, 0), (0, 0.515), (0.0015, 0.515), (0.0015, 0)], sides: 60) }
            part("back", out: v(0, 0, 0.34), anchor: c + v(0.2, -0.2, 0.004)) { s in s.turned(.silk, from: c + v(0, 0, 0.005), along: v(0, 0, -1), [(0, 0), (0, 0.515), (0.0015, 0.515), (0.0015, 0)], sides: 60) }
            part("sleeve", out: v(0, 0, -0.3), anchor: c + v(-0.3, -0.25, -0.004)) { s in s.turned(.yellow, from: c + v(0, 0, -0.004), along: v(0, 0, -1), [(0, 0), (0, 0.515), (0.0015, 0.515), (0.0015, 0)], sides: 60) }
            part("stand", out: v(0, -0.2, 0), anchor: v(0, 0.3, 0.06)) { s in s.at(v(0, 0, 0.08)) { $0.lightStand(top: 1.5, foot: 0.4) }; for h in [Float(0.49), 1.51] { s.block(.black, v(0, h, 0.03), v(0.03, 0.05, 0.09), round: 0.005) } }
        } else if model == "poly" {
            part("white", out: v(0, 0, -0.14), anchor: v(-0.2, 1.4, -0.02)) { s in s.block(.white, v(0, 1.02, -0.013), v(1.22, 1.9, 0.024), round: 0.004) }
            part("black", out: v(0, 0, 0.14), anchor: v(0.25, 1.1, 0.02)) { s in s.block(.black, v(0, 1.02, 0.013), v(1.22, 1.9, 0.024), round: 0.004) }
            part("clamp", out: v(0, 0.1, 0.24), anchor: v(0, 1.5, 0.05)) { s in s.block(.steel, v(0, 1.45, 0.05), v(0.14, 0.05, 0.05)); for q in [Float(-1), 1] { s.block(.steel, v(0.06 * q, 1.45, -0.002), v(0.028, 0.22, 0.072), round: 0.003) } }
            part("stand", out: v(0, -0.22, 0.1), anchor: v(0, 0.5, 0.1)) { s in s.at(v(0, 0, 0.1)) { $0.lightStand(top: 1.45, foot: 0.5, finish: .steel) } }
        } else {
            part("mirror", out: v(0, 0, -0.18), anchor: v(0.2, 1.65, -0.01)) { s in s.at(v(0, 1.45, 0), turned: 0.25, about: v(1, 0, 0)) { $0.block(.steel, v(0, 0, -0.012), v(1.0, 1.0, 0.005), round: 0.001) } }
            part("back", out: v(0, 0, 0.12), anchor: v(-0.3, 1.2, 0.05)) { s in s.at(v(0, 1.45, 0), turned: 0.25, about: v(1, 0, 0)) { b in b.block(.wood, v(0, 0, 0.004), v(1.04, 1.04, 0.022)); for x in [Float(-0.25), 0.25] { b.block(.metal, v(x, 0, 0.022), v(0.04, 1.0, 0.014)) } } }
            part("yoke", out: v(0, -0.12, 0.08), anchor: v(0.56, 1.2, 0)) { s in s.pipe(.black, [v(-0.56, 1.45, 0), v(-0.56, 0.9, 0), v(-0.52, 0.86, 0), v(0.52, 0.86, 0), v(0.56, 0.9, 0), v(0.56, 1.45, 0)], 0.0145, isSmooth: false); for q in [Float(-1), 1] { s.tee(v(0.57 * q, 1.45, 0), axis: v(q, 0, 0), 0.035) } }
            part("stand", out: v(0, -0.32, 0), anchor: v(0, 0.4, 0)) { s in s.lightStand(top: 0.86, foot: 0.55, finish: .steel) }
        }
    }

    private mutating func clamps(_ model: String) {
        switch model {
        case "cardellini":
            part("body", out: .zero, anchor: v(-0.05, 0.12, 0)) { s in s.block(.grey, v(-0.045, 0.1, 0), v(0.03, 0.2, 0.034), round: 0.005); s.block(.grey, v(-0.01, 0.185, 0), v(0.09, 0.03, 0.034), round: 0.005) }
            part("jaws", out: v(0.12, 0, 0), anchor: v(0.03, 0.06, 0)) { s in for (y, q) in [(Float(0.115), Float(1)), (0.035, -1)] { s.block(.steel, v(0.01, y, 0), v(0.09, 0.022, 0.05), round: 0.003); s.block(.rubber, v(0.012, y - 0.0125 * q, 0), v(0.08, 0.004, 0.046), round: 0.001) } }
            part("screw", out: v(0.02, -0.14, 0), anchor: v(0.01, -0.03, 0)) { s in s.bar(.steel, v(0.01, -0.07, 0), v(0.01, 0.105, 0), 0.007); s.block(.black, v(0.01, -0.075, 0), v(0.09, 0.014, 0.018), round: 0.006) }
            part("spigot", out: v(-0.14, 0.04, 0), anchor: v(-0.09, 0.12, 0)) { s in s.bar(.steel, v(-0.055, 0.12, 0), v(-0.135, 0.12, 0), 0.008); s.turned(.steel, from: v(-0.1, 0.12, 0), along: v(-1, 0, 0), [(0, 0.008), (0, 0.0092), (0.02, 0.0092), (0.02, 0.006), (0.027, 0.006), (0.027, 0.0092), (0.036, 0.0092), (0.036, 0)], sides: 20) }
            action("squeeze", ["jaws", "screw"], slide: v(0, 0.04, 0))
        case "spring":
            part("jaws", out: v(0, 0.1, 0), anchor: v(0, 0.17, 0)) { s in for q in [Float(-1), 1] { s.at(v(0.012 * q, 0.1, 0), turned: -0.2 * q, about: v(0, 0, 1)) { $0.block(.steel, v(0, 0.045, 0), v(0.008, 0.095, 0.026), round: 0.003); $0.block(.orange, v(-0.004 * q, 0.092, 0), v(0.014, 0.024, 0.03), round: 0.005) } } }
            part("spring", out: v(0, 0, 0.09), anchor: v(0, 0.1, 0.012)) { s in s.pipe(.steel, (0 ... 40).map { let a = Float($0) / 40 * 5 * 2 * .pi; return v(cos(a) * 0.011, 0.1 + sin(a) * 0.011, -0.011 + 0.022 * Float($0) / 40) }, 0.0016, sides: 8) }
            part("grips", out: v(0, -0.1, 0), anchor: v(0.035, 0.04, 0)) { s in for q in [Float(-1), 1] { s.at(v(0.012 * q, 0.1, 0), turned: 0.42 * q, about: v(0, 0, 1)) { $0.block(.steel, v(0, -0.042, 0), v(0.008, 0.08, 0.026), round: 0.003); $0.block(.orange, v(0, -0.064, 0), v(0.013, 0.05, 0.03), round: 0.006) } } }
        default:
            part("body", out: .zero, anchor: v(-0.03, 0.14, 0)) { s in s.block(.grey, v(-0.05, 0.1, 0), v(0.026, 0.17, 0.032), round: 0.006); s.block(.grey, v(-0.005, 0.18, 0), v(0.1, 0.028, 0.032), round: 0.006); s.block(.rubber, v(0.018, 0.163, 0), v(0.045, 0.006, 0.03), round: 0.002) }
            part("jaws", out: v(0.12, 0, 0), anchor: v(0.02, 0.05, 0)) { s in s.block(.grey, v(-0.005, 0.056, 0), v(0.1, 0.028, 0.032), round: 0.006); s.slab(.rubber, [SIMD2(-0.02, 0.012), SIMD2(0.02, 0), SIMD2(0.02, -0.004), SIMD2(-0.02, -0.004)], thick: 0.03, at: v(0.02, 0.076, 0)) }
            part("screw", out: v(0.02, -0.15, 0), anchor: v(0.018, 0, 0)) { s in s.bar(.steel, v(0.0, -0.05, 0), v(0.0, 0.05, 0), 0.0065); s.bar(.steel, v(-0.045, -0.05, 0), v(0.045, -0.05, 0), 0.0045); for q in [Float(-1), 1] { s.ball(.black, v(0.045 * q, -0.05, 0), 0.0075) } }
            part("spigot", out: v(-0.15, 0.02, 0), anchor: v(-0.1, 0.1, 0)) { s in s.turned(.steel, from: v(-0.06, 0.1, 0), along: v(-1, 0, 0), [(0, 0.01), (0.012, 0.01), (0.012, 0.0079), (0.05, 0.0079), (0.05, 0.0058), (0.058, 0.0058), (0.058, 0.0079), (0.072, 0.0079), (0.072, 0)], sides: 22) }
            action("squeeze", ["jaws", "screw"], slide: v(0, 0.055, 0))
        }
    }

    private mutating func appleBoxes(_ model: String) {
        let heights: [(String, Float)] = model == "full" ? [("full", 0.2)] : [("full", 0.2), ("half", 0.1), ("quarter", 0.05), ("pancake", 0.025)]
        var y: Float = 0
        for (i, (id, h)) in heights.enumerated() {
            let base = y
            part(id, out: v(0, 0.13 * Float(i), 0), anchor: v(0.2, base + h / 2, 0.15)) { s in
                s.at(v(0, base, 0), turned: 0.06 * Float(i), about: v(0, 1, 0)) { b in
                    if h > 0.04 {
                        for (c, q) in [(v(0, h - 0.009, 0), v(0.51, 0.018, 0.305)), (v(0, 0.009, 0), v(0.51, 0.018, 0.305)), (v(0, h / 2, 0.143), v(0.51, h - 0.034, 0.018)), (v(0, h / 2, -0.143), v(0.51, h - 0.034, 0.018))] { b.block(.wood, c, q, round: 0.003) }
                        for q in [Float(-1), 1] { b.block(.wood, v(0.245 * q, h * 0.76, 0), v(0.018, h * 0.4, 0.27), round: 0.002); b.block(.wood, v(0.245 * q, h * 0.2, 0), v(0.018, h * 0.36, 0.27), round: 0.002); for z in [Float(-0.105), 0.105] { b.block(.wood, v(0.245 * q, h * 0.5, z), v(0.018, h * 0.4, 0.07), round: 0.002) } }
                    } else { b.block(.wood, v(0, h / 2, 0), v(0.51, h, 0.305), round: 0.003) }
                    b.block(.red, v(0.16, h + 0.0004, 0.1), v(0.07, 0.0012, 0.035), round: 0.0003)
                }
            }
            y += h
        }
    }

    private mutating func sandbag(_ model: String) {
        part("sacks", out: .zero, anchor: v(0.12, 0.08, 0.06)) { s in
            for q in [Float(-1), 1] {
                s.at(v(0.135 * q, 0.052, 0), turned: -0.1 * q, about: v(0, 0, 1)) { $0.cushion(model == "shot" ? .cloth : .orange, .zero, v(0.22, 0.1, 0.3), seam: .black) }
            }
        }
        part("strap", out: v(0, 0.12, 0), anchor: v(0, 0.12, 0.05)) { s in s.pipe(.black, [v(-0.03, 0.075, -0.09), v(-0.012, 0.14, -0.05), v(0.012, 0.14, 0.05), v(0.03, 0.075, 0.09)], 0.0095); s.block(.black, v(0, 0.062, 0), v(0.09, 0.008, 0.26), round: 0.003); for q in [Float(-1), 1] { s.block(.yellow, v(0, 0.0665, 0.112 * q), v(0.075, 0.0016, 0.006), round: 0.0006) } }
        part("ring", out: v(0, 0.12, 0.16), anchor: v(0, 0.13, 0.12)) { s in s.block(.black, v(0, 0.075, 0.14), v(0.03, 0.03, 0.004), round: 0.001); s.ring(.steel, v(0, 0.1, 0.142), axis: v(0, 0, 1), 0.021, 0.0035, sides: 24) }
    }

    // MARK: Things that move the camera

    /// A camera small enough to ride along.
    private static func rider(_ s: inout Sculpt, at p: SIMD3<Float>, scale: Float = 1) {
        s.at(p) { c in
            c.block(.paint, v(0, 0.02, 0.09) * scale, v(0.12, 0.13, 0.18) * scale, round: 0.008)
            c.block(.grey, v(0, 0.02, 0.2) * scale, v(0.09, 0.11, 0.05) * scale, round: 0.006)
            c.at(v(0, 0.02, 0)) { $0.primeLens(length: 0.1 * scale, radius: 0.04 * scale) }
            c.at(v(0, 0.02, 0)) { $0.hood(at: -0.108 * scale, wide: 0.17 * scale, high: 0.125 * scale, deep: 0.07 * scale, hasTrays: true) }
            c.bar(.rubber, v(0, 0.125, 0.02) * scale, v(0, 0.125, 0.17) * scale, 0.011 * scale)
            for z in [Float(0.035), 0.15] { c.block(.grey, v(0, 0.1, z) * scale, v(0.016, 0.04, 0.016) * scale) }
        }
    }

    private mutating func dolly(_ model: String) {
        if model == "slider" {
            let y: Float = 0.62
            part("legs", out: v(0, -0.18, 0), anchor: v(-0.5, 0.35, 0)) { s in for q in [Float(-1), 1] { s.at(v(0.5 * q, 0, 0)) { $0.lightStand(top: y - 0.03, foot: 0.34) } } }
            part("rail", out: .zero, anchor: v(0.35, y, 0)) { s in for z in [Float(-0.045), 0.045] { s.bar(.black, v(-0.6, y, z), v(0.6, y, z), 0.0125, sides: 20) }; for q in [Float(-1), 1] { s.block(.grey, v(0.605 * q, y, 0), v(0.03, 0.045, 0.14), round: 0.006) }; for i in -5 ... 5 { s.block(.white, v(Float(i) * 0.1, y - 0.02, 0.0), v(0.0016, 0.001, i % 5 == 0 ? 0.03 : 0.016), round: 0.0003) } }
            part("carriage", out: v(0, 0.14, 0), anchor: v(0.06, y + 0.03, 0.05)) { s in s.block(.grey, v(0, y + 0.024, 0), v(0.15, 0.026, 0.15), round: 0.005); for x in [Float(-0.05), 0.05] { for z in [Float(-0.045), 0.045] { s.bar(.black, v(x, y + 0.002, z * 1.42 - 0.007), v(x, y + 0.002, z * 1.42 + 0.007), 0.013, sides: 18) } } }
            part("brake", out: v(0.12, 0.06, 0.12), anchor: v(0.08, y + 0.02, 0.09)) { s in s.knob(.red, v(0.04, y + 0.024, 0.075), axis: v(0, 0, 1), 0.014, 0.022) }
            part("camera", out: v(0, 0.36, 0), anchor: v(0.04, y + 0.22, 0.05)) { s in s.turned(.paint, from: v(0, y + 0.036, 0.02), along: v(0, 1, 0), [(0, 0), (0, 0.045), (0.03, 0.045), (0.06, 0.03), (0.07, 0.036), (0.08, 0.036), (0.08, 0)], sides: 28); Self.rider(&s, at: v(0, y + 0.19, -0.06)) }
            action("roll", ["carriage", "brake", "camera"], slide: v(0.86, 0, 0), rest: 0.5)
            return
        }
        let isTrack = model == "track", deck: Float = isTrack ? 0.21 : 0.2
        if isTrack {
            part("rails", out: v(0, -0.12, 0), anchor: v(0.31, 0.08, 1.0)) { s in for x in [Float(-0.31), 0.31] { s.bar(.metal, v(x, 0.075, -1.25), v(x, 0.075, 1.25), 0.019, sides: 22) }; for i in -2 ... 2 { s.block(.metal, v(0, 0.045, 0.56 * Float(i)), v(0.68, 0.026, 0.05), round: 0.004) } }
            part("wedges", out: v(0, -0.2, 0), anchor: v(0.36, 0.02, 0.6)) { s in for x in [Float(-0.33), 0.33] { for z in [Float(-0.56), 0, 0.56, 1.12, -1.12] { s.slab(.wood, [SIMD2(-0.06, 0), SIMD2(0.06, 0), SIMD2(0.06, 0.03), SIMD2(-0.06, 0.006)], thick: 0.06, at: v(x, 0.001, z)) } } }
        }
        part("wheels", out: v(0, -0.02, 0), anchor: v(0.36, 0.12, 0.4)) { s in
            for x in [Float(-0.31), 0.31] {
                for z in [Float(-0.42), 0.42] {
                    if isTrack { for (dx, dz) in [(-0.024, -0.05), (0.024, -0.05), (-0.024, 0.05), (0.024, 0.05)] as [(Float, Float)] { s.at(v(x + dx, 0.112, z + dz), turned: dx > 0 ? 0.8 : -0.8, about: v(0, 0, 1)) { $0.bar(.red, v(-0.011, 0, 0), v(0.011, 0, 0), 0.031, sides: 22) } }; s.block(.metal, v(x, 0.16, z), v(0.11, 0.022, 0.17), round: 0.004) } else { for dx in [Float(-0.03), 0.03] { s.bar(.rubber, v(x + dx - 0.02, 0.1, z), v(x + dx + 0.02, 0.1, z), 0.1, sides: 30); s.bar(.metal, v(x + dx - 0.022, 0.1, z), v(x + dx + 0.022, 0.1, z), 0.052, sides: 24) } }
                }
            }
        }
        part("deck", out: v(0, 0.1, 0), anchor: v(-0.28, deck, 0.4)) { s in s.block(isTrack ? .wood : .grey, v(0, deck, 0), v(0.76, 0.03, 1.12), round: 0.006); s.block(.black, v(0, deck + 0.016, 0), v(0.7, 0.003, 1.06), round: 0.001); for x in [Float(-0.36), 0.36] { s.block(.metal, v(x, deck, 0), v(0.03, 0.042, 1.14), round: 0.004) } }
        part("push", out: v(0, 0.12, 0.34), anchor: v(0.2, deck + 0.8, 0.62)) { s in s.pipe(.steel, [v(-0.26, deck, 0.52), v(-0.26, deck + 0.7, 0.66), v(-0.23, deck + 0.78, 0.68), v(0.23, deck + 0.78, 0.68), v(0.26, deck + 0.7, 0.66), v(0.26, deck, 0.52)], 0.0145, isSmooth: false); s.bar(.rubber, v(-0.17, deck + 0.78, 0.68), v(0.17, deck + 0.78, 0.68), 0.018) }
        part("seat", out: v(0.22, 0.2, 0.1), anchor: v(0.2, deck + 0.44, 0.24)) { s in s.bar(.steel, v(0.2, deck, 0.24), v(0.2, deck + 0.38, 0.24), 0.02); s.turned(.black, from: v(0.2, deck + 0.38, 0.24), along: v(0, 1, 0), [(0, 0), (0, 0.13), (0.02, 0.155), (0.045, 0.15), (0.055, 0.12), (0.055, 0)], sides: 32) }
        part("column", out: v(0, 0.24, -0.08), anchor: v(0.05, deck + 0.4, -0.14)) { s in
            s.turned(.metal, from: v(0, deck + 0.015, -0.14), along: v(0, 1, 0), [(0, 0), (0, 0.13), (0.02, 0.13), (0.03, 0.066), (0.36, 0.06), (0.36, 0)], sides: 34)
            s.bar(.steel, v(0, deck + 0.34, -0.14), v(0, deck + 0.68, -0.14), 0.044, sides: 28)
            s.turned(.paint, from: v(0, deck + 0.68, -0.14), along: v(0, 1, 0), [(0, 0), (0, 0.075), (0.026, 0.075), (0.026, 0)], sides: 32)
        }
        part("camera", out: v(0, 0.48, -0.1), anchor: v(0.06, deck + 1.0, -0.1)) { s in let y = deck + 0.71; s.turned(.paint, from: v(0, y, -0.14), along: v(0, 1, 0), [(0, 0), (0, 0.06), (0.03, 0.06), (0.03, 0)], sides: 30); s.block(.paint, v(0, y + 0.075, -0.14), v(0.08, 0.1, 0.09), round: 0.012); s.block(.grey, v(0, y + 0.135, -0.14), v(0.09, 0.02, 0.2)); Self.rider(&s, at: v(0, y + 0.225, -0.26), scale: 1.15); s.bar(.black, v(0.05, y + 0.08, -0.1), v(0.12, y - 0.02, 0.28), 0.0085) }
        action("roll", ["wheels", "deck", "push", "seat", "column", "camera"], slide: v(0, 0, isTrack ? 1.3 : 0.7), rest: 0.5)
        action("lift", ["camera"], slide: v(0, 0.3, 0))
    }

    private mutating func crane(_ model: String) {
        let pivot: Float = 1.25, reach: Float = model == "telescopic" ? 2.9 : 2.1, back: Float = 0.95, lift: Float = 0.24
        func along(_ d: Float) -> SIMD3<Float> { v(0, pivot + sin(lift) * d, -cos(lift) * d) }
        part("base", out: v(0, -0.25, 0), anchor: v(0.24, 0.5, 0.1)) { s in s.lightStand(top: pivot - 0.1, foot: 0.72, finish: .grey); s.bar(.grey, v(0, 0.2, 0), v(0, pivot - 0.12, 0), 0.032, sides: 22) }
        part("pivot", out: v(0.2, 0, 0), anchor: v(0.07, pivot, 0)) { s in s.turned(.steel, from: v(0, pivot - 0.12, 0), along: v(0, 1, 0), [(0, 0), (0, 0.06), (0.04, 0.06), (0.04, 0)], sides: 28); for q in [Float(-1), 1] { s.block(.steel, v(0.052 * q, pivot - 0.02, 0), v(0.014, 0.16, 0.09), round: 0.005) }; s.bar(.steel, v(-0.075, pivot, 0), v(0.075, pivot, 0), 0.013) }
        part("arm", out: v(0, 0.2, 0), anchor: along(reach * 0.55) + v(0.02, 0.03, 0)) { s in
            if model == "telescopic" { for (i, w) in [Float(0.1), 0.078, 0.058].enumerated() { let a = along(i == 0 ? -back * 0.6 : reach * (0.3 + 0.27 * Float(i - 1))), b = along(reach * (0.36 + 0.3 * Float(i))); let m = (a + b) / 2; s.at(m, turned: -lift, about: v(-1, 0, 0)) { $0.block(i == 0 ? .paint : .metal, .zero, v(w, w * 1.3, simd_length(b - a)), round: 0.006) } } } else { for dy in [Float(-0.045), 0.045] { s.bar(.metal, along(-back) + v(0, dy, 0), along(reach) + v(0, dy, 0), 0.0185, sides: 18) }; for i in 0 ..< 8 { let d = -back + (reach + back) * (Float(i) + 0.5) / 8; s.bar(.metal, along(d) + v(0, -0.045, 0), along(d + 0.12) + v(0, 0.045, 0), 0.006, sides: 8) } }
        }
        part("weights", out: v(0, 0.05, 0.45), anchor: along(-back) + v(0.13, 0, 0)) { s in s.bar(.steel, along(-back) - v(0.16, 0, 0), along(-back) + v(0.16, 0, 0), 0.014); for i in 0 ..< 3 { for q in [Float(-1), 1] { s.bar(.black, along(-back) + v((0.045 + 0.034 * Float(i)) * q - 0.014, 0, 0), along(-back) + v((0.045 + 0.034 * Float(i)) * q + 0.014, 0, 0), 0.11, sides: 34) } } }
        let tip = along(reach)
        action("lift", ["arm", "weights"], at: v(0, pivot, 0), axis: v(1, 0, 0), angle: 1.0, rest: 0.55, level: ["head": tip, "camera": tip])
        part("head", out: v(0, -0.12, -0.24), anchor: tip + v(0.09, -0.16, 0)) { s in s.turned(.paint, from: tip, along: v(0, -1, 0), [(0, 0), (0, 0.05), (0.06, 0.05), (0.06, 0)], sides: 28); s.pipe(.paint, [tip + v(0, -0.06, 0), tip + v(0.1, -0.08, 0), tip + v(0.115, -0.13, 0), tip + v(0.115, -0.25, 0)], 0.017); s.turned(.grey, from: tip + v(0.115, -0.25, 0), along: v(-1, 0, 0), [(-0.03, 0), (-0.03, 0.042), (0.03, 0.042), (0.03, 0)], sides: 26) }
        part("camera", out: v(0, -0.36, -0.34), anchor: tip + v(-0.05, -0.3, -0.05)) { s in Self.rider(&s, at: tip + v(0, -0.27, -0.06)) }
        part("control", out: v(0.2, 0.1, 0.3), anchor: v(0.36, 0.95, 0.75)) { s in s.at(v(0.36, 0, 0.75)) { $0.lightStand(top: 0.92, foot: 0.32) }; s.block(.paint, v(0.36, 1.06, 0.75), v(0.26, 0.17, 0.03), round: 0.006); s.block(.screen, v(0.36, 1.065, 0.767), v(0.235, 0.135, 0.003), round: 0.001); s.block(.grey, v(0.36, 0.945, 0.79), v(0.24, 0.024, 0.1)); for x in [Float(-0.07), 0.07] { s.bar(.steel, v(0.36 + x, 0.957, 0.79), v(0.36 + x, 0.985, 0.79), 0.004); s.ball(.black, v(0.36 + x, 0.99, 0.79), 0.012) } }
    }

    private mutating func stabiliser(_ model: String) {
        switch model {
        case "gimbal":
            let y: Float = 0.62
            part("grip", out: v(0, -0.16, 0.05), anchor: v(0.02, 0.14, 0.09)) { s in s.bar(.black, v(0, 0.03, 0.1), v(0, 0.3, 0.1), 0.021, sides: 26); s.block(.grey, v(0, 0.33, 0.095), v(0.056, 0.075, 0.06), round: 0.012); s.block(.readout, v(0, 0.345, 0.127), v(0.036, 0.036, 0.003), round: 0.001); s.knob(.black, v(0, 0.312, 0.126), axis: v(0, 0, 1), 0.011, 0.01); for i in 0 ..< 3 { let a = Float(i) / 3 * 2 * .pi; s.bar(.black, v(0, 0.035, 0.1), v(cos(a) * 0.13, 0.008, 0.1 + sin(a) * 0.13), 0.009) } }
            part("pan", out: v(0, -0.05, 0.12), anchor: v(0.03, 0.4, 0.1)) { s in s.turned(.grey, from: v(0, 0.372, 0.1), along: v(0, 1, 0), [(0, 0), (0, 0.032), (0.05, 0.032), (0.05, 0)], sides: 32); s.pipe(.grey, [v(0, 0.41, 0.12), v(0, 0.42, 0.2), v(0, 0.47, 0.235), v(0, y, 0.235)], 0.0125) }
            part("roll", out: v(0, 0.03, 0.18), anchor: v(0, y + 0.02, 0.235)) { s in s.turned(.grey, from: v(0, y, 0.25), along: v(0, 0, -1), [(0, 0), (0, 0.032), (0.05, 0.032), (0.05, 0)], sides: 32); s.pipe(.grey, [v(-0.02, y, 0.2), v(-0.09, y, 0.198), v(-0.125, y, 0.17), v(-0.125, y, 0.05)], 0.0125) }
            part("tilt", out: v(-0.17, 0, 0), anchor: v(-0.13, y, 0.03)) { s in s.turned(.grey, from: v(-0.145, y, 0.03), along: v(1, 0, 0), [(0, 0), (0, 0.032), (0.05, 0.032), (0.05, 0)], sides: 32); s.pipe(.grey, [v(-0.095, y, 0.03), v(-0.09, y - 0.05, 0.03), v(-0.07, y - 0.082, 0.03), v(0.04, y - 0.085, 0.03)], 0.01) }
            part("plate", out: v(0, -0.1, -0.12), anchor: v(0.02, y - 0.08, -0.03)) { s in s.block(.metal, v(0, y - 0.072, 0.02), v(0.05, 0.012, 0.16), round: 0.003); s.knob(.red, v(0.026, y - 0.072, 0.03), axis: v(1, 0, 0), 0.009, 0.014) }
            part("camera", out: v(0, 0.16, -0.12), anchor: v(0.03, y + 0.05, 0)) { s in s.block(.paint, v(0, y, 0.02), v(0.125, 0.085, 0.045), round: 0.012); s.block(.rubber, v(0.052, y - 0.002, 0.008), v(0.034, 0.08, 0.06), round: 0.013); s.block(.paint, v(0, y + 0.045, 0.022), v(0.046, 0.022, 0.04), round: 0.008); s.at(v(0, y, 0.0)) { $0.primeLens(length: 0.085, radius: 0.034) } }
            action("tilt", ["plate", "camera"], at: v(0, y, 0.03), axis: v(1, 0, 0), angle: 1.3, rest: 0.5)
        case "shoulder":
            let y: Float = 0.3
            part("pad", out: v(0, -0.12, 0.05), anchor: v(0, 0.18, 0.16)) { s in s.pipe(.foam, [v(0, 0.13, 0.24), v(0, 0.19, 0.2), v(0, 0.2, 0.13), v(0, 0.14, 0.09)], 0.042, sides: 16); s.block(.grey, v(0, 0.225, 0.16), v(0.07, 0.014, 0.17)) }
            part("rods", out: .zero, anchor: v(0.03, 0.245, -0.05)) { s in for x in [Float(-0.03), 0.03] { s.bar(.steel, v(x, 0.245, 0.34), v(x, 0.245, -0.2), 0.0075) } }
            part("handles", out: v(0, -0.12, -0.16), anchor: v(0.13, 0.17, -0.14)) { s in s.block(.grey, v(0, 0.245, -0.14), v(0.1, 0.026, 0.026)); for q in [Float(-1), 1] { s.bar(.grey, v(0.045 * q, 0.245, -0.14), v(0.13 * q, 0.235, -0.14), 0.008); s.bar(.rubber, v(0.13 * q, 0.24, -0.14), v(0.145 * q, 0.12, -0.15), 0.0165, sides: 20) } }
            part("weight", out: v(0, 0, 0.2), anchor: v(0.04, y, 0.34)) { s in s.block(.black, v(0, y, 0.325), v(0.1, 0.13, 0.016)); s.block(.grey, v(0, y, 0.362), v(0.098, 0.136, 0.054), round: 0.008) }
            part("camera", out: v(0, 0.18, 0), anchor: v(0.05, y + 0.08, 0.08)) { s in Self.rider(&s, at: v(0, y + 0.02, 0)) }
            part("finder", out: v(-0.16, 0.1, 0), anchor: v(-0.11, y + 0.07, 0.03)) { s in s.bar(.steel, v(-0.03, y + 0.115, 0.03), v(-0.11, y + 0.115, 0.03), 0.006); s.turned(.paint, from: v(-0.11, y + 0.08, 0), along: v(0, 0, 1), [(0, 0), (0, 0.021), (0.08, 0.022), (0.1, 0.018), (0.1, 0)], sides: 26); s.turned(.rubber, from: v(-0.11, y + 0.08, 0.098), along: v(0, 0, 1), [(0, 0.016), (0.012, 0.02), (0.03, 0.03), (0.03, 0.026), (0.008, 0.012)], sides: 26) }
        default:
            let y: Float = 1.32
            part("vest", out: v(0.25, 0, 0.3), anchor: v(0.3, 1.3, 0.62)) { s in
                for (h, w) in [(Float(1.44), Float(0.17)), (1.3, 0.19), (1.08, 0.165)] { s.pipe(.foam, (0 ... 14).map { let a = Float($0) / 14 * 2 * .pi * 0.94 + 0.2; return v(0.32 + sin(a) * w, h, 0.62 + cos(a) * w * 0.72) }, 0.03, sides: 12) }
                s.block(.grey, v(0.32, 1.27, 0.475), v(0.09, 0.44, 0.018), round: 0.006)
                for q in [Float(-1), 1] { s.pipe(.foam, [v(0.32 + 0.085 * q, 1.46, 0.5), v(0.32 + 0.09 * q, 1.6, 0.6), v(0.32 + 0.085 * q, 1.46, 0.75)], 0.027, sides: 12); s.block(.red, v(0.32 + 0.12 * q, 1.3, 0.49), v(0.03, 0.045, 0.02), round: 0.004) }
                s.block(.steel, v(0.22, 1.15, 0.46), v(0.1, 0.045, 0.045), round: 0.006)
            }
            part("arm", out: v(0.1, 0.05, 0.12), anchor: v(0.14, 1.13, 0.3)) { s in
                for (a, b) in [(v(0.17, 1.15, 0.45), v(0.15, 1.2, 0.24)), (v(0.13, 1.19, 0.22), v(0.045, 1.13, 0.04))] {
                    let side = simd_normalize(simd_cross(b - a, v(0, 1, 0))) * 0.017
                    for q in [Float(-1), 1] { s.bar(.black, a + side * q + v(0, 0.018, 0), b + side * q + v(0, 0.018, 0), 0.0075); s.bar(.black, a + side * q - v(0, 0.018, 0), b + side * q - v(0, 0.018, 0), 0.0075) }
                    s.pipe(.steel, (0 ... 60).map { let t = Float($0) / 60, w = t * 14 * 2 * .pi; let u = simd_normalize(b - a), x = simd_normalize(simd_cross(u, v(0, 1, 0))), z = simd_cross(u, x); return a + (b - a) * (0.08 + 0.84 * t) + (x * cos(w) + z * sin(w)) * 0.012 }, 0.0022, sides: 6)
                    s.bar(.grey, a - v(0, 0.036, 0), a + v(0, 0.036, 0), 0.015); s.bar(.grey, b - v(0, 0.036, 0), b + v(0, 0.036, 0), 0.015)
                }
            }
            part("gimbal", out: v(-0.12, 0.02, 0), anchor: v(-0.03, 1.16, 0)) { s in s.ring(.steel, v(0, 1.17, 0), axis: v(0, 1, 0), 0.036, 0.007); s.turned(.rubber, from: v(0, 1.06, 0), along: v(0, 1, 0), [(0, 0.018), (0.01, 0.024), (0.08, 0.022), (0.088, 0.018)], sides: 28) }
            part("post", out: .zero, anchor: v(-0.02, 0.9, 0)) { s in s.bar(.black, v(0, 0.55, 0), v(0, y - 0.02, 0), 0.02, sides: 26); for h in [Float(0.72), 0.98] { s.turned(.grey, from: v(0, h, 0), along: v(0, 1, 0), [(0, 0.02), (0, 0.026), (0.03, 0.026), (0.03, 0.02)], sides: 26); s.knob(.red, v(0.024, h + 0.015, 0), axis: v(1, 0, 0), 0.009, 0.014) } }
            part("stage", out: v(0, 0.12, 0), anchor: v(0.05, y, 0.05)) { s in s.block(.grey, v(0, y, 0), v(0.13, 0.026, 0.2), round: 0.005); s.block(.metal, v(0, y + 0.02, 0), v(0.06, 0.012, 0.22), round: 0.003); s.knob(.red, v(0.065, y, 0.06), axis: v(1, 0, 0), 0.011, 0.018) }
            part("camera", out: v(0, 0.3, 0), anchor: v(0.05, y + 0.2, 0)) { s in Self.rider(&s, at: v(0, y + 0.095, -0.09)) }
            part("sled", out: v(0, -0.22, 0), anchor: v(0.02, 0.52, 0.18)) { s in s.bar(.black, v(0, 0.52, -0.26), v(0, 0.52, 0.24), 0.0125, sides: 18); s.block(.grey, v(0, 0.52, 0), v(0.07, 0.06, 0.09), round: 0.008); for q in [Float(-0.04), 0.045] { s.block(.black, v(q, 0.47, 0.24), v(0.075, 0.13, 0.055), round: 0.007) } }
            part("screen", out: v(0, -0.16, -0.24), anchor: v(0, 0.6, -0.27)) { s in s.at(v(0, 0.59, -0.27), turned: -0.6, about: v(1, 0, 0)) { m in m.block(.paint, .zero, v(0.17, 0.11, 0.022), round: 0.005); m.block(.screen, v(0, 0, 0.012), v(0.15, 0.09, 0.003), round: 0.001) } }
        }
    }
}

extension Sculpt {
    /// A handle that sticks out of a screw.
    mutating func tee(_ base: SIMD3<Float>, axis: SIMD3<Float>, _ size: Float) {
        let z = simd_normalize(axis), side: SIMD3<Float> = abs(z.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        bar(.steel, base, base + z * size * 0.8, size * 0.2)
        bar(.steel, base + z * size * 0.8 - side * size * 0.75, base + z * size * 0.8 + side * size * 0.75, size * 0.19)
    }

    /// Two round jaws and a handle: what holds an arm on a stand.
    mutating func gripHead(at p: SIMD3<Float>) {
        turned(.steel, from: p + v(0, -0.012, 0), along: v(0, 1, 0), [(0, 0.009), (0, 0.018), (0.045, 0.018), (0.045, 0.009)], sides: 24)
        for (z, thick) in [(Float(0.014), Float(0.012)), (0.028, 0.012), (0.042, 0.007)] { turned(.steel, from: p + v(0, 0.012, z), along: v(0, 0, 1), [(0, 0), (0, 0.032), (0.002, 0.034), (thick - 0.002, 0.034), (thick, 0.032), (thick, 0)], sides: 32) }
        tee(p + v(0, 0.012, 0.05), axis: v(0, 0, 1), 0.046)
        tee(p + v(-0.018, 0.012, 0), axis: v(-1, 0, 0), 0.022)
    }

    /// Two sacks over a leg.
    mutating func saddleBag(at p: SIMD3<Float>, along d: SIMD3<Float>, _ size: Float) {
        let side = simd_normalize(simd_cross(d, v(0, 1, 0)))
        at(p, turned: atan2(side.x, side.z)) { b in
            for q in [Float(-1), 1] { b.at(v(0, -0.05 * size, 0.1 * size * q), turned: 0.95 * q, about: v(1, 0, 0)) { $0.cushion(.orange, .zero, v(0.2, 0.09, 0.17) * size, seam: .black) } }
            b.block(.black, v(0, 0.012 * size, 0), v(0.17, 0.012, 0.09) * size, round: 0.003)
            b.pipe(.black, [v(-0.05, 0.015, 0) * size, v(-0.03, 0.075, 0) * size, v(0.03, 0.075, 0) * size, v(0.05, 0.015, 0) * size], 0.0065 * size)
        }
    }
}
