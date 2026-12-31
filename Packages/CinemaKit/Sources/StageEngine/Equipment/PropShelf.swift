import Foundation
import simd

// Small things that lie about on a set: what belongs into the picture, and what somebody has forgotten there.

extension EquipmentModel {
    static let propShelf: [(item: String, models: [String])] = [
        ("prop", [
            "cup", "mug", "tin", "bottle", "canteen", "book", "letter", "hat", "phone", "clock", "radio", "reel", "photo", "news", "torch", "candle", "script", "mobile", "tray", "cable", "taped", "umbrella", "vase",
            "strand", "crumb", "lint", "mole", "puff", "tissue", "comb", "roller",
        ]),
        ("table", ["folding"]),
    ]
}

extension Bench {
    mutating func prop(_ item: String, _ model: String) -> Bool {
        switch item {
        case "table": foldingTable()
        case "prop": thing(model)
        default: return false
        }
        return true
    }

    private mutating func thing(_ model: String) {
        switch model {
        case "mug", "tin": mug(isTin: model == "tin")
        case "bottle": bottle()
        case "canteen": canteen()
        case "book": book()
        case "letter": letter()
        case "hat": hat()
        case "phone": telephone()
        case "clock": alarmClock()
        case "radio": radio()
        case "reel": reel()
        case "photo": photo()
        case "news": newspaper()
        case "torch": torch()
        case "candle": candle()
        case "script": pages()
        case "mobile": mobile()
        case "tray": tray()
        case "cable": cable(isTaped: false)
        case "taped": cable(isTaped: true)
        case "umbrella": umbrella()
        case "vase": vase()
        case "strand", "crumb", "lint", "mole": onSkin(model)
        case "puff", "tissue", "comb", "roller": fromTheCase(model)
        default: part("cup", out: .zero, anchor: v(0, 0.1, 0)) { $0.paperCup() }
        }
    }

    // MARK: To drink from

    private mutating func mug(isTin: Bool) {
        let outside: Sculpt.Finish = isTin ? .steel : .blue, inside: Sculpt.Finish = isTin ? .steel : .white
        part("mug", out: .zero, anchor: v(0, 0.08, 0)) { s in
            s.turned(outside, from: .zero, along: v(0, 1, 0), [(0, 0), (0, 0.034), (0.006, 0.0395), (0.088, 0.0415), (0.092, 0.0405)], sides: 32)
            s.turned(inside, from: .zero, along: v(0, 1, 0), [(0.092, 0.0405), (0.09, 0.038), (0.05, 0.037)], sides: 32)
            s.turned(.black, from: .zero, along: v(0, 1, 0), [(0.07, 0.0373), (0.07, 0)], sides: 32)
            s.pipe(outside, [v(0.039, 0.076, 0), v(0.06, 0.079, 0), v(0.072, 0.06, 0), v(0.069, 0.034, 0), v(0.05, 0.02, 0), v(0.038, 0.022, 0)], 0.0055, sides: 12)
        }
    }

    private mutating func bottle() {
        part("bottle", out: .zero, anchor: v(0, 0.24, 0)) { s in
            s.turned(.green, from: .zero, along: v(0, 1, 0), [(0, 0), (0, 0.034), (0.006, 0.0375), (0.19, 0.0375), (0.215, 0.031), (0.24, 0.0155), (0.29, 0.0135), (0.292, 0.0155), (0.303, 0.0155), (0.303, 0)], sides: 30)
            s.turned(.white, from: v(0, 0.06, 0), along: v(0, 1, 0), [(0, 0.0372), (0, 0.0381), (0.095, 0.0381), (0.095, 0.0372)], sides: 30)
            s.turned(.red, from: v(0, 0.1, 0), along: v(0, 1, 0), [(0, 0.038), (0, 0.0384), (0.016, 0.0384), (0.016, 0.038)], sides: 30)
        }
    }

