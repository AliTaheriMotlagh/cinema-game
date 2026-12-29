import QuartzCore
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// The booth of the dubbing room. The picture runs, three beeps count the player in, and what they say is laid on the lips.
@Observable
final class DubBooth {
    enum State: Equatable {
        case idle
        /// The microphone is being opened.
        case opening
        /// So many beeps are still to come before the line.
        case counting(Int)
        case rolling
        case keeping
    }

    private(set) var state = State.idle
    /// Why there is no new take.
    private(set) var problem: String?
    /// 0 when the count begins, 1 when the actor opens the mouth.
    private(set) var approach = 0.0

    var isBusy: Bool { state != .idle }

    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var isStopped = false

    static let name = "take"
    private static let fresh = "dubbing-take"
    /// Seconds between two beeps.
    private static let beat = 0.8

    /// What the names of all takes of one film begin with.
    static func shelf(_ film: UUID) -> String { "\(name)-\(film.uuidString)" }

    func record(_ line: ActorTrack.Line, desk: SceneDesk, bench: Bench, game: Game) {
        guard !isBusy else { return }
        problem = nil
        isStopped = false
        state = .opening
        desk.player.pause()
        job = Task { await run(line, desk, bench, game) }
    }

    /// The line is finished, so the take is too.
    func cut() { isStopped = true }

    /// Looks as it does in the middle of a take, for the tour, which has no voice.
    func pose(_ state: State, approach: Double = 0) { (self.state, self.approach) = (state, approach) }

    /// Somebody leaves in the middle. Nothing is kept.
    func stop(_ game: Game) {
        guard isBusy else { return }
        job?.cancel()
        job = nil
        game.company.tape.cut(sound: game.sound)
        game.company.tape.erase(Self.fresh)
        (state, approach) = (.idle, 0)
    }

    private func run(_ line: ActorTrack.Line, _ desk: SceneDesk, _ bench: Bench, _ game: Game) async {
        let tape = game.company.tape, work = bench.work, start = work.filmTime(of: line.time), lead = Self.beat * 3
        desk.isQuiet = true
        defer { desk.isQuiet = false }
        // Whoever speaks sees the actor for a moment before the count.
        desk.player.glance(at: max(start - lead, 0))
        await tape.roll(Self.fresh, sound: game.sound)
        guard !Task.isCancelled else { return }
        guard tape.state == .rolling(Self.fresh) else {
            problem = tape.state == .refused ? say("The microphone is off for this game. You can turn it on in the settings of the device.") : say("The microphone could not be opened. Try it once more.")
            state = .idle
            return
        }
        let zero = CACurrentMediaTime() + 0.35
        var beeps = 3, isRunning = false, cue: Double?
        while !Task.isCancelled {
            let now = CACurrentMediaTime() - zero, film = start - lead + now
            // A line at the very beginning has less picture before it than beeps.
            if !isRunning, now >= 0, film >= 0 {
                isRunning = true
                desk.player.play(from: film, isSilent: true)
            }
            if beeps > 0, now >= Double(3 - beeps) * Self.beat {
                game.sound.speak(.beep, isWished: true)
                state = .counting(beeps)
                Haptics.click()
                beeps -= 1
            }
            approach = min(max(now / lead, 0), 1)
            if cue == nil, now >= lead {
                // Where the tape stands when the actor opens the mouth.
                cue = tape.position - (now - lead) + 0.02
                state = .rolling
            }
            if cue != nil, isStopped || now > lead + line.duration + 1.2 || tape.state != .rolling(Self.fresh) { break }
            if cue == nil, isStopped { break }
            try? await Task.sleep(for: .milliseconds(12))
        }
        guard !Task.isCancelled else { return }
        desk.player.pause()
        state = .keeping
        approach = 0
        tape.cut(sound: game.sound)
        let raw = tape.hand(over: Self.fresh)
        guard let raw, let cue else {
            state = .idle
            desk.player.glance(at: start)
            return
        }
        desk.isQuiet = false
        await keep(raw.samples, rate: raw.rate, cue: cue, line, desk, bench, game)
        state = .idle
    }

    /// Cleans a take, puts it on the shelf and into the film, and plays it.
    func keep(_ samples: [Float], rate: Double, cue: Double, _ line: ActorTrack.Line, _ desk: SceneDesk, _ bench: Bench, _ game: Game) async {
        let made = await Task.detached(priority: .userInitiated) { DubTake(samples, rate: rate, cue: cue, line: line.duration) }.value
        guard !Task.isCancelled else { return }
        let start = bench.work.filmTime(of: line.time), key = "\(Self.shelf(bench.film.id))-\(UUID().uuidString.prefix(8))"
        guard let made, game.company.tape.store(made.audio, as: key) else {
            problem = say("Nobody was heard. Come closer to the microphone and say it again.")
            Haptics.failure()
            desk.player.glance(at: start)
            return
        }
        bench.edit { $0.change(line: line.index) { edit in
            edit.takes.append(key)
            (edit.take, edit.isOut) = (key, false)
            edit.shift = min(max(made.late, SceneWork.shiftReach.lowerBound), SceneWork.shiftReach.upperBound)
        } }
        Haptics.success()
        desk.play(bench.film, from: max(start - 0.8, 0))
    }
}

