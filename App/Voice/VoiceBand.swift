import SoundLab
import SwiftUI
import Wording

/// What a take looks like: how loud, how high, and where each word is.
nonisolated struct VoiceTrace: Sendable {
    var level: [Float] = []
    /// 0 is the lowest place of the melody, 1 the highest, and nothing where there is no voice.
    var melody: [Float?] = []
    var words: [(text: String, start: Double, end: Double)] = []
    var duration = 0.0

    init(_ listening: Listening, _ text: String, _ words: [(range: Range<String.Index>, start: Double, end: Double)], from: Double = 0, to: Double? = nil) {
        let end = to ?? Double(listening.count) / Listening.pace, first = max(0, Int(from * Listening.pace)), last = min(listening.count, Int(end * Listening.pace))
        guard last > first else { return }
        duration = end - from
        let top = listening.level.max() ?? -20, voiced = (first ..< last).filter { listening.pitch[$0] > 0 && listening.isSpeech($0) }.map { log2(listening.pitch[$0]) }.sorted()
        let low = voiced.isEmpty ? 0 : voiced[voiced.count / 20], high = voiced.isEmpty ? 1 : max(voiced[voiced.count * 19 / 20], low + 0.35)
        level = (first ..< last).map { min(max((listening.level[$0] - top + 38) / 38, 0), 1) }
        melody = (first ..< last).map { listening.pitch[$0] > 0 && listening.isSpeech($0) ? min(max((log2(listening.pitch[$0]) - low) / (high - low), -0.1), 1.1) : nil }
        self.words = words.map { (String(text[$0.range]), $0.start - from, $0.end - from) }
    }

    /// Somebody's take, from just before the first word to just after the last.
    init(_ heard: Heard) {
        let span = heard.listening.span
        self.init(heard.listening, heard.text, heard.words, from: max(0, Double(span.lowerBound) / Listening.pace - 0.05), to: Double(span.upperBound) / Listening.pace + 0.08)
    }
}

/// The band that runs under the picture in a dubbing room: the words in their time, and the voice below them.
struct VoiceBand: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var trace: VoiceTrace
    var colour = Theme.lamp
    /// The word that is written larger than the others.
    var strong: Int?
    /// Seconds that the band is long. Two bands of the same length can be compared.
    var length: Double?
    /// Where the voice is now, in seconds.
    var clock: (() -> Double?)?
    /// On a phone two bands and what there is to say about them have to fit under each other.
    var isLow = false
    /// The second of two bands with the same words shows only the one that was meant.
    var showsWords = true
    var hear: Hear?

    /// What plays the voice again, at the head of its band.
    struct Hear {
        var label: String
        var id: String
        var isPlaying: Bool
        var action: () -> Void
    }

    /// The rows of the words, and where the voice begins below them.
    private var rows: (first: Double, second: Double, under: Double) { !isLow ? (px(13), px(33), px(48)) : showsWords ? (px(9), px(26), px(36)) : strong != nil ? (px(9), px(9), px(18)) : (0, 0, 0) }

    var body: some View {
        HStack(spacing: px(8)) {
            if let hear {
                Button(action: hear.action) {
                    Image(systemName: hear.isPlaying ? "waveform" : "play.fill").font(.symbol(17)).foregroundStyle(colour).frame(width: px(44), height: px(44)).background(.white.opacity(0.1), in: .circle).contentShape(.circle)
                }
                .buttonStyle(Press()).accessibilityLabel(hear.label.said).accessibilityIdentifier(hear.id)
            }
            band
        }
        .padding(.horizontal, px(isLow ? 8 : 12)).padding(.vertical, px(isLow ? 5 : 8)).background(Theme.black.opacity(0.6), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line))
    }

    private var band: some View {
        // The band runs the way the words are read.
        let isMirrored = Wording.language.isRightToLeft, rows = rows
        return TimelineView(.animation(minimumInterval: 1 / 30, paused: clock == nil)) { _ in
            Canvas { context, size in
                let full = max(length ?? trace.duration, 0.3), now = clock?()
                func x(_ time: Double) -> Double { let share = time / full * size.width; return isMirrored ? size.width - share : share }
                let tall: Double = (size.height - rows.under) * 0.88, base: Double = rows.under + (size.height - rows.under) / 2, step = max(1, Int(full * Listening.pace * px(4) / size.width))
                for i in stride(from: 0, to: trace.level.count, by: step) {
                    let peak = Double(trace.level[i ..< min(i + step, trace.level.count)].max() ?? 0), time = Double(i) / Listening.pace, height = max(px(2), peak * tall)
                    let isPast = now.map { time <= $0 } ?? true, bar = CGRect(x: x(time) - px(1.2), y: base - height / 2, width: px(2.4), height: height)
                    context.fill(Path(roundedRect: bar, cornerRadius: px(1.2)), with: .color(colour.opacity(isPast ? 0.75 : 0.28)))
                }
                var line = Path(), isDrawing = false
                for i in stride(from: 0, to: trace.melody.count, by: 2) {
                    guard let height = trace.melody[i] else { isDrawing = false; continue }
                    let up: Double = base + tall * 0.42 - Double(height) * tall * 0.84, point = CGPoint(x: x(Double(i) / Listening.pace), y: up)
                    if isDrawing { line.addLine(to: point) } else { line.move(to: point); isDrawing = true }
                }
                context.stroke(line, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: px(2), lineCap: .round, lineJoin: .round))
                // Two rows, so that short words do not sit on each other.
                for (i, word) in trace.words.enumerated() {
                    context.fill(Path(CGRect(x: x(word.start) - px(0.5), y: base - tall / 2, width: px(1), height: tall)), with: .color(.white.opacity(0.18)))
                    let isStrong = i == strong, isNow = now.map { word.start <= $0 && $0 < word.end } ?? false
                    guard showsWords || isStrong else { continue }
                    let tone: Color = isStrong ? Theme.lamp : isNow ? .white : .white.opacity(0.72), text = context.resolve(Text(word.text).font(.label(isStrong ? (isLow ? 17 : 20) : isLow ? 13.5 : 15)).foregroundStyle(tone))
                    let wide: Double = text.measure(in: size).width, centre: Double = x((word.start + word.end) / 2), middle: Double = min(max(centre, wide / 2), size.width - wide / 2)
                    context.draw(text, at: CGPoint(x: middle, y: i % 2 == 0 ? rows.first : rows.second))
                }
                if let now, now >= 0, now <= full { context.fill(Path(CGRect(x: x(now) - px(1), y: 0, width: px(2), height: size.height)), with: .color(Theme.record)) }
            }
        }
        .frame(height: !isLow ? px(100) : rows.under + px(showsWords ? 40 : 34))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement().accessibilityLabel(trace.words.map(\.text).joined(separator: " "))
    }
}
