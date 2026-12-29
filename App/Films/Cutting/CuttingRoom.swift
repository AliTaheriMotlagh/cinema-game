import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The pages of the cutting room, in the order in which a film passes through them.
enum CuttingPage: String, CaseIterable, Identifiable {
    case edit, dub, sound, music, mix

    var id: String { rawValue }

    /// An Apple TV has no microphone.
    static var open: [CuttingPage] { allCases.filter { $0 != .dub || VoiceTape.isPossible } }

    var title: String {
        switch self {
        case .edit: "Edit"
        case .dub: "Dub"
        case .sound: "Sound"
        case .music: "Music"
        case .mix: "Mix"
        }
    }

    /// What the page is for, for somebody who has never been in a cutting room.
    var purpose: String {
        switch self {
        case .edit: "Choose which picture is seen, and for how long."
        case .dub: "Record a line again while its picture runs."
        case .sound: "Set the lines right, and lay noises under the picture."
        case .music: "Choose the music, and where it comes and goes."
        case .mix: "Bring voices, noises and music into balance."
        }
    }

    var symbol: String {
        switch self {
        case .edit: "scissors"
        case .dub: "mic"
        case .sound: "waveform"
        case .music: "music.note"
        case .mix: "slider.vertical.3"
        }
    }

    /// The entry on the film's board that this page belongs to.
    var job: FilmProject.Job {
        switch self {
        case .edit: .editing
        case .dub, .sound, .mix: .sound
        case .music: .music
        }
    }

    var changesPicture: Bool { self == .edit }

    init(_ job: FilmProject.Job) { self = job == .music ? .music : job == .sound ? .sound : .edit }
}

