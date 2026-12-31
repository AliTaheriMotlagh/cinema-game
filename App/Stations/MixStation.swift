import FilmScience
import QuartzCore
import SoundLab
import StudioCore
import SwiftUI
import Wording

/// Faders whose results pull against each other: a mix, a score, a budget, a jump.
struct MixStation: View {
    @Environment(\.room) private var size
    @Environment(Game.self) private var game
    @Environment(\.timeIsUp) private var timeIsUp
    var lesson: Lesson
    var mix: MixLesson
    var isLive: Bool
    var finish: (Take) -> Void

    @State private var values: [Double]
    @State private var helps = 0
    @State private var isShowing = false
    @State private var sound: Task<Void, Never>?
    /// What the loudspeakers play, for the meters and the notes.
    @State private var loop: Loop?

    /// Something that plays over and over again.
    struct Loop {
        var tracks: [LevelMap]
        var began: Double
        var lasts: Double
        var time: Double { (CACurrentMediaTime() - began).truncatingRemainder(dividingBy: max(lasts, 0.1)) }
    }

    init(lesson: Lesson, mix: MixLesson, isLive: Bool, finish: @escaping (Take) -> Void) {
        self.lesson = lesson
        self.mix = mix
        self.isLive = isLive
        self.finish = finish
        _values = State(initialValue: mix.controls.map(\.start))
    }

    private var readings: [MixLesson.Reading] { mix.model(values) }
    private var isTight: Bool { size.isShallow }
    private var handles: CGFloat { Device.canPoint ? 0 : 84 }

    var body: some View {
        let readings = readings, met = readings.count { $0.isMet }
        VStack(spacing: px(isTight ? 8 : 16)) {
            HStack(spacing: px(10)) {
                BackButton(symbol: "xmark")
                Text(mix.prompt.said).font(.title(isTight ? 19 : 24)).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                Spacer(minLength: px(6))
                MonitorButton(symbol: "lightbulb", label: say("Show me. Costs \(Scoring.helpCost) points"), isOn: isShowing, action: show).accessibilityIdentifier("showMe").comesLast()
                ActionButton(title: met == readings.count ? say("Print it") : say("\(met) of \(readings.count) are right"), symbol: met == readings.count ? "checkmark" : "record.circle", tint: met == readings.count ? .white : .white.opacity(0.55)) {
                    hand()
                }
                .accessibilityIdentifier("print")
            }
            .remoteRegion()
            advice
            let layout = size.width > size.height * 1.05 ? AnyLayout(HStackLayout(spacing: px(14))) : AnyLayout(VStackLayout(spacing: px(14)))
            layout {
                picture(readings).frame(maxWidth: .infinity, maxHeight: size.isTall ? size.height * 0.34 : .infinity)
                VStack(spacing: px(isTight ? 4 : 12)) { ForEach(readings, id: \.label) { ReadingBar(reading: $0) } }.frame(maxWidth: size.isTall ? .infinity : px(isTight ? 330 : 420))
            }
            HStack(spacing: px(10)) {
                ForEach(mix.controls.indices, id: \.self) { i in
                    ChannelFader(control: mix.controls[i], value: $values[i])
                }
            }
            // The buttons of a remote stand above and below each fader. On a phone the faders give way, so that the top stays on the glass.
            .frame(minHeight: px(isTight ? 112 : 250 + handles), maxHeight: px((isTight ? 156 : 250) + handles)).remoteRegion()
            if size.isTall { Spacer(minLength: 0) }
        }
        .padding(.horizontal, px(14)).padding(.vertical, px(8))
        .background(Theme.slate.ignoresSafeArea())
        .disabled(isShowing)
        .onChange(of: isLive) { isLive ? listen() : hush() }
        .onChange(of: values) { adjust() }
        .onChange(of: met) { old, new in if new > old, isLive { Haptics.success() } }
        .onDisappear(perform: hush)
        .onChange(of: timeIsUp) { if timeIsUp { hand() } }
    }

