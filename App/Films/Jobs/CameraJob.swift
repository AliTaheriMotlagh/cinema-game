import FilmScience
import Observation
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Pick an angle, roll, and operate it while the scene plays. The take is what the hands did.
struct CameraJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void

    private enum Phase: Equatable { case framing, slate, rolling, watching }

    @State private var phase = Phase.framing
    @State private var angle = AutoCrew.Angle.closeA
    @State private var tool = Tool.lens
    @State private var hasPuller = true
    @State private var recorder = Recorder()
    @State private var sound: Audio?
    @State private var shown: String?
    @State private var takes = 0
    /// The scene the headphones have.
    @State private var heard = -1
    @State private var job: Task<Void, Never>?

    /// Follows the hand thirty times a second.
    @Observable
    final class Recorder {
        private(set) var progress = 0.0
        @ObservationIgnored private(set) var take: CameraTake?

        func begin(with camera: CameraState) {
            take = CameraTake(base: camera)
            progress = 0
        }

        func note(_ camera: CameraState, at time: Double, of duration: Double) {
            guard var take else { return }
            while Double(take.sampleCount) / CameraTake.sampleRate <= time { take.record(camera) }
            self.take = take
            let share = min(time / max(duration, 0.1), 1)
            if abs(share - progress) > 0.004 { progress = share }
        }

        func end() -> CameraTake? {
            defer { take = nil; progress = 0 }
            return take
        }
    }

    private var mine: [Shot] { bench.work.shots.filter(\.isPlayers) }
    private var duration: Double { bench.work.performance?.duration ?? 1 }

    private var isTight: Bool { room.isShallow }
    /// A still camera is framed, and then nobody touches it until the cut.
    private var isLocked: Bool { bench.film.rule == .still }
    /// A film with one lens leaves nothing to choose.
    private var tools: [Tool] { (bench.film.rule?.lens == nil ? [.lens] : []) + (hasPuller ? [] : [.focus]) + [.height, .roll, .support] }

    var body: some View {
        SetScreen(canLook: phase == .framing || phase == .rolling && !isLocked, showsThirds: phase == .framing, isRolling: phase == .rolling) { _ in EmptyView() } top: {
            JobBar(title: "Camera") { leave($0) } middle: {
                if !isTight { if phase != .rolling { TakeInfo() } } else if phase == .framing { AngleRow(angle: $angle, angles: AutoCrew.Angle.allCases, rule: bench.film.rule) }
            }
            .disabled(phase == .slate || phase == .rolling)
        } leading: { EmptyView() } trailing: {
            VStack {
                if phase == .framing || phase == .watching { list }
                Spacer(minLength: 0)
            }
        } bottom: {
            VStack(spacing: px(4)) {
                if phase == .rolling || phase == .watching {
                    ProgressView(value: recorder.progress).tint(Theme.record).frame(maxWidth: px(520)).opacity(phase == .rolling ? 1 : 0)
                } else {
                    if !isTight { AngleRow(angle: $angle, angles: AutoCrew.Angle.allCases, rule: bench.film.rule) }
                    ToolDesk(tools: tools, selection: $tool)
                }
            }
            .frame(maxWidth: .infinity)
        } stick: {
            if phase == .framing || phase == .slate || phase == .rolling && !isLocked { WalkControl() }
        } shutter: { roll }
            .overlay { if phase == .slate { Slate(scene: bench.work.script.title, take: takes) } }
            .onAppear { open() }
            .onChange(of: bench.scene) { open() }
            .onDisappear { job?.cancel(); stage.onTick = nil }
            .animation(.easeOut(duration: 0.2), value: phase)
    }

    /// The takes in the can for this scene.
    private var list: some View {
        VStack(alignment: .leading, spacing: px(6)) {
            Button { hasPuller.toggle(); if !tools.contains(tool) { tool = tools[0] } } label: {
                Label(hasPuller ? say("Focus puller on") : say("You pull focus"), systemImage: "scope").font(.label(14)).foregroundStyle(.white).frame(minHeight: px(40))
            }
            .buttonStyle(Press()).accessibilityIdentifier("puller")
            if let lens = bench.film.rule?.lens { RuleNote(text: say("One lens: \(Int(lens)) mm. Walk instead.")) }
            if isLocked { RuleNote(text: "Frame it, let go, and roll. It stays like that until the cut.") }
            if bench.film.rule == .apart { RuleNote(text: "Only one of the two in each picture.") }
            if mine.isEmpty {
                Text(say("The company films every angle you leave.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView {
                    VStack(spacing: px(4)) {
                        ForEach(mine) { shot in
                            HStack(spacing: px(6)) {
                                Button { watch(shot) } label: {
                                    HStack { Image(systemName: shown == shot.id ? "stop.fill" : "play.fill").font(.symbol(11)); Text(shot.name.said).font(.label(14)).lineLimit(1).minimumScaleFactor(0.7); Spacer(minLength: 0) }
                                        .foregroundStyle(.white).frame(minHeight: px(40)).contentShape(.rect)
                                }
                                .buttonStyle(Press()).accessibilityIdentifier("shot.\(shot.name)")
                                Button { bench.work.removeShot(shot.id); Haptics.click() } label: { Image(systemName: "trash").font(.symbol(13)).foregroundStyle(Theme.dim).frame(width: px(34), height: px(40)) }
                                    .buttonStyle(Press()).accessibilityLabel(say("Throw away \(shot.name)"))
                            }
                        }
                    }
                }
                .frame(maxHeight: min(px(44) * CGFloat(mine.count), px(isTight ? 90 : 220)))
            }
        }
        .monitorPanel(10).frame(width: px(isTight ? 190 : 230))
    }

    private var roll: some View {
        Button { phase == .rolling ? cut() : phase == .watching ? open() : action() } label: {
            ZStack {
                Circle().stroke(.white.opacity(0.9), lineWidth: px(3))
                if phase == .framing { Circle().fill(Theme.record).padding(px(7)) } else { RoundedRectangle(cornerRadius: px(4)).fill(Theme.record).padding(px(20)) }
            }
            .frame(width: px(66), height: px(66)).contentShape(.circle)
        }
        .buttonStyle(Press(shape: .circle)).disabled(phase == .slate)
        .accessibilityLabel(phase == .framing ? say("Roll|the command") : say("Cut|the command")).accessibilityIdentifier("take")
    }

    // MARK: Work

    private func open() {
        job?.cancel()
        game.sound.stopProgramme()
        let work = bench.work
        stage.open(Setup(state: work.state, grade: bench.film.grade), performance: work.performance)
        stage.hidesGear = true
        stage.seek(0.2)
        stage.look(from: angle, rule: bench.film.rule)
        if !tools.contains(tool) { tool = tools[0] }
        shown = nil
        phase = .framing
        focus()
    }

    /// A focus puller who knows the scene: eyes of whoever this angle favours, or whoever speaks.
    private func focus() {
        let favours = angle.favours, play = bench.work.performance
        stage.onTick = { [stage, recorder] time, people in
            if hasPuller {
                let who = favours ?? play?.speaker(around: time) ?? "a"
                if let eyes = people[who]?.eyes {
                    let sharp = Operator.focusDistance(stage.setup.camera, to: eyes)
                    stage.setup.camera.focusDistance += (sharp - stage.setup.camera.focusDistance) * 0.16
                }
            }
            if phase == .rolling { recorder.note(stage.setup.camera, at: time, of: duration) }
        }
    }

    private func action() {
        phase = .slate
        takes += 1
        stage.stick = .zero
        game.sound.play(Foley.clap())
        Haptics.thump()
        job = Task {
            if sound == nil || heard != bench.scene { await record() }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            recorder.begin(with: stage.setup.camera)
            run(from: 0)
            phase = .rolling
            while !Task.isCancelled, stage.time < duration - 0.02 { try? await Task.sleep(for: .milliseconds(30)) }
            if !Task.isCancelled { cut() }
        }
    }

    /// The voices the operator hears in the headphones.
    private func record() async {
        heard = bench.scene
        guard let plan = try? await Soundtrack.plan(bench.film, company: game.company, only: bench.scene, hasMusic: false) else { return }
        sound = await Soundtrack.mix(plan).audio
    }

    /// Plays the scene from a moment, in time with its sound.
    private func run(from time: Double) {
        let head = Playhead(sound: game.sound), duration = duration
        head.start(sound.map(SoundStage.Programme.init), from: time)
        stage.clock = { min(head.picture(), duration) }
    }

    private func cut() {
        job?.cancel()
        game.sound.stopProgramme()
        game.sound.play(Foley.cut())
        let last = stage.time
        phase = .framing
        guard var take = recorder.end(), last > 1 else { open(); return }
        // Hold the last frame to the end of the scene, so the shot can be cut anywhere.
        let end = take.camera(at: take.duration)
        while take.duration < duration { take.record(end) }
        bench.work.add(take, angle: angle)
        Haptics.success()
        let view = stage.setup.camera
        open()
        stage.setup.camera = view
    }

    private func watch(_ shot: Shot) {
        if phase == .watching { open(); return }
        phase = .watching
        shown = shot.id
        stage.onTick = nil
        stage.pilot = { t, _ in (shot.take.camera(at: t), false) }
        job = Task {
            if sound == nil || heard != bench.scene { await record() }
            guard !Task.isCancelled else { return }
            run(from: 0)
            while !Task.isCancelled, stage.time < duration - 0.02 { try? await Task.sleep(for: .milliseconds(50)) }
            if !Task.isCancelled { shown = nil; open() }
        }
    }
}
