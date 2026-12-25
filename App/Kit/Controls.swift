import StudioCore
import SwiftUI
import Wording

/// A row of values on a ring, like the ring on a lens.
struct DialSpec {
    var title: String
    var values: [Double]
    var label: (Double) -> String
    /// Values with a long mark and a number.
    var isMajor: (Double) -> Bool = { _ in true }

    /// Points between two marks. A ring where every mark has a number needs room for the numbers.
    var gap: CGFloat { px(values.count(where: isMajor) * 2 > values.count ? 48 : 13) }

    func nearest(_ v: Double) -> Int { values.indices.min { abs(values[$0] - v) < abs(values[$1] - v) } ?? 0 }

    /// The value a number of clicks away, staying on the ring.
    func value(_ v: Double, movedBy clicks: Int) -> Double { values.isEmpty ? v : values[min(max(nearest(v) + clicks, 0), values.count - 1)] }
}

/// Drag to turn. Each value clicks under the finger. With a remote, or with the eyes, buttons on either side turn it.
struct Dial: View {
    var spec: DialSpec
    @Binding var value: Double
    /// The reading stands beside the ring instead of over it.
    var isFlat = false
    /// Off where a button beside the ring says the same already. The ring gets the room.
    var showsReading = true
    @State private var origin: Double?
    @State private var place = 0.0

    var body: some View {
        let layout = isFlat ? AnyLayout(HStackLayout(spacing: px(10))) : AnyLayout(VStackLayout(spacing: px(3)))
        layout {
            if showsReading { reading }
            HStack(spacing: px(6)) {
                if !Device.canPoint { step(-10, "backward.end.fill") }
                if Device.hasSteps { step(-1, "chevron.left") }
                ring
                if Device.hasSteps { step(1, "chevron.right") }
                if !Device.canPoint { step(10, "forward.end.fill") }
            }
        }
        .keepsItsSides()
        .onAppear { place = Double(spec.nearest(value)) }
        .onChange(of: value) { if origin == nil { withAnimation(.snappy(duration: 0.15)) { place = Double(spec.nearest(value)) } } }
        .onChange(of: spec.title) { place = Double(spec.nearest(value)) }
        .accessibilityElement(children: Device.hasSteps ? .contain : .ignore)
        .accessibilityLabel(spec.title.said)
        .accessibilityValue(spec.label(value))
        .accessibilityIdentifier("dial.\(spec.title)")
        .accessibilityAdjustableAction { turn($0 == .increment ? 1 : -1) }
    }

    private var reading: some View {
        let layout = isFlat ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: px(8)))
        return layout {
            Text(spec.title.said).font(.label(isFlat ? 12 : 13)).foregroundStyle(Theme.dim)
            Text(spec.label(value)).font(.gear(isFlat ? 22 : 25)).foregroundStyle(.white).contentTransition(.numericText())
        }
        .lineLimit(1).minimumScaleFactor(0.7).frame(width: isFlat ? px(88) : nil, alignment: .leading)
    }

    private var ring: some View {
        Canvas { context, size in
            let middle = size.width / 2, gap = spec.gap
            for i in spec.values.indices {
                let x = middle + (Double(i) - place) * gap
                guard x > -40, x < size.width + 40 else { continue }
                let fade = 1 - min(1, abs(x - middle) / middle), major = spec.isMajor(spec.values[i])
                context.stroke(Path { $0.move(to: CGPoint(x: x, y: px(8))); $0.addLine(to: CGPoint(x: x, y: px(major ? 20 : 14))) }, with: .color(.white.opacity(0.25 + 0.7 * fade)), lineWidth: major ? px(1.6) : px(1))
                if major { context.draw(Text(spec.label(spec.values[i])).font(.gear(13)).foregroundStyle(.white.opacity(0.15 + 0.7 * fade)), at: CGPoint(x: x, y: px(28.5))) }
            }
            // The pointer stops above the numbers, so the one it points at can be read.
            context.fill(Path { $0.move(to: CGPoint(x: middle - px(6), y: 0)); $0.addLine(to: CGPoint(x: middle + px(6), y: 0)); $0.addLine(to: CGPoint(x: middle, y: px(11))); $0.closeSubpath() }, with: .color(Theme.record))
            context.stroke(Path { $0.move(to: CGPoint(x: middle, y: px(8))); $0.addLine(to: CGPoint(x: middle, y: px(20))) }, with: .color(Theme.record), lineWidth: px(2))
        }
        .frame(height: px(36))
        .contentShape(.rect)
        #if !os(tvOS)
        // A quick flick can end before its last step was reported, so the end counts as a step too.
        .gesture(DragGesture(minimumDistance: 1).onChanged { pull($0.translation.width) }.onEnded {
            pull($0.translation.width)
            origin = nil
            withAnimation(.snappy(duration: 0.15)) { place = Double(spec.nearest(value)) }
        })
        #endif
        #if os(macOS)
        .onScroll { turn($0.height + $0.width > 0 ? 1 : -1) }
        #endif
    }

    private func pull(_ distance: CGFloat) {
        let from = origin ?? place
        origin = from
        place = min(max(from - distance / spec.gap, 0), Double(max(spec.values.count - 1, 0)))
        guard !spec.values.isEmpty else { return }
        let new = spec.values[Int(place.rounded())]
        if new != value { value = new; Haptics.click() }
    }

    private func step(_ clicks: Int, _ symbol: String) -> some View {
        Button { turn(clicks) } label: { Image(systemName: symbol).font(.symbol(13, .bold)).foregroundStyle(.white).frame(width: px(Device.canPoint ? 40 : 30), height: px(36)).background(.white.opacity(0.12), in: .rect(cornerRadius: px(5))) }
            .buttonStyle(Press()).buttonRepeatBehavior(.enabled)
            .accessibilityLabel(clicks > 0 ? say("\(spec.title) up") : say("\(spec.title) down")).accessibilityIdentifier("dial.\(spec.title).\(clicks > 0 ? "up" : "down")\(abs(clicks) > 1 ? ".fast" : "")")
    }

    private func turn(_ clicks: Int) {
        let new = spec.value(value, movedBy: clicks)
        if new != value { value = new; Haptics.click() }
    }
}

