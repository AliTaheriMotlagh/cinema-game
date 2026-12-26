import simd

// Lamps look along −Z, and their stands reach the floor at zero. The stands are all the way down, or the heads would look small.

extension EquipmentModel {
    static let lightShelf: [(item: String, models: [String])] = [
        ("fresnel", ["650", "2k", "5k", "led"]),
        ("daylight", ["par", "4k", "18k"]),
        ("openface", ["redhead", "blonde"]),
        ("spot", ["300", "600", "1200"]),
        ("panel", ["1x1", "2x1", "mat"]),
        ("softbox", ["square", "octa", "strip", "lantern"]),
        ("tube", ["short", "long", "bank"]),
        ("power", ["box", "generator"]),
    ]
}

extension Bench {
    mutating func light(_ item: String, _ model: String) -> Bool {
        switch item {
        case "fresnel": fresnel(model)
        case "daylight": daylight(model)
        case "openface": openFace(model)
        case "spot": monolight(model)
        case "panel": panel(model)
        case "softbox": softbox(model)
        case "tube": tubes(model)
        case "power": power(model)
        default: return false
        }
        return true
    }

    /// Stand, with the lamp's stirrup on top of it.
    private mutating func stand(_ top: Float, out: SIMD3<Float> = v(0, -0.28, 0), foot: Float = 0.5) {
        part("stand", out: out, anchor: v(0, top * 0.5, 0)) { $0.lightStand(top: top, foot: foot) }
    }

    /// The stirrup a head tilts in.
    private mutating func yoke(_ y: Float, _ half: Float, drop: Float, out: SIMD3<Float>) {
        part("yoke", out: out, anchor: v(half, y - drop * 0.5, 0)) { s in
            s.pipe(.steel, [v(-half, y, 0), v(-half, y - drop + 0.03, 0), v(-half + 0.03, y - drop, 0), v(half - 0.03, y - drop, 0), v(half, y - drop + 0.03, 0), v(half, y, 0)], 0.008, isSmooth: false)
            s.turned(.grey, from: v(0, y - drop - 0.05, 0), along: v(0, 1, 0), [(0, 0.012), (0, 0.02), (0.055, 0.02), (0.055, 0)], sides: 18)
            for q in [Float(-1), 1] { s.knob(.black, v(half * q, y, 0), axis: v(q, 0, 0), 0.02, 0.028) }
        }
    }

