import StageModel
import StudioCore
import SwiftUI
import Wording

/// The cutting room: the scene plays, and touching an angle cuts to it.
struct EditingJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var player: FilmPlayer?
    @State private var picked: Int?
    @State private var stills: [String: CGImage] = [:]

    private var isTight: Bool { room.isShallow }

    var body: some View {
        SetScreen { _ in EmptyView() } top: {
            JobBar(title: "Editing") { player?.stop(); leave($0) } middle: {
                if let most = bench.film.rule?.cuts { RuleNote(text: say("\(max(bench.work.cuts.count - 1, 0)) of \(most) cuts")).monitorPanel(7) }
            }
        } leading: { EmptyView() } trailing: { EmptyView() } bottom: {
            VStack(spacing: px(7)) {
                angles
                if let player { Timeline(player: player, picked: $picked, isTight: isTight, change: change) }
                transport
            }
            .padding(px(8)).background(Theme.slate.opacity(0.96), in: .rect(cornerRadius: px(10)))
        }
        .onAppear { open() }
        .onChange(of: bench.scene) { open() }
        .onDisappear { player?.stop() }
        .task(id: bench.scene) { await develop() }
    }

    /// Every angle of the scene, as a bank of buttons.
    private var angles: some View {
        let now = player.flatMap { bench.work.cut(at: $0.time)?.shot }
        return ScrollView(.horizontal) {
            HStack(spacing: px(6)) {
                ForEach(bench.work.shots) { shot in
                    let isOn = shot.id == now
                    Button { cut(to: shot) } label: {
                        ZStack(alignment: .bottomLeading) {
                            Color.black
                            if let still = stills[shot.id] { Image(decorative: still, scale: 1).resizable().scaledToFill() }
                            Text(bench.work.title(of: shot, names: bench.names)).font(.label(11)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, px(5)).padding(.vertical, px(2)).background(.black.opacity(0.7))
                        }
                        .frame(width: px(isTight ? 104 : 140), height: px(isTight ? 46 : 60)).clipShape(.rect(cornerRadius: px(4)))
                        .overlay(RoundedRectangle(cornerRadius: px(4)).stroke(isOn ? Theme.record : shot.isPlayers ? Theme.lamp.opacity(0.7) : Theme.line, lineWidth: px(isOn ? 3 : 1)))
                        .contentShape(.rect)
                    }
                    .buttonStyle(Press())
                    .accessibilityLabel(shot.isPlayers ? say("Cut to \(bench.work.title(of: shot, names: bench.names)), your take") : say("Cut to \(bench.work.title(of: shot, names: bench.names))")).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("angle.\(shot.angle?.rawValue ?? shot.id)\(shot.isPlayers ? ".mine" : "")")
                }
            }
            .padding(px(3))
        }
        .scrollIndicators(.never)
    }

    private var transport: some View {
        HStack(spacing: px(8)) {
            let isPlaying = player?.isPlaying == true
            MonitorButton(symbol: "backward.end.fill", label: "To the start") { player?.seek(bench.work.range.lowerBound) }
            MonitorButton(symbol: isPlaying ? "pause.fill" : "play.fill", label: isPlaying ? say("Pause") : say("Play")) { isPlaying ? player?.pause() : play() }.accessibilityIdentifier("play")
            ActionButton(title: isTight ? say("Cut live") : say("Cut it live from here"), symbol: "scissors", tint: Theme.lamp) { live() }.accessibilityIdentifier("cutLive")
            Spacer(minLength: 0)
            if let picked, picked > 0, bench.work.cuts.indices.contains(picked) {
                MonitorButton(symbol: "chevron.left", label: "Cut earlier") { nudge(-1.0 / 12) }.buttonRepeatBehavior(.enabled)
                MonitorButton(symbol: "chevron.right", label: "Cut later") { nudge(1.0 / 12) }.buttonRepeatBehavior(.enabled)
                MonitorButton(symbol: "trash", label: "Take this cut out") { change { $0.removeCut(picked) }; self.picked = nil }.accessibilityIdentifier("removeCut")
            }
            QuietButton(title: isTight ? say("Crew's") : say("The company's cut"), symbol: "arrow.uturn.backward") { change { $0.start = 0.4; $0.end = nil; $0.cuts = AutoCrew.edit($0) }; picked = nil }.accessibilityIdentifier("autoCut")
        }
    }

    // MARK: Work

    private func open() {
        player?.stop()
        picked = nil
        let new = FilmPlayer(game: game, film: bench.film, only: bench.scene)
        player = new
        new.seek(bench.work.range.lowerBound)
        Task { await new.prepare() }
    }

    private func change(_ edit: (inout SceneWork) -> Void) {
        edit(&bench.work)
        player?.update(bench.film)
        Haptics.click()
    }

    private func nudge(_ by: Double) {
        guard let picked, bench.work.cuts.indices.contains(picked) else { return }
        change { $0.moveCut(picked, to: $0.cuts[picked].time + by) }
        player?.seek(bench.work.cuts[picked].time)
    }

    private func play() {
        guard let player else { return }
        let range = bench.work.range
        player.play(from: player.time < range.lowerBound || player.time > range.upperBound - 0.1 ? range.lowerBound : player.time)
    }

    private func cut(to shot: Shot) {
        guard let player else { return }
        change { $0.cut(to: shot.id, at: player.time) }
        if !player.isPlaying { player.refresh() }
    }

    /// Clears the rest of the scene and plays it, so the player decides again in real time.
    private func live() {
        guard let player else { return }
        let range = bench.work.range, from = player.time > range.upperBound - 1 ? range.lowerBound : max(player.time, range.lowerBound)
        change { $0.clearCuts(after: from) }
        if bench.work.cuts.isEmpty, let first = bench.work.shots.first(where: { $0.angle == .master }) ?? bench.work.shots.first { change { $0.cut(to: first.id, at: from) } }
        picked = nil
        player.play(from: from)
        Haptics.thump()
    }

    private func develop() async {
        for shot in bench.work.shots where stills[shot.id] == nil {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            stills[shot.id] = game.still(bench.work, shot: shot, at: min(3, bench.work.range.upperBound), grade: bench.film.grade, width: 280)
        }
    }
}