/// A fader with a title and a reading.
struct Fader: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0 ... 1
    var label: (Double) -> String = { say("\($0 * 100, digits: 0)%") }
    var onEnd: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: px(2)) {
            HStack {
                Text(title.said).font(.label(13)).foregroundStyle(Theme.dim).lineLimit(1)
                Spacer(minLength: px(6))
                Text(label(value)).font(.gear(17)).foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            track.keepsItsSides()
        }
    }

    /// The knob is white. Where it rides on the filled part, that part has to be darker.
    #if os(visionOS)
    private static let fill = Color.white.opacity(0.35)
    #else
    private static let fill = Color.white
    #endif

    private var track: some View {
        #if os(tvOS)
        HStack(spacing: px(6)) {
            step(-1, "minus")
            GeometryReader { g in
                let share = (value - range.lowerBound) / max(range.upperBound - range.lowerBound, 1e-9)
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2)).frame(height: px(4))
                    Capsule().fill(.white).frame(width: max(px(4), g.size.width * min(max(share, 0), 1)), height: px(4))
                }
                .frame(maxHeight: .infinity)
            }
            step(1, "plus")
        }
        .frame(height: px(34)).accessibilityIdentifier("fader.\(title)")
        #else
        Slider(value: $value, in: range) { if !$0 { onEnd() } }
            .labelsHidden().tint(Self.fill).frame(minHeight: 34)
            .accessibilityLabel(title.said).accessibilityValue(label(value)).accessibilityIdentifier("fader.\(title)")
        #endif
    }

    private func step(_ way: Double, _ symbol: String) -> some View {
        Button {
            value = min(max(value + way * (range.upperBound - range.lowerBound) / 25, range.lowerBound), range.upperBound)
            onEnd()
        } label: { Image(systemName: symbol).font(.symbol(12, .bold)).foregroundStyle(.white).frame(width: px(28), height: px(28)).background(.white.opacity(0.14), in: .circle) }
            .buttonStyle(Press(shape: .circle)).buttonRepeatBehavior(.enabled).accessibilityLabel(way > 0 ? say("\(title) up") : say("\(title) down"))
    }
}

/// A small row of choices.
struct Choices<Value: Hashable>: View {
    var options: [(value: Value, name: String)]
    @Binding var selection: Value

    var body: some View {
        ScrollViewReader { row in list.onAppear { row.scrollTo(selection) }.onChange(of: selection) { withAnimation { row.scrollTo(selection) } } }
    }