    private mutating func canteen() {
        part("canteen", out: .zero, anchor: v(0, 0.2, 0)) { s in
            s.turned(.green, from: v(0, 0.105, -0.035), along: v(0, 0, 1), [(0, 0), (0, 0.075), (0.008, 0.094), (0.026, 0.104), (0.044, 0.104), (0.062, 0.094), (0.07, 0.075), (0.07, 0)], sides: 36)
            s.turned(.steel, from: v(0, 0.2, 0), along: v(0, 1, 0), [(0, 0.018), (0.02, 0.018)], sides: 20)
            s.turned(.black, from: v(0, 0.22, 0), along: v(0, 1, 0), [(0, 0), (0, 0.021), (0.022, 0.021), (0.026, 0.017), (0.026, 0)], sides: 20)
            s.pipe(.wood, [v(-0.1, 0.13, 0), v(-0.13, 0.19, 0.005), v(-0.07, 0.27, 0.01), v(0.03, 0.29, 0), v(0.12, 0.22, -0.01), v(0.1, 0.13, 0)], 0.006, sides: 8)
        }
    }

    private mutating func tray() {
        part("tray", out: .zero, anchor: v(0, 0.02, 0.12)) { s in
            s.block(.wood, v(0, 0.008, 0), v(0.36, 0.012, 0.2), round: 0.005)
            for q in [Float(-1), 1] {
                s.block(.wood, v(0.177 * q, 0.02, 0), v(0.01, 0.03, 0.2), round: 0.003)
                s.block(.wood, v(0, 0.02, 0.097 * q), v(0.36, 0.03, 0.01), round: 0.003)
            }
        }
        // Three cups, each with a band of its own, so that nobody has to lift a lid.
        for (i, band) in [Sculpt.Finish.black, .wood, .yellow].enumerated() { part("cup.\(i + 1)", out: v(0, 0.1, 0)) { s in s.at(v(-0.11 + 0.11 * Float(i), 0.014, 0)) { $0.paperCup(band: band) } } }
    }

    // MARK: From the make-up case

    /// What a lens finds on somebody from near by. It lies in the plane of the skin, which is towards +z.
    private mutating func onSkin(_ model: String) {
        part(model, out: .zero, anchor: .zero) { s in
            switch model {
            // Five hairs that hang together, and spread out below.
            case "strand":
                for i in 0 ..< 5 {
                    let q = Float(i) - 2
                    s.pipe(.black, [v(q * 0.0004, 0.004, -0.006), v(q * 0.0007 + 0.001, -0.02, 0.005), v(q * 0.0014 + 0.004, -0.05, 0.008), v(q * 0.0026 + 0.003, -0.078 - abs(q) * 0.004, 0.004)], 0.00042, sides: 5)
                }
            case "crumb":
                for (x, y, r) in [(Float(0), Float(0), Float(0.0024)), (0.0055, -0.0035, 0.0016), (-0.0035, -0.0065, 0.0019), (0.003, 0.0045, 0.0011)] { s.ball(.wood, v(x, y, 0.0004), r, squash: v(1, 0.8, 0.8)) }
            case "lint":
                for i in 0 ..< 7 {
                    let a = Float(i) * 0.9, r = 0.008 + 0.0035 * sin(Float(i) * 2.3)
                    s.pipe(.white, [v(-cos(a) * r, 0.0015, -sin(a) * r), v(sin(a) * 0.003, 0.0065, cos(a) * 0.002), v(cos(a + 0.5) * r, 0.002, sin(a + 0.5) * r)], 0.0006, sides: 5)
                }
            default: s.ball(.wood, v(0, 0, 0), 0.0021, squash: v(1, 1, 0.55))
            }
        }
    }

