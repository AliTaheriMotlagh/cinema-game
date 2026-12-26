import simd

// Sound, the set, and the rooms where a film is finished.

extension EquipmentModel {
    static let soundShelf: [(item: String, models: [String])] = [
        ("shotgun", ["short", "long", "hyper"]),
        ("lavalier", ["wireless", "wired"]),
        ("recorder", ["bag", "pocket", "cart"]),
        ("meter", ["incident", "spot"]),
        ("chart", ["colour", "grey"]),
        ("fog", ["hazer", "fogger"]),
        ("wind", ["drum", "fan"]),
        ("rain", ["bar", "tower"]),
        ("walkie", ["radio"]),
        ("makeup", ["kit"]),
        ("wardrobe", ["rail"]),
        ("mat", ["crash", "boxes"]),
        ("markers", ["balls"]),
        ("drives", ["cart", "field"]),
        ("edit", ["suite", "laptop"]),
        ("console", ["large", "small"]),
        ("grading", ["panel"]),
        ("foley", ["pit"]),
        ("projector", ["digital"]),
    ]
}

extension Bench {
    mutating func sound(_ item: String, _ model: String) -> Bool {
        switch item {
        case "shotgun": shotgun(model)
        case "lavalier": lavalier(model)
        case "recorder": recorder(model)
        case "meter": lightMeter(model)
        case "chart": chart(model)
        case "fog": fog(model)
        case "wind": wind(model)
        case "rain": rain(model)
        case "walkie": walkie()
        case "makeup": makeup()
        case "wardrobe": wardrobe()
        case "mat": crashMat(model)
        case "markers": markers()
        case "drives": drives(model)
        case "edit": editSuite(model)
        case "console": console(model)
        case "grading": grading()
        case "foley": foley()
        case "projector": projector()
        default: return false
        }
        return true
    }

    // MARK: Microphones

    private mutating func shotgun(_ model: String) {
        let long: Float = switch model { case "long": 0.4; case "hyper": 0.15; default: 0.25 }
        let half = long / 2, c = v(0, 0, 0)
        part("pole", out: v(0, -0.2, 0.2), anchor: v(0, -0.32, 0.42)) { s in
            let a = v(0, -0.11, 0.03), d = simd_normalize(v(0, -0.5, 0.86))
            s.bar(.black, a, a + d * 0.55, 0.0125, sides: 22); s.bar(.black, a + d * 0.5, a + d * 1.05, 0.0155, sides: 22)
            s.turned(.steel, from: a + d * 0.49, along: d, [(0, 0.0125), (0, 0.019), (0.045, 0.019), (0.045, 0.0155)], sides: 24)
            s.turned(.steel, from: a - d * 0.012, along: d, [(0, 0.004), (0, 0.0145), (0.03, 0.0145), (0.03, 0.0125)], sides: 20)
        }
        part("mount", out: v(0, -0.14, 0), anchor: v(0, -0.06, 0.03)) { s in
            s.bar(.black, c + v(0, -0.055, -half * 0.62), c + v(0, -0.055, half * 0.72), 0.007)
            s.block(.grey, v(0, -0.082, 0.024), v(0.022, 0.05, 0.026), round: 0.005); s.knob(.red, v(0.011, -0.082, 0.024), axis: v(1, 0, 0), 0.012, 0.016)
            for z in [-half * 0.55, half * 0.6] { s.ring(.black, c + v(0, 0, z), axis: v(0, 0, 1), 0.034, 0.0035, sides: 30); for i in 0 ..< 4 { let a = Float(i) * .pi / 2 + 0.78; s.bar(.rubber, c + v(cos(a) * 0.033, sin(a) * 0.033, z), c + v(cos(a) * 0.0105, sin(a) * 0.0105, z), 0.0014, sides: 6) }; s.bar(.black, c + v(0, -0.035, z), c + v(0, -0.055, z), 0.005) }
        }
        part("tube", out: v(0, 0, -0.16), anchor: v(0, 0.01, -half * 0.6)) { s in
            if model == "hyper" { s.turned(.steel, from: c + v(0, 0, -half * 0.35), along: v(0, 0, -1), [(0, 0.0095), (0.004, 0.0105), (0.03, 0.0105), (0.036, 0.007), (0.037, 0)], sides: 28); for i in 0 ..< 7 { s.ring(.black, c + v(0, 0, -half * 0.35 - 0.006 - 0.0035 * Float(i)), axis: v(0, 0, 1), 0.0104, 0.0006, sides: 24) } } else {
                s.bar(.grey, c + v(0, 0, half * 0.18), c + v(0, 0, -half), 0.0095, sides: 26)
                // The slots that let sound from the side cancel itself out.
                for i in 0 ..< Int(long * 90) { let z = half * 0.06 - long * 0.5 * Float(i) / Float(Int(long * 90)); for q in [Float(-1), 1] { s.block(.black, c + v(0.0092 * q, 0, z), v(0.0014, 0.0085, 0.0021), round: 0.0004) } }
            }
        }
        part("capsule", out: v(0, 0.07, -0.02), anchor: v(0, 0.008, half * 0.22)) { s in let z = model == "hyper" ? -half * 0.3 : half * 0.24; s.turned(.brass, from: c + v(0, 0, z), along: v(0, 0, -1), [(0, 0), (0, 0.0088), (0.008, 0.0088), (0.008, 0)], sides: 28); s.turned(.black, from: c + v(0, 0, z - 0.0081), along: v(0, 0, -1), [(0, 0), (0, 0.007), (0.0006, 0.007), (0.0006, 0)], sides: 24) }
        part("body", out: v(0, 0, 0.12), anchor: v(0, 0.01, half * 0.62)) { s in s.bar(.grey, c + v(0, 0, model == "hyper" ? -half * 0.3 : half * 0.2), c + v(0, 0, half), 0.0105, sides: 26); s.block(.black, c + v(0, 0.0102, half * 0.5), v(0.004, 0.0015, 0.012), round: 0.0005) }
        part("cable", out: v(0.08, -0.05, 0.22), anchor: v(0.02, -0.04, half + 0.07)) { s in s.turned(.steel, from: c + v(0, 0, half), along: v(0, 0, 1), [(0, 0), (0, 0.0095), (0.036, 0.0095), (0.045, 0.006), (0.045, 0)], sides: 22); s.pipe(.rubber, [c + v(0, 0, half + 0.04), v(0.01, -0.02, half + 0.08), v(0.025, -0.09, half + 0.07), v(0.018, -0.16, half * 0.7 + 0.07), v(0.014, -0.22, 0.24)], 0.0032) }
        part("basket", out: v(0.17, 0.02, 0), anchor: v(0.036, 0.03, -half * 0.3)) { s in
            // A cage of plastic ribs under thin cloth: still air round the microphone.
            let r: Float = 0.047, a = -half - 0.035, b = half + 0.02
            for i in 0 ..< 12 { let t = Float(i) / 12 * 2 * .pi, o = v(cos(t), sin(t), 0) * r; s.pipe(.grey, [v(0, 0, a - 0.035), v(o.x * 0.75, o.y * 0.75, a - 0.02), v(o.x, o.y, a + 0.01), v(o.x, o.y, b - 0.01), v(o.x * 0.75, o.y * 0.75, b + 0.02), v(0, 0, b + 0.035)], 0.0013, sides: 5) }
            for i in 0 ... 5 { s.ring(.grey, v(0, 0, a + (b - a) * Float(i) / 5), axis: v(0, 0, 1), r, i == 2 ? 0.0035 : 0.0016, sides: 36) }
        }
        part("fur", out: v(0.36, 0.05, 0), anchor: v(0.05, 0.04, half * 0.2)) { s in
            let r: Float = 0.064, a = -half - 0.05, b = half + 0.035
            s.turned(.fur, from: v(0, 0, a - 0.045), along: v(0, 0, 1), [(0, 0), (0.008, r * 0.45), (0.03, r * 0.85), (0.055, r), (b - a + 0.03, r), (b - a + 0.06, r * 0.85), (b - a + 0.085, r * 0.42), (b - a + 0.09, 0)], sides: 40)
            // Tufts, or it would be a sausage.
            for i in 0 ..< 420 {
                let t = Float(i) * 2.39996, z = a - 0.03 + (b - a + 0.06) * (Float(i) + 0.5) / 420, e = min(1, min(z - (a - 0.05), b + 0.055 - z) / 0.05), o = v(cos(t), sin(t), 0), p = v(0, 0, z) + o * r * (0.55 + 0.45 * e) * 0.97
                s.bar(.fur, p, p + simd_normalize(o + v(0, -0.5, 0.35 * sin(Float(i)))) * 0.017, 0.0021, sides: 4)
            }
        }
    }

