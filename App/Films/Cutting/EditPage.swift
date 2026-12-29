import StageModel
import StudioCore
import SwiftUI
import Wording

/// Every angle of the scene. Touching one cuts to it at the red line, or gives it to the piece that is touched.
struct AngleShelf: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    @Binding var picked: Pick?
    var stills: [String: CGImage]
    var columns: Int

    var body: some View {
        let work = bench.work, clips = work.clips
        let chosen: CutClip? = if case let .clip(i) = picked, clips.indices.contains(i) { clips[i] } else { nil }
        let now = chosen?.shot ?? desk.player.shot
        PanelScroll {
            VStack(alignment: .leading, spacing: px(6)) {
                Text(chosen == nil ? say("Cut to") : say("Show instead")).font(.label(13)).foregroundStyle(Theme.dim).reads()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: px(6)), count: columns), spacing: px(6)) {
                    ForEach(work.shots) { shot in angle(shot, isOn: shot.id == now) { cut(to: shot, chosen) } }
                }
            }
            .padding(px(8))
        }
        .background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
    }

    private func angle(_ shot: Shot, isOn: Bool, action: @escaping () -> Void) -> some View {
        let name = bench.work.title(of: shot, names: bench.names)
        return Button(action: action) {
            Color.black.aspectRatio(16 / 10, contentMode: .fit)
                .overlay { if let still = stills[shot.id] { Image(decorative: still, scale: 1).resizable().scaledToFill() } }
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: px(3)) {
                        if shot.isPlayers { Image(systemName: "video.fill").font(.symbol(8)).foregroundStyle(Theme.lamp) }
                        Text(name).font(.label(11)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .padding(.horizontal, px(4)).padding(.vertical, px(2)).background(.black.opacity(0.7))
                }
                .clipShape(.rect(cornerRadius: px(5)))
                .overlay(RoundedRectangle(cornerRadius: px(5)).stroke(isOn ? Theme.record : Theme.line, lineWidth: px(isOn ? 3 : 1)))
                .contentShape(.rect)
        }
        .buttonStyle(Press())
        .accessibilityLabel(shot.isPlayers ? say("Cut to \(name), your take") : say("Cut to \(name)")).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("angle.\(shot.angle?.rawValue ?? shot.id)\(shot.isPlayers ? ".mine" : "")")
    }

    private func cut(to shot: Shot, _ clip: CutClip?) {
        bench.edit { work in
            if let clip { work.show(shot.id, in: clip) } else { work.cut(to: shot.id, at: work.stageTime(at: desk.player.time)) }
        }
        // Two pieces of the same angle have become one, so another piece may carry the number now.
        if let clip { picked = bench.work.clip(at: clip.start).map { .clip($0.id) } }
        Haptics.click()
    }
}