    /// What to do next, in one sentence. The fader has a name, and the ear finds out which way.
    private var advice: some View {
        let next = mix.next(for: values)
        return Label {
            Text(words(next)).font(.label(isTight ? 14.5 : 17)).lineLimit(isTight ? 1 : 2).minimumScaleFactor(0.75)
        } icon: { Image(systemName: next == nil ? "checkmark.circle.fill" : "ear").font(.symbol(isTight ? 14 : 16)) }
            .foregroundStyle(next == nil ? Theme.good : Theme.lamp).frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityIdentifier("advice")
    }

    private func words(_ next: MixLesson.Step?) -> String {
        guard let next else { return say("Everything is right. You can keep it.") }
        let fader = mix.controls[next.control].title
        if let reading = next.reading { return say("\(reading.label): \(reading.place). Try the fader “\(fader)”.") }
        return next.isUp ? say("First push “\(fader)” up.") : say("First pull “\(fader)” down.")
    }

    /// The meters move with the sound, and a line runs through the notes.
    @ViewBuilder private func picture(_ readings: [MixLesson.Reading]) -> some View {
        if mix.preview == .mix {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: loop == nil)) { _ in
                let time = loop?.time ?? 0
                MixPicture(lesson: lesson.id, controls: mix.controls, values: values, readings: readings, needles: values.indices.map { i in
                    guard let track = loop?.tracks, track.indices.contains(i) else { return -100 }
                    return track[i].needle(at: time) + values[i] - Self.headroom
                })
            }
        } else {
            MixPicture(lesson: lesson.id, controls: mix.controls, values: values, readings: readings).overlay {
                if mix.preview == .score, let loop {
                    TimelineView(.animation) { _ in
                        GeometryReader { g in Rectangle().fill(Theme.record).frame(width: px(2)).offset(x: px(10) + (g.size.width - px(20)) * loop.time / loop.lasts) }
                    }
                    .keepsItsSides().padding(.vertical, px(6)).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
    }

    private func hand() { finish(Take(score: Scoring.helped(Scoring.mix(readings), helps: helps), notes: Review.mix(readings, helps: helps), picture: nil)) }

    private func show() {
        guard !isShowing else { return }
        helps += 1
        let mine = values
        isShowing = true
        Task {
            withAnimation(.easeInOut(duration: 0.8)) { values = mix.solution }
            try? await Task.sleep(for: .seconds(2.8))
            withAnimation(.easeInOut(duration: 0.5)) { values = mine }
            try? await Task.sleep(for: .milliseconds(500))
            isShowing = false
        }
    }

    // MARK: What the speakers do

    /// Loudness each stem has with its fader at zero, as the lesson's own arithmetic assumes.
    private nonisolated static let base = [-23.0, -38, -32, -24]
    /// Room above zero on every fader. Players cannot go louder than one, so stems start this much hotter.
    private nonisolated static let headroom = 12.0

    private func listen() {
        hush()
        switch mix.preview {
        case .mix:
            sound = Task {
                guard let (film, index) = try? await game.rehearsal(of: "murder1"), let plan = try? await Soundtrack.plan(film, company: game.company, only: index) else { return }
                let stems = await Soundtrack.stems(plan)
                let (levelled, maps) = await Task.detached { () -> ([Audio], [LevelMap]) in
                    let all = zip(stems, Self.base).map { Loudness.normalized($0, to: $1 + Self.headroom) }
                    return (all, all.map(LevelMap.init))
                }.value
                guard !Task.isCancelled else { return }
                game.sound.loop(levelled)
                loop = Loop(tracks: maps, began: CACurrentMediaTime(), lasts: levelled.first?.duration ?? 1)
                adjust()
            }
        case .score: adjust()
        case .none, .budget: break
        }
    }

    private func adjust() {
        guard isLive else { return }
        switch mix.preview {
        case .mix: for (i, v) in values.enumerated() { game.sound.setStem(i, gain: Decibel.gain(v - Self.headroom)) }
        case .score:
            // The composer waits for the hand to stop, then plays the new version.
            sound?.cancel()
            let settings = ScoreSettings(tempo: values[0], minor: values[1], tension: values[2], density: values[3], seed: 2)
            sound = Task {
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
                let audio = await Task.detached { SoundKit.shared.score(settings, seconds: 18) }.value
                guard !Task.isCancelled else { return }
                game.sound.loop([audio])
                game.sound.setStem(0, gain: 0.9)
                loop = Loop(tracks: [], began: CACurrentMediaTime(), lasts: audio.duration)
            }
        case .none, .budget: break
        }
    }

    private func hush() {
        sound?.cancel()
        loop = nil
        game.sound.stopStems()
    }
}

/// One reading with the window it has to land in.
struct ReadingBar: View {
    @Environment(\.room) private var room
    var reading: MixLesson.Reading

    /// The window sits in the middle of the bar and takes up two fifths of it.
    private func place(_ v: Double) -> Double {
        let low = reading.target.lowerBound, high = reading.target.upperBound, span = max(high - low, 1e-6)
        return min(max(0.3 + (v - low) / span * 0.4, 0.01), 0.99)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: px(room.isShallow ? 1 : 3)) {
            HStack {
                Text(reading.label.said).font(.label(room.isShallow ? 13.5 : 14)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: px(4))
                Text(reading.place.said).font(.label(room.isShallow ? 13 : 14)).foregroundStyle(reading.isMet ? Theme.good : Theme.lamp)
                Text(reading.text).font(.gear(room.isShallow ? 14 : 17)).foregroundStyle(.white.opacity(0.6)).contentTransition(.numericText())
            }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule().fill(Theme.good.opacity(reading.isMet ? 0.5 : 0.24)).frame(width: g.size.width * 0.4).offset(x: g.size.width * 0.3)
                    Capsule().fill(reading.isMet ? .white : Theme.lamp).frame(width: px(5), height: px(15)).offset(x: place(reading.value) * g.size.width - px(2.5))
                }
            }
            .frame(height: px(9))
            .keepsItsSides()
            .animation(.snappy(duration: 0.18), value: reading.value)
        }
        .accessibilityElement().accessibilityLabel(reading.label.said).accessibilityValue(reading.text + say(", ") + reading.place.said).accessibilityIdentifier("reading.\(reading.label)")
    }
}

