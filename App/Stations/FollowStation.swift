import FilmScience
import simd
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Keep something right from the first frame to the last: focus, frame, boom or dolly.
struct FollowStation: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var floor
    var lesson: Lesson
    var follow: FollowLesson
    var isLive: Bool
    var finish: (Take) -> Void

    @State private var player: FilmPlayer?
    @State private var hand: Hand?
    @State private var problem: String?
    @State private var helps = 0
    @State private var hintUntil = 0.0

    /// The player's hand on the control, read by the stage once for every picture.
    @Observable
    final class Hand {
        @ObservationIgnored var session: FollowSession
        @ObservationIgnored private let opening: (session: FollowSession, x: Double, y: Double)
        @ObservationIgnored private var lastBuzz = 0.0
        /// Exposure that keeps the scene's light right whatever stop the lesson uses.
        @ObservationIgnored private let gain: Double
        var x: Double
        var y: Double
        private(set) var right = 0.0
        private(set) var ideal = (x: 0.0, y: 0.0)
        private(set) var microphone = SIMD3<Float>.zero
        private(set) var isRecording = false
        @ObservationIgnored var showsIdeal = false

        init(session: FollowSession, base: CameraState, people: People) {
            self.session = session
            gain = pow(session.camera.exposure.tStop / base.exposure.tStop, 2)
            let start = session.ideal(at: session.span.lowerBound, people: people)
            (x, y) = (start.x, start.y)
            opening = (session, start.x, start.y)
            microphone = session.microphone
        }

        func start() { isRecording = true }

        /// Back to the first position, with nothing recorded.
        func reset() {
            (session, x, y) = opening
            lastBuzz = 0
            isRecording = false
        }

        /// Plays one moment and returns the camera for it.
        func picture(_ t: Double, _ people: People) -> CameraState {
            right = session.play(time: t, x: x, y: y, people: people, keeps: isRecording)
            microphone = session.microphone
            if showsIdeal { ideal = session.ideal(at: t, people: people) }
            // The control pushes back when the picture goes wrong.
            if isRecording, right < 0.5, t - lastBuzz > 0.18 { lastBuzz = t; Haptics.nudge(1 - right) }
            var c = session.camera
            c.exposure.exposureIndex *= gain
            return c
        }
    }

    var body: some View {
        SetScreen(isRolling: hand?.isRecording ?? false, hasTallMarks: isBoom) { size in
            if let hand { FollowMarks(follow: follow, hand: hand, size: size, showsIdeal: isHinting) }
        } top: {
            HStack(spacing: px(10)) {
                BackButton(symbol: "xmark").id(hand == nil)
                Text(follow.prompt.said).font(.label(17)).lineLimit(1).minimumScaleFactor(0.7).monitorPanel(9)
                Spacer()
                if let hand { Steadiness(value: hand.right, score: hand.session.samples.isEmpty ? nil : hand.session.score) }
                MonitorButton(symbol: "lightbulb", label: say("Show me the mark. Costs \(Scoring.helpCost) points"), isOn: isHinting, action: hint).accessibilityIdentifier("showMe").comesLast().id(hand == nil)
            }
        } leading: { EmptyView() } trailing: {
            if let hand, isVertical { Throttle(value: Binding(get: { hand.x }, set: { hand.x = $0 }), title: "Dolly", ideal: isHinting ? hand.ideal.x : nil).frame(width: px(92)) }
        } bottom: {
            if let hand { control(hand) }
        }
        .overlay { preparing }
        .task { await prepare() }
        .onChange(of: isLive) { if isLive { start() } }
        .onChange(of: player == nil) { if isLive { start() } }
        .onChange(of: player?.time) {
            // Some lessons need only a part of a scene.
            if let player, let hand, player.isPlaying, case let end = hand.session.span.upperBound, end < player.duration, player.time >= end { wrap() }
        }
        .takesABreak(whilePlaying: { player?.isPlaying == true }, pause: { player?.pause(); hand?.reset() }, again: { if isLive { start() } })
        .onDisappear { player?.stop() }
    }

    private var isVertical: Bool { if case .dolly = follow.control { true } else { false } }
    private var isBoom: Bool { if case .boom = follow.control { true } else { false } }
    private var isHinting: Bool { (player?.time ?? 0) < hintUntil }

    @ViewBuilder private func control(_ hand: Hand) -> some View {
        let range = hand.session.controlRange
        switch follow.control {
        case .focus:
            FocusRing(value: Binding(get: { hand.x }, set: { hand.x = $0 }), range: range.x, marks: marks, ideal: isHinting ? hand.ideal.x : nil)
        case .pan:
            Swing(value: Binding(get: { hand.x }, set: { hand.x = $0 }), range: range.x, ideal: isHinting ? hand.ideal.x : nil)
        case .boom:
            BoomPad(x: Binding(get: { hand.x }, set: { hand.x = $0 }), y: Binding(get: { hand.y }, set: { hand.y = $0 }), range: range.y, names: (name("a"), name("b")), ideal: isHinting ? hand.ideal : nil)
        case .dolly:
            Text(say("The zoom is widening by itself. You are the dolly.")).font(.label(15)).foregroundStyle(Theme.dim).frame(minHeight: px(34))
        }
    }

    /// Whom somebody plays, by the name that the task calls them.
    private func name(_ part: String) -> String { Story.of(follow.scene).character(part) }

    /// Chalk marks an assistant would measure before the take: where each actor stands now.
    private var marks: [(name: String, distance: Double)] {
        guard let camera = hand?.session.camera else { return [] }
        return floor.setup.state.actors.compactMap { actor in floor.people[actor.id].map { (name(actor.id), Operator.focusDistance(camera, to: $0.eyes)) } }
    }

    @ViewBuilder private var preparing: some View {
        if let problem { Text(problem).font(.label(16)).monitorPanel() } else if player == nil { Working(text: "The actors are taking their places") }
    }

    private func prepare() async {
        do {
            let (rehearsed, index) = try await game.rehearsal(of: follow.scene)
            var film = rehearsed
            let work = film.scenes[index], call = try game.company.call(work)
            guard let play = work.performance else { return }
            let first = follow.start(in: play), opening = call.people(work.state, play, at: first)
            follow.dress(&film.scenes[index].state, opening)
            let hand = Hand(session: FollowSession(lesson: follow, performance: play, base: work.state.camera, people: opening), base: work.state.camera, people: opening)
            let made = FilmPlayer(game: game, film: film, only: index)
            made.hand = { hand.picture($0, $1) }
            made.onEnd = { wrap() }
            await made.prepare(hasMusic: false)
            guard !Task.isCancelled else { return }
            floor.monitor.peaking = if case .focus = follow.control { true } else { false }
            self.hand = hand
            made.seek(first)
            player = made
        } catch { problem = say("The scene could not be set up. \(error.localizedDescription)") }
    }

    private func start() {
        guard let player, let hand, !hand.isRecording else { return }
        game.sound.play(Foley.clap(), gain: 0.7)
        hand.start()
        player.play(from: hand.session.span.lowerBound)
    }

    private func hint() {
        guard let player, player.isPlaying else { return }
        helps += 1
        hand?.showsIdeal = true
        hintUntil = player.time + 4
    }

    private func wrap() {
        guard let hand, let player else { return }
        player.pause()
        hand.session.close()
        finish(Take(score: Scoring.helped(hand.session.score, helps: helps), notes: Review.follow(follow.control, samples: hand.session.samples, helps: helps), picture: nil))
    }
}