    /// What helps against it.
    private mutating func fromTheCase(_ model: String) {
        part(model, out: .zero, anchor: .zero) { s in
            switch model {
            case "puff":
                s.turned(.white, from: .zero, along: v(0, 0, 1), [(0, 0), (0, 0.03), (0.006, 0.034), (0.014, 0.033), (0.018, 0.028), (0.018, 0)], sides: 30)
                s.block(.red, v(0, 0, 0.019), v(0.062, 0.012, 0.0015), round: 0.0005)
            case "tissue":
                s.at(v(0, 0, 0.004), turned: 0.3, about: v(0, 0, 1)) { $0.block(.white, .zero, v(0.075, 0.09, 0.0015), round: 0.0006) }
                s.at(v(0.004, 0.006, 0.009), turned: -0.25, about: v(0, 0, 1)) { $0.block(.white, .zero, v(0.07, 0.08, 0.0015), round: 0.0006) }
            case "comb":
                s.block(.black, v(0, 0.024, 0.004), v(0.13, 0.012, 0.0035), round: 0.0015)
                for i in 0 ..< 26 { s.block(.black, v(-0.0625 + 0.005 * Float(i), 0.008, 0.004), v(0.0018, 0.024, 0.0022), round: 0.0006) }
            default:
                s.turned(.white, from: v(-0.05, 0, 0.024), along: v(1, 0, 0), [(0, 0), (0, 0.022), (0.1, 0.022), (0.1, 0)], sides: 28)
                s.pipe(.steel, [v(0.052, 0, 0.024), v(0.066, 0, 0.024), v(0.068, 0, 0.05), v(0, 0, 0.066)], 0.0025, sides: 8)
                s.turned(.red, from: v(0, 0, 0.064), along: v(0, 0, 1), [(0, 0), (0, 0.011), (0.09, 0.013), (0.095, 0.01), (0.095, 0)], sides: 18)
            }
        }
    }

    // MARK: Paper

    private mutating func book() {
        part("book", out: .zero, anchor: v(0, 0.034, 0)) { s in
            s.block(.red, v(0, 0.003, 0), v(0.152, 0.004, 0.218), round: 0.0015)
            s.block(.red, v(0, 0.033, 0), v(0.152, 0.004, 0.218), round: 0.0015)
            s.block(.red, v(-0.075, 0.018, 0), v(0.005, 0.034, 0.218), round: 0.0015)
            s.block(.white, v(0.001, 0.018, 0), v(0.144, 0.027, 0.208), round: 0.0005)
            for z in [Float(-0.072), 0.072] { s.block(.brass, v(-0.0778, 0.018, z), v(0.001, 0.033, 0.006), round: 0.0002) }
            s.block(.brass, v(0.004, 0.0353, 0), v(0.082, 0.0006, 0.004), round: 0.0002)
        }
    }

    private mutating func letter() {
        part("letter", out: .zero, anchor: v(0, 0.006, 0)) { s in
            s.at(v(0.03, 0.001, -0.02), turned: 0.35) { $0.block(.white, .zero, v(0.21, 0.0016, 0.148), round: 0.0004) }
            s.block(.white, v(0, 0.0036, 0), v(0.22, 0.0028, 0.11), round: 0.0006)
            for q in [Float(-1), 1] { s.at(v(0.054 * q, 0.0054, -0.022), turned: 0.44 * q) { $0.block(.silver, .zero, v(0.122, 0.0005, 0.0012), round: 0.0002) } }
            s.turned(.red, from: v(0, 0.005, 0.005), along: v(0, 1, 0), [(0, 0.012), (0.0022, 0.0105), (0.0022, 0)], sides: 20)
        }
    }

    private mutating func newspaper() {
        part("news", out: .zero, anchor: v(0, 0.014, 0)) { s in
            s.block(.white, v(0, 0.006, 0), v(0.29, 0.011, 0.2), round: 0.004)
            s.block(.black, v(0, 0.0118, -0.072), v(0.25, 0.0006, 0.026), round: 0.0002)
            s.block(.grey, v(-0.072, 0.0118, 0.012), v(0.105, 0.0006, 0.1), round: 0.0002)
            for i in 0 ..< 9 { s.block(.grey, v(0.062, 0.0118, -0.036 + 0.0135 * Float(i)), v(0.125, 0.0005, 0.0045), round: 0.0002) }
        }
    }