/// Where a film is put together. One scene, one timeline, and a page for each kind of work on it: what can be added stands on
/// the left, the picture in the middle, and what can be done with the touched thing on the right.
struct CuttingRoom: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Bench.self) private var bench
    @State var page: CuttingPage
    var leave: (Bool) -> Void
    @State private var desk: SceneDesk?
    @State private var picked: Pick?
    @State private var stills: [String: CGImage] = [:]
    @State private var zoom = 44.0
    @State private var booth = DubBooth()

    var body: some View {
        SetScreen(hasPanel: true, isDeskWide: true) { size in
            if page == .dub, let desk { DubCue(desk: desk, booth: booth, picked: picked, size: size) }
        } top: { bar } leading: {
            if let desk { shelf(desk).frame(width: shelfWidth) }
        } trailing: {
            if let desk { panel(desk).frame(width: panelWidth) }
        } bottom: { counter }
            .onAppear { open() }
            .onChange(of: bench.scene) { open() }
            .onChange(of: bench.film) { desk?.update(bench.film) }
            .onChange(of: page) { turn() }
            .onDisappear { booth.stop(game); desk?.close() }
            .task(id: bench.scene) { await develop() }
            .task { if let guide = game.guide { await show(guide) } }
            .keepsWork { booth.stop(game) }
    }

    // MARK: Along the top

    private var bar: some View {
        HStack(spacing: px(room.isShallow ? 6 : 10)) {
            MonitorButton(symbol: "xmark", label: "Leave the cutting room") { finish(false) }.accessibilityIdentifier("back").comesLast()
            HStack(spacing: px(2)) { ForEach(CuttingPage.open) { tab($0) } }.padding(px(3)).background(.black.opacity(0.5), in: .rect(cornerRadius: px(8)))
            if bench.film.scenes.count > 1 { scenes }
            Spacer(minLength: 0)
            if room.width > px(560) {
                undo
                MonitorButton(symbol: "arrow.uturn.forward", label: "Redo") { bench.redo(); Haptics.click() }.hotkey("z", isCommand: true, isShifted: true).disabled(bench.future.isEmpty).accessibilityIdentifier("redo")
            }
            if room.width > px(480) { ActionButton(title: "Done", symbol: "checkmark") { finish(true) }.accessibilityIdentifier("jobDone") } else {
                MonitorButton(symbol: "checkmark", label: "Done", isOn: true) { finish(true) }.accessibilityIdentifier("jobDone")
            }
        }
    }

    private var undo: some View {
        MonitorButton(symbol: "arrow.uturn.backward", label: "Undo") { bench.undo(); Haptics.click() }.hotkey("z", isCommand: true).disabled(bench.past.isEmpty).accessibilityIdentifier("undo")
    }

    private func tab(_ one: CuttingPage) -> some View {
        let isOn = one == page
        return Button { page = one; Haptics.click() } label: {
            HStack(spacing: px(6)) {
                if !room.isSnug || room.isNarrow { Image(systemName: one.symbol).font(.symbol(14, .semibold)) }
                if !room.isNarrow { Text(one.title.said).font(.label(14.5)).lineLimit(1).fixedSize() }
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(isSlim ? 7 : room.isShallow ? 9 : 13)).frame(minWidth: px(38), minHeight: px(38)).fixedSize()
            .background(isOn ? Color.white : .clear, in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityLabel(one.title.said).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("page.\(one.rawValue)")
    }

    private var scenes: some View {
        @Bindable var bench = bench
        return Menu {
            Picker(say("Scene"), selection: $bench.scene) { ForEach(bench.film.scenes.indices, id: \.self) { Text(say("Scene \($0 + 1)")).tag($0) } }
        } label: {
            HStack(spacing: px(5)) {
                Text(say("Scene \(bench.scene + 1)")).font(.label(14)).lineLimit(1).fixedSize()
                Image(systemName: "chevron.down").font(.symbol(10, .bold))
            }
            .foregroundStyle(.white).padding(.horizontal, px(10)).frame(minHeight: px(44)).background(Theme.key, in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityIdentifier("scenes")
    }

    // MARK: On both sides of the picture

    /// The smallest phone lying down is not wide enough for two rows of angles.
    private var isSlim: Bool { room.isShallow && room.width < px(700) }

    private var shelfWidth: CGFloat {
        guard !room.isTall else { return (room.width - px(30)) * 0.42 }
        guard room.isShallow else { return px(280) }
        return page == .edit ? px(isSlim ? 104 : 184) : px(isSlim ? 172 : 190)
    }

    private var panelWidth: CGFloat { room.isTall ? (room.width - px(30)) * 0.58 : room.isShallow ? px(isSlim ? 204 : 232) : px(300) }

    @ViewBuilder private func shelf(_ desk: SceneDesk) -> some View {
        switch page {
        case .edit: AngleShelf(desk: desk, picked: $picked, stills: stills, columns: isSlim ? 1 : 2)
        case .dub: LineShelf(desk: desk, booth: booth, picked: $picked)
        case .sound: NoiseShelf(desk: desk, picked: $picked)
        case .music: MoodShelf(desk: desk)
        case .mix: MixCheck(desk: desk)
        }
    }

    private func panel(_ desk: SceneDesk) -> some View {
        SidePanel {
            switch page {
            case .edit: EditPanel(desk: desk, picked: $picked)
            case .dub: DubPanel(desk: desk, booth: booth, picked: $picked)
            case .sound: SoundPanel(desk: desk, picked: $picked) { page = $0 }
            case .music: MusicPanel(desk: desk)
            case .mix: MixPanel(desk: desk)
            }
        }
    }

    // MARK: Under the picture

    private var counter: some View {
        HStack(alignment: .center, spacing: px(8)) {
            if let desk {
                keys(desk)
                if page == .mix { MixBoard(desk: desk) } else { Timeline(desk: desk, page: page, stills: stills, picked: $picked, zoom: $zoom).allowsHitTesting(!booth.isBusy) }
            } else {
                ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: Timeline.height(page, room))
            }
        }
        .padding(px(7)).background(Theme.slate.opacity(0.96), in: .rect(cornerRadius: px(10)))
    }

    private func keys(_ desk: SceneDesk) -> some View {
        VStack(spacing: px(8)) {
            Button { desk.toggle(); Haptics.click() } label: {
                ZStack {
                    Circle().fill(.white)
                    if desk.isPlaying || desk.player.tracks != nil { Image(systemName: desk.isPlaying ? "pause.fill" : "play.fill").font(.symbol(21, .semibold)).foregroundStyle(Theme.black) } else { ProgressView().tint(.black).environment(\.colorScheme, .light) }
                }
                .frame(width: px(48), height: px(48)).contentShape(.circle)
            }
            .buttonStyle(Press(shape: .circle)).disabled(booth.isBusy).accessibilityLabel(desk.isPlaying ? say("Pause") : say("Play")).accessibilityIdentifier("play").hotkey(" ")
            MonitorButton(symbol: "backward.end.fill", label: "To the start") { desk.player.seek(0) }.disabled(booth.isBusy).accessibilityIdentifier("toStart")
            // Standing up, a phone has no room for it along the top.
            if room.width <= px(560) { undo }
        }
    }

    // MARK: Work

    private func open() {
        booth.stop(game)
        desk?.close()
        picked = nil
        // An angle has the same name in every scene.
        stills = [:]
        desk = SceneDesk(game: game, film: bench.film, scene: bench.scene, hearsMusic: page == .music)
        if page == .dub { picked = firstLine }
    }

    private var firstLine: Pick? { bench.work.performance?.lines.first.map { .line($0.line.index) } }

    private func turn() {
        booth.stop(game)
        desk?.solo = nil
        desk?.listenForMusic(page == .music)
        // What was touched stays touched where the new page can do something with it.
        switch (page, picked) {
        case (.edit, .clip), (.edit, .seam), (.sound, .line), (.sound, .noise), (.dub, .line), (.music, .music): break
        default: picked = page == .dub ? firstLine : page == .music ? .music : nil
        }
    }

    /// Whatever somebody has changed here is their work, and so is what they say is finished.
    private func finish(_ isDone: Bool) {
        booth.stop(game)
        desk?.close()
        bench.film.settle(against: bench.before, finished: isDone ? page.job : nil)
        leave(isDone)
    }

    private func develop() async {
        for shot in bench.work.shots where stills[shot.id] == nil {
            try? await Task.sleep(for: .milliseconds(40))
            await game.whenPresent()
            guard !Task.isCancelled else { return }
            stills[shot.id] = game.still(bench.work, shot: shot, at: min(3, bench.work.range.upperBound), grade: bench.film.grade, width: 280)
        }
    }
}

// MARK: The tour

private extension CuttingRoom {
    /// Works in the room by itself, one thing after the other, and waits at each of them for its picture.
    func show(_ guide: (String) async -> Void) async {
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        for _ in 0 ..< 600 where desk?.player.tracks == nil || stills.count < bench.work.shots.count { await wait(0.1) }
        guard let desk, !Task.isCancelled else { return }
        page = .edit
        desk.player.glance(at: bench.work.length * 0.4)
        await guide("edit")
        bench.edit { $0.split(at: $0.stageTime(at: desk.player.time)) }
        picked = bench.work.clip(at: desk.player.time + 0.01).map { .clip($0.id) }
        await guide("edit-piece")
        if case let .clip(i) = picked { bench.edit { $0.takeOut($0.clips[i]) } }
        picked = bench.work.seams.first.map { .seam($0.id) }
        await guide("edit-hole")
        picked = nil
        desk.play(from: 1)
        await wait(2)
        await guide("edit-playing")
        desk.player.pause()
        if let line = bench.work.performance?.lines.dropFirst().first, VoiceTape.isPossible {
            page = .dub
            await wait(0.3)
            picked = .line(line.line.index)
            desk.player.seek(bench.work.filmTime(of: line.line.time) - 0.8)
            await guide("dub")
            booth.pose(.counting(2), approach: 0.6)
            await guide("dub-count")
            booth.pose(.idle)
            // Nobody speaks in a tour, so another voice of the game does it, a little too late.
            let way = Delivery.feeling("neutral"), cast = bench.work.state.actor(line.actor)?.cast == "theo" ? "mara" : "theo"
            if let made = await game.voices.booth.record(VoiceRequest(bench.work.spoken(line.line.text), as: .named(cast), way)) {
                let lead = [Float](repeating: 0, count: Int(1.3 * Audio.rate))
                await booth.keep(lead + made.audio.left + lead, rate: Audio.rate, cue: 1, line.line, desk, bench, game)
            }
            await wait(2)
            await guide("dub-take")
            desk.player.pause()
        }
        page = .sound
        await wait(0.3)
        await guide("sound")
        let noise = SceneSound.Noise(sound: "telephone", time: bench.work.stageTime(at: bench.work.length * 0.3))
        bench.edit { $0.lay(noise) }
        picked = .noise(noise.id)
        desk.player.glance(at: bench.work.length * 0.3)
        await wait(2)
        await guide("sound-noise")
        picked = .room
        await guide("sound-air")
        page = .music
        bench.writeMusic { $0 = ScoreMood.all[5].piece }
        bench.edit { $0.moveCue(start: $0.stageTime(at: 2), end: $0.stageTime(at: $0.length * 0.7)) }
        picked = .music
        await wait(3)
        await guide("music")
        page = .mix
        desk.play(from: 1)
        await wait(3)
        await guide("mix")
        desk.player.pause()
        await guide("over")
    }
}

extension FilmProject {
    /// Marks every job in the cutting room that somebody has done something for since a film was as it was.
    mutating func settle(against before: FilmProject, finished: Job? = nil) {
        func differs(_ part: (SceneWork) -> some Equatable) -> Bool { zip(scenes, before.scenes).contains { part($0) != part($1) } }
        if differs(\.cuts) || differs(\.start) || differs(\.end) || differs(\.outs) { finish(.editing) }
        if mix != before.mix || differs(\.sound) { finish(.sound) }
        if music != before.music || differs(\.cue) { finish(.music) }
        if let finished { finish(finished) }
    }
}

/// The panel on the right of the picture. What is touched on the timeline can be changed here.
struct SidePanel<Content: View>: View {
    @Environment(\.room) private var room
    @ViewBuilder var content: Content

    var body: some View {
        PanelScroll {
            VStack(alignment: .leading, spacing: px(room.isShallow ? 8 : 12)) { content }.padding(px(room.isShallow ? 10 : 14)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .reads().background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line)).accessibilityElement(children: .contain).accessibilityIdentifier("panel.cutting")
    }
}

/// The heading of what is touched, and under it one sentence.
struct PanelHead: View {
    var title: String
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: px(3)) {
            Text(title).font(.label(16)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("picked")
            if let note { Text(note).font(.label(13)).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// A button in a panel, as wide as the panel lets it.
struct PanelButton: View {
    var title: String
    var symbol: String
    var isMain = false
    var action: () -> Void

    var body: some View {
        Button { action(); Haptics.click() } label: {
            HStack(spacing: px(7)) {
                Image(systemName: symbol).font(.symbol(14, .semibold)).frame(width: px(18))
                Text(title.said).font(.label(14.5)).lineLimit(title.said.count < 12 ? 1 : 2).multilineTextAlignment(.leading).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isMain ? Theme.black : .white).padding(.horizontal, px(10)).padding(.vertical, px(4)).frame(maxWidth: .infinity, minHeight: px(44), alignment: .leading)
            .background(isMain ? Theme.lamp : .white.opacity(0.1), in: .rect(cornerRadius: px(7))).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

/// Something that is moved a little at a time, with a word that says where it is.
struct Nudger: View {
    var title: String
    var reading: String?
    var id: String
    var less: String
    var more: String
    var move: (Double) -> Void

    var body: some View {
        HStack(spacing: px(6)) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title.said).font(.label(13.5)).lineLimit(1).minimumScaleFactor(0.75)
                if let reading { Text(reading).font(.label(12)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.75) }
            }
            Spacer(minLength: 0)
            // Earlier is on the left, as on the timeline.
            HStack(spacing: px(6)) {
                step(-1, "chevron.left", less, "\(id).earlier")
                step(1, "chevron.right", more, "\(id).later")
            }
            .keepsItsSides()
        }
    }

    private func step(_ way: Double, _ symbol: String, _ label: String, _ id: String) -> some View {
        Button { move(way) } label: { Image(systemName: symbol).font(.symbol(14, .bold)).foregroundStyle(.white).frame(width: px(44), height: px(40)).background(.white.opacity(0.13), in: .rect(cornerRadius: px(6))).contentShape(.rect) }
            .buttonStyle(Press()).buttonRepeatBehavior(.enabled).accessibilityLabel(label.said).accessibilityIdentifier(id)
    }
}

extension View {
    /// A key that does the same as a button, where there are keys.
    #if os(tvOS)
    func hotkey(_: Character, isCommand _: Bool = false, isShifted _: Bool = false) -> some View { self }
    #else
    func hotkey(_ key: Character, isCommand: Bool = false, isShifted: Bool = false) -> some View {
        var keys: EventModifiers = isCommand ? .command : []
        if isShifted { keys.insert(.shift) }
        return keyboardShortcut(KeyEquivalent(key), modifiers: keys)
    }
    #endif
}