    private mutating func lavalier(_ model: String) {
        part("capsule", out: v(0, 0.12, 0), anchor: v(0, 0.245, 0)) { s in s.turned(.black, from: v(0, 0.232, 0), along: v(0, 1, 0), [(0, 0), (0, 0.0042), (0.014, 0.0042), (0.017, 0.003), (0.017, 0)], sides: 22); s.turned(.steel, from: v(0, 0.2491, 0), along: v(0, 1, 0), [(0, 0), (0, 0.0022), (0.0004, 0.0022), (0.0004, 0)], sides: 16) }
        part("foam", out: v(0, 0.2, 0), anchor: v(0.006, 0.256, 0)) { s in s.ball(.foam, v(0, 0.252, 0), 0.0105, squash: v(1, 1.15, 1)) }
        part("clip", out: v(0.08, 0.08, 0), anchor: v(0.006, 0.232, 0.004)) { s in s.block(.black, v(0, 0.232, 0.006), v(0.01, 0.026, 0.003), round: 0.001); s.block(.steel, v(0, 0.23, 0.0105), v(0.009, 0.03, 0.002), round: 0.0008); s.ring(.black, v(0, 0.236, 0), axis: v(0, 1, 0), 0.0052, 0.0013, sides: 20) }
        part("wire", out: v(-0.06, 0.03, 0), anchor: v(-0.03, 0.17, 0)) { s in s.pipe(.rubber, [v(0, 0.232, 0), v(-0.004, 0.2, 0.002), v(-0.035, 0.175, 0.004), v(-0.03, 0.14, 0), v(-0.012, 0.125, 0), v(-0.012, 0.108, 0)], 0.0011, sides: 8) }
        if model == "wired" {
            part("plug", out: v(0, -0.05, 0), anchor: v(-0.012, 0.08, 0)) { s in s.turned(.steel, from: v(-0.012, 0.11, 0), along: v(0, -1, 0), [(0, 0), (0.004, 0.004), (0.012, 0.0095), (0.075, 0.0095), (0.075, 0)], sides: 24) }
            return
        }
        for (id, x) in [("transmitter", Float(0)), ("receiver", 0.12)] {
            part(id, out: v(x * 1.4, id == "receiver" ? 0 : -0.05, 0), anchor: v(x + 0.02, 0.06, 0.01)) { s in
                s.block(id == "receiver" ? .grey : .paint, v(x, 0.052, 0), v(0.062, 0.09, 0.018), round: 0.005)
                s.block(.readout, v(x, 0.066, 0.0095), v(0.044, 0.022, 0.0016), round: 0.0006)
                s.block(.rubber, v(x, 0.034, 0.0095), v(0.012, 0.007, 0.002), round: 0.001)
                s.bar(.rubber, v(x + 0.018, 0.096, 0), v(x + 0.018, 0.175, 0), 0.0024, sides: 10)
                s.turned(.steel, from: v(x - 0.012, 0.097, 0), along: v(0, 1, 0), [(0, 0), (0, 0.0055), (0.012, 0.0055), (0.012, 0)], sides: 18)
                s.block(.steel, v(x, 0.05, -0.0115), v(0.03, 0.07, 0.002), round: 0.0008)
            }
        }
        part("belt", out: v(-0.02, -0.02, -0.16), anchor: v(-0.09, 0.05, -0.05)) { s in s.turned(.foam, from: v(0, 0.026, -0.112), along: v(0, 1, 0), [(0, 0.097), (0, 0.1), (0.034, 0.1), (0.034, 0.097), (0, 0.097)], sides: 60); s.block(.grey, v(-0.072, 0.043, -0.042), v(0.03, 0.036, 0.004), round: 0.001) }
    }

    private mutating func recorder(_ model: String) {
        if model == "pocket" {
            part("body", out: .zero, anchor: v(0.03, 0.05, 0.02)) { s in s.block(.paint, v(0, 0.07, 0), v(0.072, 0.13, 0.034), round: 0.007); s.block(.readout, v(0, 0.092, 0.0172), v(0.052, 0.036, 0.002), round: 0.0008); for i in 0 ..< 4 { s.knob(.black, v(-0.024 + 0.016 * Float(i), 0.057, 0.017), axis: v(0, 0, 1), 0.006, 0.007) }; s.knob(.red, v(0, 0.03, 0.017), axis: v(0, 0, 1), 0.0075, 0.003) }
            part("capsules", out: v(0, 0.08, 0), anchor: v(0.012, 0.155, 0)) { s in for q in [Float(-1), 1] { s.at(v(0.012 * q, 0.142, 0), turned: 0.7 * q, about: v(0, 0, 1)) { $0.turned(.steel, from: .zero, along: v(0, 1, 0), [(0, 0), (0, 0.0085), (0.02, 0.0085), (0.025, 0.006), (0.026, 0)], sides: 22) } } }
            part("sockets", out: v(0, -0.06, 0), anchor: v(0.018, 0.005, 0)) { s in for q in [Float(-1), 1] { s.turned(.steel, from: v(0.018 * q, 0.006, 0), along: v(0, -1, 0), [(0, 0.006), (0, 0.0115), (0.012, 0.0115), (0.012, 0.0085), (0.003, 0.007)], sides: 24) } }
            part("phones", out: v(0.16, 0, 0), anchor: v(0.13, 0.13, 0)) { s in s.headphones(at: v(0.15, 0.08, 0)) }
            return
        }
        let y: Float = model == "cart" ? 0.95 : 0.12
        if model == "cart" {
            part("cart", out: v(0, -0.25, 0), anchor: v(-0.28, 0.5, 0.2)) { s in
                for x in [Float(-0.29), 0.29] { for z in [Float(-0.2), 0.2] { s.bar(.metal, v(x, 0.12, z), v(x, 1.4, z), 0.0125); s.bar(.rubber, v(x - 0.012, 0.06, z), v(x + 0.012, 0.06, z), 0.06, sides: 26) } }
                for h in [Float(0.16), 0.55, 0.88, 1.38] { s.block(.black, v(0, h, 0), v(0.6, 0.018, 0.42), round: 0.004) }
                s.block(.paint, v(0, 0.63, 0.02), v(0.46, 0.13, 0.34), round: 0.006); for i in 0 ..< 8 { s.bar(.black, v(-0.2 + 0.057 * Float(i), 1.39, -0.16), v(-0.2 + 0.057 * Float(i), 1.55, -0.16), 0.003, sides: 8) }
            }
        } else {
            part("bag", out: v(0, -0.14, 0), anchor: v(0.17, 0.08, 0.1)) { s in s.block(.foam, v(0, 0.055, 0), v(0.36, 0.11, 0.26), round: 0.02); s.pipe(.black, [v(-0.17, 0.09, 0), v(-0.2, 0.34, -0.08), v(0, 0.5, -0.16), v(0.2, 0.34, -0.08), v(0.17, 0.09, 0)], 0.013) }
        }
        part("mixer", out: .zero, anchor: v(-0.08, y + 0.05, 0.09)) { s in
            s.block(.paint, v(0, y + 0.03, 0.02), v(0.3, 0.06, 0.2), round: 0.006)
            s.block(.readout, v(0.07, y + 0.0615, 0.0), v(0.13, 0.003, 0.08), round: 0.001)
            for i in 0 ..< 8 { s.knob(.black, v(-0.125 + 0.0357 * Float(i), y + 0.03, 0.12), axis: v(0, 0, 1), 0.0105, 0.018); s.block(.white, v(-0.125 + 0.0357 * Float(i), y + 0.038, 0.1385), v(0.0016, 0.007, 0.001), round: 0.0003) }
            for i in 0 ..< 3 { s.knob(i == 0 ? .red : .grey, v(-0.115 + 0.032 * Float(i), y + 0.06, -0.02), axis: v(0, 1, 0), 0.009, 0.006) }
        }
        part("inputs", out: v(-0.18, 0.02, 0), anchor: v(-0.16, y + 0.03, -0.02)) { s in for i in 0 ..< 4 { s.turned(.steel, from: v(-0.15, y + 0.03, -0.05 + 0.042 * Float(i)), along: v(-1, 0, 0), [(0, 0.006), (0, 0.0125), (0.014, 0.0125), (0.014, 0.009), (0.003, 0.0075)], sides: 24) } }
        part("receivers", out: v(0, 0.16, -0.12), anchor: v(0.08, y + 0.1, -0.11)) { s in for i in 0 ..< 2 { let x = -0.05 + 0.1 * Float(i); s.block(.grey, v(x, y + 0.06, -0.11), v(0.08, 0.1, 0.03), round: 0.005); s.block(.readout, v(x, y + 0.085, -0.0945), v(0.055, 0.024, 0.002), round: 0.0008); for q in [Float(-1), 1] { s.bar(.rubber, v(x + 0.026 * q, y + 0.11, -0.11), v(x + 0.05 * q, y + 0.23, -0.115), 0.0024, sides: 10) } } }
        part("battery", out: v(0.2, 0, -0.04), anchor: v(0.17, y + 0.02, -0.02)) { s in s.block(.grey, v(0.175, y + 0.02, -0.02), v(0.04, 0.06, 0.1), round: 0.006); s.pipe(.red, [v(0.19, y + 0.05, -0.05), v(0.17, y + 0.1, -0.08), v(0.12, y + 0.06, -0.085)], 0.0022) }
        part("phones", out: v(0.16, 0.2, 0.1), anchor: v(0.05, y + 0.28, 0.02)) { s in s.headphones(at: model == "cart" ? v(0.17, 1.01, 0.12) : v(0.02, y + 0.16, 0.03)) }
    }