    private mutating func pages() {
        part("pages", out: .zero, anchor: v(0, 0.016, 0)) { s in
            s.block(.white, v(0, 0.006, 0), v(0.21, 0.011, 0.297), round: 0.0008)
            for i in 0 ..< 13 {
                // Names in the middle, words below them.
                let isName = i % 4 == 0
                s.block(.grey, v(isName ? 0.004 : 0, 0.0118, -0.09 + 0.0165 * Float(i)), v(isName ? 0.045 : 0.125, 0.0005, 0.004), round: 0.0002)
            }
            for z in [Float(-0.105), 0.105] { s.turned(.brass, from: v(-0.093, 0.011, z), along: v(0, 1, 0), [(0, 0.0045), (0.0018, 0.004), (0.0018, 0)], sides: 14) }
        }
    }

    private mutating func photo() {
        part("photo", out: .zero, anchor: v(0, 0.12, 0.02)) { s in
            s.at(v(0, 0.088, 0), turned: -0.22, about: v(1, 0, 0)) { f in
                f.block(.white, v(0, 0, 0.001), v(0.116, 0.156, 0.006), round: 0.001)
                f.block(.grey, v(0, 0.012, 0.0045), v(0.084, 0.1, 0.001), round: 0.0002)
                f.turned(.wood, from: v(0, 0.03, 0.005), along: v(0, 0, 1), [(0, 0.017), (0.0006, 0.017), (0.0006, 0)], sides: 24)
                f.block(.wood, v(0, -0.018, 0.0052), v(0.058, 0.038, 0.0008), round: 0.0002)
                for q in [Float(-1), 1] {
                    f.block(.brass, v(0.063 * q, 0, 0.003), v(0.012, 0.176, 0.014), round: 0.004)
                    f.block(.brass, v(0, 0.083 * q, 0.003), v(0.138, 0.012, 0.014), round: 0.004)
                }
            }
            s.bar(.black, v(0, 0.13, -0.03), v(0, 0.002, -0.07), 0.003)
        }
    }

    // MARK: What people carry

    private mutating func hat() {
        part("hat", out: .zero, anchor: v(0, 0.12, 0)) { s in
            // The brim goes up a little at its sides, and the crown is pinched from the front.
            s.turned(.grey, from: .zero, along: v(0, 1, 0), [(0.004, 0.08), (0.001, 0.12), (0.008, 0.152), (0.012, 0.152), (0.006, 0.12), (0.008, 0.09)], sides: 44)
            s.turned(.grey, from: .zero, along: v(0, 1, 0), [(0.006, 0.092), (0.05, 0.087), (0.095, 0.078), (0.116, 0.062), (0.118, 0.045), (0.106, 0.022), (0.102, 0)], sides: 44)
            s.turned(.black, from: .zero, along: v(0, 1, 0), [(0.008, 0.0905), (0.008, 0.0932), (0.036, 0.0905), (0.036, 0.088)], sides: 44)
        }
    }

    private mutating func umbrella() {
        part("umbrella", out: .zero, anchor: v(0, 0.05, 0)) { s in
            s.turned(.black, from: v(-0.36, 0.034, 0), along: v(1, 0, 0), [(0, 0.004), (0.02, 0.01), (0.2, 0.024), (0.5, 0.032), (0.58, 0.026), (0.6, 0.01)], sides: 12)
            s.bar(.steel, v(-0.44, 0.034, 0), v(-0.35, 0.034, 0), 0.0035)
            s.pipe(.wood, [v(0.23, 0.034, 0), v(0.36, 0.034, 0), v(0.41, 0.034, 0.02), v(0.415, 0.034, 0.06), v(0.38, 0.034, 0.075)], 0.009, sides: 12)
        }
    }

    private mutating func torch() {
        part("torch", out: .zero, anchor: v(0, 0.04, 0)) { s in
            s.turned(.steel, from: v(-0.1, 0.024, 0), along: v(1, 0, 0), [(0, 0), (0, 0.014), (0.004, 0.016), (0.13, 0.016), (0.155, 0.024), (0.19, 0.024), (0.19, 0.021), (0.184, 0.0205), (0.184, 0)], sides: 24)
            s.block(.red, v(-0.01, 0.041, 0), v(0.02, 0.005, 0.009), round: 0.002)
        }
    }

