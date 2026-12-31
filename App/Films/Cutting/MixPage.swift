import SoundLab
import StudioCore
import SwiftUI
import Wording

extension Reel.Stem {
    var title: String {
        switch self {
        case .voices: "Voices"
        case .room: "The air of the place"
        case .foley: "Steps and noises"
        case .music: "Music"
        }
    }

    var tone: Color {
        switch self {
        case .voices: Theme.lamp
        case .room: Timeline.airTone
        case .foley: Theme.good
        case .music: Timeline.musicTone
        }
    }

    /// How far its fader goes, in dB.
    var reach: ClosedRange<Double> { self == .voices ? -24 ... 9 : self == .music ? -36 ... 6 : -30 ... 9 }
}

/// What the mix is like just now, in words.
struct MixCheck: View {
    @Environment(Bench.self) private var bench
    var desk: SceneDesk

    var body: some View {
        PanelScroll {
            VStack(alignment: .leading, spacing: px(9)) {
                Text(say("Is it right?")).font(.label(13)).foregroundStyle(Theme.dim)
                if let report = desk.report {
                    ForEach(MixAdvice.of(report, isSilent: bench.film.isSilent)) { advice in
                        Label { Text(advice.text.said).font(.label(14)).fixedSize(horizontal: false, vertical: true) } icon: {
                            Image(systemName: advice.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.symbol(15)).foregroundStyle(advice.isGood ? Theme.good : Theme.lamp)
                        }
                        .accessibilityElement(children: .combine).accessibilityIdentifier("advice.\(advice.id).\(advice.isGood ? "good" : "bad")")
                    }
                } else { ProgressView().tint(.white) }
            }
            .padding(px(10)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .reads().background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
    }
}

/// What does not belong to one track.
struct MixPanel: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var desk: SceneDesk

    var body: some View {
        PanelHead(title: say("The balance"), note: room.isShallow ? nil : say("The faders below hold for the whole film. First the voices, then everything else as loud as it can be without covering a word."))
        Fader(title: "Music steps back under voices", value: Binding { bench.film.mix.duck } set: { new in bench.editFilm(as: "duck") { $0.mix.duck = new } }, range: 0 ... 18, label: { say("\($0, digits: 0) dB") })
        Text(say("As soon as somebody speaks, the music goes down by this much. Mixers call it ducking.")).font(.label(12.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        PanelButton(title: "The company's mix", symbol: "arrow.counterclockwise") { bench.editFilm { $0.mix = MixSettings() } }.accessibilityIdentifier("autoMix")
    }
}

/// Four faders, each beside a needle that shows what really comes through.
struct MixBoard: View {
    @Environment(\.room) private var room
    var desk: SceneDesk

    var body: some View {
        let height = Timeline.height(.sound, room)
        if room.isNarrow {
            Grid(horizontalSpacing: px(6), verticalSpacing: px(6)) {
                GridRow { MixStrip(stem: .voices, desk: desk); MixStrip(stem: .foley, desk: desk) }
                GridRow { MixStrip(stem: .room, desk: desk); MixStrip(stem: .music, desk: desk) }
            }
            .frame(height: height * 1.7)
        } else {
            HStack(spacing: px(6)) { ForEach([Reel.Stem.voices, .foley, .room, .music], id: \.self) { MixStrip(stem: $0, desk: desk) } }.frame(height: height)
        }
    }
}

private struct MixStrip: View {
    @Environment(Bench.self) private var bench
    var stem: Reel.Stem
    var desk: SceneDesk
    @State private var origin: Double?

    private var value: Double { bench.film.mix[stem] }
    private var share: Double { (value - stem.reach.lowerBound) / (stem.reach.upperBound - stem.reach.lowerBound) }
    private func set(_ share: Double) {
        let new = stem.reach.lowerBound + min(max(share, 0), 1) * (stem.reach.upperBound - stem.reach.lowerBound)
        bench.editFilm(as: "fader.\(stem.rawValue)") { $0.mix[stem] = new }
    }

    var body: some View {
        let isMuted = bench.film.mix.isMuted(stem), isSolo = desk.solo == stem
        HStack(spacing: px(7)) {
            fader.opacity(isMuted ? 0.4 : 1)
            Needle(desk: desk, stem: stem).frame(width: px(9))
            VStack(alignment: .leading, spacing: px(5)) {
                Text(stem.title.said).font(.label(13)).foregroundStyle(stem.tone).lineLimit(2).minimumScaleFactor(0.75).fixedSize(horizontal: false, vertical: true)
                Text(isMuted ? say("Off") : SoundPanel.decibels(value)).font(.gear(17)).lineLimit(1).minimumScaleFactor(0.7).accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(spacing: px(5)) {
                    key("speaker.slash.fill", say("Silence: \(stem.title)"), "mute.\(stem.rawValue)", isOn: isMuted, Theme.record) { bench.editFilm { $0.mix.mute(stem, !isMuted) } }
                    key("headphones", say("Only this: \(stem.title)"), "solo.\(stem.rawValue)", isOn: isSolo, Theme.lamp) { desk.solo = isSolo ? nil : stem }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).reads()
        }
        .padding(px(6)).background(.black.opacity(0.3), in: .rect(cornerRadius: px(7)))
    }

    private func key(_ symbol: String, _ label: String, _ id: String, isOn: Bool, _ tone: Color, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.click() } label: {
            Image(systemName: symbol).font(.symbol(13, .semibold)).foregroundStyle(isOn ? Theme.black : .white).frame(maxWidth: px(48), minHeight: px(36)).background(isOn ? tone : .white.opacity(0.13), in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(label).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier(id)
    }

    private var fader: some View {
        VStack(spacing: px(3)) {
            if !Device.canPoint { HoldStep(symbol: "plus") { set(share + 0.03) } }
            GeometryReader { g in
                let cap = px(22), travel = max(g.size.height - cap, 1), zero = -stem.reach.lowerBound / (stem.reach.upperBound - stem.reach.lowerBound)
                ZStack(alignment: .bottom) {
                    Capsule().fill(.black).frame(width: px(5))
                    // The line at which nothing is made louder or softer.
                    Rectangle().fill(.white.opacity(0.35)).frame(height: 1).offset(y: -zero * travel - cap / 2)
                    RoundedRectangle(cornerRadius: px(4)).fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.62)], startPoint: .top, endPoint: .bottom)).overlay(Rectangle().fill(Theme.record).frame(height: 2)).frame(height: cap).shadow(color: .black.opacity(0.5), radius: 3, y: 2).offset(y: -share * travel)
                }
                .frame(maxWidth: .infinity).contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let from = origin ?? share
                    if origin == nil { Haptics.click() }
                    origin = from
                    set(from - touch.translation.height / travel)
                }.onEnded { _ in origin = nil })
                #endif
                #if os(macOS)
                .onScroll { set(share + $0.height * 0.003) }
                #endif
            }
            if !Device.canPoint { HoldStep(symbol: "minus") { set(share - 0.03) } }
        }
        .frame(width: px(38))
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(stem.title.said).accessibilityValue(SoundPanel.decibels(value)).accessibilityAdjustableAction { set(share + ($0 == .increment ? 0.05 : -0.05)) }.accessibilityIdentifier("channel.\(stem.rawValue)")
    }
}

/// How loud a track is at this very moment.
private struct Needle: View {
    var desk: SceneDesk
    var stem: Reel.Stem

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !desk.isPlaying)) { _ in
            Canvas { context, size in
                // From -54 dB at the foot to 0 at the top.
                let level = min(max((desk.needle(stem) + 54) / 54, 0), 1), count = Int(size.height / px(5))
                for i in 0 ..< max(count, 1) {
                    let share = Double(i) / Double(max(count, 1)), box = CGRect(x: 0, y: size.height - Double(i + 1) * px(5), width: size.width, height: px(3.6))
                    let tone: Color = share > 0.92 ? Theme.record : share > 0.78 ? Theme.lamp : Theme.good
                    context.fill(Path(roundedRect: box, cornerRadius: 1), with: .color(share < level ? tone : .white.opacity(0.1)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