    // MARK: Measuring

    private mutating func lightMeter(_ model: String) {
        part("body", out: .zero, anchor: v(0.025, 0.05, 0.012)) { s in s.block(.paint, v(0, 0.075, 0), v(0.066, 0.13, 0.022), round: 0.009); for i in 0 ..< 3 { s.block(.rubber, v(-0.018 + 0.018 * Float(i), 0.032, 0.0115), v(0.012, 0.008, 0.003), round: 0.002) }; s.block(.rubber, v(-0.034, 0.08, 0), v(0.005, 0.03, 0.012), round: 0.002) }
        part("screen", out: v(0, 0, 0.07), anchor: v(0, 0.08, 0.012)) { s in s.block(.readout, v(0, 0.08, 0.0115), v(0.052, 0.054, 0.002), round: 0.001) }
        if model == "spot" {
            part("lens", out: v(0, 0.02, -0.09), anchor: v(0.014, 0.12, -0.03)) { s in s.turned(.paint, from: v(0, 0.118, -0.008), along: v(0, 0, -1), [(0, 0), (0, 0.019), (0.03, 0.021), (0.03, 0.017), (0.026, 0.0165)], sides: 32); s.turned(.lens, from: v(0, 0.118, -0.03), along: v(0, 0, -1), [(0, 0), (0, 0.0165), (0.003, 0.01), (0.004, 0)], sides: 32) }
            part("eyepiece", out: v(0, 0.02, 0.1), anchor: v(0.01, 0.12, 0.018)) { s in s.turned(.rubber, from: v(0, 0.12, 0.011), along: v(0, 0, 1), [(0, 0.008), (0, 0.013), (0.012, 0.015), (0.012, 0.01)], sides: 28) }
        } else {
            part("head", out: v(0, 0.05, 0), anchor: v(0.02, 0.155, 0)) { s in s.turned(.grey, from: v(0, 0.14, 0), along: v(0, 1, 0), [(0, 0), (0, 0.021), (0.008, 0.021), (0.008, 0)], sides: 28); s.block(.paint, v(0, 0.166, -0.001), v(0.05, 0.04, 0.02), round: 0.009) }
            part("dome", out: v(0, 0.05, 0.09), anchor: v(0, 0.166, 0.024)) { s in s.ball(.white, v(0, 0.166, 0.01), 0.0185) }
        }
        if model != "spot" { action("swivel", ["head", "dome"], angle: 3.6, rest: 0.5) }
        part("strap", out: v(-0.08, -0.05, 0), anchor: v(-0.05, 0.0, 0)) { s in s.pipe(.foam, [v(-0.028, 0.014, 0), v(-0.06, -0.03, 0.01), v(-0.05, -0.09, 0.02), v(-0.01, -0.09, 0.02), v(-0.02, -0.03, 0.012), v(-0.026, 0.012, 0)], 0.0026) }
    }

    private mutating func chart(_ model: String) {
        let w: Float = 0.3, h: Float = 0.21, y: Float = 0.13
        part("frame", out: v(0, 0, -0.06), anchor: v(w * 0.48, y + h * 0.4, 0)) { s in s.block(.black, v(0, y, -0.003), v(w, h, 0.006), round: 0.003); s.bar(.black, v(0, 0, -0.02), v(0, y - h * 0.3, -0.01), 0.009) }
        if model == "grey" {
            part("grey", out: .zero, anchor: v(-0.05, y + 0.04, 0.003)) { s in s.block(.grey, v(0, y, 0.0012), v(w * 0.92, h * 0.9, 0.002), round: 0.0005) }
            part("white", out: v(0, 0, 0.08), anchor: v(0.09, y - 0.03, 0.004)) { s in s.block(.white, v(w * 0.3, y, 0.0026), v(w * 0.25, h * 0.88, 0.0012), round: 0.0003) }
        } else {
            let colours: [Sculpt.Finish] = [.wood, .orange, .blue, .green, .grey, .silver, .orange, .blue, .red, .grey, .yellow, .orange, .blue, .green, .red, .yellow, .red, .blue]
            part("patches", out: v(0, 0, 0.05), anchor: v(-0.08, y + 0.05, 0.003)) { s in for (i, f) in colours.enumerated() { s.block(f, v(-w * 0.39 + w * 0.156 * Float(i % 6), y + h * (0.34 - 0.225 * Float(i / 6)), 0.0012), v(w * 0.138, h * 0.19, 0.002), round: 0.0005) } }
            part("steps", out: v(0, -0.03, 0.12), anchor: v(0.04, y - 0.07, 0.003)) { s in for (i, f) in ([.white, .silver, .metal, .grey, .paint, .black] as [Sculpt.Finish]).enumerated() { s.block(f, v(-w * 0.39 + w * 0.156 * Float(i), y - h * 0.35, 0.0012), v(w * 0.138, h * 0.19, 0.002), round: 0.0005) } }
        }
    }

    // MARK: Weather, clothes, faces, falls

    private mutating func fog(_ model: String) {
        let isHaze = model == "hazer"
        part("case", out: .zero, anchor: v(0.12, 0.22, 0.05)) { s in s.block(isHaze ? .grey : .black, v(0, 0.15, 0.02), v(0.3, 0.22, 0.42), round: 0.012); for x in [Float(-0.11), 0.11] { for z in [Float(-0.13), 0.17] { s.bar(.rubber, v(x, 0, z), v(x, 0.045, z), 0.018) } }; s.vents(v(0.15, 0.15, 0.05), along: v(0, 1, 0), across: v(0, 0, 1), count: 10, length: 0.12, gap: 0.02); s.pipe(.black, [v(-0.07, 0.26, 0.02), v(-0.06, 0.31, 0.02), v(0.06, 0.31, 0.02), v(0.07, 0.26, 0.02)], 0.011) }
        part("tank", out: v(0, 0.17, 0.12), anchor: v(0, 0.27, 0.15)) { s in s.block(.white, v(0, 0.24, 0.17), v(0.2, 0.1, 0.12), round: 0.018); s.knob(.blue, v(0.05, 0.29, 0.17), axis: v(0, 1, 0), 0.02, 0.018) }
        part("heater", out: v(0, -0.02, -0.14), anchor: v(0.05, 0.14, -0.15)) { s in s.bar(.brass, v(0, 0.14, -0.05), v(0, 0.14, -0.19), 0.036, sides: 28); s.pipe(.steel, (0 ... 40).map { let a = Float($0) / 40 * 5 * 2 * .pi; return v(cos(a) * 0.042, 0.14 + sin(a) * 0.042, -0.06 - 0.11 * Float($0) / 40) }, 0.004, sides: 8) }
        part("nozzle", out: v(0, 0, -0.32), anchor: v(0.02, 0.15, -0.23)) { s in s.turned(.steel, from: v(0, 0.14, -0.19), along: v(0, 0, -1), [(0, 0), (0, 0.034), (0.02, 0.034), (0.05, isHaze ? 0.05 : 0.016), (0.06, isHaze ? 0.05 : 0.014), (0.06, 0.008)], sides: 30) }
        part("remote", out: v(0.2, 0.05, 0.1), anchor: v(0.24, 0.03, 0.2)) { s in s.block(.black, v(0.25, 0.018, 0.2), v(0.05, 0.028, 0.1), round: 0.008); s.knob(.green, v(0.25, 0.031, 0.18), axis: v(0, 1, 0), 0.009, 0.007); s.knob(.red, v(0.25, 0.031, 0.215), axis: v(0, 1, 0), 0.009, 0.007); s.pipe(.rubber, [v(0.25, 0.012, 0.25), v(0.24, 0.008, 0.34), v(0.1, 0.01, 0.33), v(0.06, 0.08, 0.24)], 0.0032) }
    }