    private mutating func fresnel(_ model: String) {
        let r: Float = switch model { case "2k": 0.135; case "5k": 0.17; case "led": 0.095; default: 0.078 }
        let y: Float = 0.34 + r * 3.8, l = r * 2.5, isLED = model == "led"
        stand(y - r * 1.55, foot: 0.2 + r * 1.5)
        yoke(y, r * 1.32, drop: r * 1.5, out: v(0, -0.13, 0))
        part("housing", out: v(0, r * 2.9, 0), anchor: v(r * 0.7, y + r * 0.8, l * 0.35)) { s in
            let skin: Sculpt.Finish = isLED ? .paint : .blue
            // Open at both ends, so there is something to see when it is taken off.
            s.turned(skin, from: v(0, y, l * 0.62), along: v(0, 0, -1), [(0, r * 0.8), (0, r * 1.1), (l * 0.06, r * 1.16), (l * 0.84, r * 1.16), (l * 0.86, r * 1.1), (l * 0.86, r * 1.02), (l * 0.1, r * 1.02), (l * 0.04, r * 0.8)], sides: 40)
            for i in 0 ..< 5 { s.block(skin, v(0, y + r * 1.2, l * (-0.1 + 0.13 * Float(i))), v(r * 1.1, r * 0.16, r * 0.09), round: 0.003) }
            for i in 0 ..< 5 { s.block(skin, v(0, y - r * 1.17, l * (-0.1 + 0.13 * Float(i))), v(r * 0.9, r * 0.08, r * 0.09), round: 0.003) }
            s.turned(.black, from: v(0, y, l * 0.62), along: v(0, 0, 1), [(0, 0), (0, r * 0.8), (0.006, r * 0.78), (0.006, 0)], sides: 36)
        }
        part("reflector", out: v(0, 0, l * 1.15), anchor: v(0, y + r * 0.35, l * 0.42)) { s in
            if isLED {
                s.block(.metal, v(0, y, l * 0.4), v(r * 1.1, r * 1.1, 0.02))
                for i in 0 ..< 9 { s.block(.metal, v(r * (-0.48 + 0.12 * Float(i)), y, l * 0.4 + 0.03), v(0.003, r, 0.045), round: 0.001) }
            } else {
                s.turned(.silver, from: v(0, y, l * 0.5), along: v(0, 0, -1), [(0, 0), (r * 0.03, r * 0.3), (r * 0.14, r * 0.55), (r * 0.17, r * 0.56), (r * 0.05, r * 0.3), (r * 0.02, 0)], sides: 36)
                s.block(.steel, v(0, y - r * 0.74, l * 0.32), v(r * 0.8, 0.008, r * 0.8))
            }
        }
        part("bulb", out: v(0, 0, l * 0.72), anchor: v(0, y + r * 0.1, l * 0.3)) { s in
            if isLED {
                s.turned(.yellow, from: v(0, y, l * 0.38), along: v(0, 0, -1), [(0, 0), (0, r * 0.32), (0.003, r * 0.32), (0.004, 0)], sides: 30)
                s.block(.white, v(0, y, l * 0.385), v(r * 0.8, r * 0.8, 0.004), round: 0.002)
            } else {
                s.ball(.glow, v(0, y, l * 0.3), r * 0.17, squash: v(0.72, 1.35, 0.72))
                s.turned(.white, from: v(0, y - r * 0.2, l * 0.3), along: v(0, -1, 0), [(0, 0), (0, r * 0.13), (r * 0.24, r * 0.15), (r * 0.24, 0)], sides: 20)
                for q in [Float(-1), 1] { s.bar(.steel, v(r * 0.07 * q, y - r * 0.44, l * 0.3), v(r * 0.07 * q, y - r * 0.6, l * 0.3), r * 0.03) }
                s.block(.black, v(0, y - r * 0.62, l * 0.3), v(r * 0.42, r * 0.13, r * 0.3))
            }
        }
        part("focus", out: v(0, -r * 1.5, l * 0.9), anchor: v(0, y - r * 0.75, l * 0.75)) { s in
            s.bar(.steel, v(0, y - r * 0.82, -l * 0.05), v(0, y - r * 0.82, l * 0.68), 0.005)
            s.knob(.red, v(0, y - r * 0.82, l * 0.68), axis: v(0, 0, 1), r * 0.2, r * 0.24)
        }
        part("glass", out: v(0, 0, -l * 0.42), anchor: v(r * 0.5, y - r * 0.5, -l * 0.26)) { s in
            // The stepped lens: a thick one, collapsed into rings.
            let rings = 7
            var profile: [(Float, Float)] = [(0, 0), (0, r)]
            for i in 0 ..< rings { let a = r * (1 - Float(i) / Float(rings)), b = r * (1 - Float(i + 1) / Float(rings)); profile += [(0.012, a), (0.012 + r * 0.075, b + 0.001)] }
            profile.append((0.012 + r * 0.1, 0))
            s.turned(.lens, from: v(0, y, -l * 0.21), along: v(0, 0, -1), profile, sides: 44)
            s.turned(.steel, from: v(0, y, -l * 0.2), along: v(0, 0, -1), [(0, r * 0.99), (0, r * 1.05), (0.016, r * 1.05), (0.016, r * 0.99)], sides: 40)
        }
        part("scrims", out: v(r * 2.6, 0, -l * 0.5), anchor: v(r * 0.7, y + r * 0.7, -l * 0.28)) { s in
            s.ring(.green, v(0, y, -l * 0.275), axis: v(0, 0, 1), r * 1.03, 0.003)
            for i in -6 ... 6 {
                let x = r * Float(i) / 6.6, reach = (r * r - x * x).squareRoot()
                s.bar(.steel, v(x, y - reach, -l * 0.275), v(x, y + reach, -l * 0.275), 0.0006, sides: 5)
                s.bar(.steel, v(-reach, y + x, -l * 0.275), v(reach, y + x, -l * 0.275), 0.0006, sides: 5)
            }
        }
        part("doors", out: v(0, 0, -l * 0.95), anchor: v(r * 1.5, y, -l * 0.55)) { s in s.barnDoors(y: y, z: -l * 0.3, r: r * 1.1) }
        part("cable", out: v(-0.12, -0.12, l * 0.7), anchor: v(-0.1, y * 0.55, l * 0.6)) { s in
            s.pipe(.rubber, [v(-r * 0.4, y - r * 0.9, l * 0.6), v(-r * 0.6, y - r * 2, l * 0.75), v(-0.09, y * 0.45, l * 0.5), v(-0.05, 0.05, 0.03)], 0.006)
            s.block(.orange, v(-r * 0.62, y - r * 1.7, l * 0.75), v(0.022, 0.075, 0.03), round: 0.008)
        }
        action("tilt", ["housing", "reflector", "bulb", "focus", "glass", "scrims", "doors"], at: v(0, y, 0), axis: v(1, 0, 0), angle: 1.5, rest: 0.5)
        // Towards the lens for a wide beam, away from it for a narrow one.
        action("flood", ["reflector", "bulb"], slide: v(0, 0, -l * 0.36))
    }

