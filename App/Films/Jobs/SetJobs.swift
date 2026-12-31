import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

extension Stage {
    /// Brings on a scene from a film, at the moment everybody has reached their marks, seen from the master angle.
    func bring(_ work: SceneWork, grade: Grade, call: CrewCall?) {
        open(Setup(state: work.state, grade: grade), performance: work.performance)
        if let play = work.performance, let call { seek(call.lightingMoment(play)) }
        look(from: .master)
    }

    /// Stands the camera where the crew would for an angle, and leaves the exposure alone.
    func look(from angle: AutoCrew.Angle, rule: Rule? = nil) { setup.camera = AutoCrew.camera(angle, base: setup.camera, people: people, manifest: manifest, rule: rule) }
}

/// Angles to look at the set from.
struct AngleRow: View {
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    @Binding var angle: AutoCrew.Angle
    var angles: [AutoCrew.Angle] = [.master, .closeA, .closeB]
    var rule: Rule?

    var body: some View {
        Choices(options: angles.map { ($0, name($0)) }, selection: Binding(get: { angle }, set: { angle = $0; stage.look(from: $0, rule: rule) }))
    }

    private func name(_ angle: AutoCrew.Angle) -> String {
        if rule == .apart, let first = bench.names[AutoCrew.alone(angle)] { return angle == .master || angle == .insert ? say("Wide, on \(first)") : angle.favours == nil || angle == .overA || angle == .overB ? say("Medium, on \(first)") : first }
        guard let part = angle.favours, let first = bench.names[part] else { return angle == .master ? say("Wide") : say("Profile") }
        return angle == .overA || angle == .overB ? say("Over, on \(first)") : first
    }
}

/// The hand that walks the camera on a set.
struct WalkControl: View {
    @Environment(Stage.self) private var stage
    var size: CGFloat = 100

    var body: some View {
        #if os(tvOS)
        OperateButton()
        #else
        @Bindable var stage = stage
        ThumbStick(vector: $stage.stick, size: px(size))
        #endif
    }
}

/// Paint, costume and set dressing.
struct DesignJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var tool = Tool.paint
    @State private var angle = AutoCrew.Angle.master

    private var isTight: Bool { room.isShallow }

    var body: some View {
        SetScreen(canLook: true, hasPanel: true) { _ in EmptyView() } top: {
            JobBar(title: "Design") { collect(bench.scene); leave($0) }
        } leading: {
            SetPanel(tool: tool).frame(width: px(isTight ? 250 : 300))
        } trailing: {
            // On a phone a thumb on the picture is enough, and the angles below do the walking.
            if !room.isHandheld { VStack { Spacer(); WalkControl() } }
        } bottom: {
            HStack { ToolRow(tools: [.paint, .wardrobe, .dressing], selection: $tool); AngleRow(angle: $angle) }
        }
        .onAppear { open(); bench.collect = { collect(bench.scene) } }
        .onChange(of: bench.scene) { old, _ in collect(old); open() }
        .animation(.easeOut(duration: 0.2), value: tool)
    }

    private func open() {
        stage.bring(bench.work, grade: bench.film.grade, call: try? game.company.call(bench.work))
        angle = .master
    }

    /// Paint and dressing belong to a place, so every scene shot there gets them. Costumes follow the actor.
    private func collect(_ index: Int) {
        let now = stage.setup.state, old = bench.film.scenes[index].state
        if now.paint != old.paint || now.struck != old.struck {
            for i in bench.film.scenes.indices where bench.film.scenes[i].state.set == now.set {
                bench.film.scenes[i].state.paint = now.paint
                bench.film.scenes[i].state.struck = now.struck
            }
        }
        for actor in now.actors where old.actor(actor.id)?.wardrobe != actor.wardrobe { bench.film.dress(bench.film.scenes[index].script.character(actor.id), in: actor.wardrobe) }
    }
}