    private mutating func wind(_ model: String) {
        let r: Float = model == "drum" ? 0.42 : 0.24, y: Float = model == "drum" ? 0.62 : 1.1
        if model == "drum" { part("stand", out: v(0, -0.14, 0), anchor: v(0.3, 0.12, 0.1)) { s in for x in [Float(-0.26), 0.26] { s.pipe(.black, [v(x, 0.02, -0.3), v(x * 0.9, 0.2, -0.05), v(x * 0.85, 0.24, 0.06), v(x, 0.02, 0.34)], 0.0135) }; s.bar(.black, v(-0.24, 0.21, 0), v(0.24, 0.21, 0), 0.0125); for x in [Float(-0.27), 0.27] { s.bar(.rubber, v(x - 0.02, 0.05, 0.3), v(x + 0.02, 0.05, 0.3), 0.05) } } } else { part("stand", out: v(0, -0.18, 0)) { s in s.lightStand(top: y - r * 0.9, foot: 0.44) } }
        part("housing", out: v(0, 0, 0.22), anchor: v(r * 0.7, y + r * 0.7, 0)) { s in s.turned(.yellow, from: v(0, y, 0.13), along: v(0, 0, -1), [(0, r * 0.98), (0, r * 1.03), (0.26, r * 1.03), (0.26, r * 0.98), (0, r * 0.98)], sides: 48) }
        part("motor", out: v(0, 0, 0.42), anchor: v(0, y, 0.1)) { s in s.bar(.grey, v(0, y, 0.12), v(0, y, 0.0), r * 0.2, sides: 28); for i in 0 ..< 3 { let a = Float(i) / 3 * 2 * .pi + 0.5; s.bar(.steel, v(0, y, 0.09), v(cos(a) * r, y + sin(a) * r, 0.09), 0.008) } }
        part("blades", out: v(0, 0, -0.12), anchor: v(r * 0.4, y + r * 0.4, -0.03)) { s in
            s.turned(.black, from: v(0, y, 0), along: v(0, 0, -1), [(0, 0), (0, r * 0.17), (0.04, r * 0.15), (0.055, 0)], sides: 24)
            for i in 0 ..< 5 { s.at(v(0, y, -0.02), turned: Float(i) / 5 * 2 * .pi, about: v(0, 0, 1)) { hub in hub.at(v(0, r * 0.54, 0), turned: 0.55, about: v(0, 1, 0)) { $0.slab(.metal, [SIMD2(-r * 0.09, -r * 0.4), SIMD2(r * 0.09, -r * 0.4), SIMD2(r * 0.19, r * 0.3), SIMD2(r * 0.12, r * 0.4), SIMD2(-r * 0.17, r * 0.4)], thick: 0.003) } } }
        }
        action("spin", ["blades"], at: v(0, y, 0), axis: v(0, 0, 1), angle: -2 * .pi)
        part("guard", out: v(0, 0, -0.34), anchor: v(-r * 0.5, y + r * 0.5, -0.13)) { s in for i in 1 ... 7 { s.ring(.steel, v(0, y, -0.135 - 0.02 * (1 - Float(i) / 7)), axis: v(0, 0, 1), r * Float(i) / 7, 0.0022, sides: 40) }; for i in 0 ..< 4 { let a = Float(i) / 4 * .pi; s.bar(.steel, v(cos(a) * r, y + sin(a) * r, -0.135), v(-cos(a) * r, y - sin(a) * r, -0.135), 0.003, sides: 8) } }
    }

    private mutating func rain(_ model: String) {
        let y: Float = 2.4
        part("stands", out: v(0, -0.25, 0), anchor: v(-1.1, 1.0, 0)) { s in for q in model == "tower" ? [Float(0)] : [Float(-1), 1] { s.at(v(1.1 * q, 0, 0)) { $0.lightStand(top: y - 0.05, foot: 0.6, finish: .steel) } } }
        part("pipe", out: .zero, anchor: v(0.4, y, 0)) { s in if model == "tower" { s.bar(.metal, v(0, y - 0.05, 0), v(0, y + 0.35, 0), 0.02); s.pipe(.metal, [v(0, y + 0.34, 0), v(0, y + 0.44, -0.12), v(0, y + 0.44, -0.4)], 0.018) } else { s.bar(.metal, v(-1.15, y, 0), v(1.15, y, 0), 0.0165, sides: 20) } }
        part("heads", out: v(0, -0.14, 0), anchor: v(0.3, y - 0.05, 0)) { s in if model == "tower" { s.turned(.steel, from: v(0, y + 0.44, -0.4), along: v(0, -1, 0), [(0, 0), (0, 0.022), (0.03, 0.03), (0.06, 0.075), (0.072, 0.075), (0.072, 0)], sides: 34) } else { for i in 0 ..< 7 { let x = -0.96 + 0.32 * Float(i); s.turned(.brass, from: v(x, y - 0.014, 0), along: v(0, -1, 0), [(0, 0), (0, 0.009), (0.02, 0.009), (0.034, 0.019), (0.042, 0.019), (0.042, 0)], sides: 24) } } }
        part("valve", out: v(0.2, 0, 0.2), anchor: v(model == "tower" ? 0.04 : 1.14, 1.05, 0.04)) { s in let x: Float = model == "tower" ? 0.045 : 1.14; s.block(.brass, v(x, 1.05, 0.03), v(0.036, 0.07, 0.036), round: 0.006); s.block(.red, v(x, 1.05, 0.062), v(0.015, 0.075, 0.01), round: 0.004) }
        part("hose", out: v(0.12, -0.12, 0.26), anchor: v(model == "tower" ? 0.3 : 1.35, 0.1, 0.4)) { s in let x: Float = model == "tower" ? 0.045 : 1.14; s.pipe(.green, [v(x, y - 0.02, 0.012), v(x, 1.6, 0.035), v(x, 1.0, 0.035), v(x + 0.03, 0.12, 0.08), v(x + 0.22, 0.02, 0.3), v(x + 0.12, 0.02, 0.62), v(x - 0.3, 0.02, 0.7)], 0.0125) }
    }

    private mutating func walkie() {
        part("radio", out: .zero, anchor: v(0.02, 0.08, 0.02)) { s in s.block(.paint, v(0, 0.075, 0), v(0.056, 0.13, 0.034), round: 0.007); for i in 0 ..< 6 { s.block(.black, v(0, 0.062 + 0.008 * Float(i), 0.0172), v(0.034, 0.003, 0.002), round: 0.0006) }; s.knob(.black, v(0.014, 0.14, 0), axis: v(0, 1, 0), 0.0075, 0.013); s.knob(.black, v(-0.004, 0.14, 0), axis: v(0, 1, 0), 0.0065, 0.009) }
        part("aerial", out: v(0, 0.08, 0), anchor: v(-0.02, 0.2, 0)) { s in s.turned(.rubber, from: v(-0.02, 0.14, 0), along: v(0, 1, 0), [(0, 0), (0, 0.0065), (0.02, 0.0065), (0.03, 0.0045), (0.12, 0.0035), (0.122, 0)], sides: 18) }
        part("key", out: v(-0.08, 0, 0), anchor: v(-0.03, 0.095, 0)) { s in s.block(.rubber, v(-0.0295, 0.092, 0), v(0.005, 0.042, 0.018), round: 0.002); s.block(.orange, v(-0.0295, 0.122, 0), v(0.005, 0.011, 0.015), round: 0.002) }
        action("press", ["key"], slide: v(0.0028, 0, 0))
        part("battery", out: v(0, -0.02, -0.09), anchor: v(0.01, 0.06, -0.026)) { s in s.block(.grey, v(0, 0.066, -0.0245), v(0.052, 0.108, 0.014), round: 0.004); s.block(.steel, v(0, 0.08, -0.035), v(0.02, 0.06, 0.004), round: 0.0015) }
        part("headset", out: v(0.14, 0.02, 0), anchor: v(0.1, 0.12, 0)) { s in s.pipe(.rubber, [v(0.028, 0.115, 0), v(0.05, 0.1, 0.01), v(0.07, 0.03, 0.012), v(0.1, 0.03, 0.01), v(0.11, 0.09, 0.006)], 0.0018); s.block(.black, v(0.11, 0.105, 0.006), v(0.016, 0.034, 0.012), round: 0.004); s.pipe(.black, [v(0.11, 0.12, 0.006), v(0.115, 0.17, 0.006), v(0.135, 0.2, 0.006), v(0.155, 0.185, 0.006), v(0.15, 0.165, 0.006)], 0.0022); s.ball(.rubber, v(0.146, 0.165, 0.006), 0.0095) }
    }

