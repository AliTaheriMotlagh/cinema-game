import StudioCore
import SwiftUI
import Wording

/// What somebody at work has on their belt: the picture of the film camera, and the needles that belong to the job.
struct FloorInstruments: View {
    @Environment(\.room) private var room
    var host: FloorHost
    /// Which of the two layouts these belong to: the one for a device that stands, or the one for a device that lies.
    var stands: Bool
    var showsPicture = true
    var showsNeedles = true

    /// - Parameter isLarge: For somebody who changes the picture, and has to see what became of it.
    static func width(in room: CGSize, isLarge: Bool = false) -> CGFloat { room.isTall ? min(room.width * (isLarge ? 0.62 : 0.56), px(isLarge ? 300 : 240)) : min(room.width * (isLarge ? 0.33 : 0.27), px(isLarge ? 430 : 330)) }

    var body: some View {
        let width = Self.width(in: room, isLarge: host.board != nil)
        VStack(alignment: .trailing, spacing: px(6)) {
            if showsPicture, host.isFeedWanted { LivePicture(host: host, stands: stands).frame(width: width, height: width * 9 / 16) }
            if showsNeedles, !host.needles.isEmpty {
                VStack(spacing: px(7)) { ForEach(host.needles) { NeedleScale(host: host, needle: $0) } }.monitorPanel(9).frame(width: min(width, px(250)))
            }
        }
    }
}

/// The place where the renderer lays the little picture in, with the frame round it.
struct LivePicture: View {
    var host: FloorHost
    var stands: Bool

    /// Whose picture it is: of the film as it was, or of what the player has made of it.
    private var status: String {
        if host.isPhotograph { return say("The last take") }
        if host.task?.id == "set.finder" { return say("The film") }
        guard let board = host.board else { return host.isRolling ? say("REC") : say("STBY") }
        return board.isComparing || board.changed.isEmpty && board.about == nil ? say("The film") : say("Your version")
    }

    var body: some View {
        Color.clear
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { host.panes[stands] = $0 }
            .overlay { Rectangle().stroke(host.isRolling ? Theme.record : .white.opacity(0.55), lineWidth: px(1.5)) }
            .overlay(alignment: .topLeading) {
                HStack(spacing: px(4)) {
                    Circle().fill(host.isRolling ? Theme.record : .white.opacity(0.45)).frame(width: px(6))
                    Text(status).font(.gear(10)).foregroundStyle(.white)
                }
                .padding(.horizontal, px(5)).padding(.vertical, px(2)).background(.black.opacity(0.5), in: .rect(cornerRadius: px(3))).padding(px(5))
            }
            .overlay(alignment: .bottom) {
                if host.board?.isInPicture == true {
                    Text(say("You are in the picture")).font(.label(11.5)).foregroundStyle(Theme.black).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, px(8)).padding(.vertical, px(3)).background(Theme.lamp, in: .capsule).padding(px(6)).transition(.opacity).accessibilityIdentifier("inPicture")
                }
            }
            .animation(.easeOut(duration: 0.2), value: host.board?.isInPicture)
            .onDisappear { host.panes[stands] = nil }
            .accessibilityElement().accessibilityLabel(host.isPhotograph ? say("The photograph of the last take") : say("What the film camera sees")).accessibilityIdentifier("livePicture")
    }
}

/// A needle on its scale: green is where it belongs. When it may stand anywhere there is no green. The value moves with every
/// picture, so it is drawn and not laid out.
struct NeedleScale: View {
    @Environment(Stage.self) private var stage
    var host: FloorHost
    var needle: FloorHost.Needle

    var body: some View {
        VStack(spacing: px(3)) {
            Text(needle.label).font(.label(12)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, alignment: .leading)
            Canvas { [picture = stage.pictures] context, size in
                guard picture >= 0, let gauge = host.day?.world.gauges.first(where: { $0.id == needle.id }) else { return }
                let high = px(7), bar = CGRect(x: 0, y: size.height - high, width: size.width, height: high), isGood = gauge.good.contains(gauge.value)
                let good = CGRect(x: size.width * gauge.good.lowerBound, y: bar.minY, width: size.width * (gauge.good.upperBound - gauge.good.lowerBound), height: high)
                context.fill(Path(roundedRect: bar, cornerRadius: high / 2), with: .color(.white.opacity(0.16)))
                if gauge.good != 0 ... 1 { context.fill(Path(roundedRect: good, cornerRadius: high / 2), with: .color(Theme.good.opacity(0.45))) }
                let x = min(size.width - px(2), max(px(2), size.width * gauge.value))
                context.fill(Path(roundedRect: CGRect(x: x - px(1.75), y: bar.minY - px(4), width: px(3.5), height: high + px(4)), cornerRadius: px(1.5)), with: .color(isGood ? .white : Theme.record))
                if !gauge.text.isEmpty { context.draw(Text(gauge.text).font(.gear(12)).foregroundStyle(isGood ? .white : Theme.record), at: CGPoint(x: size.width, y: 0), anchor: .topTrailing) }
            }
            .frame(height: px(24)).keepsItsSides()
        }
        .accessibilityElement().accessibilityLabel(needle.label).accessibilityValue(host.day?.world.gauges.first { $0.id == needle.id }?.text ?? "").accessibilityIdentifier("needle.\(needle.id)")
    }
}

/// How high the finder is held: three buttons at the edge of the picture.
struct FinderHeights: View {
    var host: FloorHost

    private static let symbols = ["arrow.up.right", "eye", "arrow.down.right"]

    var body: some View {
        VStack(spacing: px(10)) {
            // The highest at the top, as in the room.
            ForEach(Array(host.choices.enumerated()).filter { $0.element.id.hasPrefix("level.") }.reversed(), id: \.element.id) { i, choice in
                VStack(spacing: px(3)) {
                    MonitorButton(symbol: Self.symbols[min(i, 2)], label: choice.title, isOn: choice.isOn) { host.choose(i) }.accessibilityIdentifier("answer.\(choice.id)")
                    if host.hands.hasNames { KeyCap(i: i, host: host) }
                }
            }
        }
    }
}
