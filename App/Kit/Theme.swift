import StudioCore
import SwiftUI

/// The look of the game: end credits on black, a camera monitor on set, and coloured script paper in between.
enum Theme {
    static let black = Color(red: 0.035, green: 0.035, blue: 0.04)
    static let slate = Color(red: 0.10, green: 0.105, blue: 0.115)
    static let line = Color.white.opacity(0.16)
    static let dim = Color.white.opacity(0.62)
    static let record = Color(red: 0.90, green: 0.20, blue: 0.16)
    static let lamp = Color(red: 1.0, green: 0.72, blue: 0.35)
    static let good = Color(red: 0.45, green: 0.86, blue: 0.52)
    static let ink = Color(red: 0.13, green: 0.12, blue: 0.11)

    /// Script revisions are printed on coloured paper, in this order. Each department keeps one colour.
    static func paper(_ department: Department) -> Color {
        let papers: [Color] = [
            Color(red: 0.97, green: 0.96, blue: 0.93), Color(red: 0.76, green: 0.86, blue: 0.93), Color(red: 0.96, green: 0.80, blue: 0.82), Color(red: 0.97, green: 0.92, blue: 0.62),
            Color(red: 0.76, green: 0.89, blue: 0.74), Color(red: 0.94, green: 0.78, blue: 0.42), Color(red: 0.94, green: 0.85, blue: 0.70), Color(red: 0.96, green: 0.70, blue: 0.60), Color(red: 0.86, green: 0.45, blue: 0.48),
        ]
        return papers[(Department.allCases.firstIndex(of: department) ?? 0) % papers.count]
    }
}

extension Font {
    /// Credits and headings.
    static func title(_ size: CGFloat, heavy: Bool = false) -> Font { .custom(heavy ? "Futura-Bold" : "Futura-Medium", size: size, relativeTo: .title) }
    /// Anything a crew would read off equipment.
    static func gear(_ size: CGFloat) -> Font { .custom("DINCondensed-Bold", size: size, relativeTo: .body) }
    static func label(_ size: CGFloat) -> Font { .custom("DINAlternate-Bold", size: size, relativeTo: .body) }
    /// Script pages.
    static func script(_ size: CGFloat, bold: Bool = false) -> Font { .custom(bold ? "CourierNewPS-BoldMT" : "CourierNewPSMT", size: size, relativeTo: .body) }
}

/// Three frames of film: lit ones are earned.
struct Stars: View {
    var count: Int
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: size * 0.3) {
            ForEach(0 ..< 3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star").font(.system(size: size)).foregroundStyle(i < count ? Theme.lamp : .white.opacity(0.3))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(count) of 3 stars")
    }
}

/// The main action on a screen.
struct ActionButton: View {
    var title: String
    var symbol: String?
    var tint = Color.white
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.label(17)).foregroundStyle(Theme.black).padding(.horizontal, 20).frame(minHeight: 46)
            .background(tint, in: .rect(cornerRadius: 5))
        }
        .buttonStyle(Press())
    }
}

struct QuietButton: View {
    var title: String
    var symbol: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.label(16)).foregroundStyle(.white).padding(.horizontal, 15).frame(minHeight: 44)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.line))
            .contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

/// A round control on the monitor.
struct MonitorButton: View {
    var symbol: String
    var label: String
    var isOn = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(isOn ? Theme.black : .white).frame(width: 44, height: 44)
                .background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.black.opacity(0.45)), in: .circle)
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.65 : 1).scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Dark, legible backing for controls that lie over a picture.
struct MonitorPanel: ViewModifier {
    var padding: CGFloat = 12
    func body(content: Content) -> some View {
        content.padding(padding).background(.black.opacity(0.66), in: .rect(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
    }
}

extension View {
    func monitorPanel(_ padding: CGFloat = 12) -> some View { modifier(MonitorPanel(padding: padding)) }
}

/// A script page.
struct Paper<Content: View>: View {
    var colour: Color
    @ViewBuilder var content: Content

    var body: some View {
        content.foregroundStyle(Theme.ink).padding(.horizontal, 26).padding(.vertical, 22)
            .background(colour, in: .rect(cornerRadius: 3))
            .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }
}