    private mutating func makeup() {
        part("case", out: v(0, -0.1, 0), anchor: v(0.2, 0.06, 0.13)) { s in s.block(.black, v(0, 0.06, 0), v(0.44, 0.12, 0.28), round: 0.012); s.at(v(0, 0.12, -0.14), turned: -1.9, about: v(1, 0, 0)) { $0.block(.black, v(0, 0, 0.14), v(0.44, 0.024, 0.28), round: 0.01); $0.block(.steel, v(0, -0.0125, 0.14), v(0.33, 0.002, 0.22), round: 0.001) } }
        part("trays", out: v(0, 0.08, 0), anchor: v(-0.12, 0.13, 0.05)) { s in s.block(.grey, v(-0.11, 0.128, 0.02), v(0.2, 0.014, 0.2), round: 0.003); for i in 0 ..< 12 { s.turned(([.wood, .orange, .red, .brass, .white, .wood] as [Sculpt.Finish])[i % 6], from: v(-0.18 + 0.046 * Float(i % 4), 0.135, -0.045 + 0.06 * Float(i / 4)), along: v(0, 1, 0), [(0, 0), (0, 0.018), (0.004, 0.018), (0.004, 0)], sides: 22) } }
        part("brushes", out: v(0.12, 0.14, 0), anchor: v(0.1, 0.2, 0.04)) { s in for i in 0 ..< 6 { let x = 0.06 + 0.022 * Float(i); s.bar(.wood, v(x, 0.12, 0.06), v(x + 0.004, 0.25, 0.03), 0.0032, sides: 10); s.bar(.steel, v(x + 0.004, 0.25, 0.03), v(x + 0.0045, 0.272, 0.025), 0.0045, sides: 12); s.ball(.fur, v(x + 0.005, 0.287, 0.021), 0.009 + 0.0014 * Float(i % 3), squash: v(0.8, 1.7, 0.6)) }; s.turned(.grey, from: v(0.115, 0.12, 0.062), along: v(0, 1, 0), [(0, 0), (0, 0.062), (0.05, 0.062), (0.05, 0.058), (0.004, 0.056)], sides: 30) }
        part("powder", out: v(0, 0.18, 0.12), anchor: v(0.15, 0.15, 0.1)) { s in s.turned(.white, from: v(0.17, 0.122, 0.1), along: v(0, 1, 0), [(0, 0), (0, 0.032), (0.018, 0.032), (0.018, 0)], sides: 30); s.ball(.fur, v(0.17, 0.148, 0.1), 0.028, squash: v(1, 0.45, 1)) }
        part("blood", out: v(0.18, 0.08, 0.1), anchor: v(0.27, 0.06, 0.06)) { s in s.turned(.red, from: v(0.27, 0, 0.06), along: v(0, 1, 0), [(0, 0), (0, 0.024), (0.075, 0.024), (0.09, 0.011), (0.105, 0.01), (0.125, 0.003), (0.125, 0)], sides: 26) }
        part("lamps", out: v(0, 0.3, -0.08), anchor: v(-0.21, 0.32, -0.17)) { s in for q in [Float(-1), 1] { for i in 0 ..< 4 { s.at(v(0, 0.12, -0.14), turned: -1.9, about: v(1, 0, 0)) { $0.ball(.glow, v(0.194 * q, -0.018, 0.045 + 0.063 * Float(i)), 0.014) } } } }
    }

    private mutating func wardrobe() {
        part("rail", out: v(0, -0.12, 0), anchor: v(0.6, 1.0, 0)) { s in s.pipe(.steel, [v(-0.6, 0.08, 0), v(-0.6, 1.62, 0), v(-0.57, 1.66, 0), v(0.57, 1.66, 0), v(0.6, 1.62, 0), v(0.6, 0.08, 0)], 0.0145, isSmooth: false); for x in [Float(-0.6), 0.6] { s.bar(.steel, v(x, 0.09, -0.24), v(x, 0.09, 0.24), 0.0145); for z in [Float(-0.22), 0.22] { s.bar(.rubber, v(x - 0.012, 0.036, z), v(x + 0.012, 0.036, z), 0.036) } } }
        part("clothes", out: v(0, 0.02, 0.16), anchor: v(-0.1, 1.2, 0.18)) { s in
            for i in 0 ..< 7 {
                let x = -0.42 + 0.125 * Float(i), f = ([.blue, .grey, .red, .cloth, .white, .wood, .green] as [Sculpt.Finish])[i], long: Float = [0.75, 0.78, 1.05, 0.95, 0.68, 1.1, 0.72][i]
                s.at(v(x, 1.55, 0), turned: .pi / 2 + 0.12 * sin(Float(i) * 2.3), about: v(0, 1, 0)) { c in
                    c.pipe(.wood, [v(-0.2, -0.055, 0), v(-0.02, 0.005, 0), v(0.02, 0.005, 0), v(0.2, -0.055, 0)], 0.007, isSmooth: false)
                    c.pipe(.steel, [v(0, 0.005, 0), v(0, 0.06, 0), v(0.012, 0.105, 0), v(0, 0.122, 0), v(-0.012, 0.108, 0)], 0.0022)
                    c.slab(f, [SIMD2(-0.045, -0.01), SIMD2(-0.215, -0.065), SIMD2(-0.225 - 0.02 * Float(i % 3), -long), SIMD2(0.225 + 0.02 * Float(i % 3), -long), SIMD2(0.215, -0.065), SIMD2(0.045, -0.01)], thick: 0.036)
                }
            }
        }
        part("tags", out: v(0, 0.15, 0.2), anchor: v(0.08, 1.45, 0.24)) { s in for i in 0 ..< 7 { let x = -0.42 + 0.125 * Float(i); s.block(.yellow, v(x, 1.43, 0.235), v(0.004, 0.075, 0.045), round: 0.001) } }
        part("steamer", out: v(0.3, 0, 0.12), anchor: v(0.92, 0.2, 0.1)) { s in s.turned(.white, from: v(0.92, 0.04, 0.1), along: v(0, 1, 0), [(0, 0), (0, 0.11), (0.05, 0.13), (0.2, 0.11), (0.24, 0.05), (0.24, 0)], sides: 34); s.bar(.steel, v(0.92, 0.2, 0.06), v(0.92, 1.45, 0.06), 0.011); s.pipe(.grey, [v(0.92, 0.26, 0.12), v(1.02, 0.5, 0.2), v(1.03, 1.0, 0.18), v(0.97, 1.36, 0.1)], 0.0145); s.block(.white, v(0.95, 1.43, 0.1), v(0.16, 0.04, 0.05), round: 0.014) }
        part("shoes", out: v(0, -0.02, 0.34), anchor: v(-0.2, 0.06, 0.1)) { s in for i in 0 ..< 3 { for q in [Float(-1), 1] { let c = v(-0.36 + 0.24 * Float(i) + 0.045 * q, 0.034, 0.08), f = ([.wood, .cloth, .red] as [Sculpt.Finish])[i]; s.ball(f, c + v(0, 0, 0.055), 0.042, squash: v(0.9, 0.7, 1.5)); s.ball(f, c + v(0, 0.016, -0.06), 0.038, squash: v(0.85, 1.15, 1.1)); s.block(.rubber, c + v(0, -0.028, 0), v(0.07, 0.013, 0.24), round: 0.005) } } }
    }

