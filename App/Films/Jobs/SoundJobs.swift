import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A desk under a playing scene. Moving a fader mixes the scene again while it runs.
private struct Desk<Side: View>: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Bench.self) private var bench
    var title: String
    var controls: [MixLesson.Control]
    @Binding var values: [Double]
    /// Whoever writes the music has to hear it, whatever the film has promised.
    var hasMusic: Bool?
    var leave: (Bool) -> Void
    @ViewBuilder var side: (Reel.Report?) -> Side
    @State private var player: FilmPlayer?
    @State private var remix: Task<Void, Never>?

    private var isTight: Bool { room.isShallow }

    var body: some View {
        SetScreen { _ in EmptyView() } top: {
            JobBar(title: title) { player?.stop(); leave($0) } middle: {
                MonitorButton(symbol: player?.isPlaying == true ? "pause.fill" : "play.fill", label: player?.isPlaying == true ? say("Pause") : say("Play")) {
                    guard let player else { return }
                    if player.isPlaying { player.pause() } else { player.play() }
                }
                .accessibilityIdentifier("play")
                if player?.isPreparing == true { ProgressView().tint(.white).accessibilityLabel(say("Mixing")) }
            }
        } leading: { EmptyView() } trailing: {
            side(player?.report).frame(width: px(isTight ? 210 : 300))
        } bottom: {
            HStack(spacing: px(10)) { ForEach(controls.indices, id: \.self) { ChannelFader(control: controls[$0], value: $values[$0]) } }
                .frame(height: px((isTight ? 150 : 230) + (Device.canPoint ? 0 : 84)))
        }
        .onAppear { open() }
        .onChange(of: bench.scene) { open() }
        .onChange(of: bench.film.mix) { mixAgain() }
        .onChange(of: bench.film.music) { mixAgain() }
        .onDisappear { remix?.cancel(); player?.stop() }
    }

    private func open() {
        remix?.cancel()
        player?.stop()
        let new = FilmPlayer(game: game, film: bench.film, only: bench.scene)
        player = new
        new.seek(0)
        new.onEnd = { [weak new] in new?.play(from: 0) }
        remix = Task {
            await new.prepare(hasMusic: hasMusic)
            if !Task.isCancelled { new.play(from: 0) }
        }
    }

    /// Waits for the hand to rest, then lays the new mix under the picture without stopping it.
    private func mixAgain() {
        guard let player else { return }
        player.update(bench.film)
        remix?.cancel()
        remix = Task {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            await player.prepare(hasMusic: hasMusic)
            if !Task.isCancelled, player.isPlaying { player.play(from: player.time) }
        }
    }
}

/// Voices, room, steps and music in balance.
struct SoundJob: View {
    @Environment(\.room) private var room
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void

    private static let controls: [MixLesson.Control] = [
        .init(id: "voices", title: "Voices", range: -12 ... 6, start: 0, unit: "dB"), .init(id: "room", title: "Room", range: -24 ... 9, start: 0, unit: "dB"), .init(id: "foley", title: "Steps and hands", range: -24 ... 9, start: 0, unit: "dB"),
        .init(id: "music", title: "Music", range: -30 ... 3, start: -9, unit: "dB"), .init(id: "duck", title: "Music steps back", range: 0 ... 18, start: 6, unit: "dB"),
    ]

    var body: some View {
        Desk(title: "Sound", controls: Self.controls, values: Binding(get: { let m = bench.film.mix; return [m.voices, m.room, m.foley, m.music, m.duck] }, set: { bench.film.mix = MixSettings(voices: $0[0], room: $0[1], foley: $0[2], music: $0[3], duck: $0[4]) }), leave: leave) { report in
            VStack(alignment: .leading, spacing: px(room.isShallow ? 7 : 12)) {
                if let report {
                    if let over = report.voiceOverMusic { ReadingBar(reading: .init(label: "Voices over music", value: over, target: 8 ... 22, unit: "dB")) }
                    ReadingBar(reading: .init(label: "Loudness", value: report.loudness, target: -17.5 ... -14.5, unit: "LUFS"))
                    ReadingBar(reading: .init(label: "Loudest peak", value: report.peak, target: -12 ... -0.9, unit: "dB"))
                } else { ProgressView().tint(.white) }
                if !room.isShallow { Text(say("Every word must land. The music may only touch it.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            }
            .monitorPanel(room.isShallow ? 9 : 12)
        }
    }
}

/// The score, written against the picture.
struct MusicJob: View {
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void

    private static let controls: [MixLesson.Control] = [
        .init(id: "tempo", title: "Pulse", range: 50 ... 140, start: 70, unit: "bpm"), .init(id: "minor", title: "Major to minor", range: 0 ... 1, start: 0.8, unit: ""), .init(id: "tension", title: "Tension", range: 0 ... 1, start: 0.3, unit: ""),
        .init(id: "density", title: "Notes", range: 0 ... 1, start: 0.3, unit: ""),
    ]

    var body: some View {
        let music = bench.film.music
        Desk(title: "Music", controls: Self.controls, values: Binding(get: { [music.tempo, music.minor, music.tension, music.density] }, set: { bench.film.music = ScoreSettings(tempo: $0[0], minor: $0[1], tension: $0[2], density: $0[3], seed: music.seed) }), hasMusic: true, leave: leave) { _ in
            VStack(alignment: .leading, spacing: px(10)) {
                Canvas { context, size in MixPicture.score(music, context, size) }.frame(minHeight: px(44), maxHeight: px(150)).accessibilityHidden(true)
                if bench.film.rule == .noMusic { RuleNote(text: "This film does without music. What you write here waits for the credits.") }
                QuietButton(title: "Another theme", symbol: "dice") { bench.film.music.seed = bench.film.music.seed % 40 + 1; Haptics.click() }.accessibilityIdentifier("theme")
            }
            .monitorPanel()
        }
    }
}