/// The lines of the scene, to be spoken again one by one.
struct LineShelf: View {
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    var booth: DubBooth
    @Binding var picked: Pick?

    var body: some View {
        let work = bench.work
        ScrollViewReader { page in
            PanelScroll {
                VStack(alignment: .leading, spacing: px(5)) {
                    Text(say("Which line?")).font(.label(13)).foregroundStyle(Theme.dim)
                    ForEach(work.performance?.lines ?? [], id: \.line.index) { actor, line in row(actor, line).id(line.index) }
                }
                .padding(px(8))
            }
            .onChange(of: picked) { if case let .line(i) = picked { withAnimation { page.scrollTo(i) } } }
        }
        .reads().background(Theme.slate.opacity(0.94), in: .rect(cornerRadius: px(10))).overlay(RoundedRectangle(cornerRadius: px(10)).stroke(Theme.line)).disabled(booth.isBusy)
    }

    private func row(_ actor: String, _ line: ActorTrack.Line) -> some View {
        let isOn = picked == .line(line.index), isDubbed = bench.work.lineWork(line.index).take != nil
        return Button {
            picked = .line(line.index)
            desk.player.seek(bench.work.filmTime(of: line.time) + 0.02)
            Haptics.click()
        } label: {
            VStack(alignment: .leading, spacing: px(1)) {
                HStack(spacing: px(5)) {
                    Text(bench.names[actor] ?? "").font(.label(12)).foregroundStyle(isOn ? Theme.black.opacity(0.7) : actor == "a" ? Theme.lamp : Theme.sky)
                    if isDubbed { Image(systemName: "mic.fill").font(.symbol(10)).foregroundStyle(Theme.record) }
                }
                Text(bench.work.spoken(line.text)).font(.label(14)).lineLimit(3).multilineTextAlignment(.leading)
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(9)).padding(.vertical, px(6)).frame(maxWidth: .infinity, minHeight: px(44), alignment: .leading)
            .background(isOn ? Color.white : .white.opacity(0.09), in: .rect(cornerRadius: px(6))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityLabel(isDubbed ? say("\(bench.names[actor] ?? ""): \(bench.work.spoken(line.text)). Recorded again") : "\(bench.names[actor] ?? ""): \(bench.work.spoken(line.text))").accessibilityIdentifier("say.\(line.index)")
    }
}

/// Record, compare, choose.
struct DubPanel: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    var booth: DubBooth
    @Binding var picked: Pick?

    var body: some View {
        if case let .line(i) = picked, let found = bench.work.performance?.lines.first(where: { $0.line.index == i }) {
            line(found.actor, found.line)
        } else {
            PanelHead(title: say("Dubbing"), note: say("Touch the line that you want to speak yourself."))
        }
    }

    @ViewBuilder private func line(_ actor: String, _ line: ActorTrack.Line) -> some View {
        let edit = bench.work.lineWork(line.index)
        if room.isShallow == false { PanelHead(title: bench.names[actor] ?? "", note: say("The picture runs, and three beeps count you in. Speak when the bar reaches the edge, and stay on the lips. Headphones help.")) }
        recorder(line)
        if let problem = booth.problem { Text(problem).font(.label(13.5)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("dubProblem") }
        if !booth.isBusy {
            if edit.takes.isEmpty, room.isShallow { Text(say("Three beeps count you in. Speak when the bar reaches the edge of the picture.")).font(.label(13)).foregroundStyle(.white.opacity(0.72)).fixedSize(horizontal: false, vertical: true) }
            if !edit.takes.isEmpty { takes(edit, line) }
            if edit.take != nil { place(edit, line) }
        }
    }

    private func recorder(_ line: ActorTrack.Line) -> some View {
        Button { if booth.isBusy { booth.cut() } else { booth.record(line, desk: desk, bench: bench, game: game) } } label: {
            HStack(spacing: px(9)) {
                switch booth.state {
                case .idle:
                    Image(systemName: "mic.fill").font(.symbol(17, .semibold))
                    Text(say("Record")).font(.label(17))
                case .opening, .keeping: ProgressView().tint(.white)
                case .counting, .rolling:
                    RoundedRectangle(cornerRadius: px(2)).fill(.white).frame(width: px(14), height: px(14))
                    Text(say("Stop")).font(.label(17))
                    Capsule().fill(.white.opacity(0.35)).frame(height: px(6)).overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(.white).frame(width: g.size.width * game.company.tape.level) } }
                }
            }
            .foregroundStyle(.white).padding(.horizontal, px(14)).frame(maxWidth: .infinity, minHeight: px(50)).background(Theme.record, in: .rect(cornerRadius: px(8))).contentShape(.rect)
        }
        .buttonStyle(Press()).disabled(booth.state == .opening || booth.state == .keeping).accessibilityLabel(booth.isBusy ? say("Stop") : say("Record")).accessibilityIdentifier("record")
    }