    private mutating func crashMat(_ model: String) {
        if model == "boxes" {
            part("boxes", out: .zero, anchor: v(0.6, 0.6, 0.5)) { s in for k in 0 ..< 2 { for i in 0 ..< 4 { for j in 0 ..< 3 { s.at(v(-0.72 + 0.48 * Float(i), 0.23 + 0.45 * Float(k), -0.48 + 0.48 * Float(j)), turned: 0.03 * sin(Float(i * 7 + j * 3 + k)), about: v(0, 1, 0)) { $0.block(.wood, .zero, v(0.45, 0.43, 0.45), round: 0.004); $0.block(.yellow, v(0, 0.2155, 0), v(0.05, 0.002, 0.44), round: 0.0006) } } } } }
            part("sheet", out: v(0, 0.22, 0), anchor: v(-0.5, 0.94, 0.3)) { s in s.block(.blue, v(0, 0.92, 0), v(2.0, 0.03, 1.5), round: 0.012) }
        } else {
            part("cover", out: v(0, -0.1, 0), anchor: v(0.8, 0.3, 0.7)) { s in s.block(.blue, v(0, 0.26, 0), v(2.1, 0.52, 1.6), round: 0.05); for x in [Float(-0.7), 0, 0.7] { s.block(.black, v(x, 0.26, 0.805), v(0.05, 0.4, 0.008), round: 0.002); s.pipe(.black, [v(x - 0.08, 0.3, 0.81), v(x, 0.24, 0.84), v(x + 0.08, 0.3, 0.81)], 0.009) } }
            part("top", out: v(0, 0.2, 0), anchor: v(-0.5, 0.56, 0.2)) { s in s.block(.grey, v(0, 0.545, 0), v(2.0, 0.06, 1.5), round: 0.022) }
            part("vents", out: v(0, 0, 0.26), anchor: v(0.35, 0.15, 0.82)) { s in for x in [Float(-0.35), 0.35] { s.block(.black, v(x, 0.13, 0.802), v(0.3, 0.09, 0.01), round: 0.003) } }
        }
        part("mark", out: v(0, 0.36, 0), anchor: v(0, model == "boxes" ? 0.95 : 0.59, 0)) { s in let y: Float = model == "boxes" ? 0.937 : 0.577; for a in [Float(0.785), -0.785] { s.at(v(0, y, 0), turned: a, about: v(0, 1, 0)) { $0.block(.orange, .zero, v(0.5, 0.003, 0.05), round: 0.001) } } }
        part("harness", out: v(0.5, 0.1, 0.2), anchor: v(1.35, 1.0, 0)) { s in s.pipe(.steel, [v(1.35, 1.55, 0), v(1.35, 1.2, 0)], 0.003); s.ring(.steel, v(1.35, 1.18, 0), axis: v(0, 0, 1), 0.02, 0.004, sides: 24); for (h, w) in [(Float(0.95), Float(0.15)), (0.72, 0.16)] { s.ring(.red, v(1.35, h, 0), axis: v(0, 1, 0), w, 0.014, sides: 34) }; for q in [Float(-1), 1] { s.pipe(.red, [v(1.35, 1.16, 0), v(1.35 + 0.12 * q, 1.08, 0.05), v(1.35 + 0.13 * q, 0.95, 0.07), v(1.35 + 0.14 * q, 0.72, 0.07)], 0.0115); s.ring(.red, v(1.35 + 0.085 * q, 0.56, 0), axis: v(0.25 * q, 1, 0), 0.085, 0.0125, sides: 28) } }
    }

    private mutating func markers() {
        part("chrome", out: v(0, 0.12, 0), anchor: v(-0.2, 1.22, 0.06)) { s in s.ball(.steel, v(-0.17, 1.2, 0), 0.1); s.bar(.black, v(-0.17, 0.86, 0), v(-0.17, 1.11, 0), 0.009) }
        part("grey", out: v(0.12, 0.12, 0), anchor: v(0.2, 1.22, 0.06)) { s in s.ball(.grey, v(0.17, 1.2, 0), 0.1); s.bar(.black, v(0.17, 0.86, 0), v(0.17, 1.11, 0), 0.009) }
        part("stand", out: v(0, -0.14, 0), anchor: v(0, 0.5, 0)) { s in s.lightStand(top: 0.85, foot: 0.42); s.block(.black, v(0, 0.86, 0), v(0.4, 0.024, 0.03)) }
        part("crosses", out: v(0, 0, -0.26), anchor: v(0.42, 1.6, -0.5)) { s in s.block(.green, v(0, 1.0, -0.52), v(1.7, 1.9, 0.012), round: 0.003); for x in [Float(-0.6), 0, 0.6] { for y in [Float(0.35), 1.0, 1.65] { s.block(.orange, v(x, y, -0.5125), v(0.09, 0.014, 0.003), round: 0.0006); s.block(.orange, v(x, y, -0.5125), v(0.014, 0.09, 0.003), round: 0.0006) } } }
    }

    // MARK: After the shoot

    private mutating func drives(_ model: String) {
        if model == "field" {
            part("laptop", out: .zero, anchor: v(0.08, 0.14, -0.1)) { s in s.laptop(at: v(0, 0, 0)) }
        } else {
            part("cart", out: v(0, -0.2, 0), anchor: v(0.34, 0.4, 0.2)) { s in for x in [Float(-0.36), 0.36] { for z in [Float(-0.22), 0.22] { s.bar(.black, v(x, 0.08, z), v(x, 0.86, z), 0.0125); s.bar(.rubber, v(x - 0.012, 0.045, z), v(x + 0.012, 0.045, z), 0.045) } }; for h in [Float(0.16), 0.5, 0.86] { s.block(.grey, v(0, h, 0), v(0.76, 0.02, 0.48), round: 0.004) } }
            part("laptop", out: v(0, 0.08, 0), anchor: v(0.06, 1.0, -0.1)) { s in s.laptop(at: v(-0.14, 0.87, 0.02)) }
        }
        let y: Float = model == "field" ? 0 : 0.87
        part("reader", out: v(0.14, 0.1, 0.1), anchor: v(0.23, y + 0.03, 0.1)) { s in s.block(.paint, v(0.24, y + 0.02, 0.1), v(0.075, 0.036, 0.09), round: 0.005); s.block(.blue, v(0.24, y + 0.026, 0.155), v(0.03, 0.007, 0.036), round: 0.001) }
        for (i, id) in ["first", "second", "third"].enumerated() {
            let x = 0.19 + 0.085 * Float(i)
            part(id, out: v(0.09 * Float(i), 0.16 + 0.07 * Float(i), -0.05), anchor: v(x, y + 0.075, -0.1)) { s in s.block(i == 2 ? .orange : .metal, v(x, y + 0.055, -0.1), v(0.036, 0.11, 0.14), round: 0.006); s.vents(v(x, y + 0.06, -0.029), along: v(0, 1, 0), across: v(1, 0, 0), count: 4, length: 0.06, gap: 0.007); s.ball(.green, v(x, y + 0.016, -0.029), 0.0025); s.pipe(.rubber, [v(x, y + 0.03, -0.17), v(x - 0.02, y + 0.02, -0.21), v(0.1, y + 0.012, -0.2), v(0.06, y + 0.012, -0.09)], 0.002) }
        }
        part("label", out: v(0.12, 0.05, 0.22), anchor: v(0.3, y + 0.02, 0.2)) { s in s.turned(.orange, from: v(0.33, y, 0.18), along: v(0, 1, 0), [(0, 0.026), (0, 0.045), (0.024, 0.045), (0.024, 0.026)], sides: 34) }
    }

    private mutating func editSuite(_ model: String) {
        if model == "laptop" {
            part("computer", out: .zero, anchor: v(0.08, 0.14, -0.1)) { s in s.laptop(at: .zero) }
            part("drive", out: v(0.12, 0, 0), anchor: v(0.24, 0.02, 0)) { s in s.block(.metal, v(0.24, 0.011, 0), v(0.075, 0.02, 0.11), round: 0.005); s.pipe(.rubber, [v(0.24, 0.012, -0.055), v(0.23, 0.01, -0.1), v(0.19, 0.01, -0.08), v(0.165, 0.01, -0.05)], 0.002) }
            part("phones", out: v(-0.14, 0.05, 0), anchor: v(-0.28, 0.12, 0.05)) { s in s.headphones(at: v(-0.3, 0.075, 0.05)) }
            return
        }
        part("desk", out: v(0, -0.16, 0), anchor: v(0.6, 0.72, 0.2)) { s in s.block(.wood, v(0, 0.73, 0), v(1.7, 0.036, 0.75), round: 0.006); for x in [Float(-0.78), 0.78] { for z in [Float(-0.32), 0.32] { s.bar(.black, v(x, 0, z), v(x, 0.715, z), 0.018) } } }
        part("bins", out: v(-0.12, 0.1, 0), anchor: v(-0.38, 1.1, -0.18)) { s in s.screenOnFoot(at: v(-0.38, 0.75, -0.18), 0.62, turned: 0.22) }
        part("timeline", out: v(0.12, 0.1, 0), anchor: v(0.32, 1.1, -0.18)) { s in s.screenOnFoot(at: v(0.32, 0.75, -0.18), 0.62, turned: -0.16) }
        part("picture", out: v(0, 0.34, -0.1), anchor: v(0, 1.62, -0.34)) { s in s.block(.paint, v(0, 1.62, -0.34), v(0.95, 0.55, 0.035), round: 0.006); s.block(.screen, v(0, 1.62, -0.321), v(0.92, 0.52, 0.003), round: 0.001); s.bar(.black, v(0, 0.75, -0.35), v(0, 1.4, -0.35), 0.018) }
        part("keys", out: v(0, 0.06, 0.2), anchor: v(-0.08, 0.77, 0.2)) { s in s.block(.grey, v(-0.08, 0.757, 0.2), v(0.42, 0.016, 0.13), round: 0.004); for r in 0 ..< 5 { for k in 0 ..< 15 { s.block(([.white, .white, .yellow, .blue, .red, .green] as [Sculpt.Finish])[(r * 5 + k * 3) % 6], v(-0.272 + 0.0272 * Float(k), 0.767, 0.153 + 0.0235 * Float(r)), v(0.022, 0.006, 0.0185), round: 0.0018) } } }
        part("wheel", out: v(0.16, 0.08, 0.2), anchor: v(0.27, 0.78, 0.2)) { s in s.block(.paint, v(0.27, 0.76, 0.2), v(0.13, 0.022, 0.13), round: 0.006); s.turned(.steel, from: v(0.27, 0.771, 0.2), along: v(0, 1, 0), [(0, 0), (0, 0.043), (0.014, 0.043), (0.018, 0.038), (0.018, 0)], sides: 40); s.turned(.black, from: v(0.293, 0.789, 0.2), along: v(0, 1, 0), [(0, 0), (0, 0.009), (0.0006, 0.009), (0.0006, 0)], sides: 18) }
        action("jog", ["wheel"], at: v(0.27, 0, 0.2), angle: -2 * .pi)
        part("speakers", out: v(0, 0.14, 0.08), anchor: v(0.74, 0.92, -0.16)) { s in for q in [Float(-1), 1] { s.at(v(0.74 * q, 0.9, -0.17), turned: -0.42 * q, about: v(0, 1, 0)) { c in c.block(.paint, .zero, v(0.19, 0.3, 0.2), round: 0.008); c.turned(.grey, from: v(0, -0.05, 0.1), along: v(0, 0, 1), [(-0.02, 0), (-0.018, 0.03), (0, 0.062), (0.003, 0.068), (0.003, 0)], sides: 34); c.turned(.steel, from: v(0, 0.08, 0.1), along: v(0, 0, 1), [(0, 0), (0, 0.024), (0.003, 0.024), (0.004, 0)], sides: 26) } } }
    }