    private mutating func mobile() {
        part("mobile", out: .zero, anchor: v(0, 0.014, 0)) { s in
            s.block(.black, v(0, 0.0045, 0), v(0.076, 0.008, 0.156), round: 0.0035)
            s.block(.glow, v(0, 0.0088, 0), v(0.068, 0.0008, 0.146), round: 0.0003)
        }
    }

    // MARK: What stands about in a room

    private mutating func telephone() {
        part("phone", out: .zero, anchor: v(0, 0.13, 0)) { s in
            s.block(.black, v(0, 0.018, 0), v(0.2, 0.034, 0.185), round: 0.012)
            s.at(v(0, 0.045, 0.01), turned: 0.42, about: v(1, 0, 0)) { f in
                f.block(.black, v(0, 0, 0), v(0.17, 0.05, 0.13), round: 0.018)
                f.turned(.white, from: v(0, 0.025, 0.01), along: v(0, 1, 0), [(0, 0.047), (0.002, 0.047), (0.002, 0)], sides: 32)
                f.ring(.steel, v(0, 0.0275, 0.01), axis: v(0, 1, 0), 0.043, 0.004, sides: 32)
                for i in 0 ..< 10 { let a = Float(i) / 12 * 2 * .pi + 0.8; f.turned(.black, from: v(cos(a) * 0.031, 0.0272, 0.01 + sin(a) * 0.031), along: v(0, 1, 0), [(0, 0.0058), (0.0008, 0.0058), (0.0008, 0)], sides: 12) }
                f.turned(.red, from: v(0, 0.0272, 0.01), along: v(0, 1, 0), [(0, 0.016), (0.0008, 0.016), (0.0008, 0)], sides: 20)
            }
            for q in [Float(-1), 1] { s.block(.black, v(0.062 * q, 0.086, -0.045), v(0.02, 0.04, 0.034), round: 0.006) }
            s.pipe(.black, [v(-0.1, 0.116, -0.045), v(-0.05, 0.13, -0.045), v(0.05, 0.13, -0.045), v(0.1, 0.116, -0.045)], 0.0125, sides: 14)
            for q in [Float(-1), 1] { s.turned(.black, from: v(0.1 * q, 0.126, -0.045), along: v(0, -1, 0), [(0, 0), (0, 0.021), (0.018, 0.029), (0.03, 0.03), (0.03, 0)], sides: 24) }
        }
    }

    private mutating func alarmClock() {
        let middle = v(0, 0.075, 0)
        part("case", out: .zero, anchor: v(0, 0.13, 0)) { s in
            s.turned(.red, from: middle + v(0, 0, -0.025), along: v(0, 0, 1), [(0, 0), (0, 0.05), (0.006, 0.056), (0.046, 0.056), (0.05, 0.052), (0.05, 0.047)], sides: 36)
            s.turned(.white, from: middle + v(0, 0, 0.02), along: v(0, 0, 1), [(0, 0.05), (0.0005, 0.049), (0.0005, 0)], sides: 36)
            for i in 0 ..< 12 { let a = Float(i) / 12 * 2 * .pi, d = v(sin(a), cos(a), 0); s.at(middle + d * 0.041 + v(0, 0, 0.021), turned: -a, about: v(0, 0, 1)) { $0.block(.black, .zero, v(0.0026, i % 3 == 0 ? 0.011 : 0.006, 0.0006), round: 0.0002) } }
            for q in [Float(-1), 1] {
                s.turned(.brass, from: middle + v(0.034 * q, 0.053, 0), along: v(0.45 * q, 1, 0), [(0, 0.004), (0.006, 0.02), (0.014, 0.018), (0.022, 0.008), (0.023, 0)], sides: 22)
                s.bar(.brass, middle + v(0.03 * q, -0.045, 0), middle + v(0.045 * q, -0.074, 0), 0.0045)
            }
        }
        // Turned by whoever has to know what time it was: noon when they are at rest.
        part("hour", out: .zero, anchor: middle) { s in s.block(.black, middle + v(0, 0.012, 0.0222), v(0.0045, 0.028, 0.0008), round: 0.0003) }
        part("minute", out: .zero, anchor: middle) { s in s.block(.black, middle + v(0, 0.018, 0.0234), v(0.003, 0.04, 0.0008), round: 0.0003) }
        action("hour", ["hour"], at: middle, axis: v(0, 0, 1), angle: -2 * .pi)
        action("minute", ["minute"], at: middle, axis: v(0, 0, 1), angle: -2 * .pi)
    }