/// A long fader from a mixing console.
struct ChannelFader: View {
    @Environment(\.room) private var room
    var control: MixLesson.Control
    @Binding var value: Double
    @State private var origin: Double?

    private var span: Double { control.range.upperBound - control.range.lowerBound }
    private var share: Double { (value - control.range.lowerBound) / span }
    private func set(_ s: Double) { value = control.range.lowerBound + min(max(s, 0), 1) * span }

    var body: some View {
        VStack(spacing: px(4)) {
            Text(MixLesson.format(value, unit: control.unit)).font(.gear(19)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            if !Device.canPoint { HoldStep(symbol: "plus") { set(share + 0.025) } }
            GeometryReader { g in
                let cap = px(26), travel = max(g.size.height - cap, 1)
                ZStack(alignment: .bottom) {
                    Canvas { context, size in
                        for i in 0 ... 10 {
                            let y = cap / 2 + travel * CGFloat(i) / 10, w = size.width * (i.isMultiple(of: 5) ? 0.5 : 0.32)
                            context.stroke(Path { $0.move(to: CGPoint(x: (size.width - w) / 2, y: y)); $0.addLine(to: CGPoint(x: (size.width + w) / 2, y: y)) }, with: .color(.white.opacity(0.18)), lineWidth: 1)
                        }
                        context.fill(Path(roundedRect: CGRect(x: size.width / 2 - 2.5, y: 0, width: 5, height: size.height), cornerRadius: 2.5), with: .color(.black))
                    }
                    RoundedRectangle(cornerRadius: px(4)).fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.62)], startPoint: .top, endPoint: .bottom)).overlay(Rectangle().fill(Theme.record).frame(height: 2))
                        .frame(width: min(g.size.width * 0.7, px(58)), height: cap).shadow(color: .black.opacity(0.5), radius: 4, y: 3).offset(y: -share * travel)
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
            if !Device.canPoint { HoldStep(symbol: "minus") { set(share - 0.025) } }
            Text(control.title.said).font(.label(13)).foregroundStyle(Theme.dim).lineLimit(room.isShallow ? 1 : 2).multilineTextAlignment(.center).minimumScaleFactor(0.65).frame(height: px(room.isShallow ? 18 : 32))
        }
        .padding(px(6)).frame(maxWidth: px(150)).background(.black.opacity(0.28), in: .rect(cornerRadius: px(6)))
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(control.title.said).accessibilityValue(MixLesson.format(value, unit: control.unit))
        .accessibilityAdjustableAction { set(share + ($0 == .increment ? 0.05 : -0.05)) }.accessibilityIdentifier("channel.\(control.id)")
    }
}