/// What the eye needs over the picture while following.
private struct FollowMarks: View {
    @Environment(Stage.self) private var stage
    var follow: FollowLesson
    var hand: FollowStation.Hand
    var size: CGSize
    var showsIdeal: Bool

    var body: some View {
        let frame = stage.pictureFrame(in: size), tint: Color = hand.right > 0.8 ? Theme.good : hand.right > 0.4 ? Theme.lamp : Theme.record
        Canvas { context, _ in
            func place(_ p: SIMD2<Double>) -> CGPoint { CGPoint(x: frame.minX + p.x * frame.width, y: frame.minY + p.y * frame.height) }
            switch follow.control {
            case let .pan(_, x):
                let half = frame.width * 0.06, box = CGRect(x: frame.minX + frame.width * x - half, y: frame.minY + frame.height * 0.14, width: half * 2, height: frame.height * 0.5)
                var bracket = Path()
                for (px, d) in [(box.minX, 1.0), (box.maxX, -1.0)] {
                    bracket.move(to: CGPoint(x: px + 14 * d, y: box.minY)); bracket.addLine(to: CGPoint(x: px, y: box.minY)); bracket.addLine(to: CGPoint(x: px, y: box.maxY)); bracket.addLine(to: CGPoint(x: px + 14 * d, y: box.maxY))
                }
                context.stroke(bracket, with: .color(tint), lineWidth: 3)
            case let .dolly(id):
                // The head has to stay between these two lines.
                guard let person = stage.livePeople[id]?.framed(by: hand.session.camera) else { return }
                let middle = (person.headTop.y + person.chin.y) / 2, half = 1.0 / 6
                for y in [middle - half, middle + half] {
                    let p = place(SIMD2(person.eyes.x, y))
                    context.stroke(Path { $0.move(to: CGPoint(x: p.x - frame.width * 0.12, y: p.y)); $0.addLine(to: CGPoint(x: p.x + frame.width * 0.12, y: p.y)) }, with: .color(tint), style: StrokeStyle(lineWidth: 3, dash: [9, 5]))
                }
            case .boom:
                guard let tip = CameraGeometry(stage.setup.camera).project(hand.microphone)?.frame else { return }
                let p = place(tip)
                context.stroke(Path { $0.move(to: CGPoint(x: p.x + frame.width * 0.32, y: min(p.y - 90, frame.minY - 60))); $0.addLine(to: p) }, with: .color(Color(white: 0.12)), lineWidth: 5)
                context.fill(Path(roundedRect: CGRect(x: p.x - 8, y: p.y - 6, width: 16, height: 40), cornerRadius: 8), with: .color(Color(white: 0.22)))
                context.stroke(Path(roundedRect: CGRect(x: p.x - 8, y: p.y - 6, width: 16, height: 40), cornerRadius: 8), with: .color(tint), lineWidth: 2)
            case .focus:
                guard let person = stage.livePeople[hand.session.subject(at: stage.time)]?.framed(by: hand.session.camera), person.isInFront else { return }
                let p = place(person.eyes), r = max(18, person.headHeight * frame.height * 0.5)
                context.stroke(Path(roundedRect: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2.2), cornerRadius: 6), with: .color(tint.opacity(0.9)), lineWidth: 2)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// How right it is now, and how the take is going.
struct Steadiness: View {
    var value: Double
    var score: Int?

    var body: some View {
        HStack(spacing: px(10)) {
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16))
                Capsule().fill(value > 0.8 ? Theme.good : value > 0.4 ? Theme.lamp : Theme.record).frame(width: px(110) * max(0.04, value))
            }
            .frame(width: px(110), height: px(9))
            Text(score.map { numeral($0) } ?? "––").font(.gear(24)).frame(minWidth: px(30), alignment: .trailing)
        }
        .monitorPanel(9)
        .accessibilityElement().accessibilityLabel(say("Holding")).accessibilityValue(say("\(Int(value * 100)) percent now")).accessibilityIdentifier("steadiness")
    }
}