    private mutating func radio() {
        part("radio", out: .zero, anchor: v(0, 0.16, 0)) { s in
            s.block(.red, v(0, 0.076, 0), v(0.24, 0.15, 0.068), round: 0.012)
            s.block(.silver, v(-0.045, 0.068, 0.0345), v(0.125, 0.11, 0.003), round: 0.002)
            for i in 0 ..< 9 { s.block(.black, v(-0.045, 0.024 + 0.011 * Float(i), 0.0362), v(0.112, 0.0045, 0.0008), round: 0.0002) }
            s.block(.white, v(0.066, 0.106, 0.0345), v(0.078, 0.034, 0.003), round: 0.001)
            s.block(.red, v(0.055, 0.106, 0.0366), v(0.002, 0.03, 0.001), round: 0.0002)
            for y in [Float(0.034), 0.068] { s.turned(.black, from: v(0.07, y, 0.034), along: v(0, 0, 1), [(0, 0.0125), (0.012, 0.0115), (0.012, 0)], sides: 24) }
            s.pipe(.black, [v(-0.09, 0.15, 0), v(-0.085, 0.178, 0), v(0.085, 0.178, 0), v(0.09, 0.15, 0)], 0.0055, sides: 10)
            s.bar(.steel, v(0.1, 0.15, -0.022), v(0.2, 0.42, -0.022), 0.0022)
        }
    }

    private mutating func reel() {
        part("can", out: .zero, anchor: v(0, 0.04, 0.1)) { s in
            s.turned(.silver, from: .zero, along: v(0, 1, 0), [(0, 0), (0, 0.182), (0.002, 0.185), (0.02, 0.185), (0.02, 0.188), (0.036, 0.188), (0.039, 0.183), (0.036, 0.165), (0.0365, 0)], sides: 52)
            s.block(.white, v(0, 0.0372, 0.05), v(0.16, 0.0008, 0.06), round: 0.0002)
            s.block(.red, v(0, 0.0378, 0.036), v(0.13, 0.0006, 0.009), round: 0.0002)
            for i in 0 ..< 2 { s.block(.black, v(-0.02, 0.0378, 0.052 + 0.013 * Float(i)), v(0.09, 0.0006, 0.0035), round: 0.0002) }
        }
    }

    private mutating func candle() {
        part("candle", out: .zero, anchor: v(0, 0.16, 0)) { s in
            s.turned(.brass, from: .zero, along: v(0, 1, 0), [(0, 0), (0, 0.052), (0.004, 0.056), (0.01, 0.054), (0.006, 0.03), (0.02, 0.018), (0.034, 0.019), (0.034, 0)], sides: 30)
            s.ring(.brass, v(0.066, 0.012, 0), axis: v(0, 0, 1), 0.013, 0.003, sides: 20)
            s.turned(.white, from: v(0, 0.03, 0), along: v(0, 1, 0), [(0, 0.0125), (0.112, 0.012), (0.116, 0.009), (0.113, 0)], sides: 20)
            s.bar(.black, v(0, 0.142, 0), v(0.001, 0.154, 0), 0.0009)
        }
        part("flame", out: .zero, anchor: v(0, 0.17, 0)) { s in s.turned(.glow, from: v(0.001, 0.15, 0), along: v(0, 1, 0), [(0, 0.001), (0.006, 0.0055), (0.014, 0.0048), (0.03, 0.0005)], sides: 14) }
    }