    private mutating func console(_ model: String) {
        let strips = model == "small" ? 8 : 20, wide = Float(strips) * 0.05 + 0.1, y: Float = 0.75
        part("frame", out: v(0, -0.14, 0), anchor: v(wide * 0.45, 0.6, 0.2)) { s in s.at(v(0, y, 0), turned: 0.14, about: v(1, 0, 0)) { $0.block(.paint, v(0, 0, 0), v(wide, 0.06, 0.62), round: 0.01); for q in [Float(-1), 1] { $0.block(.wood, v((wide / 2 + 0.012) * q, 0.004, 0), v(0.024, 0.09, 0.66), round: 0.006) } }; for q in [Float(-1), 1] { s.block(.black, v(wide * 0.42 * q, y * 0.46, 0), v(0.05, y * 0.92, 0.5), round: 0.008) } }
        func desk(_ s: inout Sculpt, _ build: (inout Sculpt) -> Void) { s.at(v(0, y, 0), turned: 0.14, about: v(1, 0, 0), build) }
        func x(_ i: Int) -> Float { (Float(i) - Float(strips - 1) / 2) * 0.05 }
        part("faders", out: v(0, 0.13, 0.12), anchor: v(-0.05, y + 0.02, 0.2)) { s in desk(&s) { d in for i in 0 ..< strips { d.block(.black, v(x(i), 0.0305, 0.17), v(0.004, 0.002, 0.13), round: 0.0006); let z = 0.17 + 0.045 * sin(Float(i) * 1.7); d.block(i % 5 == 4 ? .red : .metal, v(x(i), 0.038, z), v(0.016, 0.014, 0.03), round: 0.003); d.block(.white, v(x(i), 0.0455, z), v(0.016, 0.0012, 0.002), round: 0.0003) } } }
        part("pans", out: v(0, 0.2, 0.02), anchor: v(0.1, y + 0.05, -0.02)) { s in desk(&s) { d in for i in 0 ..< strips { d.knob(.black, v(x(i), 0.03, 0.05), axis: v(0, 1, 0), 0.0085, 0.014) } } }
        part("tone", out: v(0, 0.27, -0.08), anchor: v(-0.1, y + 0.06, -0.12)) { s in desk(&s) { d in for i in 0 ..< strips { for k in 0 ..< 4 { d.knob(([.red, .green, .blue, .grey] as [Sculpt.Finish])[k], v(x(i), 0.03, -0.005 - 0.036 * Float(k)), axis: v(0, 1, 0), 0.0068, 0.012) } } } }
        part("buttons", out: v(0, 0.16, 0.07), anchor: v(0.18, y + 0.03, 0.09)) { s in desk(&s) { d in for i in 0 ..< strips { d.block(.red, v(x(i) - 0.009, 0.0325, 0.085), v(0.012, 0.006, 0.008), round: 0.002); d.block(.yellow, v(x(i) + 0.009, 0.0325, 0.085), v(0.012, 0.006, 0.008), round: 0.002) } } }
        part("meters", out: v(0, 0.3, -0.16), anchor: v(0, y + 0.22, -0.3)) { s in s.at(v(0, y + 0.17, -0.31), turned: -0.32, about: v(1, 0, 0)) { m in m.block(.paint, .zero, v(wide, 0.2, 0.03), round: 0.006); m.block(.lens, v(0, 0, 0.0155), v(wide * 0.96, 0.16, 0.003), round: 0.001); for i in 0 ..< strips { let lit = 4 + (i * 5) % 6; for k in 0 ..< lit { m.block(k > 7 ? .red : k > 5 ? .yellow : .green, v(x(i), -0.066 + 0.0142 * Float(k), 0.0178), v(0.02, 0.009, 0.0016), round: 0.0005) } } } }
    }

    private mutating func grading() {
        let y: Float = 0.75
        part("desk", out: v(0, -0.14, 0), anchor: v(0.6, 0.7, 0.2)) { s in s.block(.black, v(0, y - 0.02, 0), v(1.5, 0.036, 0.7), round: 0.006); for x in [Float(-0.68), 0.68] { s.block(.grey, v(x, y / 2 - 0.02, 0), v(0.04, y - 0.04, 0.6), round: 0.006) } }
        part("panel", out: v(0, 0.06, 0.08), anchor: v(-0.3, y + 0.03, 0.2)) { s in s.at(v(0, y + 0.03, 0.12), turned: 0.16, about: v(1, 0, 0)) { $0.block(.paint, .zero, v(0.76, 0.05, 0.36), round: 0.01) } }
        part("balls", out: v(0, 0.2, 0.14), anchor: v(-0.22, y + 0.09, 0.2)) { s in for x in [Float(-0.24), 0, 0.24] { s.turned(.black, from: v(x, y + 0.045, 0.2), along: v(0, 1, 0.16), [(0, 0.03), (0, 0.047), (0.008, 0.047), (0.008, 0.03)], sides: 34); s.ball(.grey, v(x, y + 0.052, 0.2), 0.034) } }
        part("rings", out: v(0, 0.13, 0.12), anchor: v(0.24, y + 0.06, 0.25)) { s in for x in [Float(-0.24), 0, 0.24] { s.turned(.steel, from: v(x, y + 0.048, 0.2), along: v(0, 1, 0.16), [(0, 0.052), (0, 0.068), (0.012, 0.068), (0.012, 0.052)], sides: 44) } }
        part("knobs", out: v(0, 0.24, 0.02), anchor: v(0.12, y + 0.09, 0.02)) { s in for i in 0 ..< 12 { s.knob(.metal, v(-0.33 + 0.06 * Float(i), y + 0.075, 0.02), axis: v(0, 1, 0.16), 0.011, 0.02) } }
        part("monitor", out: v(0, 0.26, -0.16), anchor: v(0.2, y + 0.42, -0.22)) { s in s.screenOnFoot(at: v(0, y, -0.22), 0.9, turned: 0) }
        part("bias", out: v(0, 0.2, -0.36), anchor: v(-0.6, y + 0.5, -0.33)) { s in s.block(.grey, v(0, y + 0.42, -0.36), v(1.5, 1.0, 0.02), round: 0.004); s.block(.glow, v(0, y + 0.1, -0.31), v(0.7, 0.012, 0.012), round: 0.004) }
    }

