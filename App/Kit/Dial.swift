import StudioCore
import SwiftUI

/// A row of values on a ring, like the ring on a lens.
struct DialSpec {
    var title: String
    var values: [Double]
    var label: (Double) -> String
    /// Values with a long mark and a number.
    var isMajor: (Double) -> Bool = { _ in true }

    func nearest(_ v: Double) -> Int { values.indices.min { abs(values[$0] - v) < abs(values[$1] - v) } ?? 0 }
}

/// Drag to turn. Each value clicks under the finger.
struct Dial: View {
    var spec: DialSpec
    @Binding var value: Double
    var spacing: CGFloat = 13
    @State private var origin: Double?
    @State private var place = 0.0

    var body: some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(spec.title).font(.label(13)).foregroundStyle(Theme.dim)
                Text(spec.label(value)).font(.gear(25)).foregroundStyle(.white).contentTransition(.numericText())
            }
            Canvas { context, size in
                let middle = size.width / 2
                for i in spec.values.indices {
                    let x = middle + (Double(i) - place) * spacing
                    guard x > -40, x < size.width + 40 else { continue }
                    let fade = 1 - min(1, abs(x - middle) / middle), major = spec.isMajor(spec.values[i])
                    context.stroke(Path { $0.move(to: CGPoint(x: x, y: 2)); $0.addLine(to: CGPoint(x: x, y: major ? 15 : 9)) }, with: .color(.white.opacity(0.25 + 0.7 * fade)), lineWidth: major ? 1.6 : 1)
                    if major { context.draw(Text(spec.label(spec.values[i])).font(.gear(13)).foregroundStyle(.white.opacity(0.15 + 0.7 * fade)), at: CGPoint(x: x, y: 25)) }
                }
                context.fill(Path { $0.move(to: CGPoint(x: middle - 5, y: 36)); $0.addLine(to: CGPoint(x: middle + 5, y: 36)); $0.addLine(to: CGPoint(x: middle, y: 0)); $0.closeSubpath() }, with: .color(Theme.record.opacity(0.9)))
            }
            .frame(height: 36)
        }
        .contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 1).onChanged { g in
            let from = origin ?? place
            origin = from
            place = min(max(from - g.translation.width / spacing, 0), Double(spec.values.count - 1))
            let new = spec.values[Int(place.rounded())]
            if new != value { value = new; Haptics.click() }
        }.onEnded { _ in
            origin = nil
            withAnimation(.snappy(duration: 0.15)) { place = Double(spec.nearest(value)) }
        })
        .onAppear { place = Double(spec.nearest(value)) }
        .onChange(of: value) { if origin == nil { withAnimation(.snappy(duration: 0.15)) { place = Double(spec.nearest(value)) } } }
        .onChange(of: spec.title) { place = Double(spec.nearest(value)) }
        .accessibilityElement()
        .accessibilityLabel(spec.title)
        .accessibilityValue(spec.label(value))
        .accessibilityIdentifier("dial.\(spec.title)")
        .accessibilityAdjustableAction { direction in
            let i = spec.nearest(value) + (direction == .increment ? 1 : -1)
            if spec.values.indices.contains(i) { value = spec.values[i] }
        }
    }
}

/// A fader with a title and a reading.
struct Fader: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0 ... 1
    var label: (Double) -> String = { String(format: "%.0f%%", $0 * 100) }
    var onEnd: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.label(13)).foregroundStyle(Theme.dim)
                Spacer()
                Text(label(value)).font(.gear(17)).foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            Slider(value: $value, in: range) { if !$0 { onEnd() } }
                .tint(.white).frame(minHeight: 34)
                .accessibilityLabel(title).accessibilityValue(label(value)).accessibilityIdentifier("fader.\(title)")
        }
    }
}

/// A small row of choices.
struct Choices<Value: Hashable>: View {
    var options: [(value: Value, name: String)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(options, id: \.value) { option in
                    Button { selection = option.value; Haptics.click() } label: {
                        Text(option.name).font(.label(14)).foregroundStyle(option.value == selection ? Theme.black : .white).padding(.horizontal, 12).frame(height: 38)
                            .background(option.value == selection ? .white : .white.opacity(0.1), in: .rect(cornerRadius: 5)).frame(minHeight: 44)
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(option.value == selection ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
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
        .contentShape(.circle)
        .gesture(DragGesture(minimumDistance: 0).onChanged { g in
            var v = SIMD2(Float(g.location.x / size * 2 - 1), Float(1 - g.location.y / size * 2)) * 1.35
            let length = (v.x * v.x + v.y * v.y).squareRoot()
            if length > 1 { v /= length }
            vector = v
        }.onEnded { _ in vector = .zero })
        .accessibilityElement()
        .accessibilityLabel("Walk the camera")
        .accessibilityHint("Drag to move the camera across the floor")
        .accessibilityIdentifier("stick")
    }
}