    private mutating func daylight(_ model: String) {
        let r: Float = switch model { case "4k": 0.2; case "18k": 0.3; default: 0.12 }
        let y: Float = 0.3 + r * 3.6, l = r * 1.9
        stand(y - r * 1.6, foot: 0.22 + r * 1.3)
        yoke(y, r * 1.36, drop: r * 1.52, out: v(0, -0.15, 0))
        part("housing", out: v(0, r * 2.8, 0), anchor: v(r * 0.6, y + r * 0.9, l * 0.3)) { s in
            s.turned(.grey, from: v(0, y, l * 0.7), along: v(0, 0, -1), [(0, r * 0.5), (0, r * 0.94), (l * 0.14, r * 1.14), (l * 0.9, r * 1.18), (l * 0.92, r * 1.04), (l * 0.2, r * 1.0), (l * 0.05, r * 0.5)], sides: 44)
            for i in 0 ..< 9 { s.ring(.black, v(0, y, l * (0.5 - 0.075 * Float(i))), axis: v(0, 0, 1), r * 1.17, 0.0035) }
            s.pipe(.steel, [v(-r * 0.5, y + r * 1.12, l * 0.2), v(-r * 0.4, y + r * 1.45, l * 0.2), v(r * 0.4, y + r * 1.45, l * 0.2), v(r * 0.5, y + r * 1.12, l * 0.2)], 0.008)
            s.turned(.black, from: v(0, y, l * 0.7), along: v(0, 0, 1), [(0, 0), (0, r * 0.5), (0.01, r * 0.46), (0.01, 0)], sides: 30)
        }
        part("reflector", out: v(0, 0, l * 1.05), anchor: v(0, y + r * 0.6, l * 0.2)) { s in
            s.turned(.silver, from: v(0, y, l * 0.52), along: v(0, 0, -1), [(0, r * 0.12), (r * 0.12, r * 0.45), (r * 0.42, r * 0.8), (r * 0.8, r * 0.97), (r * 0.83, r * 0.97), (r * 0.46, r * 0.77), (r * 0.16, r * 0.42), (r * 0.05, r * 0.12)], sides: 44)
        }
        part("bulb", out: v(0, 0, l * 0.55), anchor: v(0, y, l * 0.2)) { s in
            s.ball(.glow, v(0, y, l * 0.22), r * 0.09)
            s.bar(.white, v(0, y, l * 0.22), v(0, y, l * 0.02), r * 0.035)
            s.bar(.white, v(0, y, l * 0.22), v(0, y, l * 0.45), r * 0.035)
            s.turned(.white, from: v(0, y, l * 0.42), along: v(0, 0, 1), [(0, 0), (0, r * 0.13), (l * 0.12, r * 0.13), (l * 0.12, 0)], sides: 22)
        }
        part("glass", out: v(0, 0, -l * 0.5), anchor: v(r * 0.5, y - r * 0.5, -l * 0.24)) { s in
            s.turned(.steel, from: v(0, y, -l * 0.21), along: v(0, 0, -1), [(0, r * 0.98), (0, r * 1.12), (0.018, r * 1.12), (0.018, r * 0.98)], sides: 44)
            s.turned(.lens, from: v(0, y, -l * 0.215), along: v(0, 0, -1), [(0, 0), (0, r), (0.008, r), (r * 0.12, r * 0.6), (r * 0.15, 0)], sides: 44)
            for i in -4 ... 4 { let x = r * Float(i) / 4.6, reach = (r * r - x * x).squareRoot(); s.block(.lens, v(x, y, -l * 0.215 - r * 0.1), v(r * 0.12, reach * 1.7, r * 0.05), round: r * 0.02) }
        }
        part("doors", out: v(0, 0, -l * 1.0), anchor: v(r * 1.5, y, -l * 0.55)) { s in s.barnDoors(y: y, z: -l * 0.27, r: r * 1.14) }
        part("ballast", out: v(0.35, 0, 0.2), anchor: v(0.42, 0.24, 0.32)) { s in
            let big: Float = model == "18k" ? 1.4 : model == "4k" ? 1.15 : 0.9
            s.block(.grey, v(0.42, 0.13 * big + 0.02, 0.32), v(0.2, 0.24, 0.36) * big, round: 0.014)
            s.pipe(.black, [v(0.42, 0.25 * big + 0.02, 0.32 - 0.12 * big), v(0.42, 0.31 * big + 0.02, 0.32 - 0.1 * big), v(0.42, 0.31 * big + 0.02, 0.32 + 0.1 * big), v(0.42, 0.25 * big + 0.02, 0.32 + 0.12 * big)], 0.009)
            s.vents(v(0.42 + 0.1 * big, 0.13 * big + 0.02, 0.32), along: v(0, 1, 0), across: v(0, 0, 1), count: 11, length: 0.13 * big, gap: 0.018)
            s.knob(.red, v(0.36, 0.19 * big + 0.02, 0.32 - 0.18 * big), axis: v(0, 0, -1), 0.013, 0.012)
            s.knob(.green, v(0.41, 0.19 * big + 0.02, 0.32 - 0.18 * big), axis: v(0, 0, -1), 0.013, 0.012)
            s.knob(.black, v(0.47, 0.18 * big + 0.02, 0.32 - 0.18 * big), axis: v(0, 0, -1), 0.02, 0.02)
        }
        part("header", out: v(0.14, 0.06, 0.24), anchor: v(0.15, y * 0.5, 0.43)) { s in
            // The thick cable between ballast and head.
            s.pipe(.rubber, [v(0, y - r * 0.2, l * 0.74), v(0.03, y - r * 0.9, l * 0.95 + 0.06), v(0.12, y * 0.55, 0.42), v(0.22, 0.12, 0.5), v(0.33, 0.06, 0.56), v(0.42, 0.12, 0.5)], 0.011)
            s.turned(.steel, from: v(0, y - r * 0.2, l * 0.72), along: v(0, -0.3, 1), [(0, 0), (0, 0.022), (0.05, 0.022), (0.05, 0)], sides: 20)
        }
        action("tilt", ["housing", "reflector", "bulb", "glass", "doors"], at: v(0, y, 0), axis: v(1, 0, 0), angle: 0.9, rest: 0.5)
        action("flood", ["bulb"], slide: v(0, 0, -l * 0.2))
    }