extension SceneWork {
    /// An angle by the name of who is in it.
    func title(of shot: Shot, names: [String: String]) -> String {
        guard let angle = shot.angle else { return shot.name.said }
        let who = angle.favours.flatMap { names[$0] } ?? ""
        return switch angle {
        case .master: say("Wide")
        case .insert: say("Profile")
        case .overA, .overB: say("Over, \(who)")
        case .closeA, .closeB: say("Close, \(who)")
        }
    }
}

/// Lines of dialogue above, shots below, with edges that can be dragged.
private struct Timeline: View {
    @Environment(Bench.self) private var bench
    var player: FilmPlayer
    @Binding var picked: Int?
    var isTight: Bool
    var change: ((inout SceneWork) -> Void) -> Void
    @State private var held: Grip?

    private enum Grip: Equatable { case start, end, cut(Int), playhead }

    var body: some View {
        let work = bench.work, total = work.performance?.duration ?? 1, range = work.range
        GeometryReader { g in
            let scale = Double(g.size.width) / total, words = px(16), top = words + px(6), tall = g.size.height - top
            Canvas { context, size in
                for (actor, line) in work.performance?.lines ?? [] {
                    let isFirst = actor == "a", lane = words / 2 - 1
                    let box = CGRect(x: line.time * scale, y: isFirst ? 0 : Double(words) / 2 + 1, width: max(line.duration * scale, 2), height: Double(lane))
                    context.fill(Path(roundedRect: box, cornerRadius: 2), with: .color(isFirst ? Theme.lamp.opacity(0.85) : Theme.sky))
                }
                for (i, cut) in work.cuts.enumerated() {
                    let end = i + 1 < work.cuts.count ? work.cuts[i + 1].time : range.upperBound
                    let box = CGRect(x: cut.time * scale, y: top, width: max((end - cut.time) * scale, 1), height: tall).insetBy(dx: 0.5, dy: 0)
                    let shot = work.shot(cut.shot)
                    context.fill(Path(roundedRect: box, cornerRadius: 3), with: .color(picked == i ? .white : shot?.isPlayers == true ? Color(red: 0.55, green: 0.42, blue: 0.24) : Color(white: 0.3)))
                    if box.width > px(30), let shot {
                        context.drawLayer { layer in
                            layer.clip(to: Path(box))
                            layer.draw(Text(work.title(of: shot, names: bench.names)).font(.label(11)).foregroundStyle(picked == i ? Theme.black : .white), at: CGPoint(x: box.minX + px(5), y: box.midY), anchor: .leading)
                        }
                    }
                }
                // What was trimmed away stays visible, but dark.
                for (a, b) in [(0, range.lowerBound), (range.upperBound, total)] { context.fill(Path(CGRect(x: a * scale, y: 0, width: (b - a) * scale, height: size.height)), with: .color(.black.opacity(0.6))) }
                for edge in [range.lowerBound, range.upperBound] { context.fill(Path(roundedRect: CGRect(x: edge * scale - px(3), y: top - px(2), width: px(6), height: tall + px(4)), cornerRadius: 3), with: .color(Theme.lamp)) }
                let x = player.time * scale
                context.fill(Path(CGRect(x: x - 1, y: 0, width: 2, height: size.height)), with: .color(Theme.record))
            }
            .contentShape(.rect)
            #if !os(tvOS)
            .gesture(DragGesture(minimumDistance: 0).onChanged { touch in drag(touch, scale: scale, top: top, total: total) }.onEnded { _ in held = nil })
            #endif
        }
        .frame(height: px(isTight ? 52 : 66))
        .onChange(of: player.time) { if player.isPlaying, player.time > range.upperBound { player.pause() } }
        .accessibilityElement().accessibilityLabel(say("Timeline")).accessibilityValue(say("\(work.cuts.count) cuts, \(Int(range.upperBound - range.lowerBound)) seconds")).accessibilityIdentifier("timeline")
        .accessibilityAdjustableAction { player.seek(player.time + ($0 == .increment ? 0.5 : -0.5)) }
        if !Device.canPoint { steps }
    }

