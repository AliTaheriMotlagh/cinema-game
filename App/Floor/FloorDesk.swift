import StageModel
import StudioCore
import SwiftUI
import Wording

/// What is said, what can be said, and how: everything along the lower edge.
struct FloorDesk: View {
    @Environment(\.room) private var room
    var host: FloorHost

    /// In a low window the needles of a scene reach down to where the words of the actors stand, so these keep clear of them.
    private var words: CGFloat? {
        guard host.board != nil, !host.needles.isEmpty, !room.isTall, room.height < px(780) else { return nil }
        return max(px(340), room.width - 2 * px(274))
    }

    var body: some View {
        VStack(spacing: px(8)) {
            if host.isShown {
                Text(say("This is how it is done. Touch anything, and it is your turn.")).font(.label(14)).foregroundStyle(Theme.black).multilineTextAlignment(.center).padding(.horizontal, px(14)).padding(.vertical, px(7)).background(Theme.lamp, in: .capsule)
                    .reads().transition(.opacity).accessibilityIdentifier("shown")
            }
            if let step = host.lesson { FloorCoach(host: host, step: step, isOnGlass: false).transition(.opacity).id(step) }
            // The next words get a box of their own, because a box that grows into another one leaves them outside for a moment.
            // On a small glass they would lie on the very face that is looked at, so there they stand at the top.
            if let caption = host.caption ?? host.overheard, !(host.isAtAFace && room.isShallow) { Subtitle(caption: caption, isMine: caption.person == FloorWorld.player).frame(maxWidth: words).id(caption).transition(.asymmetric(insertion: .opacity, removal: .identity)) }
            if let wheel = host.wheel, wheel.isFader || !wheel.chalk.isEmpty {
                Group { if wheel.isFader { FaderStrip(host: host, wheel: wheel) } else if let follower = wheel.follower { RailStrip(host: host, wheel: wheel, follower: follower) } else { MarkedRing(host: host, wheel: wheel) } }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let line = host.line {
                LineStrip(host: host, line: line).transition(.move(edge: .bottom).combined(with: .opacity))
            } else if host.hasLens {
                if let wheel = host.wheel { LensRing(host: host, wheel: wheel).transition(.move(edge: .bottom).combined(with: .opacity)) }
            } else if host.hasTools {
                ToolBelt(host: host).transition(.move(edge: .bottom).combined(with: .opacity))
            } else if !host.choices.isEmpty {
                Answers(host: host).transition(.move(edge: .bottom).combined(with: .opacity))
            } else if let board = host.board {
                InsideDesk(host: host, board: board).transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(maxWidth: px(room.isTall ? 460 : host.board == nil ? 620 : 720)).animation(.snappy(duration: 0.25), value: host.choices).animation(.easeOut(duration: 0.2), value: host.caption ?? host.overheard).animation(.snappy(duration: 0.25), value: host.line)
        .animation(.easeOut(duration: 0.25), value: host.isShown).animation(.easeOut(duration: 0.25), value: host.lesson)
    }
}

/// What somebody says, under their name.
struct Subtitle: View {
    var caption: FloorHost.Caption
    var isMine: Bool

    var body: some View {
        VStack(spacing: px(1)) {
            Text(caption.name).font(.label(12)).foregroundStyle(isMine ? Theme.sky : Theme.lamp)
            Text(caption.text).font(.label(17)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, px(14)).padding(.vertical, px(7)).background(.black.opacity(0.62), in: .rect(cornerRadius: px(7))).reads()
        .accessibilityElement(children: .combine).accessibilityIdentifier("caption")
    }
}

/// The next line as it stands on the page, how long nobody has spoken, and what to do to the other one with it.
private struct LineStrip: View {
    @Environment(\.room) private var room
    var host: FloorHost
    var line: String

    var body: some View {
        VStack(spacing: px(8)) {
            VStack(spacing: px(5)) {
                Text(host.name(of: FloorWorld.player)).font(.script(13, bold: true)).opacity(0.75)
                Text(line).font(.script(18)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                SilenceBar(host: host)
            }
            .foregroundStyle(Theme.ink).padding(.horizontal, px(18)).padding(.vertical, px(9)).frame(maxWidth: .infinity)
            .background(Theme.paper(.cast), in: .rect(cornerRadius: px(3))).shadow(color: .black.opacity(0.5), radius: 8, y: 4)
            .accessibilityElement(children: .combine).accessibilityIdentifier("line")
            HStack(spacing: px(8)) {
                ForEach(Array(host.choices.enumerated()), id: \.element.id) { i, choice in
                    Button { host.choose(i) } label: {
                        VStack(spacing: px(1)) {
                            HStack(spacing: px(6)) { KeyCap(i: i, host: host); Text(choice.title.said).font(.label(17)).lineLimit(1).minimumScaleFactor(0.7) }
                            if let detail = choice.detail { Text(detail.said).font(.label(11.5)).opacity(0.72).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8) }
                        }
                        .foregroundStyle(host.chosen == i ? Theme.black : .white).padding(.horizontal, px(8)).frame(maxWidth: .infinity, minHeight: px(54)).background(host.chosen == i ? AnyShapeStyle(Theme.lamp) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(7)))
                        .overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityIdentifier("verb.\(i)")
                }
            }
        }
        .reads()
    }
}

/// How long nobody has spoken. The light part is how long the page wants it.
private struct SilenceBar: View {
    @Environment(Stage.self) private var stage
    var host: FloorHost

    var body: some View {
        Canvas { [picture = stage.pictures] context, size in
            guard picture >= 0 else { return }
            let whole = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
            context.fill(whole, with: .color(Theme.ink.opacity(0.14)))
            guard let silence = host.silence else { return }
            // The best moment is a little after the wanted silence, and the bar ends well after it.
            let end = max(silence.wanted * 2.2, 2.2), good = CGRect(x: size.width * silence.wanted / end, y: 0, width: size.width * 0.75 / end, height: size.height)
            context.clip(to: whole)
            context.fill(Path(good), with: .color(Color(red: 0.25, green: 0.6, blue: 0.32)))
            let x = size.width * min(1, silence.now / end), isLate = silence.now > silence.wanted + 1.2
            context.fill(Path(CGRect(x: 0, y: size.height * 0.28, width: x, height: size.height * 0.44)), with: .color(isLate ? Theme.record : Theme.ink))
        }
        .frame(height: px(6)).accessibilityHidden(true)
    }
}

/// The key or the button that chooses it.
struct KeyCap: View {
    var i: Int
    var host: FloorHost

    var body: some View {
        if host.hands.hasNames {
            let names = host.hands.isOnPad ? ["X", "Y", "B", "↓", "L"] : [1, 2, 3, 4, 5].map { numeral($0) }
            if names.indices.contains(i) {
                Text(names[i]).font(.gear(14)).foregroundStyle(Theme.black).frame(width: px(20), height: px(20)).background(.white.opacity(0.9), in: .rect(cornerRadius: px(4))).accessibilityHidden(true)
            }
        }
    }
}

/// What one can say or decide.
struct Answers: View {
    @Environment(\.room) private var room
    var host: FloorHost

    var body: some View {
        // Lying down there is width, and standing up there is height.
        let columns = [GridItem(.adaptive(minimum: px(room.isTall ? 420 : 240)), spacing: px(8))]
        LazyVGrid(columns: columns, spacing: px(6)) {
            ForEach(Array(host.choices.enumerated()), id: \.element.id) { i, choice in
                Button { host.choose(i) } label: {
                    HStack(spacing: px(10)) {
                        KeyCap(i: i, host: host)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(choice.title.said).font(.label(16)).fixedSize(horizontal: false, vertical: true)
                            if let detail = choice.detail { Text(detail.said).font(.label(12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
                        }
                        .multilineTextAlignment(.leading).padding(.vertical, px(5))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.white).padding(.horizontal, px(13)).frame(maxWidth: .infinity, minHeight: px(48)).background(Theme.key, in: .rect(cornerRadius: px(7))).overlay(RoundedRectangle(cornerRadius: px(7)).stroke(Theme.line)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityIdentifier("answer.\(choice.id)")
            }
        }
        .reads()
    }
}

/// The parts of a lamp that a hand can turn: which of them, and the wheel for it.
private struct ToolBelt: View {
    var host: FloorHost

    private static func symbol(_ id: String) -> String {
        switch id {
        case "tool.high": "arrow.up.and.down"
        case "tool.dim": "sun.max.fill"
        case "tool.beam": "flashlight.on.fill"
        case "tool.bag": "scalemass.fill"
        case "tool.puff": "circle.dotted.circle"
        case "tool.tissue": "hands.sparkles.fill"
        case "tool.comb": "comb.fill"
        case "tool.roller": "tshirt.fill"
        case "tool.lens": "camera.aperture"
        case "tool.film": "film"
        case "tool.tip": "lightbulb.fill"
        case "tool.again": "arrow.counterclockwise"
        case "tool.soft": "scope"
        case "tool.bright": "sun.max.fill"
        case "tool.dark": "moon.fill"
        case "tool.crooked": "rotate.right.fill"
        case "tool.next": "arrow.forward"
        case "done": "checkmark"
        default: "arrow.up.and.down.and.arrow.left.and.right"
        }
    }

    var body: some View {
        VStack(spacing: px(8)) {
            HStack(alignment: .top, spacing: px(6)) {
                ForEach(Array(host.choices.enumerated()), id: \.element.id) { i, choice in
                    VStack(spacing: px(3)) {
                        MonitorButton(symbol: Self.symbol(choice.id), label: choice.title, isOn: choice.isOn) { host.choose(i) }.accessibilityIdentifier("answer.\(choice.id)")
                        Text(choice.title.said).font(.label(11)).foregroundStyle(choice.isOn ? .white : Theme.dim).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).accessibilityHidden(true)
                        KeyCap(i: i, host: host)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if let wheel = host.wheel { HandWheel(host: host, wheel: wheel) }
        }
        .padding(.horizontal, px(10)).padding(.vertical, px(9)).background(.black.opacity(0.6), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line)).reads()
    }
}

/// A knurled wheel that lies under the thumb. It has no marks, and what it does is read beside it.
private struct HandWheel: View {
    var host: FloorHost
    var wheel: FloorWheel
    @State private var began: Double?
    @State private var width: CGFloat = 300

    var body: some View {
        HStack(spacing: px(10)) {
            Canvas { [value = wheel.value] context, size in
                let gap = px(9), all = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: px(7))
                context.fill(all, with: .linearGradient(Gradient(colors: [.black, Color(white: 0.32), .black]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
                context.clip(to: all)
                // The ribs go with the thumb, and stand closer where the wheel turns away.
                let count = Int(size.width / gap) + 2, shift = (value * Double(size.width)).truncatingRemainder(dividingBy: Double(gap))
                for i in 0 ..< count {
                    let x = CGFloat(i - 1) * gap + CGFloat(shift), off = abs(x / size.width - 0.5) * 2
                    context.fill(Path(CGRect(x: x, y: 0, width: px(2.5), height: size.height)), with: .color(.white.opacity(0.42 * max(0, 1 - Double(off * off)))))
                }
                let end = CGRect(x: 0, y: size.height - px(3), width: size.width * value, height: px(3))
                context.fill(Path(end), with: .color(Theme.lamp))
            }
            .frame(height: px(40)).onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(.rect)
            #if !os(tvOS)
            .gesture(DragGesture(minimumDistance: 1).onChanged { drag in
                let from = began ?? wheel.value
                began = from
                host.turn(to: min(1, max(0, from + Double(drag.translation.width / max(width, 1)))))
            }.onEnded { _ in began = nil })
            #endif
            .keepsItsSides()
            Text(wheel.text).font(.gear(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(width: px(58), alignment: .trailing)
        }
        .accessibilityElement().accessibilityLabel(wheel.label.said).accessibilityValue(wheel.text).accessibilityIdentifier("wheel")
        .accessibilityAdjustableAction { way in host.turn(to: min(1, max(0, wheel.value + (way == .increment ? 0.05 : -0.05)))) }
    }
}

/// The follow focus: it turns freely, and what stands on it was measured with a tape.
private struct MarkedRing: View {
    var host: FloorHost
    var wheel: FloorWheel

    var body: some View {
        FocusRing(value: Binding(get: { FocusScale.metres(at: wheel.value) }, set: { host.turn(to: FocusScale.share(of: $0)) }), range: FocusScale.near ... FocusScale.far, marks: wheel.chalk.map { ($0.name, FocusScale.metres(at: $0.value)) }, ideal: nil)
    }
}

/// The fader of a recorder, laid on its side: how far it is open, and a pencil line for the place of every voice.
private struct FaderStrip: View {
    var host: FloorHost
    var wheel: FloorWheel
    @State private var origin: Double?

    private func push(_ value: Double) { host.turn(to: min(1, max(0, value))) }

    var body: some View {
        HStack(spacing: px(8)) {
            if !Device.canPoint { HoldStep(symbol: "minus") { push(wheel.value - 0.02) } }
            GeometryReader { g in
                let side = px(24), wide = max(1, g.size.width - side * 2)
                Canvas { context, size in
                    let x = { (share: Double) -> CGFloat in side + share * wide }, way = size.height * 0.44
                    for i in 0 ... 20 { context.fill(Path(CGRect(x: x(Double(i) / 20) - px(0.5), y: way - px(i.isMultiple(of: 5) ? 13 : 8), width: px(1), height: px(i.isMultiple(of: 5) ? 26 : 16))), with: .color(.white.opacity(0.35))) }
                    context.fill(Path(roundedRect: CGRect(x: side, y: way - px(2), width: wide, height: px(4)), cornerRadius: px(2)), with: .color(.black))
                    context.stroke(Path(roundedRect: CGRect(x: side, y: way - px(2), width: wide, height: px(4)), cornerRadius: px(2)), with: .color(.white.opacity(0.4)))
                    for mark in wheel.chalk {
                        let p = x(mark.value)
                        context.fill(Path(CGRect(x: p - px(1), y: way - px(15), width: px(2), height: px(32))), with: .color(Theme.lamp))
                        context.draw(Text(mark.name).font(.label(12)).foregroundStyle(Theme.lamp), at: CGPoint(x: min(size.width - px(26), max(px(26), p)), y: way + px(27)))
                    }
                    let hand = x(wheel.value)
                    context.fill(Path(roundedRect: CGRect(x: hand - px(13), y: way - px(17), width: px(26), height: px(34)), cornerRadius: px(4)), with: .color(.white))
                    context.fill(Path(CGRect(x: hand - px(1), y: way - px(13), width: px(2), height: px(26))), with: .color(.black))
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let from = origin ?? wheel.value
                    origin = from
                    push(from + touch.translation.width / wide)
                }.onEnded { _ in origin = nil })
                #endif
                #if os(macOS)
                .onScroll { push(wheel.value + ($0.height + $0.width) * 0.002) }
                #endif
            }
            Text(wheel.text).font(.gear(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6).frame(width: px(74))
            if !Device.canPoint { HoldStep(symbol: "plus") { push(wheel.value + 0.02) } }
        }
        .frame(height: px(82)).padding(.horizontal, px(8)).background(.black.opacity(0.62), in: .rect(cornerRadius: px(8)))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(wheel.label.said).accessibilityValue(wheel.text).accessibilityIdentifier("fader")
        .accessibilityAdjustableAction { way in push(wheel.value + (way == .increment ? 0.05 : -0.05)) }
    }
}

/// The rails from the side: two marks, the dolly, and the hand that pulls it along. It is heavy, so it comes after the hand.
private struct RailStrip: View {
    var host: FloorHost
    var wheel: FloorWheel
    var follower: Double
    @State private var origin: Double?

    private func push(_ value: Double) { host.turn(to: min(1, max(0, value))) }

    var body: some View {
        HStack(spacing: px(8)) {
            if !Device.canPoint { HoldStep(symbol: "minus") { push(wheel.value - 0.02) } }
            GeometryReader { g in
                let side = px(26), wide = max(1, g.size.width - side * 2)
                Canvas { context, size in
                    let x = { (share: Double) -> CGFloat in side + share * wide }, rail = size.height * 0.62
                    for i in 0 ... 12 { context.fill(Path(CGRect(x: x(Double(i) / 12) - px(3), y: rail, width: px(6), height: px(7))), with: .color(.white.opacity(0.28))) }
                    context.fill(Path(CGRect(x: 0, y: rail - px(2), width: size.width, height: px(3))), with: .color(.white.opacity(0.7)))
                    for mark in wheel.chalk {
                        let p = x(mark.value)
                        context.fill(Path { $0.move(to: CGPoint(x: p, y: rail + px(3))); $0.addLine(to: CGPoint(x: p - px(7), y: rail + px(15))); $0.addLine(to: CGPoint(x: p + px(7), y: rail + px(15))); $0.closeSubpath() }, with: .color(Theme.lamp))
                        context.draw(Text(numeral(Int(mark.name) ?? 0)).font(.gear(13)).foregroundStyle(Theme.lamp), at: CGPoint(x: p + px(15), y: rail + px(11)))
                    }
                    // A deck, two wheels, the column with the camera on it, and the bar.
                    let d = x(follower), deck = rail - px(13)
                    for q in [CGFloat(-1), 1] { context.fill(Path(ellipseIn: CGRect(x: d + q * px(13) - px(4), y: rail - px(10), width: px(8), height: px(8))), with: .color(.white)) }
                    context.fill(Path(roundedRect: CGRect(x: d - px(21), y: deck - px(2), width: px(42), height: px(5)), cornerRadius: px(1.5)), with: .color(.white))
                    context.fill(Path(CGRect(x: d + px(6), y: deck - px(13), width: px(3), height: px(12))), with: .color(.white))
                    context.fill(Path(roundedRect: CGRect(x: d + px(1), y: deck - px(22), width: px(15), height: px(10)), cornerRadius: px(2)), with: .color(.white))
                    context.stroke(Path { $0.move(to: CGPoint(x: d - px(20), y: deck)); $0.addLine(to: CGPoint(x: d - px(24), y: deck - px(14))) }, with: .color(.white), lineWidth: px(2.5))
                    // The hand, and the rope between the two.
                    let hand = x(wheel.value)
                    context.stroke(Path { $0.move(to: CGPoint(x: d, y: deck)); $0.addLine(to: CGPoint(x: hand, y: deck)) }, with: .color(Theme.lamp.opacity(0.8)), style: StrokeStyle(lineWidth: px(2), dash: [px(3), px(3)]))
                    context.stroke(Path(ellipseIn: CGRect(x: hand - px(15), y: deck - px(15), width: px(30), height: px(30))), with: .color(Theme.lamp), lineWidth: px(3))
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let from = origin ?? wheel.value
                    origin = from
                    push(from + touch.translation.width / wide)
                }.onEnded { _ in origin = nil })
                #endif
                #if os(macOS)
                .onScroll { push(wheel.value + ($0.height + $0.width) * 0.002) }
                #endif
            }
            Text(wheel.text).font(.gear(15)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(width: px(92))
            if !Device.canPoint { HoldStep(symbol: "plus") { push(wheel.value + 0.02) } }
        }
        .frame(height: px(70)).padding(.horizontal, px(8)).background(.black.opacity(0.62), in: .rect(cornerRadius: px(8)))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(wheel.label.said).accessibilityValue(wheel.text).accessibilityIdentifier("rails")
        .accessibilityAdjustableAction { push(wheel.value + ($0 == .increment ? 0.04 : -0.04)) }
    }
}

/// The ring of whatever is in the player's hands. It clicks from one mark to the next.
private struct LensRing: View {
    @Environment(\.room) private var room
    var host: FloorHost
    var wheel: FloorWheel

    var body: some View {
        let marks = wheel.marks, last = Double(max(1, marks.count - 1))
        Dial(spec: DialSpec(title: wheel.label, values: marks.indices.map(Double.init), label: { i in marks.indices.contains(Int(i)) ? marks[Int(i)] : "" }), value: Binding(get: { (wheel.value * last).rounded() }, set: { host.turn(to: $0 / last) }), isFlat: true)
            .padding(.horizontal, px(12)).padding(.vertical, px(8)).background(.black.opacity(0.6), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
    }
}