    private mutating func openFace(_ model: String) {
        let r: Float = model == "blonde" ? 0.16 : 0.115, y: Float = 0.34 + r * 3.6, l = r * 1.2, skin: Sculpt.Finish = model == "blonde" ? .yellow : .red
        stand(y - r * 1.55, foot: 0.34)
        yoke(y, r * 1.3, drop: r * 1.46, out: v(0, -0.12, 0))
        part("housing", out: v(0, 0, l * 1.2), anchor: v(r * 0.7, y + r * 0.6, l * 0.5)) { s in
            s.turned(skin, from: v(0, y, l * 0.85), along: v(0, 0, -1), [(0, r * 0.25), (0, r * 0.6), (l * 0.35, r * 1.05), (l * 0.85, r * 1.14), (l * 0.87, r * 1.06), (l * 0.38, r * 0.98), (l * 0.05, r * 0.5)], sides: 40)
            s.vents(v(0, y + r * 0.92, l * 0.42), along: v(1, 0, 0), across: v(0, 0, 1), count: 4, length: r * 0.9, gap: 0.012)
            s.knob(.black, v(0, y - r * 0.2, l * 0.86), axis: v(0, 0, 1), r * 0.2, r * 0.2)
        }
        part("reflector", out: v(0, 0, l * 0.62), anchor: v(0, y + r * 0.6, l * 0.25)) { s in
            s.turned(.silver, from: v(0, y, l * 0.6), along: v(0, 0, -1), [(0, 0), (r * 0.08, r * 0.4), (r * 0.3, r * 0.78), (r * 0.62, r), (r * 0.64, r), (r * 0.33, r * 0.75), (r * 0.1, r * 0.38), (r * 0.03, 0)], sides: 40)
        }
        part("bulb", out: v(0, 0, l * 0.1), anchor: v(0, y, l * 0.2)) { s in
            s.bar(.glow, v(-r * 0.42, y, l * 0.24), v(r * 0.42, y, l * 0.24), r * 0.055)
            for q in [Float(-1), 1] { s.block(.white, v(r * 0.5 * q, y, l * 0.24), v(r * 0.14, r * 0.17, r * 0.17), round: 0.003) }
        }
        part("wire", out: v(0, 0, -l * 0.55), anchor: v(r * 0.6, y + r * 0.6, -l * 0.04)) { s in
            s.ring(.steel, v(0, y, -l * 0.04), axis: v(0, 0, 1), r * 1.05, 0.003)
            for i in -5 ... 5 { let x = r * Float(i) / 5.5, reach = (r * r - x * x).squareRoot(); s.bar(.steel, v(x, y - reach, -l * 0.04), v(x, y + reach, -l * 0.04), 0.0008, sides: 5); s.bar(.steel, v(-reach, y + x, -l * 0.04), v(reach, y + x, -l * 0.04), 0.0008, sides: 5) }
        }
        part("doors", out: v(0, 0, -l * 1.4), anchor: v(r * 1.4, y, -l * 0.5)) { s in s.barnDoors(y: y, z: -l * 0.1, r: r * 1.1) }
        part("cable", out: v(-0.12, -0.12, l * 1.1), anchor: v(-0.1, y * 0.55, l * 0.9)) { s in s.pipe(.rubber, [v(-r * 0.3, y - r * 0.7, l * 0.8), v(-r * 0.6, y - r * 2, l * 1.05), v(-0.09, y * 0.45, l * 0.8), v(-0.05, 0.05, 0.03)], 0.006); s.block(.orange, v(-r * 0.6, y - r * 1.9, l * 1.05), v(0.022, 0.075, 0.03), round: 0.008) }
        action("tilt", ["housing", "reflector", "bulb", "wire", "doors"], at: v(0, y, 0), axis: v(1, 0, 0), angle: 1.4, rest: 0.5)
        action("flood", ["bulb"], slide: v(0, 0, -l * 0.3))
    }

    /// One bright chip, and whatever is put in front of it.
    private mutating func monolight(_ model: String) {
        let big: Float = switch model { case "1200": 1.45; case "600": 1.2; default: 1 }
        let y: Float = 0.62 + 0.1 * big, w = 0.115 * big, l = 0.27 * big
        stand(y - w * 1.35, foot: 0.34)
        yoke(y, w * 0.95, drop: w * 1.25, out: v(0, -0.14, 0))
        part("body", out: .zero, anchor: v(w * 0.4, y + w * 0.45, l * 0.6)) { s in
            s.block(.grey, v(0, y, l * 0.55), v(w * 1.3, w * 1.3, l), round: 0.014)
            s.vents(v(0, y + w * 0.65, l * 0.6), along: v(1, 0, 0), across: v(0, 0, 1), count: 9, length: w * 0.9, gap: 0.014)
            s.vents(v(w * 0.65, y, l * 0.6), along: v(0, 1, 0), across: v(0, 0, 1), count: 9, length: w * 0.7, gap: 0.014)
            s.block(.readout, v(0, y + w * 0.12, l * 1.05 + 0.001), v(w * 0.7, w * 0.36, 0.003), round: 0.001)
            s.knob(.red, v(0, y - w * 0.32, l * 1.05), axis: v(0, 0, 1), 0.012, 0.014)
        }
        part("mount", out: v(0, 0, -0.08), anchor: v(w * 0.5, y + w * 0.3, 0)) { s in s.turned(.steel, from: v(0, y, l * 0.05), along: v(0, 0, -1), [(0, 0.045), (0, 0.066), (0.02, 0.066), (0.02, 0.056), (0.012, 0.045)], sides: 40) }
        part("chip", out: v(0, 0, -0.16), anchor: v(0, y, -0.01)) { s in s.turned(.yellow, from: v(0, y, 0.004), along: v(0, 0, -1), [(0, 0), (0, 0.019 * big), (0.004, 0.019 * big), (0.005, 0)], sides: 30); s.turned(.white, from: v(0, y, 0.006), along: v(0, 0, -1), [(0, 0.019 * big), (0, 0.042), (0.002, 0.042), (0.002, 0.019 * big)], sides: 30) }
        part("reflector", out: v(0, 0, -0.32), anchor: v(0.07, y + 0.06, -0.07)) { s in
            s.turned(.silver, from: v(0, y, -0.012), along: v(0, 0, -1), [(0, 0.05), (0.03, 0.066), (0.13, 0.098), (0.13, 0.095), (0.03, 0.062), (0.004, 0.046)], sides: 44)
            s.turned(.black, from: v(0, y, -0.011), along: v(0, 0, -1), [(0, 0.052), (0.03, 0.069), (0.131, 0.101), (0.131, 0.097)], sides: 44)
        }
        part("power", out: v(0.24, -0.02, 0.2), anchor: v(0.16, 0.36, 0.06)) { s in
            s.block(.black, v(0.07, 0.27, 0.05), v(0.075, 0.26, 0.12) * big, round: 0.012)
            s.pipe(.rubber, [v(w * 0.4, y - w * 0.55, l * 0.95), v(w * 0.8, y - 0.16, l), v(0.11, 0.5, 0.12), v(0.07, 0.27 + 0.13 * big, 0.06)], 0.0055)
        }
        action("tilt", ["body", "mount", "chip", "reflector"], at: v(0, y, 0), axis: v(1, 0, 0), angle: 1.4, rest: 0.5)
    }