    /// Moving along the cuts without a finger.
    private var steps: some View {
        HStack(spacing: px(8)) {
            HoldStep(symbol: "minus") { player.seek(player.time - 0.25) }
            HoldStep(symbol: "plus") { player.seek(player.time + 0.25) }
            QuietButton(title: "Last cut", symbol: "arrow.left.to.line") { pick(-1) }
            QuietButton(title: "Next cut", symbol: "arrow.right.to.line") { pick(1) }
        }
    }

    private func pick(_ way: Int) {
        guard !bench.work.cuts.isEmpty else { return }
        let new = min(max((picked ?? 0) + way, 0), bench.work.cuts.count - 1)
        picked = new
        player.seek(bench.work.cuts[new].time)
    }

    #if !os(tvOS)
    private func drag(_ touch: DragGesture.Value, scale: Double, top: CGFloat, total: Double) {
        let work = bench.work, time = min(max(touch.location.x / scale, 0), total), reach = px(14) / scale, from = touch.startLocation.x / scale
        if held == nil {
            let isOnShots = touch.startLocation.y >= top
            let near = work.cuts.indices.dropFirst().min { abs(work.cuts[$0].time - from) < abs(work.cuts[$1].time - from) }
            if isOnShots, abs(from - work.range.lowerBound) < reach { held = .start } else if isOnShots, abs(from - work.range.upperBound) < reach { held = .end } else if isOnShots, let near, abs(work.cuts[near].time - from) < reach {
                held = .cut(near)
                picked = near
            } else {
                held = .playhead
                picked = isOnShots ? work.cuts.lastIndex { $0.time <= from } : nil
            }
            Haptics.click()
        }
        switch held {
        case .start: change { $0.trim(from: time, to: $0.range.upperBound) }; player.seek(bench.work.range.lowerBound)
        case .end: change { $0.trim(from: $0.range.lowerBound, to: time) }; player.seek(bench.work.range.upperBound)
        case let .cut(i): change { $0.moveCut(i, to: time) }; if bench.work.cuts.indices.contains(i) { player.seek(bench.work.cuts[i].time) }
        case .playhead: player.seek(time)
        case nil: break
        }
    }
    #endif
}