/// What can be done with a piece of the picture.
struct EditPanel: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    @Binding var picked: Pick?
    /// The red line stood too close to a cut for another one.
    @State private var isTooClose = false

    var body: some View {
        let work = bench.work, clips = work.clips
        if isTooClose { Text(say("There is a cut here already. Move the red line a little.")).font(.label(13.5)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("tooClose") }
        if case let .clip(i) = picked, clips.indices.contains(i) { clip(clips[i], of: clips) } else if case let .seam(i) = picked, let seam = work.seams.first(where: { $0.id == i }) { hole(seam) } else { idle }
        if let most = bench.film.rule?.cuts { RuleNote(text: say("\(max(work.visibleClips.count - 1, 0)) of \(most) cuts")) }
    }

    // MARK: Nothing is touched

    @ViewBuilder private var idle: some View {
        PanelHead(title: say("At the red line"), note: say("Touch an angle on the left to cut to it here. Touch a piece on the timeline to change it."))
        PanelButton(title: "Split the picture", symbol: "scissors", isMain: true) { split() }.hotkey("b").accessibilityIdentifier("split")
        PanelButton(title: "Cut it live from here", symbol: "record.circle") { live() }.accessibilityIdentifier("cutLive")
        Text(say("Live: the scene plays, and it cuts to every angle you touch.")).font(.label(12.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        PanelButton(title: "The company's cut", symbol: "arrow.counterclockwise") {
            bench.edit { ($0.start, $0.end, $0.outs) = (0.4, nil, nil); $0.cuts = AutoCrew.edit($0) }
        }
        .accessibilityIdentifier("autoCut")
    }

    private func split() {
        let time = desk.player.time
        var isSplit = false
        bench.edit { isSplit = $0.split(at: $0.stageTime(at: time)) }
        if isSplit { picked = bench.work.clip(at: time + 0.01).map { .clip($0.id) } } else {
            Haptics.failure()
            withAnimation { isTooClose = true }
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { isTooClose = false }
            }
        }
    }

    /// Clears the rest of the scene and plays it, so the player decides again in real time.
    private func live() {
        let time = desk.player.time > bench.work.length - 1 ? 0 : desk.player.time
        bench.edit { work in
            let from = work.stageTime(at: time)
            work.clearCuts(after: from)
            if work.cuts.isEmpty, let first = work.shots.first(where: { $0.angle == .master }) ?? work.shots.first { work.cut(to: first.id, at: from) }
        }
        picked = nil
        desk.play(from: time)
        Haptics.thump()
    }

    // MARK: A piece

    @ViewBuilder private func clip(_ clip: CutClip, of clips: [CutClip]) -> some View {
        let work = bench.work, isFirst = clip.id == 0, isLast = clip.id == clips.count - 1
        let name = work.shot(clip.shot).map { work.title(of: $0, names: bench.names) } ?? ""
        PanelHead(title: say("\(name), \(clip.length, digits: 1) seconds"))
        HStack(spacing: px(6)) {
            PanelButton(title: "Split|the picture", symbol: "scissors") { split() }.hotkey("b").accessibilityIdentifier("split")
            PanelButton(title: "Take out", symbol: "trash") { takeOut(clip) }.hotkey("\u{8}").disabled(clips.count < 2).accessibilityIdentifier("takeOut")
        }
        Text(words(for: work.join(before: clip.id))).font(.label(13)).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true)
        Nudger(title: "Begins", id: "begins", less: "It begins earlier", more: "It begins later") { way in
            bench.edit(as: "begins\(clip.id)") { if isFirst { $0.moveStart(by: way / 12) } else { $0.moveEdge(before: clip.id, to: clip.start + way / 12) } }
            look(at: isFirst ? 0 : bench.work.clips[min(clip.id, bench.work.clips.count - 1)].start)
        }
        Nudger(title: "Ends", id: "ends", less: "It ends earlier", more: "It ends later") { way in
            bench.edit(as: "ends\(clip.id)") { if isLast { $0.moveEnd(by: way / 12) } else { $0.moveEdge(before: clip.id + 1, to: clip.end + way / 12) } }
            look(at: bench.work.clips[min(clip.id, bench.work.clips.count - 1)].end - 0.03)
        }
        if !isFirst, let join = work.join(before: clip.id), join != .jump {
            PanelButton(title: "Without this cut", symbol: "arrow.left.to.line") {
                bench.edit { $0.joinUp(clip.id) }
                picked = bench.work.clip(at: clip.start).map { .clip($0.id) }
            }
            .accessibilityIdentifier("removeCut")
        }
        if !room.isShallow { Text(say("Pull the yellow ends on the timeline, or touch another angle on the left.")).font(.label(12.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
    }

    private func look(at time: Double) { desk.show(bench.film, at: time) }

    private func takeOut(_ clip: CutClip) {
        var isOut = false
        bench.edit { isOut = $0.takeOut(clip) }
        guard isOut else { Haptics.failure(); return }
        picked = nil
        desk.show(bench.film, at: clip.start)
    }

    /// The trade has a name for every kind of cut.
    private func words(for join: Join?) -> String {
        switch join {
        case nil: say("The scene begins with this piece.")
        case .straight: say("Picture and sound change together. That is a straight cut.")
        case let .soundFirst(speaker): say("\(bench.names[speaker] ?? "") is heard first and seen a moment later. Editors call it a J-cut.")
        case let .pictureFirst(speaker): say("\(bench.names[speaker] ?? "") still speaks, and we already look at somebody else. Editors call it an L-cut.")
        case .pause: say("The cut falls into a pause. Nobody notices it.")
        case .jump: say("A piece is missing, and everybody jumps. That is a jump cut. Another angle here would hide it.")
        case .unseen: say("The same picture goes on, so nobody sees this cut. Touch another angle for one of the two pieces.")
        }
    }

    // MARK: A hole

    @ViewBuilder private func hole(_ seam: Seam) -> some View {
        PanelHead(title: say("A piece was taken out here"), note: say("\(seam.out.upperBound - seam.out.lowerBound, digits: 1) seconds, picture and sound."))
        PanelButton(title: "Bring it back", symbol: "arrow.uturn.backward", isMain: true) {
            bench.edit { $0.bringBack(seam) }
            picked = nil
        }
        .accessibilityIdentifier("bringBack")
    }
}