    private mutating func panel(_ model: String) {
        let w: Float = model == "2x1" ? 0.62 : 0.31, h: Float = model == "mat" ? 0.34 : 0.31, y: Float = 0.86
        stand(y - h * 0.72, foot: 0.36)
        if model == "mat" {
            part("frame", out: v(0, 0, 0.12), anchor: v(0.1, y + 0.1, 0.012)) { s in for q in [Float(-1), 1] { s.pipe(.steel, [v(-w * 0.5 * q, y - h * 0.5, 0.012), v(0, y, 0.02), v(w * 0.5 * q, y + h * 0.5, 0.012)], 0.004) }; s.block(.black, v(0, y, 0.024), v(0.05, 0.05, 0.02)); s.bar(.black, v(0, y, 0.03), v(0, y - h * 0.72, 0), 0.01) }
            part("sheet", out: .zero, anchor: v(-w * 0.3, y + h * 0.3, 0)) { s in s.block(.white, v(0, y, 0), v(w, h, 0.005), round: 0.002); s.frame(.black, v(0, y, 0), SIMD2(w + 0.012, h + 0.012), 0.006) }
        } else {
            yoke(y, w * 0.55, drop: h * 0.68, out: v(0, -0.12, 0))
            part("housing", out: v(0, 0, 0.14), anchor: v(w * 0.35, y + h * 0.35, 0.05)) { s in
                s.block(.paint, v(0, y, 0.034), v(w, h, 0.05), round: 0.008)
                for i in 0 ..< 8 { s.block(.black, v(w * (-0.38 + 0.108 * Float(i)), y, 0.066), v(0.004, h * 0.7, 0.018), round: 0.001) }
                s.block(.readout, v(0, y - h * 0.36, 0.061), v(0.09, 0.04, 0.003), round: 0.001)
                for q in [Float(-1), 1] { s.knob(.black, v(0.08 * q, y - h * 0.36, 0.06), axis: v(0, 0, 1), 0.012, 0.016) }
            }
            part("sheet", out: .zero, anchor: v(-w * 0.3, y + h * 0.3, 0)) { s in s.block(.black, v(0, y, 0.006), v(w * 0.95, h * 0.95, 0.004), round: 0.001) }
        }
        part("diodes", out: v(0, 0, -0.1), anchor: v(w * 0.2, y + h * 0.2, -0.002)) { s in
            let across = Int(w / 0.026), down = Int(h / 0.026)
            for i in 0 ..< across { for k in 0 ..< down { s.block((i + k) % 2 == 0 ? .yellow : .white, v(w * 0.95 * ((Float(i) + 0.5) / Float(across) - 0.5), y + h * 0.95 * ((Float(k) + 0.5) / Float(down) - 0.5), 0.002), v(0.008, 0.008, 0.003), round: 0.0006) } }
        }
        part("diffuser", out: v(0, 0, -0.24), anchor: v(-w * 0.2, y - h * 0.2, -0.01)) { s in s.block(.glow, v(0, y, -0.006), v(w * 0.96, h * 0.96, 0.002), round: 0.0008) }
        part("grid", out: v(0, 0, -0.42), anchor: v(w * 0.4, y - h * 0.4, -0.04)) { s in
            let across = Int(w / 0.05), down = Int(h / 0.05)
            for i in 0 ... across { s.block(.black, v(w * (Float(i) / Float(across) - 0.5), y, -0.034), v(0.0018, h, 0.04), round: 0.0005) }
            for k in 0 ... down { s.block(.black, v(0, y + h * (Float(k) / Float(down) - 0.5), -0.034), v(w, 0.0018, 0.04), round: 0.0005) }
        }
        action("tilt", ["frame", "housing", "sheet", "diodes", "diffuser", "grid"], at: v(0, y, 0), axis: v(1, 0, 0), angle: 1.6, rest: 0.5)
    }

