import FilmScience
import simd
import SoundLab
import StageEngine
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A whole day on the floor with one scene: direct the actors, choose the angles, watch the takes, and answer everybody.
struct FloorStation: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    var lesson: Lesson
    var plan: FloorLesson
    var isLive: Bool
    var finish: (Take) -> Void

    private enum Act: Equatable { case working(String), floor, running, slate, rolling, judging, screening }
    private enum Tab: Hashable { case aims, script, shots }

    @State private var day: ShootingDay
    @State private var act = Act.working("The crew unloads")
    @State private var tab = Tab.aims
    @State private var beat: Int?
    @State private var film: FilmProject?
    @State private var index = 0
    @State private var player: FilmPlayer?
    @State private var shots: [AutoCrew.Angle: Shot] = [:]
    @State private var pictures: [AutoCrew.Angle: CGImage] = [:]
    @State private var accident = Accident()
    @State private var shown: Reading?
    @State private var showsSteps = false
    @State private var problem: String?
    @State private var job: Task<Void, Never>?

    init(lesson: Lesson, plan: FloorLesson, isLive: Bool, finish: @escaping (Take) -> Void) {
        self.lesson = lesson
        self.plan = plan
        self.isLive = isLive
        self.finish = finish
        // Every day is unlucky in its own way, except for tests.
        let seed: UInt64 = LaunchPlan.current.goesSomewhere || LaunchPlan.current.tour != nil ? 7 : .random(in: 0 ... .max)
        _day = State(initialValue: ShootingDay(lesson: plan, cast: ScriptScene.defaultCast[plan.scene] ?? [:], seed: seed))
    }

    private var isTight: Bool { room.isSnug }
    private var work: SceneWork? { film?.scenes[index] }
    private var names: [String: String] { work?.names ?? [:] }
    private var isOnFloor: Bool { act == .floor }
    private var isTrouble: Trouble? { if act == .floor, case let .trouble(trouble) = day.phase { trouble } else { nil } }

    var body: some View {
        SetScreen(canLook: isOnFloor && isLive, isRolling: act == .rolling, hasPanel: isOnFloor, isDeskWide: true) { _ in EmptyView() } top: { bar } leading: {
            if isOnFloor {
                VStack(spacing: px(6)) {
                    if isTight { Choices(options: [(Tab.aims, "Scene"), (.script, "Script"), (.shots, "Shots")], selection: $tab) }
                    switch isTight ? tab : .script {
                    case .aims: AimList(day: day, names: names)
                    case .script: ScriptPage(script: day.script, reading: day.reading, names: names, beat: $beat)
                    case .shots: ShotList(day: day, pictures: pictures, choose: place)
                    }
                }
                .frame(width: px(isTight ? 292 : 340))
            }
        } trailing: {
            if isOnFloor, !isTight {
                VStack(spacing: px(8)) {
                    AimList(day: day, names: names)
                    ShotList(day: day, pictures: pictures, choose: place)
                }
                .frame(width: px(290))
            }
        } bottom: { desk }
            .overlay { cards }
            .overlay { if showsSteps { StepsCard(lesson: lesson) { showsSteps = false } } }
            .overlay { waiting }
            .task { await prepare() }
            .takesABreak(whilePlaying: { player?.isPlaying == true }, pause: { player?.pause() }, again: { player?.play() })
            .onDisappear { job?.cancel(); player?.stop(); stage.microphone = nil }
            .animation(.easeOut(duration: 0.2), value: act)
            .animation(.easeOut(duration: 0.2), value: beat)
            .animation(.easeOut(duration: 0.2), value: day.phase)
    }

    // MARK: Along the edges

    private var bar: some View {
        HStack(spacing: px(8)) {
            BackButton(symbol: "xmark")
            if act == .rolling || act == .judging || act == .slate {
                HStack(spacing: px(7)) {
                    Circle().fill(act == .rolling ? Theme.record : .white.opacity(0.35)).frame(width: px(10), height: px(10))
                    Text(say("Take \(day.takes)")).font(.gear(20))
                    if let angle = day.angle { Text(day.name(angle)).font(.label(14)).foregroundStyle(Theme.dim).lineLimit(1) }
                }
                .monitorPanel(8)
            } else {
                DayClock(day: day)
            }
            Spacer(minLength: 0)
            if act == .rolling { SoundBars(level: { level }) }
            if isOnFloor {
                MonitorButton(symbol: "list.number", label: "Steps", isOn: showsSteps) { showsSteps.toggle() }.accessibilityIdentifier("steps").comesLast()
                MonitorButton(symbol: "lightbulb", label: say("Show me one way to play it. Costs \(Scoring.helpCost) points")) { shown = day.showMe() }.accessibilityIdentifier("showMe").comesLast()
            }
        }
    }

    /// What a sound mixer would see on the meter: the voice, and anything that is not the voice.
    private var level: Double {
        guard let player, let play = work?.performance else { return 0 }
        let t: Double = player.time, isSpeaking = play.lines.contains { $0.line.time <= t && t <= $0.line.time + $0.line.duration }
        let fast: Double = abs(sin(t * 11)), faster: Double = abs(sin(t * 23)), slow: Double = abs(sin(t * 3))
        let voice: Double = isSpeaking ? 0.5 + 0.18 * fast + 0.1 * faster : 0.08 + 0.03 * slow
        return min(1, voice + accident.noise * 0.42)
    }

    @ViewBuilder private var desk: some View {
        switch act {
        case .floor:
            HStack(spacing: px(10)) {
                Text(day.word.said).font(.script(14)).foregroundStyle(.white.opacity(0.9)).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("word")
                QuietButton(title: "Rehearse", symbol: "arrow.triangle.2.circlepath", action: rehearse).accessibilityIdentifier("rehearse")
                if !day.prints.isEmpty { QuietButton(title: "Wrap", symbol: "moon.stars", action: wrap).accessibilityIdentifier("wrap") }
                if day.angle == nil {
                    ActionButton(title: "Choose a shot", symbol: "video") { tab = .shots }.accessibilityIdentifier("chooseShot")
                } else {
                    ActionButton(title: "Roll|the command", symbol: "record.circle", tint: Theme.lamp, action: roll).accessibilityIdentifier("roll")
                }
            }
            .reads().padding(.horizontal, px(12)).padding(.vertical, px(5)).background(.black.opacity(0.6), in: .rect(cornerRadius: px(8)))
            .disabled(day.phase != .floor)
        case .running, .rolling:
            HStack(spacing: px(12)) {
                LinePrompt(script: day.script, reading: day.reading, names: names, performance: work?.performance, time: player?.time ?? 0)
                Button { if act == .rolling { cut() } else { endRehearsal() } } label: {
                    Text(say("Cut|the command")).font(.title(24)).foregroundStyle(act == .rolling ? .white : Theme.black).frame(width: px(130), height: px(64)).background(act == .rolling ? Theme.record : .white, in: .rect(cornerRadius: px(8)))
                }
                .buttonStyle(Press()).accessibilityIdentifier("cut")
                #if !os(tvOS)
                .keyboardShortcut(.space, modifiers: [])
                #endif
            }
        case .judging:
            HStack(spacing: px(12)) {
                Text(day.word.said).font(.script(16)).frame(maxWidth: .infinity, alignment: .leading).accessibilityIdentifier("word")
                QuietButton(title: "Go again", symbol: "arrow.counterclockwise") { judge(false) }.accessibilityIdentifier("goAgain")
                ActionButton(title: "Print it", symbol: "checkmark") { judge(true) }.accessibilityIdentifier("print")
            }
            .reads().padding(.horizontal, px(12)).padding(.vertical, px(6)).background(.black.opacity(0.7), in: .rect(cornerRadius: px(8)))
        case .screening:
            HStack {
                Text(say("The editor cut it overnight.")).font(.script(14)).foregroundStyle(.white.opacity(0.85))
                Spacer()
                QuietButton(title: "To the notes", symbol: "forward.end", action: report).accessibilityIdentifier("skip")
            }
        case .working, .slate: EmptyView()
        }
    }

    @ViewBuilder private var cards: some View {
        if let trouble = isTrouble {
            TroubleCard(trouble: trouble) { day.answer($0); Haptics.click(); if day.isOver { screen() } }.id(trouble.id)
        } else if let beat, isOnFloor {
            NoteCard(
                script: day.script, beat: beat, name: names[day.script.beats[beat].part] ?? "", current: day.reading[beat], verb: day.script.verb(beat, in: day.reading), price: say("\(ShootingDay.noteCost) min"),
                give: { note in day.note(beat, note); self.beat = nil; Haptics.thump(); if day.isOver { screen() } }, close: { self.beat = nil }
            ).id(beat)
        } else if let shown {
            ZStack {
                Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { self.shown = nil }
                VStack(spacing: px(10)) {
                    Text(say("One way to play it")).font(.label(17))
                    ScriptPage(script: day.script, reading: shown, names: names, beat: .constant(nil), isEditable: false).frame(maxWidth: px(420))
                    ActionButton(title: "Back to work") { self.shown = nil }.accessibilityIdentifier("closeHint")
                }
                .padding(px(16))
            }
        }
        if act == .slate { Slate(scene: lesson.title, take: day.takes).transition(.scale(scale: 0.9).combined(with: .opacity)) }
    }

    @ViewBuilder private var waiting: some View {
        if let problem { Text(problem).font(.label(16)).monitorPanel() } else if case let .working(text) = act { Working(text: text) }
    }

    // MARK: The floor

    private func prepare() async {
        do {
            let (rehearsed, i) = try await game.rehearsal(of: plan.scene, reading: day.reading)
            index = i
            film = rehearsed
            followSun()
            showFloor()
            await photograph()
            if let show = game.guide { await demonstrate(show) }
        } catch { problem = say("The scene could not be set up. \(error.localizedDescription)") }
    }

    /// The set between takes: the actors wait on their marks, and the camera stands where the crew put it.
    private func showFloor() {
        player?.stop()
        player = nil
        accident.clear()
        guard let film, let work else { return }
        stage.open(Setup(state: work.state, grade: film.grade))
        stage.hidesGear = true
        stage.look(from: day.angle ?? .master)
        game.sound.ambience(set: work.state.set, isNight: !(6.5 ... 18.5).contains(work.state.atmosphere.hour), gain: 0.35)
        act = .floor
        if day.isOver { screen() }
    }

    /// Outdoors the light moves on, and the lamps have to follow it.
    private func followSun() {
        guard let hour = day.hour, var work, abs(work.state.atmosphere.hour - hour) > 0.02, let call = try? game.company.call(work) else { return }
        work.state.atmosphere.hour = hour
        call.light(&work, meter: stage.meter)
        work.isLitByPlayer = true
        film?.scenes[index] = work
        shots = [:]
    }

    /// A small picture of every angle, for the shot list.
    private func photograph() async {
        guard let film, let work, let play = work.performance, let call = try? game.company.call(work) else { return }
        let people = call.people(work.state, play, at: 1)
        for angle in AutoCrew.Angle.allCases {
            var setup = Setup(state: work.state, grade: film.grade)
            setup.camera = AutoCrew.camera(angle, base: work.state.camera, people: people, manifest: call.manifest)
            pictures[angle] = stage.photograph(setup, performance: play, time: 1, width: 260)
            // The room stays alive while the lab works.
            try? await Task.sleep(for: .milliseconds(60))
            await game.whenPresent()
            if Task.isCancelled { return }
        }
    }

    private func place(_ angle: AutoCrew.Angle) {
        guard isOnFloor, day.phase == .floor, angle != day.angle else { return }
        day.place(angle)
        Haptics.thump()
        followSun()
        if day.hour != nil { showFloor() } else { stage.look(from: angle); if day.isOver { screen() } }
    }

    // MARK: Running the scene

    /// Has the actors play it the way they were last told.
    private func play(strength: Double) async throws {
        guard var work, work.reading != day.reading || work.performance == nil || abs(work.intensity - strength) > 0.01 else { return }
        if work.reading != day.reading { shots = [:] }
        work.reading = day.reading
        work.intensity = strength
        work.performance = try await game.company.rehearse(work)
        film?.scenes[index] = work
    }

    /// The camera work for an angle, once for every reading.
    private func shoot(_ angle: AutoCrew.Angle) async throws -> Shot {
        if let ready = shots[angle] { return ready }
        guard let work, let play = work.performance else { throw CocoaError(.featureUnsupported) }
        let call = try game.company.call(work)
        let shot = await Task.detached { AutoCrew.shoot(angle, state: work.state, performance: play, manifest: call.manifest) { call.people(work.state, play, at: $0) } }.value
        shots[angle] = shot
        return shot
    }

    /// A player that shows one angle, with whatever goes wrong in front of it.
    private func rig(_ shot: Shot, take: ShootingDay.Take?) async -> FilmPlayer? {
        guard let film else { return nil }
        let made = FilmPlayer(game: game, film: film, only: index)
        accident.clear()
        made.hand = { [weak made, accident, stage, game] t, _ in
            let camera = shot.take.camera(at: t)
            guard let take, let made else { return camera }
            return accident.show(take, on: camera, at: t, of: made.duration, isPlaying: made.isPlaying, stage: stage, sound: game.sound)
        }
        await made.prepare(hasMusic: false)
        return Task.isCancelled ? nil : made
    }

    private func start(_ words: String, _ body: @escaping () async throws -> Void) {
        act = .working(words)
        beat = nil
        game.sound.ambience(set: nil)
        job = Task {
            do { try await body() } catch is CancellationError {} catch {
                game.problem = say("The scene stopped. \(error.localizedDescription)")
                showFloor()
            }
        }
    }

    private func rehearse() {
        guard isOnFloor, day.phase == .floor else { return }
        start("They run their lines") {
            try await play(strength: 1)
            guard let watch = try await rig(shoot(day.angle ?? .master), take: nil) else { return }
            watch.onEnd = { endRehearsal() }
            player = watch
            act = .running
            watch.play(from: 0)
        }
    }

    private func endRehearsal() {
        guard act == .running else { return }
        day.rehearse()
        showFloor()
    }

    private func roll() {
        guard isOnFloor, day.phase == .floor, let angle = day.angle, let take = day.roll() else { return }
        start("Last looks") {
            // Somebody who is tired gives less, and it shows in the face.
            try await play(strength: 0.62 + 0.45 * take.quality)
            guard let watch = try await rig(shoot(angle), take: take) else { return }
            watch.onEnd = { cut() }
            player = watch
            watch.seek(0)
            act = .slate
            game.sound.play(Foley.clap())
            Haptics.thump()
            try await Task.sleep(for: .milliseconds(1100))
            act = .rolling
            watch.play(from: 0)
        }
    }

    private func cut() {
        guard act == .rolling, let player else { return }
        let share = player.time / max(player.duration, 0.1)
        player.pause()
        game.sound.play(Foley.cut())
        Haptics.thump()
        accident.clear()
        day.cut(at: share)
        if day.phase == .judging { act = .judging } else { showFloor() }
    }

    private func judge(_ isPrinted: Bool) {
        guard act == .judging else { return }
        day.judge(isPrinted: isPrinted)
        if isPrinted { Haptics.success(); game.sound.play(Foley.thump(), gain: 0.6) }
        showFloor()
    }

    /// A short day that directs itself, for the tour that photographs every screen.
    private func demonstrate(_ show: (String) async -> Void) async {
        func wait(_ seconds: Double, until isDone: () -> Bool) async {
            let end = Date().addingTimeInterval(seconds)
            while !isDone(), Date() < end, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(150)) }
        }
        func answer() async { while let trouble = isTrouble { await show("trouble-\(trouble.id)"); day.answer(plan.solution.answers[trouble.id] ?? 0) } }
        let goal = plan.solution.reading, beats = day.script.beats.indices.filter { day.reading[$0] != goal[$0] }
        await show("scene")
        tab = .script
        beat = beats.first
        await show("note")
        beat = nil
        for i in beats { day.note(i, goal[i]); await answer() }
        await show("script")
        tab = .shots
        await show("shots")
        rehearse()
        await wait(60) { act == .running && (player?.time ?? 0) > 3 }
        await show("rehearsal")
        endRehearsal()
        await answer()
        for angle in plan.solution.order {
            place(angle)
            await answer()
            roll()
            await wait(60) { act == .rolling && (player?.time ?? 0) > 2.5 }
            await show("rolling-\(angle.rawValue)")
            await wait(60) { act != .rolling }
            if angle == plan.solution.order[0] { await show("judging") }
            judge(true)
            await answer()
        }
        tab = .aims
        await show("done")
        wrap()
        await wait(60) { act == .screening && (player?.time ?? 0) > 4 }
        await show("screening")
        report()
    }

    // MARK: The screening

    private func wrap() {
        guard isOnFloor, day.phase == .floor else { return }
        day.wrap()
        screen()
    }

    /// The scene as the editor made it of what was printed, accidents included.
    private func screen() {
        guard day.isOver, act != .screening else { return }
        beat = nil
        guard !day.usable.isEmpty else { report(); return }
        start("The editor cuts it overnight") {
            try await play(strength: 1)
            for take in day.usable { _ = try await shoot(take.angle) }
            guard var film else { return }
            day.assemble(&film.scenes[index]) { shots[$0]! }
            self.film = film
            let watch = FilmPlayer(game: game, film: film, only: index), prints = day.prints
            accident.clear()
            watch.touch = { [weak watch, accident, stage, game] camera, shot, t in
                guard let watch, let angle = shot.angle, let take = prints[angle] else { return camera }
                return accident.show(take, on: camera, at: t, of: watch.duration, isPlaying: watch.isPlaying, stage: stage, sound: game.sound)
            }
            watch.onEnd = { report() }
            await watch.prepare(hasMusic: true)
            guard !Task.isCancelled else { return }
            player = watch
            act = .screening
            watch.play(from: 0)
        }
    }

    private func report() {
        player?.stop()
        accident.clear()
        stage.microphone = nil
        var picture: CGImage?
        if let film, let work, let play = work.performance, let shot = work.shots.first(where: { $0.angle?.favours != nil }) ?? work.shots.first {
            var setup = Setup(state: work.state, grade: film.grade)
            let time = play.lines.last { $0.actor == shot.angle?.favours }.map { $0.line.time + $0.line.duration / 2 } ?? 1
            setup.camera = shot.take.camera(at: time)
            picture = stage.photograph(setup, performance: play, time: time)
        }
        act = .working("Everybody finds a seat")
        finish(Take(score: day.score, notes: day.notes, picture: picture))
    }
}