/// Blocking, how big they play it, and a rehearsal to see it.
struct DirectionJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var angle = AutoCrew.Angle.master
    @State private var intensity = 1.0
    @State private var isRehearsing = false
    @State private var player: FilmPlayer?
    @State private var job: Task<Void, Never>?
    @State private var beat: Int?
    @State private var tab = Tab.lines

    private enum Tab: Hashable { case lines, places }

    private var hasNews: Bool { intensity != bench.work.intensity || stage.setup.state.actors != bench.work.state.actors }

    private var isTight: Bool { room.isShallow }

    var body: some View {
        SetScreen(canLook: player == nil, hasPanel: player == nil) { _ in EmptyView() } top: {
            JobBar(title: "Direction") { stopWatching(); collect(bench.scene); leave($0) }
        } leading: {
            if player == nil {
                VStack(spacing: px(6)) {
                    Choices(options: [(Tab.lines, "Lines"), (.places, "Places")], selection: $tab)
                    switch tab {
                    case .lines: ScriptPage(script: bench.work.script, reading: bench.work.reading ?? Reading(), names: bench.names, beat: $beat)
                    case .places: places
                    }
                }
                .frame(width: px(isTight ? 280 : 330))
            }
        } trailing: {
            if !room.isHandheld { VStack { Spacer(); if player == nil { WalkControl() } } }
        } bottom: {
            HStack(spacing: px(12)) {
                if player == nil { AngleRow(angle: $angle) } else { LinePrompt(script: bench.work.script, reading: bench.work.reading ?? Reading(), names: bench.names, performance: bench.work.performance, time: player?.time ?? 0) }
                Spacer(minLength: 0)
                ActionButton(title: player == nil ? say("Rehearse") : say("Cut|the command"), symbol: player == nil ? "play.fill" : "stop.fill") { player == nil ? rehearse() : stopWatching() }.accessibilityIdentifier("rehearse")
            }
        }
        .overlay { note }
        .overlay { if isRehearsing { Working(text: "They run their lines") } }
        .disabled(isRehearsing)
        .animation(.easeOut(duration: 0.2), value: beat)
        .onAppear { open(); bench.collect = { if player == nil, !isRehearsing { collect(bench.scene) } } }
        .onChange(of: bench.scene) { old, _ in beat = nil; stopWatching(); collect(old); open() }
        .onDisappear { job?.cancel(); player?.stop() }
    }

    @ViewBuilder private var note: some View {
        if let beat, bench.work.script.beats.indices.contains(beat) {
            let work = bench.work, reading = work.reading ?? Reading()
            NoteCard(
                script: work.script, beat: beat, name: bench.names[work.script.beats[beat].part] ?? "", current: reading[beat], verb: work.script.verb(beat, in: reading),
                give: { note in
                    collect(bench.scene)
                    bench.film.direct(bench.scene, beat, note)
                    self.beat = nil
                    Haptics.thump()
                }, close: { self.beat = nil }
            ).id(beat)
        }
    }

    private var places: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: px(12)) {
                if bench.work.state.players.count > 1 { eyes }
                BlockingPanel()
                Fader(title: "How big they play it", value: $intensity, range: 0.5 ... 1.6, label: { $0 < 0.8 ? say("A whisper") : $0 < 1.2 ? say("As written") : $0 < 1.4 ? say("Big") : say("To the back row") })
                if bench.work.hasPlayersShots, hasNews {
                    Text(say("New staging means new shots. The takes you filmed for this scene will go.")).font(.label(13)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(px(12))
        }
        .scrollIndicators(.never).background(.black.opacity(0.72), in: .rect(cornerRadius: px(10)))
    }

    /// Whose scene it is. The company cuts it from that side, and the press will ask.
    private var eyes: some View {
        VStack(alignment: .leading, spacing: px(5)) {
            Text(say("Whose scene is it?")).font(.label(15))
            Choices(options: bench.work.state.players.map { ($0.id, bench.names[$0.id] ?? "") } + [(SceneWork.nobody, "Nobody’s")], selection: Binding(
                get: { bench.work.eyes ?? SceneWork.nobody }, set: { bench.film.tell(bench.scene, through: $0) }
            ))
            Text(bench.work.eyes == nil ? say("We watch from outside, and take no side.") : say("We stay with this face, most of all when the other one is talking.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func open() {
        var work = bench.work
        work.performance = nil
        stage.bring(work, grade: bench.film.grade, call: nil)
        intensity = work.intensity
        angle = .master
        game.sound.ambience(set: work.state.set, isNight: !(6.5 ... 18.5).contains(work.state.atmosphere.hour), gain: 0.4)
    }

    private func collect(_ index: Int) {
        guard intensity != bench.film.scenes[index].intensity || stage.setup.state.actors != bench.film.scenes[index].state.actors else { return }
        bench.film.scenes[index].intensity = intensity
        bench.film.scenes[index].state.actors = stage.setup.state.actors
        // The company lights again for the new marks, unless the light is the player's.
        if !bench.film.scenes[index].isLitByPlayer { bench.film.scenes[index].state.lights = [] }
        bench.film.scenes[index].restage()
    }

    private func rehearse() {
        collect(bench.scene)
        isRehearsing = true
        game.sound.ambience(set: nil)
        job = Task {
            defer { isRehearsing = false }
            do {
                if bench.work.performance == nil { bench.work.performance = try await game.company.rehearse(bench.work) }
                await game.whenPresent()
                var film = bench.film
                if film.scenes[bench.scene].needsLight { try game.company.call(film.scenes[bench.scene]).light(&film.scenes[bench.scene], meter: stage.meter) }
                let watch = FilmPlayer(game: game, film: film, only: bench.scene), angle = angle, manifest = stage.manifest
                watch.hand = { [stage] _, people in AutoCrew.camera(angle, base: stage.setup.camera, people: people, manifest: manifest) }
                watch.onEnd = { stopWatching() }
                await watch.prepare(hasMusic: false)
                guard !Task.isCancelled else { return }
                player = watch
                watch.play(from: 0)
            } catch { game.problem = say("The rehearsal stopped. \(error.localizedDescription)") }
        }
    }

    private func stopWatching() {
        guard let watch = player else { return }
        watch.stop()
        player = nil
        open()
    }
}

/// Lamps, practicals, air and exposure, with the press's own marks to work towards.
struct LightingJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var tool = Tool.lights
    @State private var angle = AutoCrew.Angle.closeA

    private var tools: [Tool] { [.lights, .practicals, .iris, .filter, .sensitivity, .whiteBalance, .haze] + (stage.manifest?.isExterior == true ? [.hour, .rain] : []) }
    private var goals: [Goal] {
        Critics.lightGoals(bench.work.script.mood, parts: bench.names)
    }

    private var isTight: Bool { room.isSnug }

    var body: some View {
        let goals = goals, results = goals.map { goal in stage.reading.map(goal.check) ?? Goal.Result(isMet: false, closeness: 0, reading: "…") }
        SetScreen(canLook: true, hasPanel: tool.hasPanel) { _ in EmptyView() } top: {
            HStack(alignment: .top) {
                JobBar(title: "Lighting") { collect(bench.scene); leave($0) } middle: { if isTight { GoalStrip(goals: goals, results: results, refusals: 0) } }
            }
        } leading: {
            if tool.hasPanel { SetPanel(tool: tool, ordersLamps: true).frame(width: px(isTight ? 250 : 300)) }
        } trailing: {
            if !isTight {
                GoalList(goals: goals, results: results, refusals: 0).frame(width: px(250))
                WaveformView().frame(width: px(250), height: px(110))
            }
            if !room.isHandheld { Spacer(minLength: 0) }
            SideButtons {
                MonitorButton(symbol: "circle.lefthalf.filled", label: "False colour", isOn: stage.monitor.view == .falseColour) { stage.monitor.view = stage.monitor.view == .falseColour ? .graded : .falseColour }.accessibilityIdentifier("falseColour")
                MonitorButton(symbol: "moon", label: "Switch every lamp off") { clear() }.accessibilityIdentifier("dark")
                MonitorButton(symbol: "person.2.badge.gearshape", label: "Let the gaffer light it") { gaffer() }.accessibilityIdentifier("gaffer")
            }
        } bottom: {
            VStack(spacing: px(2)) {
                if room.isHandheld, tool.hasPanel {
                    ToolRow(tools: tools, selection: $tool)
                    AngleRow(angle: $angle)
                } else {
                    HStack { ToolRow(tools: tools, selection: $tool); AngleRow(angle: $angle).frame(maxWidth: px(260)) }
                    if !tool.hasPanel { ToolControl(tool: tool, isFlat: room.isHandheld, showsReading: !room.isHandheld).frame(maxWidth: px(640)) }
                }
            }
        } stick: {
            WalkControl()
        } shutter: {
            EmptyView()
        }
        .onAppear { open(); bench.collect = { collect(bench.scene) } }
        .onChange(of: bench.scene) { old, _ in collect(old); open() }
        .animation(.easeOut(duration: 0.2), value: tool)
    }

    private func open() {
        stage.bring(bench.work, grade: bench.film.grade, call: try? game.company.call(bench.work))
        stage.look(from: .closeA)
        angle = .closeA
        if !tools.contains(tool) { tool = .lights }
        game.sound.ambience(set: bench.work.state.set, isNight: !(6.5 ... 18.5).contains(bench.work.state.atmosphere.hour), gain: 0.4)
    }

    private func clear() {
        for i in stage.setup.state.lights.indices { stage.setup.state.lights[i].isOn = false }
        Haptics.thump()
    }

    /// Asks the company's gaffer for a plan, which the player can then change.
    private func gaffer() {
        var work = bench.work
        work.performance = work.performance ?? stage.performance
        guard let call = try? game.company.call(work) else { return }
        call.light(&work, meter: stage.meter)
        let view = stage.setup.camera
        stage.setup.state.lights = work.state.lights
        stage.setup.state.practicals = work.state.practicals
        stage.setup.camera = view
        stage.setup.camera.exposure = work.state.camera.exposure
        Haptics.thump()
    }

    private func collect(_ index: Int) {
        var work = bench.film.scenes[index], new = stage.setup.state
        let camera = stage.setup.camera, hasNewStop = camera.exposure != work.state.camera.exposure || camera.whiteBalance != work.state.camera.whiteBalance
        new.camera = work.state.camera
        guard new != work.state || hasNewStop else { return }
        work.state = new
        work.isLitByPlayer = true
        work.expose(camera.exposure, whiteBalance: camera.whiteBalance)
        bench.film.scenes[index] = work
    }
}

/// The grade: one look for the whole film, tried on any moment of it.
struct ColourJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var time = 1.0
    @State private var isBefore = false
    @State private var kept: Grade?

    private var isTight: Bool { room.isSnug }

    var body: some View {
        SetScreen(hasPanel: true) { _ in EmptyView() } top: {
            JobBar(title: "Colour") { collect(); leave($0) }
        } leading: {
            SetPanelWithWheels().frame(width: px(isTight ? 250 : 310)).disabled(isBefore)
        } trailing: {
            VStack(alignment: .trailing, spacing: px(8)) {
                if !isTight { WaveformView().frame(width: px(250), height: px(130)) }
                Spacer(minLength: 0)
                MonitorButton(symbol: "square.split.2x1", label: "Show it ungraded", isOn: isBefore, action: compare).accessibilityIdentifier("compare")
            }
        } bottom: {
            Fader(title: "Moment", value: $time, range: bench.work.range, label: { say("\($0, digits: 1) s") }).frame(maxWidth: px(620))
        }
        .onAppear { open(); bench.collect = { collect() } }
        .onChange(of: bench.scene) { collect(); open() }
    }

    private struct SetPanelWithWheels: View {
        var body: some View {
            ScrollView { GradePanel(showsWheels: true).padding(px(12)) }.scrollIndicators(.never)
                .background(.black.opacity(0.72), in: .rect(cornerRadius: px(10))).clipShape(.rect(cornerRadius: px(10)))
        }
    }

    private func open() {
        let work = bench.work
        time = work.cuts.first { work.shot($0.shot)?.angle?.favours != nil }.map { $0.time + 0.8 } ?? work.range.lowerBound + 1
        stage.open(Setup(state: work.state, grade: bench.film.grade), performance: work.performance)
        stage.hidesGear = true
        stage.clock = { time }
        stage.pilot = { t, _ in
            guard let cut = work.cut(at: t), let shot = work.shot(cut.shot) else { return (work.state.camera, false) }
            return (shot.take.camera(at: t), false)
        }
    }

    private func compare() {
        if let mine = kept { stage.setup.grade = mine; kept = nil } else { kept = stage.setup.grade; stage.setup.grade = Grade(look: "neutral") }
        isBefore = kept != nil
        Haptics.click()
    }

    private func collect() {
        if isBefore { compare() }
        if stage.setup.grade != bench.film.grade { bench.film.grade = stage.setup.grade }
    }
}
