import StudioCore
import SwiftUI
import Wording

/// Shows a newcomer with which hand one walks, turns the head and talks, until each of them has been done once. On glass a
/// thumb of light does it first, everywhere else the keys, sticks and pinches are named.
struct FloorCoach: View {
    @Environment(\.room) private var room
    var host: FloorHost
    var step: FirstSteps.Step
    /// Drawn over the picture, where the thumb belongs. Otherwise it is a line above the words that somebody says.
    var isOnGlass: Bool

    private var isThumb: Bool { host.hands.kind == .glass && step != .talk }

    var body: some View {
        if isThumb == isOnGlass {
            Group {
                if isThumb { GhostThumb(isWalking: step == .walk, isBesideNeedles: host.board != nil && InsideDesk.isAside(in: room)) } else if let control = FloorControl.all(for: host.hands.kind).first(where: { $0.step == step }) {
                    ControlCaps(control: control, isLarge: true).reads().padding(.horizontal, px(16)).padding(.vertical, px(9)).background(.black.opacity(0.62), in: .rect(cornerRadius: px(9))).overlay(RoundedRectangle(cornerRadius: px(9)).stroke(Theme.lamp.opacity(0.6)))
                }
            }
            .allowsHitTesting(false).accessibilityElement(children: .combine).accessibilityIdentifier("coach.\(step.rawValue)")
        }
    }
}

/// A thumb of light on the half of the glass where the player's own belongs.
private struct GhostThumb: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isWalking: Bool
    /// On a tablet that lies the needles hang where the right thumb would be shown.
    var isBesideNeedles: Bool

    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { time in
                // There and back in two seconds, with a rest at the beginning.
                let share = reduceMotion ? 0.5 : max(0, sin((time.date.timeIntervalSinceReferenceDate / 2).truncatingRemainder(dividingBy: 1) * 2 * .pi))
                VStack(spacing: px(12)) {
                    ZStack {
                        if isWalking {
                            Circle().fill(.black.opacity(0.28)).overlay(Circle().stroke(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [px(5), px(5)])))
                            Image(systemName: "chevron.up").font(.symbol(15, .bold)).foregroundStyle(Theme.lamp).offset(y: -px(70)).opacity(0.4 + 0.6 * share)
                        } else {
                            Capsule().fill(.black.opacity(0.28)).overlay(Capsule().stroke(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [px(5), px(5)]))).frame(width: px(150), height: px(52))
                        }
                        Image(systemName: "hand.point.up.left.fill").font(.symbol(27)).foregroundStyle(.white).shadow(color: .black.opacity(0.7), radius: 4)
                            .offset(x: px(8) + (isWalking ? 0 : px(CGFloat(44 - 88 * share))), y: px(12) - (isWalking ? px(CGFloat(38 * share)) : 0))
                    }
                    .frame(width: px(isWalking ? 104 : 150), height: px(104)).accessibilityHidden(true)
                    Text(say(isWalking ? "Push with your left thumb, and you walk." : "Drag with your right thumb, and you turn your head.")).font(.label(15)).multilineTextAlignment(.center).shadow(color: .black, radius: 3)
                        .padding(.horizontal, px(12)).padding(.vertical, px(6)).background(.black.opacity(0.5), in: .rect(cornerRadius: px(8))).frame(width: min(px(200), g.size.width * 0.43)).reads()
                }
            }
            .position(x: g.size.width * (isWalking ? 0.23 : isBesideNeedles ? 0.62 : 0.73), y: g.size.height * (isBesideNeedles ? 0.55 : 0.58))
        }
    }
}

/// One thing that hands can do on the set, and with what.
struct FloorControl: Identifiable {
    /// What is printed on a key or a button, or a drawing of it.
    enum Cap: Hashable { case key(String), symbol(String) }

    var caps: [Cap]
    var text: String
    /// The first steps that it belongs to.
    var step: FirstSteps.Step?
    var id: String { text }

    /// What the hands do for somebody with a scene on their desk. There is no line to say there, and no ring to turn.
    static func desk(for kind: FloorHands.Kind) -> [FloorControl] {
        let usual = all(for: kind), feet = usual.filter { $0.step != nil }, one = "1", nine = "9", film = "C", stop = "P", lens = "V", follow = "F"
        let numbers = "What lies on your desk, and every way to do it", before = "The film as it was, and back to yours", hold = "The scene stops, and goes on.", finder = "You look through the film camera.", arrow = "You walk to the yellow arrow by yourself."
        switch kind {
        case .keys:
            return feet + [
                FloorControl(caps: [.key(one), .symbol("ellipsis"), .key(nine)], text: numbers), FloorControl(caps: [.key(film)], text: before), FloorControl(caps: [.key(stop)], text: hold), FloorControl(caps: [.key(lens)], text: finder), FloorControl(caps: [.key(follow)], text: arrow),
            ]
        case .pad:
            return feet + [
                FloorControl(caps: [.symbol("dpad.fill")], text: numbers), FloorControl(caps: [.symbol("x.circle.fill")], text: before), FloorControl(caps: [.symbol("y.circle.fill")], text: "You show the director what you have."),
                FloorControl(caps: [.symbol("lt.button.roundedtop.horizontal.fill")], text: hold), FloorControl(caps: [.symbol("r.joystick.press.down.fill")], text: arrow),
            ]
        case .glass, .eyes, .remote: return usual
        }
    }