    private mutating func foley() {
        for (i, (id, f)) in ([("gravel", .grey), ("wood", .wood), ("sand", .yellow), ("tiles", .white)] as [(String, Sculpt.Finish)]).enumerated() {
            let x = -0.6 + 1.2 * Float(i % 2), z = -0.42 + 0.84 * Float(i / 2)
            part(id, out: v(x * 0.35, 0.02, z * 0.35), anchor: v(x, 0.12, z)) { s in
                for (c, q) in [(v(x, 0.06, z - 0.38), v(1.1, 0.12, 0.03)), (v(x, 0.06, z + 0.38), v(1.1, 0.12, 0.03)), (v(x - 0.54, 0.06, z), v(0.03, 0.12, 0.74)), (v(x + 0.54, 0.06, z), v(0.03, 0.12, 0.74))] { s.block(.wood, c, q) }
                switch id {
                case "wood": for k in 0 ..< 7 { s.block(.wood, v(x, 0.09, z - 0.315 + 0.105 * Float(k)), v(1.05, 0.024, 0.1), round: 0.003) }
                case "tiles": for a in 0 ..< 5 { for b in 0 ..< 3 { s.block((a + b) % 2 == 0 ? .white : .black, v(x - 0.42 + 0.21 * Float(a), 0.09, z - 0.235 + 0.235 * Float(b)), v(0.2, 0.02, 0.225), round: 0.002) } }
                default: s.block(f, v(x, 0.05, z), v(1.05, 0.06, 0.74), round: 0.01); for k in 0 ..< 260 { let a = Float(k) * 0.6180339, b = Float(k) * 0.7548776; s.ball(f, v(x - 0.5 + a.truncatingRemainder(dividingBy: 1), 0.082, z - 0.35 + 0.7 * b.truncatingRemainder(dividingBy: 1)), id == "sand" ? 0.013 : 0.022, squash: v(1.2, 0.7, 1)) }
                }
            }
        }
        part("shoes", out: v(0, 0.3, 0), anchor: v(-0.55, 0.2, 0.42)) { s in for q in [Float(-1), 1] { let c = v(-0.6 + 0.07 * q, 0.145, 0.4); s.ball(.cloth, c + v(0, 0, 0.055), 0.042, squash: v(0.9, 0.7, 1.5)); s.ball(.cloth, c + v(0, 0.016, -0.06), 0.038, squash: v(0.85, 1.15, 1.1)); s.block(.rubber, c + v(0, -0.028, 0), v(0.07, 0.013, 0.24), round: 0.005) } }
        part("microphone", out: v(0, 0.2, -0.2), anchor: v(0, 0.95, -0.72)) { s in s.at(v(0, 0, -1.0)) { $0.lightStand(top: 1.05, foot: 0.4) }; s.bar(.black, v(0, 1.05, -1.0), v(0, 0.95, -0.72), 0.008); s.bar(.steel, v(0, 0.98, -0.8), v(0, 0.86, -0.58), 0.016, sides: 26) }
        part("props", out: v(0.4, 0.05, 0), anchor: v(1.45, 0.5, 0)) { s in s.block(.wood, v(1.45, 0.44, 0), v(0.5, 0.03, 0.9), round: 0.004); for z in [Float(-0.4), 0.4] { for dx in [Float(-0.2), 0.2] { s.bar(.wood, v(1.45 + dx, 0, z), v(1.45 + dx, 0.43, z), 0.016) } }; s.turned(.metal, from: v(1.4, 0.456, -0.25), along: v(0, 1, 0), [(0, 0), (0, 0.04), (0.1, 0.05), (0.1, 0.046), (0.006, 0.036)], sides: 30); s.ring(.steel, v(1.5, 0.47, 0.05), axis: v(0, 1, 0.1), 0.05, 0.006); s.block(.cloth, v(1.45, 0.475, 0.28), v(0.24, 0.04, 0.2), round: 0.016) }
    }

    private mutating func projector() {
        let y: Float = 1.15
        part("pedestal", out: v(0, -0.2, 0), anchor: v(0.3, 0.45, 0.2)) { s in s.block(.black, v(0, 0.44, 0.1), v(0.6, 0.84, 0.85), round: 0.012); s.block(.grey, v(0, 0.87, 0.1), v(0.66, 0.03, 0.95), round: 0.006) }
        part("housing", out: v(0, 0.5, 0), anchor: v(0.28, y + 0.2, 0.2)) { s in for (c, q) in [(v(0, y + 0.26, 0.1), v(0.66, 0.03, 1.0)), (v(-0.325, y, 0.1), v(0.02, 0.52, 1.0)), (v(0, y, 0.6), v(0.66, 0.52, 0.02))] { s.block(.grey, c, q, round: 0.006) }; s.vents(v(-0.335, y, 0.25), along: v(0, 1, 0), across: v(0, 0, 1), count: 14, length: 0.3, gap: 0.03) }
        part("lamp", out: v(0.1, 0.02, 0.42), anchor: v(0.05, y + 0.08, 0.42)) { s in s.turned(.silver, from: v(0, y, 0.5), along: v(0, 0, -1), [(0, 0.03), (0.04, 0.09), (0.12, 0.14), (0.2, 0.155), (0.2, 0.15), (0.12, 0.133), (0.05, 0.085), (0.01, 0.03)], sides: 40); s.ball(.glow, v(0, y, 0.4), 0.022); s.bar(.white, v(0, y, 0.53), v(0, y, 0.27), 0.009) }
        part("engine", out: v(0.32, 0.02, 0), anchor: v(0.1, y + 0.08, 0.06)) { s in s.block(.black, v(0, y, 0.06), v(0.2, 0.2, 0.22), round: 0.01); for (q, f) in [(Float(-0.07), Sculpt.Finish.red), (0, .green), (0.07, .blue)] { s.block(f, v(q, y + 0.115, 0.06), v(0.05, 0.03, 0.1), round: 0.004) } }
        part("lens", out: v(0, 0, -0.4), anchor: v(0.06, y + 0.08, -0.4)) { s in s.turned(.paint, from: v(0, y, -0.08), along: v(0, 0, -1), [(0, 0), (0, 0.09), (0.1, 0.09), (0.12, 0.075), (0.36, 0.08), (0.36, 0.068), (0.34, 0.066)], sides: 40); s.turned(.lens, from: v(0, y, -0.41), along: v(0, 0, -1), [(0, 0), (0, 0.067), (0.008, 0.04), (0.01, 0)], sides: 40) }
        part("server", out: v(0.36, -0.1, 0.1), anchor: v(0.31, 0.6, 0.1)) { s in s.block(.paint, v(0.305, 0.62, 0.1), v(0.02, 0.16, 0.44), round: 0.004); s.block(.readout, v(0.3165, 0.65, 0.02), v(0.003, 0.05, 0.12), round: 0.001); for i in 0 ..< 4 { s.block(.metal, v(0.3165, 0.64, 0.14 + 0.045 * Float(i)), v(0.004, 0.1, 0.036), round: 0.002) } }
        part("touch", out: v(0.16, 0.24, 0.2), anchor: v(0.42, y + 0.1, 0.5)) { s in s.bar(.black, v(0.33, y - 0.05, 0.5), v(0.42, y + 0.02, 0.5), 0.011); s.at(v(0.43, y + 0.12, 0.5), turned: 0.7, about: v(0, 1, 0)) { $0.block(.paint, .zero, v(0.24, 0.17, 0.022), round: 0.005); $0.block(.readout, v(0, 0, 0.0115), v(0.22, 0.15, 0.003), round: 0.001) } }
    }
}

private extension Sculpt {
    mutating func headphones(at p: SIMD3<Float>) {
        pipe(.black, (0 ... 10).map { let a = Float($0) / 10 * .pi; return p + SIMD3(cos(a) * 0.078, 0.02 + sin(a) * 0.092, 0) }, 0.0075, sides: 12)
        for q in [Float(-1), 1] {
            turned(.grey, from: p + SIMD3(0.09 * q, -0.012, 0), along: SIMD3(-q, 0, 0), [(0, 0), (0, 0.03), (0.018, 0.036), (0.018, 0)], sides: 30)
            ring(.foam, p + SIMD3(0.066 * q, -0.012, 0), axis: SIMD3(1, 0, 0), 0.026, 0.0115, sides: 28)
        }
    }

    mutating func laptop(at p: SIMD3<Float>) {
        block(.metal, p + v(0, 0.009, 0.0), v(0.34, 0.016, 0.235), round: 0.006)
        block(.black, p + v(0, 0.0175, -0.02), v(0.29, 0.0016, 0.1), round: 0.0006)
        block(.grey, p + v(0, 0.0175, 0.073), v(0.12, 0.0014, 0.07), round: 0.0006)
        at(p + v(0, 0.016, -0.115), turned: -0.32, about: v(1, 0, 0)) { $0.block(.metal, v(0, 0.112, 0), v(0.34, 0.224, 0.007), round: 0.003); $0.block(.screen, v(0, 0.113, 0.0036), v(0.325, 0.205, 0.0016), round: 0.0006) }
    }

    mutating func screenOnFoot(at p: SIMD3<Float>, _ wide: Float, turned angle: Float) {
        at(p, turned: angle) { s in
            let high = wide * 0.59
            s.block(.grey, v(0, 0.006, -0.01), v(wide * 0.4, 0.012, 0.17), round: 0.005)
            s.block(.grey, v(0, 0.09, -0.03), v(0.05, 0.18, 0.02), round: 0.005)
            s.block(.paint, v(0, 0.11 + high / 2, 0), v(wide, high, 0.026), round: 0.006)
            s.block(.screen, v(0, 0.11 + high / 2, 0.0135), v(wide * 0.975, high * 0.95, 0.002), round: 0.001)
        }
    }
}