    private mutating func softbox(_ model: String) {
        let y: Float = 1.12, sides = model == "octa" ? 8 : 4
        stand(y - 0.17)
        yoke(y, 0.11, drop: 0.14, out: v(0, -0.12, 0))
        part("lamp", out: v(0, 0, 0.4), anchor: v(0.05, y + 0.06, 0.24)) { s in s.block(.grey, v(0, y, 0.2), v(0.15, 0.15, 0.28), round: 0.014); s.vents(v(0, y + 0.075, 0.22), along: v(1, 0, 0), across: v(0, 0, 1), count: 8, length: 0.1, gap: 0.014) }
        if model == "lantern" {
            let r: Float = 0.3, c = v(0, y, -r - 0.03)
            part("ring", out: v(0, 0, 0.1), anchor: v(0.06, y + 0.05, 0.03)) { s in s.turned(.steel, from: v(0, y, 0.05), along: v(0, 0, -1), [(0, 0.05), (0, 0.075), (0.025, 0.075), (0.025, 0.05)], sides: 36) }
            part("rods", out: v(0, 0.36, 0), anchor: c + v(0, r * 1.02, 0)) { s in for i in 0 ..< 8 { let a = Float(i) / 8 * 2 * .pi; s.pipe(.steel, (0 ... 8).map { k in let b = Float(k) / 8 * .pi; return c + v(cos(a) * sin(b), sin(a) * sin(b), cos(b)) * r }, 0.002, sides: 6) } }
            part("front", out: v(0, 0, -0.3), anchor: c + v(-r * 0.6, r * 0.3, -r * 0.7)) { s in s.ball(.glow, c, r * 0.99) }
            part("skirt", out: v(0, -0.42, -0.1), anchor: c + v(r * 0.8, -r * 0.4, 0)) { s in s.turned(.cloth, from: c + v(0, r * 0.35, 0), along: v(0, -1, 0), [(0, r * 0.95), (r * 0.35, r * 1.02), (r * 0.9, r * 1.03), (r * 0.9, r * 1.02), (r * 0.35, r * 1.01), (0, r * 0.94)], sides: 40) }
            return
        }
        let half: SIMD2<Float> = switch model { case "octa": SIMD2(0.6, 0.6); case "strip": SIMD2(0.17, 0.62); default: SIMD2(0.45, 0.45) }
        let depth: Float = 0.48, back: Float = 0.085
        func rim(_ i: Int) -> SIMD2<Float> {
            if sides == 4 { return [SIMD2(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)][i % 4] * half }
            let a = (Float(i % 8) + 0.5) / 8 * 2 * .pi
            return SIMD2(cos(a), sin(a)) * half
        }
        part("ring", out: v(0, 0, 0.2), anchor: v(0.06, y + 0.05, 0.03)) { s in
            s.turned(.steel, from: v(0, y, 0.05), along: v(0, 0, -1), [(0, 0.05), (0, 0.08), (0.03, 0.08), (0.03, 0.05)], sides: 36)
            for i in 0 ..< sides { let p = simd_normalize(rim(i)) * 0.082; s.bar(.steel, v(p.x, y + p.y, 0.035), v(p.x * 1.15, y + p.y * 1.15, 0.0), 0.007, sides: 10) }
        }
        part("rods", out: .zero, anchor: v(half.x * 0.7, y + half.y * 0.7, -depth * 0.6)) { s in
            for i in 0 ..< sides { let p = simd_normalize(rim(i)) * back, q = rim(i); s.pipe(.steel, [v(p.x, y + p.y, 0.02), v((p.x + q.x) * 0.56, y + (p.y + q.y) * 0.56, -depth * 0.5), v(q.x, y + q.y, -depth)], 0.003, sides: 8) }
        }
        part("skin", out: v(0, 0, -0.52), anchor: v(half.x * 0.6, y - half.y * 0.55, -depth * 0.5)) { s in
            for i in 0 ..< sides {
                let a = simd_normalize(rim(i)) * back, b = simd_normalize(rim(i + 1)) * back, c = rim(i + 1), d = rim(i)
                s.sheet(.cloth, v(a.x, y + a.y, 0.022), v(b.x, y + b.y, 0.022), v(c.x, y + c.y, -depth), v(d.x, y + d.y, -depth))
                s.sheet(.silver, v(a.x, y + a.y, 0.018) * v(0.985, 1, 1), v(b.x, y + b.y, 0.018) * v(0.985, 1, 1), v(c.x * 0.985, y + c.y * 0.985, -depth), v(d.x * 0.985, y + d.y * 0.985, -depth))
            }
        }
        part("baffle", out: v(0, 0, -0.95), anchor: v(-half.x * 0.3, y + half.y * 0.3, -depth * 0.62)) { s in s.slab(.white, (0 ..< sides).map { rim($0) * 0.68 }, thick: 0.002, at: v(0, y, -depth * 0.62)) }
        part("front", out: v(0, 0, -0.95), anchor: v(-half.x * 0.5, y - half.y * 0.5, -depth)) { s in s.slab(.glow, (0 ..< sides).map { rim($0) * 0.99 }, thick: 0.002, at: v(0, y, -depth - 0.002)) }
        part("grid", out: v(0, 0, -1.15), anchor: v(half.x * 0.7, y + half.y * 0.5, -depth - 0.05)) { s in
            let n = 9, z = -depth - 0.045
            for i in 0 ... n {
                let t = Float(i) / Float(n) * 2 - 1
                func reach(_ t: Float) -> Float { sides == 4 ? 1 : min(1, 1.36 - abs(t) * 1.0) * 0.93 }
                s.block(.cloth, v(half.x * t * 0.97, y, z), v(0.0016, half.y * 2 * reach(t), 0.05), round: 0.0004)
                s.block(.cloth, v(0, y + half.y * t * 0.97, z), v(half.x * 2 * reach(t), 0.0016, 0.05), round: 0.0004)
            }
        }
        action("tilt", ["lamp", "ring", "rods", "skin", "baffle", "front", "grid"], at: v(0, y, 0), axis: v(1, 0, 0), angle: 1.1, rest: 0.5)
    }

