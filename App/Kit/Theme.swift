import StudioCore
import SwiftUI
import Wording

/// The look of the game: end credits on black, a camera monitor on set, and coloured script paper in between.
enum Theme {
    static let black = Color(red: 0.035, green: 0.035, blue: 0.04)
    static let slate = Color(red: 0.10, green: 0.105, blue: 0.115)
    /// A choice nobody has made: dark enough to read white words on, over any picture.
    static let key = Color(white: 0.17).opacity(0.88)
    static let line = Color.white.opacity(0.16)
    static let dim = Color.white.opacity(0.62)
    static let record = Color(red: 0.90, green: 0.20, blue: 0.16)
    static let lamp = Color(red: 1.0, green: 0.72, blue: 0.35)
    static let good = Color(red: 0.45, green: 0.86, blue: 0.52)
    static let sky = Color(red: 0.62, green: 0.79, blue: 0.93)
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

/// Three frames of film: lit ones are earned.
struct Stars: View {
    var count: Int
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: px(size * 0.3)) {
            ForEach(0 ..< 3, id: \.self) { i in
                Image(systemName: i < count ? "star.fill" : "star").font(.symbol(size)).foregroundStyle(i < count ? Theme.lamp : .white.opacity(0.3))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(say("\(count) of 3 stars"))
    }
}

/// The main action on a screen.
struct ActionButton: View {
    var title: String
    var symbol: String?
    var tint = Color.white
    /// On coloured paper a white button would be the palest thing there; ink is what stands out.
    var isOnPaper = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: px(8)) {
                if let symbol { Image(systemName: symbol) }
                Text(title.said).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.label(17)).foregroundStyle(isOnPaper ? .white : Theme.black).padding(.horizontal, px(20)).frame(minHeight: px(46))
            .background(isOnPaper ? Theme.ink : tint, in: .rect(cornerRadius: px(5)))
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
            HStack(spacing: px(7)) {
                if let symbol { Image(systemName: symbol) }
                Text(title.said).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.label(16)).foregroundStyle(.white).padding(.horizontal, px(15)).frame(minHeight: px(44))
            .background(.black.opacity(0.4), in: .rect(cornerRadius: px(5))).overlay(RoundedRectangle(cornerRadius: px(5)).stroke(Theme.line))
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
            Image(systemName: symbol).font(.symbol(17, .medium)).foregroundStyle(isOn ? Theme.black : .white).frame(width: px(44), height: px(44))
                .background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .circle)
                .overlay(Circle().stroke(.white.opacity(isOn ? 0 : 0.3), lineWidth: px(1)))
                .contentShape(.circle)
        }
        .buttonStyle(Press(shape: .circle))
        .accessibilityLabel(label.said)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        #if os(macOS) || os(visionOS)
        .help(label.said)
        #endif
    }
}

/// Every button in the game: dips under a finger, lights up under the remote, a pointer or a look.
struct Press: ButtonStyle {
    enum Shape { case rect, circle }
    var shape = Shape.rect

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, shape: shape) }

    private struct Face: View {
        @Environment(\.isFocused) private var isFocused
        @Environment(\.isEnabled) private var isEnabled
        @State private var isUnderPointer = false
        var configuration: Configuration
        var shape: Shape

        var body: some View {
            let isLit = Device.canPoint ? false : isFocused
            configuration.label
                .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.65 : 1)
                .brightness(isUnderPointer && isEnabled ? 0.08 : 0)
                .overlay {
                    if isLit {
                        Group { if shape == .circle { Circle().stroke(Theme.lamp, lineWidth: px(2.5)) } else { RoundedRectangle(cornerRadius: px(6)).stroke(Theme.lamp, lineWidth: px(2.5)) } }.padding(-px(3))
                    }
                }
                .scaleEffect(configuration.isPressed ? 0.97 : isLit ? 1.05 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .animation(.easeOut(duration: 0.15), value: isLit)
                #if os(macOS)
                .onHover { isUnderPointer = $0 }
                #endif
                #if os(visionOS)
                .hoverEffect(.highlight)
                #endif
        }
    }
}

/// Dark, legible backing for controls that lie over a picture.
struct MonitorPanel: ViewModifier {
    var padding: CGFloat = 12
    /// Over a white page it has to cover more than over a picture.
    var isOverPaper = false
    func body(content: Content) -> some View {
        content.reads().padding(px(padding)).background(.black.opacity(isOverPaper ? 0.94 : 0.66), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
    }
}

extension View {
    func monitorPanel(_ padding: CGFloat = 12, isOverPaper: Bool = false) -> some View { modifier(MonitorPanel(padding: padding, isOverPaper: isOverPaper)) }
}

/// A script page.
struct Paper<Content: View>: View {
    var colour: Color
    @ViewBuilder var content: Content

    var body: some View {
        content.reads().foregroundStyle(Theme.ink).padding(.horizontal, px(26)).padding(.vertical, px(22))
            .background { RoundedRectangle(cornerRadius: px(3)).fill(colour).shadow(color: .black.opacity(0.5), radius: 18, y: 8) }
    }
}

/// Puts things in rows, as many to a row as fit.
struct Flow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: proposal.width.map { min($0, rows.width) } ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        for (view, place) in zip(subviews, arrange(subviews, width: bounds.width).places) {
            // What fits is asked for nothing: measured to the point, a word can still lose its end where a screen is scaled.
            let isWhole = place.width < bounds.width
            view.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), proposal: isWhole ? .unspecified : ProposedViewSize(place.size))
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (places: [CGRect], width: CGFloat, height: CGFloat) {
        var places: [CGRect] = [], x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            var size = view.sizeThatFits(.unspecified)
            // A television rounds what a word gets to whole points, and half a point less than it needs costs it its end.
            size.width = min(size.width.rounded(.up) + 1, width)
            if x > 0, x + size.width > width + 0.5 { (x, y, row) = (0, y + row + spacing, 0) }
            places.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return (places, widest, y + row)
    }
}