/// Acts out what goes wrong in a take. Nobody announces it.
final class Accident {
    private var hasFlown = false
    private var dimmers: [String: Double] = [:]
    /// How much of the sound is not the actors, 0 to 1.
    private(set) var noise = 0.0

    func clear() {
        hasFlown = false
        dimmers = [:]
        noise = 0
    }

    func show(_ take: ShootingDay.Take, on camera: CameraState, at time: Double, of duration: Double, isPlaying: Bool, stage: Stage, sound: SoundStage) -> CameraState {
        var c = camera
        let since = time - take.faultAt * duration
        noise = 0
        stage.microphone = nil
        guard let fault = take.fault, since >= 0, since <= fault.length else { return c }
        let swell = Float(sin(min(1, since / fault.length) * .pi))
        switch fault {
        case .boom:
            // Down into the top of the frame, and up again when the operator hisses.
            let reach = Float(camera.focusDistance) * 0.86, half = tan(Float(camera.verticalFieldOfView) / 2) * reach
            let up: SIMD3<Float> = camera.orientation.act(SIMD3<Float>(0, 1, 0)), middle: SIMD3<Float> = camera.position + camera.forward * reach
            let height: Float = half * (1.3 - 0.52 * swell) + 0.12
            stage.microphone = StageFrame.Microphone(position: middle + up * height, target: middle - up * half)
        case .plane:
            if !hasFlown, isPlaying { sound.play(.plane); hasFlown = true }
            noise = Double(swell)
        case .focus: c.focusDistance = max(0.35, c.focusDistance * Double(1 - 0.62 * swell))
        case .bump:
            let shock = exp(-Float(since) * 5)
            c.yaw += sin(Float(since) * 46) * 0.035 * shock
            c.pitch += cos(Float(since) * 39) * 0.03 * shock
        case .lamp:
            let isOn = since < 0.5 && Int(since * 18).isMultiple(of: 2)
            for i in stage.setup.state.lights.indices where stage.setup.state.lights[i].id.hasPrefix("auto.key") {
                let light = stage.setup.state.lights[i], full = dimmers[light.id] ?? light.dimmer
                dimmers[light.id] = full
                stage.setup.state.lights[i].dimmer = isOn ? full : 0.001
            }
        }
        return c
    }
}
