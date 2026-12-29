import FilmScience
import simd
import StudioCore
import SwiftUI
import Wording

extension Color {
    init(_ rgb: RGB) { self.init(red: min(max(rgb.x, 0), 1), green: min(max(rgb.y, 0), 1), blue: min(max(rgb.z, 0), 1)) }
}

/// Hue round the edge, strength from the middle. The second mark shows the colour it has to live with.
struct ColourWheel: View {
    var title: String
    @Binding var colour: RGB
    var other: RGB?
    /// Smallest brightness offered: a black wall tells nobody anything.
    var darkest = 0.12
    /// How far beside the middle of the mark somebody has taken hold of it.
    @State private var grip = CGSize.zero

    var body: some View {
        let hsv = ColorScience.hsv(colour)
        VStack(spacing: px(8)) {
            wheel(hsv)
            if !Device.canPoint {
                Fader(title: "Hue", value: bind(hsv, \.hue), range: 0 ... 359, label: { numeral($0, digits: 0, unit: "°") })
                Fader(title: "Strength", value: bind(hsv, \.saturation))
            }
            Fader(title: "Brightness", value: bind(hsv, \.value), range: darkest ... 1)
        }
    }

    private struct Parts { var hue: Double, saturation: Double, value: Double }

    private func bind(_ hsv: (hue: Double, saturation: Double, value: Double), _ part: WritableKeyPath<Parts, Double>) -> Binding<Double> {
        Binding(get: { Parts(hue: hsv.hue, saturation: hsv.saturation, value: hsv.value)[keyPath: part] }, set: { v in
            var parts = Parts(hue: hsv.hue, saturation: hsv.saturation, value: hsv.value)
            parts[keyPath: part] = v
            colour = ColorScience.rgb(hue: parts.hue, saturation: parts.saturation, value: max(parts.value, darkest))
        })
    }

    private func wheel(_ hsv: (hue: Double, saturation: Double, value: Double)) -> some View {
        GeometryReader { g in
            let size = min(g.size.width, g.size.height), r = size / 2
            ZStack {
                Circle().fill(AngularGradient(colors: stride(from: 0, through: 360, by: 30).map { Color(ColorScience.rgb(hue: $0, saturation: 1, value: 0.95)) }, center: .center))
                Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: r))
                Circle().fill(.black.opacity(1 - hsv.value)).opacity(0.75)
                if let other { mark(ColorScience.hsv(other), r, isMine: false) }
                mark(hsv, r, isMine: true)
            }
            .frame(width: size, height: size).frame(maxWidth: .infinity, maxHeight: .infinity)
            .handles(handles(hsv, middle: CGPoint(x: g.size.width / 2, y: g.size.height / 2), r))
        }
        .keepsItsSides()
        .aspectRatio(1, contentMode: .fit).frame(maxHeight: px(170))
        .accessibilityElement().accessibilityLabel(title.said)
        .accessibilityValue(say("Hue \(hsv.hue, digits: 0) degrees, strength \(hsv.saturation * 100, digits: 0) percent"))
        .accessibilityAdjustableAction { way in colour = ColorScience.rgb(hue: hsv.hue + (way == .increment ? 15 : -15), saturation: max(hsv.saturation, 0.3), value: hsv.value) }
        .accessibilityIdentifier("wheel.\(title)")
    }

    /// The mark is there to be dragged, and a tap picks a colour. A finger that comes down anywhere else wants to see the rest
    /// of the page.
    private func handles(_ hsv: (hue: Double, saturation: Double, value: Double), middle: CGPoint, _ r: CGFloat) -> Handles {
        let a = hsv.hue * .pi / 180
        let mark = CGPoint(x: middle.x + cos(a) * hsv.saturation * r, y: middle.y + sin(a) * hsv.saturation * r)
        func pick(_ p: CGPoint) {
            let x = p.x - middle.x, y = p.y - middle.y, hue = (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
            colour = ColorScience.rgb(hue: hue, saturation: min(1, hypot(x, y) / r), value: max(hsv.value, darkest))
        }
        func isOnMark(_ p: CGPoint) -> Bool { hypot(p.x - mark.x, p.y - mark.y) < px(26) }
        return Handles(
            holds: { Device.hasMouse || isOnMark($0) }, tap: { if hypot($0.x - middle.x, $0.y - middle.y) < r + px(8) { pick($0); Haptics.click() } },
            begin: { grip = isOnMark($0) ? CGSize(width: mark.x - $0.x, height: mark.y - $0.y) : .zero; Haptics.click() },
            move: { pick(CGPoint(x: $0.x + grip.width, y: $0.y + grip.height)) }
        )
    }

    private func mark(_ hsv: (hue: Double, saturation: Double, value: Double), _ r: CGFloat, isMine: Bool) -> some View {
        let a = hsv.hue * .pi / 180
        return Group {
            if isMine {
                Circle().fill(Color(ColorScience.rgb(hue: hsv.hue, saturation: hsv.saturation, value: hsv.value))).overlay(Circle().stroke(.white, lineWidth: px(3))).frame(width: px(30), height: px(30)).shadow(color: .black.opacity(0.5), radius: px(3))
            } else {
                Image(systemName: "tshirt.fill").font(.symbol(13)).foregroundStyle(.black).padding(px(4)).background(.white.opacity(0.85), in: .circle)
            }
        }
        .offset(x: cos(a) * hsv.saturation * r, y: sin(a) * hsv.saturation * r).allowsHitTesting(false)
    }
}