    private mutating func tubes(_ model: String) {
        let long: Float = model == "short" ? 0.6 : 1.2, y: Float = 0.78
        stand(y - 0.12, foot: 0.36)
        if model == "bank" {
            part("housing", out: v(0, 0, 0.16), anchor: v(0.3, y + 0.14, 0.05)) { s in s.block(.black, v(0, y, 0.045), v(long + 0.08, 0.34, 0.012), round: 0.004); for q in [Float(-1), 1] { s.block(.black, v((long / 2 + 0.035) * q, y, 0.015), v(0.02, 0.34, 0.07), round: 0.004) } }
            part("reflector", out: v(0, 0, 0.08), anchor: v(-0.3, y + 0.12, 0.03)) { s in s.block(.silver, v(0, y, 0.034), v(long + 0.04, 0.32, 0.003), round: 0.001) }
            part("tube", out: v(0, 0, -0.1), anchor: v(0.2, y, 0.01)) { s in for i in 0 ..< 4 { let h = y - 0.117 + 0.078 * Float(i); s.bar(.glow, v(-long / 2, h, 0.006), v(long / 2, h, 0.006), 0.017); for q in [Float(-1), 1] { s.bar(.steel, v((long / 2 - 0.012) * q, h, 0.006), v((long / 2 + 0.022) * q, h, 0.006), 0.0178) } } }
            part("doors", out: v(0, 0, -0.26), anchor: v(-0.3, y + 0.24, -0.06)) { s in for q in [Float(-1), 1] { s.at(v(0, y + 0.172 * q, -0.018), turned: 0.9 * q, about: v(1, 0, 0)) { $0.block(.black, v(0, 0, -0.075), v(long + 0.06, 0.004, 0.15), round: 0.0015) } } }
        } else {
            part("tube", out: v(0, 0, -0.08), anchor: v(long * 0.2, y, 0)) { s in s.bar(.glow, v(-long / 2 + 0.05, y, -0.004), v(long / 2 - 0.05, y, -0.004), 0.0185) }
            part("spine", out: v(0, 0, 0.09), anchor: v(-long * 0.2, y, 0.018)) { s in s.block(.grey, v(0, y, 0.014), v(long - 0.08, 0.034, 0.016), round: 0.004); s.block(.readout, v(-long * 0.36, y, 0.0225), v(0.05, 0.016, 0.002), round: 0.0005) }
            part("caps", out: v(0, 0.09, 0), anchor: v(long / 2 - 0.02, y + 0.02, 0)) { s in for q in [Float(-1), 1] { s.bar(.black, v((long / 2 - 0.055) * q, y, 0), v(long / 2 * q, y, 0), 0.0235); s.knob(.steel, v(long / 2 * q, y, 0), axis: v(q, 0, 0), 0.007, 0.012) } }
        }
        part("clip", out: v(0, -0.09, 0.08), anchor: v(0.02, y - 0.05, 0.03)) { s in s.block(.black, v(0, y - 0.012, 0.03), v(0.05, 0.062, 0.022), round: 0.006); s.bar(.black, v(0, y - 0.04, 0.03), v(0, y - 0.12, 0), 0.01); s.knob(.red, v(0.012, y - 0.08, 0.02), axis: v(1, 0, 0), 0.012, 0.018) }
    }