    private mutating func vase() {
        part("vase", out: .zero, anchor: v(0, 0.2, 0)) { s in
            s.turned(.blue, from: .zero, along: v(0, 1, 0), [(0, 0), (0, 0.032), (0.02, 0.046), (0.075, 0.058), (0.125, 0.044), (0.165, 0.023), (0.2, 0.025), (0.21, 0.031)], sides: 34)
            for i in 0 ..< 5 {
                let a = Float(i) / 5 * 2 * .pi, d = v(cos(a), 0, sin(a)), top = v(0, 0.33 + 0.03 * Float(i % 2), 0) + d * (0.045 + 0.015 * Float(i % 3))
                s.pipe(.green, [v(0, 0.12, 0), v(0, 0.22, 0) + d * 0.012, top], 0.0022, sides: 8)
                s.turned(i % 2 == 0 ? .yellow : .red, from: top, along: d * 0.5 + v(0, 1, 0), [(-0.006, 0.004), (0, 0.016), (0.012, 0.021), (0.022, 0.014), (0.024, 0)], sides: 16)
            }
        }
    }

    // MARK: Floors and tables

    private mutating func cable(isTaped: Bool) {
        let way: [SIMD3<Float>] = [v(-1.25, 0.011, -0.24), v(-0.85, 0.011, 0.02), v(-0.45, isTaped ? 0.011 : 0.03, 0.14), v(-0.05, 0.011, -0.02), v(0.35, isTaped ? 0.011 : 0.036, -0.16), v(0.8, 0.011, 0.04), v(1.25, 0.011, 0.22)]
        part("cable", out: .zero, anchor: v(0, 0.05, 0)) { s in s.pipe(.orange, way, 0.0105, sides: 10) }
        guard isTaped else { return }
        part("tape", out: .zero, anchor: v(0, 0.05, 0)) { s in
            for (at, turn) in [(way[1], Float(0.4)), (way[3], -0.35), (way[5], 0.35)] {
                s.at(SIMD3(at.x, 0.0205, at.z), turned: turn) { $0.block(.silver, .zero, v(0.07, 0.0025, 0.3), round: 0.001) }
            }
        }
    }

    private mutating func foldingTable() {
        part("top", out: .zero, anchor: v(0.3, 0.74, 0.2)) { s in
            s.block(.grey, v(0, 0.725, 0), v(0.9, 0.026, 0.56), round: 0.008)
            s.block(.silver, v(0, 0.725, 0), v(0.908, 0.012, 0.568), round: 0.004)
        }
        part("legs", out: .zero, anchor: v(0.36, 0.4, 0.2)) { s in
            for x in [Float(-0.36), 0.36] {
                for z in [Float(-0.22), 0.22] { s.bar(.black, v(x, 0, z * 1.08), v(x, 0.713, z * 0.86), 0.011); s.ball(.rubber, v(x, 0.012, z * 1.08), 0.014) }
                s.bar(.black, v(x, 0.32, -0.215), v(x, 0.32, 0.215), 0.008)
            }
            s.bar(.black, v(-0.36, 0.32, 0), v(0.36, 0.32, 0), 0.008)
        }
    }
}

extension Sculpt {
    /// A cup with a lid, as it comes from the van in front of the studio.
    mutating func paperCup(band: Finish = .wood) {
        turned(.white, from: .zero, along: v(0, 1, 0), [(0.004, 0), (0.004, 0.026), (0, 0.027), (0, 0.0285), (0.1, 0.0385)], sides: 28)
        turned(band, from: v(0, 0.03, 0), along: v(0, 1, 0), [(0, 0.031), (0, 0.0326), (0.044, 0.0369), (0.044, 0.035)], sides: 28)
        turned(.black, from: v(0, 0.098, 0), along: v(0, 1, 0), [(0, 0.038), (0, 0.0412), (0.006, 0.0412), (0.009, 0.0375), (0.018, 0.0355), (0.018, 0.031), (0.013, 0.03), (0.013, 0)], sides: 28)
    }
}
