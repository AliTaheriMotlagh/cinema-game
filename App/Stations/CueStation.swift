import simd
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The scene plays, and something has to happen on the moment: a clap, a step, a cut, a gust of wind.
struct CueStation: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var floor
    var lesson: Lesson
    var cue: CueLesson
    var isLive: Bool
    var finish: (Take) -> Void

    @State private var player: FilmPlayer?
    @State private var problem: String?
    @State private var moments: [Double] = []
    @State private var taps: [Double] = []
    @State private var verdict: Verdict?
    @State private var isPressed = false
    @State private var job: Task<Void, Never>?
    /// Cameras for the lessons where the tap changes the picture.
    @State private var angles: [AutoCrew.Angle: CameraTake] = [:]

    private struct Verdict: Equatable { var text: String; var isGood: Bool; var id = UUID() }

    private var time: Double { player?.time ?? 0 }
    private var length: Double { min((moments.last ?? 10) + 1.4, player?.duration ?? 10) }
    private var hasStarted: Bool { player?.isPlaying == true || !taps.isEmpty }

    var body: some View {
        SetScreen { _ in EmptyView() } top: {
            HStack(spacing: px(10)) {
                BackButton(symbol: "xmark").id(player == nil)
                Text(cue.prompt.said).font(.label(17)).lineLimit(1).minimumScaleFactor(0.7).monitorPanel(9)
                Spacer()
                Text(say("\(hits) of \(moments.count)")).font(.gear(24)).monitorPanel(8).accessibilityLabel(say("\(hits) of \(moments.count) landed"))
            }
        } leading: { EmptyView() } trailing: { EmptyView() } bottom: {
            HStack(alignment: .center, spacing: px(14)) {
                CueSheet(time: time, moments: moments, taps: taps, tolerance: cue.tolerance, lines: player?.film.scenes.first { $0.scene == cue.scene }?.performance?.lines ?? [], counts: counts)
                    .frame(height: px(86))
                button
            }
        }
        .overlay { if cue.sound == "shutter" { Flash(count: taps.count) } }
        .overlay { if let verdict { VerdictFlash(text: verdict.text, isGood: verdict.isGood).id(verdict.id) } }
        .overlay { preparing }
        .task { await prepare() }
        .onChange(of: isLive) { if isLive { start() } }
        .onChange(of: player == nil) { if isLive { start() } }
        .takesABreak(whilePlaying: { player?.isPlaying == true }, pause: { job?.cancel(); player?.pause(); taps = []; verdict = nil }, again: { if isLive { start() } })
        .onChange(of: time) { if player?.isPlaying == true, time >= length { wrap() } }
        .onDisappear { job?.cancel(); player?.stop() }
    }

    private var hits: Int { Scoring.hits(taps: taps, moments: moments, tolerance: cue.tolerance).hits.count { $0.error != nil } }

    /// Beats spoken before a clap, so the clapper can hear it coming.
    private var counts: [Double] { if case .fixed = cue.moments { moments.flatMap { m in [3.0, 2, 1].map { m - $0 } } } else { [] } }

    private var button: some View {
        Button {} label: {
            Text(cue.button.said).font(.title(24)).foregroundStyle(Theme.black).frame(width: px(150), height: px(84))
                .background(isPressed ? Theme.lamp : .white, in: .rect(cornerRadius: px(8)))
        }
        // The moment counts when the finger lands, not when it lifts.
        .buttonStyle(Trigger(isPressed: $isPressed, fire: tap))
        #if !os(tvOS)
        .keyboardShortcut(.space, modifiers: [])
        #endif
        .disabled(player?.isPlaying != true)
        .accessibilityLabel(cue.button.said).accessibilityIdentifier("cue")
    }

    @ViewBuilder private var preparing: some View {
        if let problem { Text(problem).font(.label(16)).monitorPanel() } else if player == nil { Working(text: "The actors are taking their places") }
    }

    private func prepare() async {
        do {
            let (rehearsed, index) = try await game.rehearsal(of: cue.scene)
            var film = rehearsed
            let work = film.scenes[index], call = try game.company.call(work)
            guard let play = work.performance else { return }
            cue.dress(&film.scenes[index].state, call.people(work.state, play, at: 0))
            moments = cue.times(in: play, troupe: call.troupe)
            for angle in [AutoCrew.Angle.closeA, .closeB, .overA, .overB, .master, .insert] where wanted.contains(angle) {
                let shot = await Task.detached { AutoCrew.shoot(angle, state: work.state, performance: play, manifest: call.manifest) { call.people(work.state, play, at: $0) } }.value
                angles[angle] = shot.take
            }
            let made = FilmPlayer(game: game, film: film, only: index)
            made.hand = { t, _ in camera(at: t) }
            await made.prepare(hasMusic: false)
            guard !Task.isCancelled else { return }
            made.seek(0)
            player = made
        } catch { problem = say("The scene could not be set up. \(error.localizedDescription)") }
    }

    /// Angles this lesson needs: the editor cuts between two, the others watch from one place.
    private var wanted: Set<AutoCrew.Angle> {
        switch cue.sound {
        case "cut": [.overB, .closeA]
        case "breath": [.overB]
        case "track": [.closeB, .insert]
        case "clap": [.master]
        case "hold": [.closeA, .closeB, .master]
        case "shutter": [.closeA]
        default: [.master]
        }
    }

    /// Where the camera stands: moved by the player's own taps, so timing can be seen as well as heard.
    private func camera(at t: Double) -> CameraState {
        func take(_ angle: AutoCrew.Angle) -> CameraState { angles[angle]?.camera(at: t) ?? floor.setup.camera }
        switch cue.sound {
        case "cut":
            // Each good cut shows Walter until Hildy speaks again.
            let last = Scoring.hits(taps: taps, moments: moments, tolerance: cue.tolerance).hits.last { $0.error != nil && $0.moment + ($0.error ?? 0) <= t }
            guard let last, let lines = player?.film.scenes.first(where: { $0.scene == cue.scene })?.performance?.lines else { return take(.overB) }
            let answer = lines.first { $0.actor == "b" && $0.line.time > last.moment }?.line.time ?? .infinity
            return t < answer - 0.1 ? take(.closeA) : take(.overB)
        case "hold":
            // The silent face stays until the cut: whoever has just been told something. After the last silence we see them all.
            let hits = Scoring.hits(taps: taps, moments: moments, tolerance: cue.tolerance).hits
            let done = hits.count { hit in hit.error.map { hit.moment + $0 <= t } ?? (hit.moment + cue.tolerance < t) }
            guard done < moments.count, let lines = player?.film.scenes.first(where: { $0.scene == cue.scene })?.performance?.lines else { return take(.master) }
            return take(lines.last { $0.line.time < moments[done] }?.actor == "a" ? .closeB : .closeA)
        case "shutter": return take(.closeA)
        case "track":
            // Every push adds its share of the way in.
            var pushed = 0.0
            for tap in taps { pushed += min(max((t - tap) / 1.6, 0), 1) }
            let share = pushed / Double(max(moments.count, 1))
            return take(.insert).mixed(with: take(.closeB), min(share, 1) * 0.85)
        case "step":
            var c = take(.master)
            if case let .footsteps(id) = cue.moments, let walker = floor.livePeople[id] { Operator.watchFeet(&c, of: walker) }
            return c
        default: return take(.master)
        }
    }

    private func start() {
        guard let player, !player.isPlaying, taps.isEmpty else { return }
        player.play(from: 0)
        guard !counts.isEmpty else { return }
        // The count: a click on each beat.
        job = Task {
            for beat in counts {
                // By the film's own clock: it waits for the picture, and so does the count.
                while player.time < beat {
                    try? await Task.sleep(for: .seconds(min(max(beat - player.time, 0.004), 0.1)))
                    if Task.isCancelled { return }
                }
                game.sound.play(Foley.cut(), gain: 0.8)
            }
        }
    }

    private func tap() {
        guard let player, player.isPlaying else { return }
        let t = player.time
        taps.append(t)
        let set = floor.setup.state.set
        game.sound.play(SoundKit.shared.named(cue.sound, surface: .of(set: set), seed: UInt64(taps.count)))
        Haptics.thump()
        if cue.sound == "gust" { gust() }
        let nearest = moments.min { abs($0 - t) < abs($1 - t) }
        if let nearest, abs(nearest - t) <= cue.tolerance, !taps.dropLast().contains(where: { abs($0 - nearest) <= cue.tolerance }) {
            let off = t - nearest, isTight = abs(off) < cue.tolerance * 0.34
            verdict = Verdict(text: isTight ? say("On it") : off < 0 ? say("A little early") : say("A little late"), isGood: isTight)
        } else {
            verdict = Verdict(text: "Nothing there", isGood: false)
        }
    }

    /// Dust thrown up by the wind machine, settling again.
    private func gust() {
        let calm = floor.setup.state.atmosphere.haze
        Task {
            for i in 0 ... 40 {
                let t = Double(i) / 40
                let puff = 0.75 * sin(t * .pi) * (1 - t * 0.4)
                floor.setup.state.atmosphere.haze = min(1, calm + puff)
                try? await Task.sleep(for: .milliseconds(45))
            }
            floor.setup.state.atmosphere.haze = calm
        }
    }

    /// The frame a photographer would keep: the press closest to its moment.
    private var best: CGImage? {
        guard cue.sound == "shutter", let scene = player?.film.scenes.first(where: { $0.scene == cue.scene }) else { return nil }
        let hit = Scoring.hits(taps: taps, moments: moments, tolerance: cue.tolerance).hits.filter { $0.error != nil }.min { abs($0.error ?? 9) < abs($1.error ?? 9) }
        guard let hit, let error = hit.error else { return nil }
        var setup = floor.setup
        setup.camera = camera(at: hit.moment + error)
        return floor.photograph(setup, performance: scene.performance, time: hit.moment + error, width: 960)
    }

    private func wrap() {
        guard let player, player.isPlaying else { return }
        player.pause()
        job?.cancel()
        let picture = best
        finish(Take(score: Scoring.cues(taps: taps, moments: moments, tolerance: cue.tolerance), notes: Review.cues(taps: taps, moments: moments, tolerance: cue.tolerance), picture: picture))
    }
}