    private mutating func power(_ model: String) {
        if model == "generator" {
            part("frame", out: v(0, 0.3, 0), anchor: v(0.3, 0.55, 0.2)) { s in for z in [Float(-0.21), 0.21] { s.pipe(.black, [v(-0.33, 0.06, z), v(-0.33, 0.52, z), v(-0.29, 0.56, z), v(0.29, 0.56, z), v(0.33, 0.52, z), v(0.33, 0.06, z)], 0.0135, isSmooth: false) }; for x in [Float(-0.29), 0.29] { s.bar(.black, v(x, 0.56, -0.21), v(x, 0.56, 0.21), 0.0135) } }
            part("engine", out: .zero, anchor: v(-0.18, 0.3, 0.17)) { s in s.block(.grey, v(-0.13, 0.25, 0), v(0.3, 0.3, 0.32), round: 0.02); s.vents(v(-0.13, 0.25, 0.16), along: v(0, 1, 0), across: v(1, 0, 0), count: 11, length: 0.2, gap: 0.022); s.turned(.black, from: v(-0.28, 0.25, 0), along: v(-1, 0, 0), [(0, 0), (0, 0.1), (0.03, 0.1), (0.04, 0.06), (0.04, 0)], sides: 30) }
            part("tank", out: v(0, 0.2, 0), anchor: v(0.05, 0.47, 0.12)) { s in s.block(.red, v(0, 0.46, 0), v(0.5, 0.11, 0.34), round: 0.03); s.knob(.black, v(-0.1, 0.515, 0), axis: v(0, 1, 0), 0.034, 0.025) }
            part("alternator", out: v(0.24, 0, 0), anchor: v(0.2, 0.28, 0.1)) { s in s.bar(.metal, v(0.03, 0.23, 0), v(0.3, 0.23, 0), 0.115, sides: 30); for i in 0 ..< 6 { s.ring(.grey, v(0.08 + 0.035 * Float(i), 0.23, 0), axis: v(1, 0, 0), 0.116, 0.004) } }
            part("sockets", out: v(0.12, 0, 0.2), anchor: v(0.18, 0.38, 0.2)) { s in s.block(.black, v(0.17, 0.33, 0.185), v(0.24, 0.17, 0.03), round: 0.006); for i in 0 ..< 3 { s.turned(.blue, from: v(0.1 + 0.07 * Float(i), 0.3, 0.2), along: v(0, 0, 1), [(0, 0.012), (0, 0.026), (0.014, 0.026), (0.014, 0.018), (0.003, 0.016)], sides: 22) }; for i in 0 ..< 4 { s.block(.white, v(0.085 + 0.045 * Float(i), 0.375, 0.202), v(0.018, 0.026, 0.01), round: 0.002) } }
            part("wheels", out: v(0, -0.18, 0), anchor: v(0.24, 0.07, 0.24)) { s in for z in [Float(-0.25), 0.25] { s.bar(.rubber, v(0.24, 0.085, z - 0.022), v(0.24, 0.085, z + 0.022), 0.085, sides: 30); s.bar(.steel, v(0.24, 0.085, z - 0.025), v(0.24, 0.085, z + 0.025), 0.04, sides: 24) }; s.bar(.steel, v(0.24, 0.085, -0.25), v(0.24, 0.085, 0.25), 0.01); for z in [Float(-0.15), 0.15] { s.bar(.black, v(-0.25, 0, z), v(-0.25, 0.09, z), 0.018) } }
        } else {
            part("feed", out: v(-0.3, 0, 0.05), anchor: v(-0.36, 0.08, 0.1)) { s in s.pipe(.rubber, [v(-0.17, 0.12, 0.02), v(-0.3, 0.09, 0.04), v(-0.42, 0.02, 0.12), v(-0.36, 0.018, 0.26), v(-0.2, 0.018, 0.27), v(-0.14, 0.018, 0.4)], 0.014); s.bar(.red, v(-0.24, 0.108, 0.026), v(-0.15, 0.125, 0.02), 0.03, sides: 24) }
            part("case", out: .zero, anchor: v(0.12, 0.26, 0)) { s in s.block(.rubber, v(0, 0.14, 0), v(0.32, 0.26, 0.2), round: 0.02); s.pipe(.black, [v(-0.1, 0.27, 0), v(-0.09, 0.33, 0), v(0.09, 0.33, 0), v(0.1, 0.27, 0)], 0.012) }
            part("breakers", out: v(0, 0.17, 0.12), anchor: v(-0.05, 0.22, 0.105)) { s in s.block(.grey, v(0, 0.215, 0.1), v(0.26, 0.06, 0.012)); for i in 0 ..< 8 { s.block(i == 0 ? .red : .black, v(-0.108 + 0.031 * Float(i), 0.215, 0.11), v(0.016, 0.03, 0.014), round: 0.003) } }
            part("sockets", out: v(0, -0.02, 0.18), anchor: v(0.06, 0.1, 0.12)) { s in for i in 0 ..< 6 { let c = v(-0.09 + 0.09 * Float(i % 3), 0.145 - 0.075 * Float(i / 3), 0.098); s.turned(.blue, from: c, along: v(0, 0, 1), [(0, 0.014), (0, 0.03), (0.018, 0.03), (0.018, 0.021), (0.004, 0.019)], sides: 24) } }
            part("tails", out: v(0.3, 0, 0.12), anchor: v(0.3, 0.03, 0.3)) { s in for i in 0 ..< 2 { let x = Float(i) * 0.09; s.pipe(.rubber, [v(x, 0.07 + 0.075 * Float(1 - i), 0.13), v(x + 0.04, 0.05, 0.2), v(x + 0.16, 0.012, 0.24), v(x + 0.24, 0.012, 0.36)], 0.007); s.bar(.blue, v(x, 0.07 + 0.075 * Float(1 - i), 0.1), v(x, 0.07 + 0.075 * Float(1 - i), 0.155), 0.02) } }
        }
    }
}

extension Sculpt {
    /// Four leaves round the front of a lamp.
    mutating func barnDoors(y: Float, z: Float, r: Float) {
        turned(.black, from: v(0, y, z + 0.004), along: v(0, 0, -1), [(0, r * 0.95), (0, r * 1.06), (0.012, r * 1.06), (0.012, r * 0.95)], sides: 40)
        for k in 0 ..< 4 {
            let isWide = k % 2 == 0, a = Float(k) * .pi / 2, deep = r * (isWide ? 1.3 : 1.05), inner = r * (isWide ? 0.92 : 0.62), outer = r * (isWide ? 1.25 : 0.62)
            at(v(0, y, z - 0.008), turned: a, about: v(0, 0, 1)) { s in
                s.at(v(0, r * 1.02, 0), turned: 0.66, about: v(1, 0, 0)) { leaf in
                    leaf.slab(.black, [SIMD2(-inner, 0), SIMD2(inner, 0), SIMD2(outer, deep), SIMD2(-outer, deep)], thick: 0.0022, right: v(1, 0, 0), up: v(0, 0, -1))
                    leaf.bar(.steel, v(-inner * 0.7, 0, 0), v(inner * 0.7, 0, 0), 0.0035, sides: 8)
                }
            }
        }
    }
}