    private var list: some View {
        ScrollView(.horizontal) {
            HStack(spacing: px(6)) {
                ForEach(options, id: \.value) { option in
                    Button { selection = option.value; Haptics.click() } label: {
                        Text(option.name.said).font(.label(14)).foregroundStyle(option.value == selection ? Theme.black : .white).lineLimit(1).padding(.horizontal, px(12)).frame(height: px(38))
                            .background(option.value == selection ? Color.white : Theme.key, in: .rect(cornerRadius: px(5))).frame(minHeight: px(44))
                            .contentShape(.rect)
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(option.value == selection ? .isSelected : [])
                    .accessibilityIdentifier("choice.\(option.name)")
                }
            }
            .padding(.horizontal, Device.canPoint ? 0 : px(6))
        }
        .scrollIndicators(.never)
        .scrollClipDisabled(!Device.canPoint)
    }
}

/// A switch drawn like a breaker on a lighting board.
struct Breaker: View {
    var title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle(); Haptics.thump() } label: {
            HStack(spacing: px(9)) {
                ZStack(alignment: isOn ? .top : .bottom) {
                    RoundedRectangle(cornerRadius: px(3)).fill(.white.opacity(0.14)).frame(width: px(16), height: px(28))
                    RoundedRectangle(cornerRadius: px(2.5)).fill(isOn ? Theme.lamp : .white.opacity(0.5)).frame(width: px(12), height: px(12)).padding(px(2))
                }
                Text(title.said).font(.label(15)).foregroundStyle(isOn ? .white : Theme.dim).lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: px(44)).contentShape(.rect)
        }
        .buttonStyle(Press())
        .accessibilityLabel(title.said).accessibilityValue(isOn ? say("On") : say("Off")).accessibilityAddTraits(.isToggle).accessibilityIdentifier("breaker.\(title)")
    }
}

/// Thumb stick for walking the camera across the floor.
struct ThumbStick: View {
    @Binding var vector: SIMD2<Float>
    var size: CGFloat = 104

    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.35)).overlay(Circle().stroke(Theme.line, lineWidth: 1.5))
            Image(systemName: "arrow.up.and.down.and.arrow.left.and.right").font(.system(size: 20, weight: .light)).foregroundStyle(.white.opacity(vector == .zero ? 0.5 : 0.15))
            Circle().fill(.white.opacity(0.85)).frame(width: size * 0.38).offset(x: CGFloat(vector.x) * size * 0.32, y: CGFloat(-vector.y) * size * 0.32)
                .opacity(vector == .zero ? 0.25 : 1)
        }
        .frame(width: size, height: size)
        .keepsItsSides()
        .contentShape(.circle)
        #if !os(tvOS)
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            var v = SIMD2(Float(g.location.x / size * 2 - 1), Float(1 - g.location.y / size * 2)) * 1.35
            let length = (v.x * v.x + v.y * v.y).squareRoot()
            if length > 1 { v /= length }
            vector = v
        }.onEnded { _ in vector = .zero })
        #endif
        .accessibilityElement()
        .accessibilityLabel(say("Walk the camera"))
        .accessibilityHint(say("Drag to move the camera across the floor"))
        .accessibilityIdentifier("stick")
        .accessibilityAction(named: say("Step forward")) { nudge(SIMD2(0, 1)) }
        .accessibilityAction(named: say("Step back")) { nudge(SIMD2(0, -1)) }
        .accessibilityAction(named: say("Step left")) { nudge(SIMD2(-1, 0)) }
        .accessibilityAction(named: say("Step right")) { nudge(SIMD2(1, 0)) }
    }

    /// One step for players who cannot drag.
    private func nudge(_ way: SIMD2<Float>) {
        vector = way
        Task { try? await Task.sleep(for: .milliseconds(450)); vector = .zero }
    }
}

#if os(macOS)
extension View {
    /// Scroll wheel and two-finger scrolling while the pointer is over this view.
    func onScroll(_ action: @escaping (CGSize) -> Void) -> some View { modifier(ScrollReader(action: action)) }
}

private struct ScrollReader: ViewModifier {
    var action: (CGSize) -> Void
    @State private var monitor: Any?

    func body(content: Content) -> some View {
        content.onHover { isInside in
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = isInside ? NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
                let move = CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY)
                if abs(move.width) + abs(move.height) > 0.5 { MainActor.assumeIsolated { action(move) } }
                return nil
            } : nil
        }
        .onDisappear { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}
#endif