/// The finder goes dark for the blink in which a picture is taken.
private struct Flash: View {
    var count: Int
    @State private var isShut = false

    var body: some View {
        Color.black.opacity(isShut ? 0.9 : 0).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
            .onChange(of: count) { old, new in
                guard new > old else { return }
                isShut = true
                withAnimation(.easeOut(duration: 0.16).delay(0.05)) { isShut = false }
            }
    }
}

/// Fires when the button goes down.
struct Trigger: ButtonStyle {
    @Binding var isPressed: Bool
    var fire: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        Press().makeBody(configuration: configuration)
            .onChange(of: configuration.isPressed) { _, down in
                isPressed = down
                if down { fire() }
            }
    }
}

/// A strip of the scene running past a mark, as on a foley stage.
struct CueSheet: View {
    var time: Double
    var moments: [Double]
    var taps: [Double]
    var tolerance: Double
    var lines: [(actor: String, line: ActorTrack.Line)]
    var counts: [Double]

    var body: some View {
        // The first third shows what is coming. After that the ear has to know.
        let shown = max(1, (moments.count + 2) / 3)
        let landed = Scoring.hits(taps: taps, moments: moments, tolerance: tolerance).hits
        Canvas { context, size in
            let scale = size.width / 7, now = size.width * 0.28, middle = size.height * 0.62
            func x(_ t: Double) -> CGFloat { now + (t - time) * scale }
            for item in lines {
                let left = x(item.line.time), right = x(item.line.time + item.line.duration)
                guard right > 0, left < size.width else { continue }
                let box = CGRect(x: left, y: size.height * 0.1, width: right - left, height: size.height * 0.3)
                context.fill(Path(roundedRect: box, cornerRadius: 3), with: .color(.white.opacity(item.actor == "a" ? 0.2 : 0.11)))
                var clip = context
                clip.clip(to: Path(box))
                clip.draw(Text(item.line.text.said).font(.script(12)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: max(left, 0) + px(5), y: box.midY), anchor: .leading)
            }
            for beat in counts where x(beat) > 0 && x(beat) < size.width {
                context.stroke(Path { $0.move(to: CGPoint(x: x(beat), y: middle - px(8))); $0.addLine(to: CGPoint(x: x(beat), y: middle + px(8))) }, with: .color(.white.opacity(0.35)), lineWidth: px(2))
            }
            for (i, hit) in landed.enumerated() {
                let isPast = hit.moment + tolerance < time
                guard i < shown || isPast || hit.error != nil else { continue }
                let p = CGPoint(x: x(hit.moment), y: middle), r = px(11)
                guard p.x > -20, p.x < size.width + 20 else { continue }
                let colour: Color = hit.error != nil ? Theme.good : isPast ? Theme.record : .white
                context.stroke(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(colour), lineWidth: px(2.5))
            }
            for t in taps where x(t) > -10 {
                context.fill(Path(ellipseIn: CGRect(x: x(t) - px(4), y: middle - px(4), width: px(8), height: px(8))), with: .color(Theme.lamp))
            }
            context.stroke(Path { $0.move(to: CGPoint(x: now, y: 0)); $0.addLine(to: CGPoint(x: now, y: size.height)) }, with: .color(Theme.record), lineWidth: px(2.5))
        }
        .background(.black.opacity(0.62), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line)).clipShape(.rect(cornerRadius: px(8)))
        .accessibilityElement().accessibilityLabel(say("Cue sheet")).accessibilityValue(say("\(landed.count { $0.error != nil }) landed"))
    }
}

/// One word about the last thing the player did, gone in a moment.
struct VerdictFlash: View {
    var text: String
    var isGood: Bool
    @State private var isGone = false

    var body: some View {
        Text(text.said).font(.title(28)).foregroundStyle(isGood ? Theme.good : .white).shadow(color: .black, radius: 6)
            .opacity(isGone ? 0 : 1).offset(y: isGone ? -px(24) : 0)
            .frame(maxHeight: .infinity, alignment: .top).padding(.top, px(74)).allowsHitTesting(false)
            .onAppear { withAnimation(.easeOut(duration: 0.8).delay(0.25)) { isGone = true } }
            .accessibilityHidden(true)
    }
}

/// Something is being got ready.
struct Working: View {
    var text: String
    var share: Double?

    var body: some View {
        VStack(spacing: px(10)) {
            if let share { ProgressView(value: share).tint(Theme.lamp).frame(width: px(220)) } else { ProgressView().tint(.white) }
            Text(text.said).font(.label(16)).foregroundStyle(.white).multilineTextAlignment(.center)
        }
        .monitorPanel(18)
        .accessibilityElement(children: .combine).accessibilityIdentifier("working")
    }
}
