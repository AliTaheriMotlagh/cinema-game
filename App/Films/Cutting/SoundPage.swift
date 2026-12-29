import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The noises of the house. A touch on a name plays it, and the plus lays it under the picture at the red line.
struct NoiseShelf: View {
    @Environment(Game.self) private var game
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    @Binding var picked: Pick?

    var body: some View {
        PanelScroll {
            VStack(alignment: .leading, spacing: px(4)) {
                Text(say("Add at the red line")).font(.label(13)).foregroundStyle(Theme.dim)
                ForEach(SoundThing.Kind.allCases, id: \.self) { kind in
                    Text(kind.title.said).font(.label(12)).foregroundStyle(Theme.lamp).padding(.top, px(6)).accessibilityAddTraits(.isHeader)
                    ForEach(SoundThing.all.filter { $0.kind == kind }) { row($0) }
                }
            }
            .padding(px(8))
        }
        .reads().background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line))
    }

    private func row(_ thing: SoundThing) -> some View {
        HStack(spacing: px(4)) {
            Button { hear(thing) } label: {
                HStack(spacing: px(7)) {
                    Image(systemName: thing.symbol).font(.symbol(13)).foregroundStyle(Theme.good).frame(width: px(20))
                    Text(thing.name.said).font(.label(13.5)).lineLimit(2).multilineTextAlignment(.leading).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(.white).frame(minHeight: px(44)).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityLabel(say("Hear: \(thing.name)")).accessibilityIdentifier("hear.\(thing.id)")
            Button { add(thing) } label: { Image(systemName: "plus").font(.symbol(14, .bold)).foregroundStyle(.white).frame(width: px(40), height: px(40)).background(.white.opacity(0.13), in: .rect(cornerRadius: px(6))).contentShape(.rect) }
                .buttonStyle(Press()).accessibilityLabel(say("Add: \(thing.name)")).accessibilityIdentifier("add.\(thing.id)")
        }
    }

    private func hear(_ thing: SoundThing) {
        desk.player.pause()
        game.sound.hush()
        game.sound.speak(SoundKit.shared.thing(thing.id), isWished: true)
    }

    private func add(_ thing: SoundThing) {
        let noise = SceneSound.Noise(sound: thing.id, time: bench.work.stageTime(at: desk.player.time))
        bench.edit { $0.lay(noise) }
        picked = .noise(noise.id)
        Haptics.thump()
    }
}

/// What can be done with a line, a noise, the steps or the air of the place.
struct SoundPanel: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    @Binding var picked: Pick?
    var turn: (CuttingPage) -> Void

    var body: some View {
        switch picked {
        case let .line(i): if let line = bench.work.performance?.lines.first(where: { $0.line.index == i }) { voice(line.actor, line.line) } else { idle }
        case let .noise(id): if let noise = bench.work.sound?.effects.first(where: { $0.id == id }) { self.noise(noise) } else { idle }
        case .steps: steps
        case .room: air
        default: idle
        }
    }

    @ViewBuilder private var idle: some View {
        PanelHead(title: say("The sound of this scene"), note: say("Touch a line or a noise on the timeline to change it. New noises are on the left."))
        PanelButton(title: "Footsteps", symbol: "shoeprints.fill") { picked = .steps }.accessibilityIdentifier("toSteps")
        PanelButton(title: "The air of the place", symbol: "wind") { picked = .room }.accessibilityIdentifier("toAir")
        PanelButton(title: "Everything too loud or too soft?", symbol: "slider.vertical.3") { turn(.mix) }.accessibilityIdentifier("toMix")
    }

    // MARK: A line

    @ViewBuilder private func voice(_ actor: String, _ line: ActorTrack.Line) -> some View {
        let edit = bench.work.lineWork(line.index), words = bench.work.spoken(line.text)
        PanelHead(title: bench.names[actor] ?? "", note: game.language == .persian ? "«\(words)»" : "“\(words)”")
        PlayHere(desk: desk, from: bench.work.filmTime(of: line.time + edit.shift), lasts: line.duration)
        Breaker(title: "In the film", isOn: Binding { !bench.work.lineWork(line.index).isOut } set: { isIn in bench.edit { $0.change(line: line.index) { $0.isOut = !isIn } } })
        if !edit.isOut {
            loudness("gain\(line.index)", Binding { bench.work.lineWork(line.index).gain } set: { new in bench.edit(as: "gain\(line.index)") { $0.change(line: line.index) { $0.gain = new } } })
            Nudger(title: "Its place", reading: lateness(edit.shift), id: "shift", less: "Earlier|in time", more: "Later|in time") { way in
                bench.edit(as: "shift\(line.index)") { $0.change(line: line.index) { $0.shift = min(max(($0.shift * 20 + way).rounded() / 20, SceneWork.shiftReach.lowerBound), SceneWork.shiftReach.upperBound) } }
            }
            if VoiceTape.isPossible { PanelButton(title: edit.takes.isEmpty ? "Record this line again" : "Choose a take", symbol: "mic") { turn(.dub) }.accessibilityIdentifier("toDub") }
        }
    }

    // MARK: A noise

    @ViewBuilder private func noise(_ noise: SceneSound.Noise) -> some View {
        PanelHead(title: SoundThing.named(noise.sound).name.said, note: room.isShallow ? nil : say("Push it along the timeline until it falls on the right moment."))
        PlayHere(desk: desk, from: bench.work.filmTime(of: noise.time), lasts: desk.lengths[noise.sound] ?? 1)
        loudness("gain\(noise.id)", Binding { bench.work.sound?.effects.first { $0.id == noise.id }?.gain ?? 0 } set: { new in change(noise, as: "gain\(noise.id)") { $0.gain = new } })
        Nudger(title: "Its place", reading: say("\(bench.work.filmTime(of: noise.time), digits: 2) seconds"), id: "shift", less: "Earlier|in time", more: "Later|in time") { way in
            let range = bench.work.range
            change(noise, as: "move\(noise.id)") { $0.time = min(max($0.time + way / 24, range.lowerBound), range.upperBound) }
        }
        PanelButton(title: "Take it out", symbol: "trash") {
            bench.edit { $0.changeSound { $0.effects.removeAll { $0.id == noise.id } } }
            picked = nil
        }
        .accessibilityIdentifier("takeOut")
    }

    private func change(_ noise: SceneSound.Noise, as hand: String, _ change: (inout SceneSound.Noise) -> Void) {
        bench.edit(as: hand) { $0.changeSound { all in if let i = all.effects.firstIndex(where: { $0.id == noise.id }) { change(&all.effects[i]) } } }
    }

    // MARK: Steps and air

    @ViewBuilder private var steps: some View {
        PanelHead(title: say("Footsteps"), note: say("Made afterwards by somebody in the right shoes, a foley artist, because a microphone on the set hears only voices."))
        Breaker(title: "In the film", isOn: Binding { bench.work.sound?.hasSteps ?? true } set: { isIn in bench.edit { $0.changeSound { $0.hasSteps = isIn } } })
        if bench.work.sound?.hasSteps ?? true { loudness("steps", Binding { bench.work.sound?.stepsGain ?? 0 } set: { new in bench.edit(as: "steps") { $0.changeSound { $0.stepsGain = new } } }) }
    }

    @ViewBuilder private var air: some View {
        let now = bench.work.sound?.room
        PanelHead(title: say("The air of the place"), note: say("Every place sounds of something when nobody speaks. This room tone lies under the whole scene."))
        loudness("air", Binding { bench.work.sound?.roomGain ?? 0 } set: { new in bench.edit(as: "air") { $0.changeSound { $0.roomGain = new } } })
        ForEach(SoundThing.rooms, id: \.name) { room in
            Button { bench.edit { $0.changeSound { $0.room = room.id } }; Haptics.click() } label: {
                HStack {
                    Text(room.name.said).font(.label(14)).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if room.id == now { Image(systemName: "checkmark").font(.symbol(13, .bold)) }
                }
                .foregroundStyle(room.id == now ? Theme.black : .white).padding(.horizontal, px(10)).frame(minHeight: px(44)).background(room.id == now ? Color.white : .white.opacity(0.1), in: .rect(cornerRadius: px(6))).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityAddTraits(room.id == now ? .isSelected : []).accessibilityIdentifier("room.\(room.id ?? "own")")
        }
    }

    private func loudness(_ id: String, _ value: Binding<Double>) -> some View {
        Fader(title: "Volume", value: value, range: SceneWork.gainReach, label: Self.decibels).id(id)
    }

    static func decibels(_ value: Double) -> String { say("\(value, digits: 0, isSigned: true) dB") }

    private func lateness(_ shift: Double) -> String {
        abs(shift) < 0.01 ? say("As it was spoken") : shift > 0 ? say("\(shift, digits: 2) seconds later") : say("\(-shift, digits: 2) seconds earlier")
    }
}

/// Plays a moment with a little before it and a little after it, because nobody can judge a sound without what is round it.
struct PlayHere: View {
    var desk: SceneDesk
    var from: Double
    var lasts: Double
    @State private var end: Task<Void, Never>?

    var body: some View {
        PanelButton(title: "Hear it in the scene", symbol: "play.fill", isMain: true) {
            desk.play(from: max(from - 0.8, 0))
            end?.cancel()
            end = Task {
                while !Task.isCancelled, desk.player.time < from + lasts + 0.7 { try? await Task.sleep(for: .milliseconds(50)) }
                guard !Task.isCancelled, desk.isPlaying else { return }
                desk.player.pause()
                desk.player.glance(at: from)
            }
        }
        .accessibilityIdentifier("hearHere").onDisappear { end?.cancel() }
    }
}