/// What the numbers mean, drawn: a jump, a purse, a level, a score or a row of meters.
struct MixPicture: View {
    @Environment(\.layoutDirection) private var direction
    var lesson: String
    var controls: [MixLesson.Control]
    var values: [Double]
    var readings: [MixLesson.Reading]
    /// How loud every track is just now, in dB, where something plays.
    var needles: [Double]?

    var body: some View {
        Canvas { context, size in
            switch lesson {
            case "st.fall": jump(context, size)
            case "pr.budget", "mk.release": purse(context, size)
            case "so.level": level(context, size)
            case "wr.secret": secret(context, size)
            case "ac.small": nod(context, size)
            case "cm.score", "cm.against": Self.score(ScoreSettings(tempo: values[0], minor: values[1], tension: values[2], density: values[3], seed: 2), context, size)
            default: meters(context, size)
            }
        }
        .padding(px(10)).background(.black.opacity(0.34), in: .rect(cornerRadius: px(8)))
        .animation(.snappy(duration: 0.2), value: values)
        .keepsItsSides()
        .accessibilityHidden(true)
    }

    /// The arc of the jump, the mat, and where the body lands on it.
    private func jump(_ context: GraphicsContext, _ size: CGSize) {
        let a = values[1] * .pi / 180, vx = values[0] * cos(a), vy = values[0] * sin(a), roof = 2.0
        let metre = min(size.width / 11, size.height / 5.2), ground = size.height - metre * 0.5, start = metre * 1.5
        func place(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: start + x * metre, y: ground - y * metre) }
        context.fill(Path(CGRect(x: 0, y: place(0, roof).y, width: start, height: size.height)), with: .color(Color(red: 0.42, green: 0.24, blue: 0.2)))
        context.fill(Path(CGRect(x: 0, y: ground, width: size.width, height: size.height - ground)), with: .color(.white.opacity(0.12)))
        let good = readings[0].isMet
        context.fill(Path(roundedRect: CGRect(x: place(5, 0).x, y: place(0, values[2]).y, width: metre * 2, height: values[2] * metre), cornerRadius: 4), with: .color(good ? Theme.good.opacity(0.75) : Theme.lamp.opacity(0.75)))
        let time = (vy + (vy * vy + 2 * 9.81 * roof).squareRoot()) / 9.81
        var arc = Path()
        for i in 0 ... 40 {
            let t = time * Double(i) / 40, p = place(vx * t, roof + vy * t - 4.905 * t * t)
            if i == 0 { arc.move(to: p) } else { arc.addLine(to: p) }
        }
        context.stroke(arc, with: .color(.white), style: StrokeStyle(lineWidth: px(2), dash: [6, 5]))
        let end = place(vx * time, 0)
        context.fill(Path(ellipseIn: CGRect(x: end.x - px(7), y: end.y - px(7), width: px(14), height: px(14))), with: .color(good ? Theme.good : Theme.record))
        context.draw(Image(systemName: "figure.run"), in: CGRect(x: start - metre * 0.75, y: place(0, roof).y - metre * 0.72, width: metre * 0.6, height: metre * 0.7))
        for m in 1 ... 9 { context.draw(Text(numeral(m)).font(.gear(13)).foregroundStyle(.white.opacity(0.5)), at: CGPoint(x: place(Double(m), 0).x, y: ground + px(9))) }
    }

    private static let inks: [Color] = [Color(red: 0.96, green: 0.80, blue: 0.45), Color(red: 0.62, green: 0.79, blue: 0.93), Color(red: 0.70, green: 0.87, blue: 0.66), Color(red: 0.95, green: 0.68, blue: 0.58), Color(red: 0.82, green: 0.70, blue: 0.90), .white]

    /// Money as one long bar: what is spent, on what, and what is left.
    private func purse(_ context: GraphicsContext, _ size: CGSize) {
        let limit = readings.first { $0.label.hasPrefix("Total") }?.target.upperBound ?? 200
        let total = values.reduce(0, +), scale = size.width / CGFloat(max(limit * 1.25, total)), tall = min(size.height * 0.5, px(74)), top = (size.height - tall) / 2
        var x: CGFloat = 0
        for (i, v) in values.enumerated() {
            let box = CGRect(x: x, y: top, width: v * scale, height: tall)
            context.fill(Path(box.insetBy(dx: 1, dy: 0)), with: .color(Self.inks[i % Self.inks.count]))
            if box.width > px(40) { context.draw(Text(String(controls[i].title.said.prefix { $0 != "," && $0 != "،" })).font(.label(11)).foregroundStyle(Theme.black), in: box.insetBy(dx: px(5), dy: px(5))) }
            x += box.width
        }
        let edge = limit * scale
        context.stroke(Path { $0.move(to: CGPoint(x: edge, y: max(top - px(16), px(20)))); $0.addLine(to: CGPoint(x: edge, y: top + tall + px(16))) }, with: .color(total > limit ? Theme.record : .white), lineWidth: px(2.5))
        context.draw(Text(say("\(Int(limit))k")).font(.gear(18)).foregroundStyle(total > limit ? Theme.record : .white), at: CGPoint(x: edge, y: max(top - px(26), px(9))))
    }

    /// A line of dialogue between the noise and the ceiling.
    private func level(_ context: GraphicsContext, _ size: CGSize) {
        func y(_ db: Double) -> CGFloat { size.height * CGFloat(min(max(-db / 80, 0), 1)) }
        let noise = -100 + values[0], closer = -20 * log10(values[1] / 0.5), whisper = -78 + closer + values[0], shout = -42 + closer + values[0] - values[2]
        context.fill(Path(CGRect(x: 0, y: y(noise), width: size.width, height: size.height)), with: .color(Theme.record.opacity(0.25)))
        context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y(0))); $0.addLine(to: CGPoint(x: size.width, y: y(0))) }, with: .color(Theme.record), lineWidth: 2)
        let middle = size.height / 2
        for i in 0 ..< 90 {
            let t = Double(i) / 90, isShout = t > 0.62, db = isShout ? shout : whisper
            let wave = abs(sin(t * 61) * sin(t * 23 + 1)), tall = (size.height - y(min(db, 0))) * wave
            context.fill(Path(roundedRect: CGRect(x: size.width * t, y: middle - tall / 2, width: size.width / 130, height: max(tall, 2)), cornerRadius: 1), with: .color(db > 0 ? Theme.record : isShout ? .white : Theme.lamp))
        }
        context.draw(Text(say("whisper")).font(.label(12)).foregroundStyle(Theme.dim), at: CGPoint(x: size.width * 0.3, y: size.height - px(8)))
        context.draw(Text(say("shout")).font(.label(12)).foregroundStyle(Theme.dim), at: CGPoint(x: size.width * 0.8, y: size.height - px(8)))
    }

    /// The film as one line for each head: grey until they know, bright from then on. We sit in the first row.
    private func secret(_ context: GraphicsContext, _ size: CGSize) {
        let names = [say("We"), say("Haji Agha"), say("He forgives them")], minutes = controls[0].range.upperBound, left = px(8), width = size.width - left * 2
        let row = (size.height - px(20)) / 3, tall = min(row * 0.46, px(34))
        func x(_ minute: Double) -> CGFloat { left + width * minute / minutes }
        // Between our knowing and hers lies the suspense.
        if values[1] > values[0] {
            let box = CGRect(x: x(values[0]), y: 0, width: x(values[1]) - x(values[0]), height: row * 2)
            context.fill(Path(box), with: .color((readings[1].isMet ? Theme.good : Theme.lamp).opacity(0.16)))
            if box.width > px(96) { context.draw(Text(say("suspense")).font(.label(13)).foregroundStyle(readings[1].isMet ? Theme.good : Theme.lamp), at: CGPoint(x: box.midX, y: row)) }
        }
        for (i, name) in names.enumerated() {
            let y = row * (CGFloat(i) + 0.62) - tall / 2, bar = CGRect(x: left, y: y, width: width, height: tall)
            context.fill(Path(roundedRect: bar, cornerRadius: 3), with: .color(.white.opacity(0.1)))
            let known = CGRect(x: x(values[i]), y: y, width: max(left + width - x(values[i]), 2), height: tall)
            context.fill(Path(roundedRect: known, cornerRadius: 3), with: .color(Self.inks[i]))
            context.draw(Text(name).font(.label(12)).foregroundStyle(.white.opacity(0.8)), at: CGPoint(x: left, y: y - px(8)), anchor: .leading)
        }
        for m in stride(from: 0, through: Int(minutes), by: 2) {
            context.draw(Text(say("\(m) min")).font(.gear(12)).foregroundStyle(.white.opacity(0.45)), at: CGPoint(x: min(max(x(Double(m)), px(18)), size.width - px(22)), y: size.height - px(7)))
        }
    }

    /// His face as the lens sees it, at the top of the nod and at the bottom.
    private func nod(_ context: GraphicsContext, _ size: CGSize) {
        let tall = size.height, wide = min(size.width, tall * 1.85), frame = CGRect(x: (size.width - wide) / 2, y: 0, width: wide, height: tall)
        let face = tall * min(readings[0].value / 100, 1.6), travel = tall * readings[1].value / 100
        var inside = context
        inside.clip(to: Path(frame))
        inside.fill(Path(frame), with: .linearGradient(Gradient(colors: [Color(white: 0.16), Color(white: 0.07)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: tall)))
        for (shift, strength) in [(travel, 0.28), (0, 1.0)] {
            let middle = CGPoint(x: frame.midX, y: tall * 0.45 + shift), w = face * 0.74
            let skin = Color(red: 0.86, green: 0.68, blue: 0.56).opacity(strength)
            inside.fill(Path(roundedRect: CGRect(x: middle.x - face * 1.02, y: tall * 0.45 + face * 0.62, width: face * 2.04, height: tall * 2), cornerRadius: face * 0.42), with: .color(Color(red: 0.2, green: 0.22, blue: 0.26).opacity(strength)))
            inside.fill(Path(CGRect(x: middle.x - face * 0.17, y: middle.y + face * 0.3, width: face * 0.34, height: face * 0.42)), with: .color(skin))
            inside.fill(Path(ellipseIn: CGRect(x: middle.x - w / 2, y: middle.y - face / 2, width: w, height: face)), with: .color(skin))
            for side in [-1.0, 1] {
                inside.fill(Path(ellipseIn: CGRect(x: middle.x + side * w * 0.21 - face * 0.045, y: middle.y - face * 0.07, width: face * 0.09, height: face * 0.055)), with: .color(Theme.black.opacity(strength)))
            }
            inside.stroke(Path { $0.move(to: CGPoint(x: middle.x - w * 0.15, y: middle.y + face * 0.24)); $0.addLine(to: CGPoint(x: middle.x + w * 0.15, y: middle.y + face * 0.24)) }, with: .color(Theme.black.opacity(0.7 * strength)), lineWidth: max(1, face * 0.018))
        }
        context.stroke(Path(frame.insetBy(dx: 1, dy: 1)), with: .color(.white.opacity(0.5)), lineWidth: px(1.5))
        // The travel of the chin, as the focus puller would mark it.
        let chin = tall * 0.45 + face / 2, edge = frame.maxX - px(16), colour = readings[1].isMet ? Theme.good : Theme.lamp
        context.stroke(Path { $0.move(to: CGPoint(x: edge - px(8), y: chin)); $0.addLine(to: CGPoint(x: edge + px(8), y: chin)); $0.move(to: CGPoint(x: edge - px(8), y: chin + travel)); $0.addLine(to: CGPoint(x: edge + px(8), y: chin + travel)); $0.move(to: CGPoint(x: edge, y: chin)); $0.addLine(to: CGPoint(x: edge, y: chin + travel)) }, with: .color(colour), lineWidth: px(2))
    }

    /// The notes themselves, on a roll.
    static func score(_ settings: ScoreSettings, seconds: Double = 18, _ context: GraphicsContext, _ size: CGSize) {
        let notes = Score.compose(settings, seconds: seconds)
        for note in notes where (28 ... 90).contains(note.pitch) {
            let colour: Color = switch note.voice {
            case .piano: .white
            case .harp, .wind: Self.inks[0].opacity(0.8)
            case .line, .horn: Self.inks[3].opacity(0.75)
            case .strings: Self.inks[1].opacity(0.45)
            case .bass: Self.inks[4].opacity(0.6)
            case .pulse, .drum: Theme.record.opacity(0.8)
            }
            let y = size.height * (1 - CGFloat(note.pitch - 28) / 62), x = size.width * note.time / seconds
            context.fill(Path(roundedRect: CGRect(x: x, y: y, width: max(3, size.width * note.length / seconds - 1), height: max(2.5, size.height / 62 * 1.3)), cornerRadius: 1.5), with: .color(colour))
        }
    }

    /// One tall meter for each fader. Where something plays, it shows what comes out of the loudspeaker.
    private func meters(_ context: GraphicsContext, _ size: CGSize) {
        let gap = size.width / CGFloat(max(values.count, 1)), foot = px(17), tall = size.height - foot
        for (i, v) in values.enumerated() {
            let range = controls[i].range, cells = 22, w = min(gap * 0.42, px(44))
            // In the order of the faders below, which begin on the right in Persian.
            let middle = gap * (CGFloat(direction == .rightToLeft ? values.count - 1 - i : i) + 0.5)
            // From -60 dB at the foot to 0 at the top.
            let share = needles.map { ($0[i] + 60) / 60 } ?? (v - range.lowerBound) / (range.upperBound - range.lowerBound)
            for k in 0 ..< cells {
                let level = Double(k) / Double(cells), h = tall / CGFloat(cells), tone = level > 0.92 ? Theme.record : level > 0.78 ? Theme.lamp : Theme.good
                context.fill(Path(CGRect(x: middle - w / 2, y: tall - CGFloat(k + 1) * h, width: w, height: h - 2)), with: .color(level < share ? tone : .white.opacity(0.07)))
            }
            // The name without what stands in brackets behind it, as small as it has to be.
            let name = controls[i].title.said.components(separatedBy: " (")[0]
            func words(_ size: CGFloat) -> GraphicsContext.ResolvedText { context.resolve(Text(name).font(.label(size)).foregroundStyle(.white.opacity(0.75))) }
            let wide = words(12).measure(in: CGSize(width: 1000, height: 100)).width
            context.draw(words(min(12, 12 * gap * 0.94 / max(wide, 1))), at: CGPoint(x: middle, y: tall + foot / 2 + px(1)))
        }
    }
}