    static func all(for kind: FloorHands.Kind) -> [FloorControl] {
        switch kind {
        case .keys:
            let letters = ["W", "A", "S", "D"], one = "1", four = "4", use = "E", finder = "V", follow = "F", hands = "G", away = "Q", lower = "Z", higher = "X"
            return [
                FloorControl(caps: letters.map(Cap.key), text: "You walk. With the shift key you walk faster.", step: .walk), FloorControl(caps: [.symbol("computermouse.fill")], text: "Drag the picture, and you turn your head.", step: .look),
                FloorControl(caps: [.key(use)], text: "Go to somebody and talk to them. It also does whatever the white button says.", step: .talk), FloorControl(caps: [.key(one), .symbol("ellipsis"), .key(four)], text: "Your answer, or how you say a line"),
                FloorControl(caps: [.key(follow)], text: "You walk to the yellow arrow by yourself."), FloorControl(caps: [.key(finder)], text: "You look through the film camera."), FloorControl(caps: [.key(hands)], text: "You wave, applaud or dance."),
                FloorControl(caps: [.key(away)], text: "You look away from the other one."), FloorControl(caps: [.key(lower), .key(higher)], text: "You turn the ring or the wheel."),
            ]
        case .glass:
            return [
                FloorControl(caps: [.symbol("hand.point.up.left.fill")], text: "Push with your left thumb, and you walk.", step: .walk), FloorControl(caps: [.symbol("hand.draw.fill")], text: "Drag with your right thumb, and you turn your head.", step: .look),
                FloorControl(caps: [.symbol("hand.raised.fill")], text: "Go to somebody and touch the white button.", step: .talk), FloorControl(caps: [.symbol("hand.tap.fill")], text: "Tap the floor, a person or the yellow arrow, and you walk there by yourself."),
            ]
        case .pad:
            let left = FloorControl.Cap.symbol("lb.button.roundedbottom.horizontal.fill"), right = FloorControl.Cap.symbol("rb.button.roundedbottom.horizontal.fill")
            return [
                FloorControl(caps: [.symbol("l.joystick.fill")], text: "You walk. Press the stick to walk faster.", step: .walk), FloorControl(caps: [.symbol("r.joystick.fill")], text: "You turn your head.", step: .look),
                FloorControl(caps: [.symbol("a.circle.fill")], text: "Go to somebody and talk to them. It also does whatever the white button says.", step: .talk), FloorControl(caps: [.symbol("dpad.fill")], text: "Your answer, or how you say a line"),
                FloorControl(caps: [.symbol("r.joystick.press.down.fill")], text: "You walk to the yellow arrow by yourself."), FloorControl(caps: [.symbol("x.circle.fill")], text: "You look through the film camera."), FloorControl(caps: [.symbol("y.circle.fill")], text: "You wave, applaud or dance."),
                FloorControl(caps: [left], text: "You look away from the other one."), FloorControl(caps: [left, right], text: "You turn the ring or the wheel."),
            ]
        case .remote:
            return [
                FloorControl(caps: [.symbol("arrow.up.and.down")], text: "Swipe up, and you walk.", step: .walk), FloorControl(caps: [.symbol("arrow.left.and.right")], text: "Swipe to the side, and you turn.", step: .look),
                FloorControl(caps: [.symbol("appletvremote.gen4.fill")], text: "Go to somebody and press.", step: .talk),
            ]
        case .eyes:
            return [
                FloorControl(caps: [.symbol("hand.point.up.left.fill")], text: "Look to the left, pinch and pull, and you walk.", step: .walk), FloorControl(caps: [.symbol("hand.draw.fill")], text: "Look to the right, pinch and pull, and you turn your head.", step: .look),
                FloorControl(caps: [.symbol("hand.raised.fill")], text: "Go to somebody and touch the white button.", step: .talk), FloorControl(caps: [.symbol("hand.tap.fill")], text: "Tap the floor, a person or the yellow arrow, and you walk there by yourself."),
            ]
        }
    }
}

/// The caps of the keys, and what they do.
struct ControlCaps: View {
    var control: FloorControl
    var isLarge = false
    /// How many keys stand side by side in the longest line of the list. A finger is one picture, and its words stand right beside it.
    var most = 4

    private var side: CGFloat { px(isLarge ? 30 : 23) }

    var body: some View {
        HStack(spacing: px(isLarge ? 13 : 10)) {
            HStack(spacing: px(4)) { ForEach(control.caps, id: \.self) { cap($0) } }.environment(\.layoutDirection, .leftToRight).frame(minWidth: isLarge ? nil : px(26) * CGFloat(most), alignment: .leading)
            Text(control.text.said).font(.label(isLarge ? 16 : 13.5)).foregroundStyle(.white).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func cap(_ cap: FloorControl.Cap) -> some View {
        switch cap {
        case let .key(name): Text(verbatim: name).font(.gear(isLarge ? 17 : 13)).foregroundStyle(Theme.black).padding(.horizontal, px(5)).frame(minWidth: side, minHeight: side).background(.white.opacity(0.92), in: .rect(cornerRadius: px(5)))
        case let .symbol(name): Image(systemName: name).font(.symbol(isLarge ? 21 : 16)).foregroundStyle(.white).frame(minWidth: side, minHeight: side)
        }
    }
}