/// The follow focus: a wheel on a logarithmic scale, with the actors' distances chalked on it.
struct FocusRing: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var marks: [(name: String, distance: Double)]
    var ideal: Double?
    @State private var origin: Double?

    private func share(_ d: Double) -> Double { log(max(d, range.lowerBound) / range.lowerBound) / log(range.upperBound / range.lowerBound) }
    private func distance(_ share: Double) -> Double { range.lowerBound * pow(range.upperBound / range.lowerBound, min(max(share, 0), 1)) }

    var body: some View {
        HStack(spacing: px(8)) {
            if !Device.canPoint { HoldStep(symbol: "minus") { value = distance(share(value) - 0.012) } }
            GeometryReader { g in
                let wide = g.size.width * 2.2, middle = g.size.width / 2
                Canvas { context, size in
                    let x = { (d: Double) -> CGFloat in middle + (share(d) - share(value)) * wide }
                    for d in [0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 6, 7, 8, 9] where range.contains(d) {
                        let isMajor = d == d.rounded() || d == 1.5
                        context.stroke(Path { $0.move(to: CGPoint(x: x(d), y: 0)); $0.addLine(to: CGPoint(x: x(d), y: px(isMajor ? 18 : 10))) }, with: .color(.white.opacity(0.8)), lineWidth: isMajor ? 2 : 1)
                        if isMajor { context.draw(Text(DistanceFormat.metres(d)).font(.gear(15)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: x(d), y: px(28))) }
                    }
                    for mark in marks {
                        let p = x(mark.distance)
                        context.fill(Path { $0.move(to: CGPoint(x: p, y: px(38))); $0.addLine(to: CGPoint(x: p - px(7), y: px(50))); $0.addLine(to: CGPoint(x: p + px(7), y: px(50))); $0.closeSubpath() }, with: .color(Theme.lamp))
                        context.draw(Text(mark.name.said).font(.label(12)).foregroundStyle(Theme.lamp), at: CGPoint(x: p, y: px(59)))
                    }
                    if let ideal { context.stroke(Path { $0.move(to: CGPoint(x: x(ideal), y: 0)); $0.addLine(to: CGPoint(x: x(ideal), y: size.height)) }, with: .color(Theme.good), style: StrokeStyle(lineWidth: 3, dash: [5, 4])) }
                    context.stroke(Path { $0.move(to: CGPoint(x: middle, y: 0)); $0.addLine(to: CGPoint(x: middle, y: size.height)) }, with: .color(Theme.record), lineWidth: 2.5)
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let from = origin ?? share(value)
                    origin = from
                    value = distance(from - touch.translation.width / wide)
                }.onEnded { _ in origin = nil })
                #endif
                #if os(macOS)
                .onScroll { value = distance(share(value) + ($0.height + $0.width) * 0.002) }
                #endif
            }
            if !Device.canPoint { HoldStep(symbol: "plus") { value = distance(share(value) + 0.012) } }
        }
        .frame(height: px(70)).padding(.horizontal, px(6)).background(.black.opacity(0.62), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).clipShape(.rect(cornerRadius: px(8)))
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(say("Focus ring")).accessibilityValue(DistanceFormat.metres(value))
        .accessibilityAdjustableAction { value = distance(share(value) + ($0 == .increment ? 0.03 : -0.03)) }.accessibilityIdentifier("focusRing")
    }
}