    /// What there is of this line. A touch puts it into the film and plays it.
    @ViewBuilder private func takes(_ edit: SceneSound.LineWork, _ line: ActorTrack.Line) -> some View {
        Text(say("Which voice is in the film?")).font(.label(13)).foregroundStyle(Theme.dim)
        choice(say("The voice from the set"), "take.set", isOn: edit.take == nil) { use(nil, line) }
        ForEach(Array(edit.takes.enumerated()), id: \.element) { i, key in
            HStack(spacing: px(5)) {
                choice(say("Take \(i + 1)"), "take.\(i + 1)", isOn: edit.take == key) { use(key, line) }
                MonitorButton(symbol: "trash", label: say("Throw take \(i + 1) away")) {
                    bench.edit { $0.change(line: line.index) { all in
                        all.takes.removeAll { $0 == key }
                        if all.take == key { (all.take, all.shift) = (nil, 0) }
                    } }
                }
            }
        }
    }

    private func choice(_ name: String, _ id: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: px(8)) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.symbol(16))
                Text(name).font(.label(14.5)).lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.symbol(12)).opacity(0.6)
            }
            .foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(10)).frame(maxWidth: .infinity, minHeight: px(44)).background(isOn ? Color.white : .white.opacity(0.1), in: .rect(cornerRadius: px(7))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier(id)
    }

    private func use(_ key: String?, _ line: ActorTrack.Line) {
        bench.edit { $0.change(line: line.index) { edit in
            if edit.take != key { edit.shift = 0 }
            edit.take = key
        } }
        desk.play(bench.film, from: max(bench.work.filmTime(of: line.time) - 0.8, 0))
    }

    /// How the take sits on the lips, and what helps.
    @ViewBuilder private func place(_ edit: SceneSound.LineWork, _ line: ActorTrack.Line) -> some View {
        Text(verdict(edit, line)).font(.label(13.5)).foregroundStyle(abs(edit.shift) < 0.12 ? Theme.good : .white.opacity(0.85)).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("sync")
        Nudger(title: "Its place", id: "shift", less: "Earlier|in time", more: "Later|in time") { way in
            bench.edit(as: "shift\(line.index)") { $0.change(line: line.index) { $0.shift = min(max($0.shift + way / 24, SceneWork.shiftReach.lowerBound), SceneWork.shiftReach.upperBound) } }
        }
        if abs(edit.shift) > 0.02 {
            PanelButton(title: "Begin with the lips", symbol: "mouth") {
                bench.edit { $0.change(line: line.index) { $0.shift = 0 } }
                desk.play(bench.film, from: max(bench.work.filmTime(of: line.time) - 0.8, 0))
            }
            .accessibilityIdentifier("onTheLips")
        }
    }

    private func verdict(_ edit: SceneSound.LineWork, _ line: ActorTrack.Line) -> String {
        let long = (edit.take.flatMap { game.company.tape.take($0)?.audio.duration } ?? line.duration) - line.duration
        let start = abs(edit.shift) < 0.12 ? say("It begins with the lips.") : edit.shift > 0 ? say("It begins \(edit.shift, digits: 1) seconds after the lips.") : say("It begins \(-edit.shift, digits: 1) seconds before the lips.")
        let end = abs(long) < 0.35 ? "" : long > 0 ? say("The mouth is closed before you have finished. Speak a little faster.") : say("The mouth still moves when you are done. Take a little more time.")
        return end.isEmpty ? start : "\(start) \(end)"
    }
}

/// What lies over the picture: the words, and a bar that crosses the picture and arrives with the line.
struct DubCue: View {
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var desk: SceneDesk
    var booth: DubBooth
    var picked: Pick?
    var size: CGSize

    var body: some View {
        let frame = stage.pictureFrame(in: size)
        ZStack {
            if case .counting = booth.state {
                Rectangle().fill(.white.opacity(0.9)).frame(width: px(4), height: frame.height).position(x: frame.minX + frame.width * booth.approach, y: frame.midY)
            }
            if case let .counting(n) = booth.state { Text(numeral(n)).font(.gear(54)).foregroundStyle(.white).shadow(color: .black, radius: 6).position(x: frame.midX, y: frame.midY).accessibilityIdentifier("count") }
            if booth.state == .rolling {
                RoundedRectangle(cornerRadius: px(3)).stroke(Theme.record, lineWidth: px(3)).frame(width: frame.width, height: frame.height).position(x: frame.midX, y: frame.midY)
            }
            if case let .line(i) = picked, !desk.isPlaying || booth.isBusy, let line = bench.work.performance?.lines.first(where: { $0.line.index == i })?.line {
                Text(bench.work.spoken(line.text)).font(.label(16)).foregroundStyle(booth.state == .rolling ? Theme.lamp : .white).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
                    .padding(.horizontal, px(10)).padding(.vertical, px(4)).background(.black.opacity(0.72), in: .rect(cornerRadius: px(6))).frame(maxWidth: frame.width * 0.94).reads()
                    .frame(width: frame.width, height: frame.height - px(8), alignment: .bottom).position(x: frame.midX, y: frame.midY)
            }
        }
        .allowsHitTesting(false)
    }
}