/// A pan handle: drag across, and the head turns with the hand.
struct Swing: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var ideal: Double?
    @State private var origin: Double?

    private func share(_ v: Double) -> CGFloat { CGFloat((range.upperBound - v) / (range.upperBound - range.lowerBound)) }
    private func set(_ v: Double) { value = min(max(v, range.lowerBound), range.upperBound) }

    var body: some View {
        HStack(spacing: px(8)) {
            if !Device.canPoint { HoldStep(symbol: "chevron.left") { set(value + 0.02) } }
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.16)).frame(height: px(6)).frame(maxHeight: .infinity)
                    if let ideal { Capsule().fill(Theme.good).frame(width: 4, height: px(44)).offset(x: share(ideal) * g.size.width - 2) }
                    Circle().fill(.white).frame(width: px(44), height: px(44)).overlay(Image(systemName: "arrow.left.and.right").font(.symbol(15, .bold)).foregroundStyle(Theme.black)).offset(x: share(value) * g.size.width - px(22))
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let from = origin ?? value
                    origin = from
                    // Finer than one to one: a long throw is what makes a pan smooth.
                    set(from - touch.translation.width / g.size.width * (range.upperBound - range.lowerBound) * 0.7)
                }.onEnded { _ in origin = nil })
                #endif
            }
            if !Device.canPoint { HoldStep(symbol: "chevron.right") { set(value - 0.02) } }
        }
        .keepsItsSides()
        .frame(height: px(60)).padding(.horizontal, px(26)).monitorPanel(4)
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(say("Pan handle")).accessibilityAdjustableAction { set(value + ($0 == .increment ? -0.04 : 0.04)) }.accessibilityIdentifier("swing")
    }
}

/// Swing between the actors, and up and down over them.
struct BoomPad: View {
    @Binding var x: Double
    @Binding var y: Double
    var range: ClosedRange<Double>
    /// Who sits at which end.
    var names: (String, String)
    var ideal: (x: Double, y: Double)?

    private func level(_ v: Double) -> CGFloat { CGFloat((range.upperBound - v) / (range.upperBound - range.lowerBound)) }

    var body: some View {
        HStack(spacing: px(8)) {
            if !Device.canPoint {
                HoldStep(symbol: "chevron.left") { x = max(0, x - 0.05) }
                HoldStep(symbol: "chevron.right") { x = min(1, x + 0.05) }
            }
            GeometryReader { g in
                let place = CGPoint(x: x * g.size.width, y: level(y) * g.size.height)
                ZStack(alignment: .topLeading) {
                    HStack { Text(names.0); Spacer(); Text(names.1) }.font(.label(13)).foregroundStyle(Theme.dim).padding(.horizontal, px(28)).frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, px(4))
                    if let ideal { Circle().stroke(Theme.good, lineWidth: 3).frame(width: px(40), height: px(40)).offset(x: ideal.x * g.size.width - px(20), y: level(ideal.y) * g.size.height - px(20)) }
                    Image(systemName: "mic.fill").font(.symbol(17)).foregroundStyle(Theme.black).frame(width: px(38), height: px(38)).background(.white, in: .circle).offset(x: place.x - px(19), y: place.y - px(19))
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    x = min(max(touch.location.x / g.size.width, 0), 1)
                    y = range.upperBound - min(max(touch.location.y / g.size.height, 0), 1) * (range.upperBound - range.lowerBound)
                })
                #endif
            }
            if !Device.canPoint {
                HoldStep(symbol: "chevron.up") { y = min(range.upperBound, y + 0.02) }
                HoldStep(symbol: "chevron.down") { y = max(range.lowerBound, y - 0.02) }
            }
        }
        .keepsItsSides()
        .frame(height: px(96)).padding(.horizontal, px(20)).monitorPanel(6)
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(say("Boom pole")).accessibilityValue(say("\(y, digits: 2) metres up, \(x * 100, digits: 0) percent across"))
        .accessibilityAdjustableAction { x = min(max(x + ($0 == .increment ? 0.15 : -0.15), 0), 1) }
        .accessibilityAction(named: say("Raise")) { y = min(range.upperBound, y + 0.05) }.accessibilityAction(named: say("Lower")) { y = max(range.lowerBound, y - 0.05) }
        .accessibilityIdentifier("boom")
    }
}

/// The dolly's place on its track.
struct Throttle: View {
    @Binding var value: Double
    var title: String
    var ideal: Double?
    @State private var origin: Double?

    var body: some View {
        VStack(spacing: px(6)) {
            if !Device.canPoint { HoldStep(symbol: "chevron.up") { value = min(1, value + 0.012) } }
            GeometryReader { g in
                ZStack(alignment: .bottom) {
                    // Sleepers and two rails.
                    Canvas { context, size in
                        for y in stride(from: 6.0, to: size.height, by: 16) { context.fill(Path(CGRect(x: size.width * 0.18, y: y, width: size.width * 0.64, height: 5)), with: .color(.white.opacity(0.14))) }
                        for x in [0.3, 0.7] { context.fill(Path(CGRect(x: size.width * x - 1.5, y: 0, width: 3, height: size.height)), with: .color(.white.opacity(0.45))) }
                    }
                    if let ideal { Capsule().fill(Theme.good).frame(height: 4).offset(y: -ideal * (g.size.height - px(40)) - px(18)) }
                    RoundedRectangle(cornerRadius: px(6)).fill(.white).frame(height: px(40)).overlay(Image(systemName: "video.fill").foregroundStyle(Theme.black)).offset(y: -value * (g.size.height - px(40)))
                }
                .contentShape(.rect)
                #if !os(tvOS)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    let from = origin ?? value
                    origin = from
                    value = min(max(from - touch.translation.height / max(g.size.height - px(40), 1), 0), 1)
                }.onEnded { _ in origin = nil })
                #endif
            }
            if !Device.canPoint { HoldStep(symbol: "chevron.down") { value = max(0, value - 0.012) } }
            Text(title.said).font(.label(13)).foregroundStyle(Theme.dim)
        }
        .monitorPanel(8)
        .accessibilityElement(children: Device.canPoint ? .ignore : .contain).accessibilityLabel(title.said).accessibilityValue(say("\(Int(value * 100)) percent of the track"))
        .accessibilityAdjustableAction { value = min(max(value + ($0 == .increment ? 0.04 : -0.04), 0), 1) }.accessibilityIdentifier("throttle")
    }
}

/// A button that keeps working while it is held, for remotes.
struct HoldStep: View {
    var symbol: String
    var action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.symbol(14, .bold)).foregroundStyle(.white).frame(width: px(36), height: px(36)).background(.white.opacity(0.16), in: .circle) }
            .buttonStyle(Press(shape: .circle)).buttonRepeatBehavior(.enabled)
    }
}
