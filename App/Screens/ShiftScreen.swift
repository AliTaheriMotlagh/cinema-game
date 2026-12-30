import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A day in one job. Somebody always wants something, the clock is always running, and in between the work has to be done.
struct ShiftScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isReadAloud
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var shift: Shift

    private enum Phase: Equatable { case sheet, working, answered, wrap }

    @State private var phase = Phase.sheet
    @State private var beat = 0
    @State private var book: DayBook
    @State private var choice: Int?
    @State private var change = Effect()
    @State private var take: Take?
    @State private var left = 0.0
    @State private var full = 1.0
    @State private var isOver = false
    @State private var hasSet = false
    @State private var round = 0

    init(shift: Shift) {
        self.shift = shift
        _book = State(initialValue: DayBook(shift))
    }

    private var role: Role { .named(shift.role) }
    private var now: Shift.Beat { shift.beats[beat] }
    private var work: Work? { if case let .work(work) = now { work } else { nil } }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            if let work, phase != .sheet, phase != .wrap, let task = work.task {
                StationView(lesson: task, isLive: phase == .working, finish: finish).id([beat, round]).environment(\.timeIsUp, isOver)
                    .allowsHitTesting(phase == .working).disabled(phase != .working && !Device.canPoint).accessibilityHidden(phase != .working).environment(\.isCovered, phase != .working)
                    // The verdict is read over it, so the work steps back into the dark.
                    .opacity(phase == .working ? 1 : 0.14)
                if phase == .working, !isTimed(task) { ClockLine(left: left, full: full) }
            } else {
                StageView().ignoresSafeArea().opacity(hasSet ? 1 : 0).accessibilityHidden(true)
                LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false)
            }
            switch phase {
            case .sheet: sheet.transition(.opacity)
            case .working: if case let .call(dilemma) = now { call(dilemma).id(beat).transition(.opacity) }
            case .answered: Group { if case let .call(dilemma) = now { answer(dilemma) } else { result } }.transition(.opacity)
            case .wrap: wrap.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.3), value: phase)
        .animation(.easeOut(duration: 0.3), value: beat)
        .task(id: round) { await dressSet() }
        .task(id: [beat, round, phase == .working ? 1 : 0]) { await runClock() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
        .onDisappear { game.sound.silence(); stage.onTick = nil; stage.viewer = nil }
    }

    // MARK: The call sheet

    private var sheet: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                Paper(colour: Theme.paper(role.department)) {
                    VStack(alignment: .leading, spacing: px(13)) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(say("Call sheet")).font(.script(15, bold: true))
                            Spacer()
                            Text(role.title.said).font(.script(15))
                        }
                        .opacity(0.7)
                        Text(shift.title.said).font(.title(30)).accessibilityAddTraits(.isHeader)
                        Rectangle().fill(Theme.ink.opacity(0.3)).frame(height: 1)
                        Text(say("Somebody will want something from you \(shift.calls.count) times today, and once you have to roll up your sleeves. There is seldom one right answer. Everything has a price: time, money, the crew, or the film.")).font(.script(15)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: px(18)) { ForEach(DayBook.Gauge.allCases, id: \.self) { gauge in Label(gauge.name.said, systemImage: gauge.symbol).font(.label(15)) } }
                        if let homage = Homage.of(.day(shift.role)) { HomageNote(homage: homage) }
                        if !isLow {
                            Button { start() } label: {
                                Text(say("Start the day")).font(.label(18)).foregroundStyle(.white).padding(.horizontal, px(24)).frame(height: px(48)).background(Theme.ink, in: .rect(cornerRadius: 4))
                            }
                            .buttonStyle(Press()).padding(.top, 4).accessibilityIdentifier("startShift").comesFirst()
                        }
                    }
                }
                .frame(maxWidth: px(620)).padding(.top, px(24)).padding(.bottom, px(isLow ? 84 : 24)).padding(.horizontal, px(74)).frame(maxWidth: .infinity, minHeight: room.height)
            }
            if isLow { ActionButton(title: "Start the day", symbol: "play.fill", action: start).accessibilityIdentifier("startShift").atTheFoot() }
            BackButton(symbol: "xmark").inCorner()
        }
        .reads()
    }

    // MARK: Calls

    private func call(_ dilemma: Dilemma) -> some View {
        DecisionDesk(book: book, change: nil, isWide: isWide) {
            CallWords(dilemma: dilemma, isWide: isWide) { if !isReadAloud { ClockFace(left: left, full: full) } }
        } answers: {
            CallChoices(dilemma: dilemma, turn: round + game.progress.attempts(shift.id)) { decide(dilemma, $0) }
        }
    }

    private func answer(_ dilemma: Dilemma) -> some View {
        DecisionDesk(book: book, change: change, isWide: isWide) { AnswerWords(dilemma: dilemma, choice: choice, isWide: isWide) } answers: { Wisdom(dilemma: dilemma, goOn: goOn) }
    }

    private var result: some View {
        DecisionDesk(book: book, change: change, isWide: isWide) {
            VStack(alignment: .leading, spacing: px(12)) {
                let score = take?.score ?? 0
                Text(isOver ? say("Time. They roll with what is there.") : score >= Scoring.pass ? say("That is good work.") : say("It will have to do.")).font(.title(24)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                HStack(spacing: px(12)) { Stars(count: Scoring.stars(score), size: 20); Text(numeral(score)).font(.gear(34)) }
                if let picture = take?.picture { Image(decorative: picture, scale: 1).resizable().scaledToFit().frame(maxHeight: px(150)).clipShape(.rect(cornerRadius: px(5))) }
            }
        } answers: {
            VStack(alignment: .leading, spacing: px(14)) {
                Notes(notes: Array((take?.notes ?? []).prefix(4)))
                ActionButton(title: "Go on", symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn")
            }
        }
    }

    // MARK: Wrap

    private var wrap: some View {
        let score = book.score(shift), echoes = book.echoes(shift)
        return DecisionDesk(book: book, change: nil, isWide: isWide) {
            VStack(alignment: .leading, spacing: px(13)) {
                Text(role.title.said).font(.label(15)).foregroundStyle(Theme.dim)
                Text(book.broken.map { gauge in say("The day broke. \(gauge.loss)") } ?? (score >= Scoring.pass ? say("That is a wrap.") : say("You got through it."))).font(.title(28)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("wrap")
                HStack(alignment: .center, spacing: px(16)) {
                    Text(numeral(score)).font(.gear(54)).foregroundStyle(score >= Scoring.pass ? .white : Theme.record).accessibilityLabel(say("Score \(score) of 100")).accessibilityIdentifier("shiftScore")
                    Stars(count: Scoring.stars(score), size: 22)
                }
                HStack(spacing: px(10)) {
                    ActionButton(title: "Leave set", symbol: "door.left.hand.open") { game.path.removeLast() }.accessibilityIdentifier("leave").comesFirst()
                    QuietButton(title: "Another day", symbol: "arrow.counterclockwise", action: again).accessibilityIdentifier("again")
                }
            }
        } answers: {
            VStack(alignment: .leading, spacing: px(12)) {
                VStack(alignment: .leading, spacing: px(10)) {
                    Text(echoes.isEmpty ? say("Nothing followed you home. That is rarer than an award.") : say("What came of it, later")).font(.label(15)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true)
                    Notes(notes: echoes)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(px(14)).background(Theme.key, in: .rect(cornerRadius: px(7)))
                if let homage = Homage.of(.day(shift.role)) { HomageCard(homage: homage, tells: false) }
            }
        }
    }

    private var isWide: Bool { room.width > room.height * 1.15 }
    /// A phone that lies down. The day has to begin within reach there, however long the sheet is.
    private var isLow: Bool { room.isShallow && Device.canPoint }

    private func isTimed(_ lesson: Lesson) -> Bool {
        switch lesson.activity {
        case .cue, .follow, .floor: true
        default: false
        }
    }

    // MARK: The day

    private func start() {
        beat = 0
        phase = .working
        Haptics.click()
        announce()
    }

    private func announce() {
        isOver = false
        if case let .call(dilemma) = now { game.sound.play(dilemma.channel.sound, gain: 0.5); Haptics.thump() }
    }

    private func decide(_ dilemma: Dilemma, _ index: Int?) {
        guard phase == .working else { return }
        choice = index
        change = book.answer(dilemma, call: shift.beats[..<beat].count { if case .call = $0 { true } else { false } }, choice: index)
        phase = .answered
        Haptics.verdict(index != nil && change.sum > 0)
    }

    private func finish(_ take: Take) {
        guard phase == .working else { return }
        self.take = take
        change = book.work(score: take.score, share: work?.task.map(isTimed) == true ? 0.4 : 1 - left / full)
        phase = .answered
        Haptics.verdict(take.score >= Scoring.pass)
    }

    private func goOn() {
        let wasWork = work != nil
        choice = nil
        take = nil
        if beat + 1 < shift.beats.count, book.broken == nil {
            beat += 1
            phase = .working
            announce()
        } else {
            game.record(shift, score: book.score(shift))
            phase = .wrap
            game.sound.play(.stamp, gain: 0.6)
        }
        // The station had the set. Now it is the background again.
        if wasWork, work == nil || phase == .wrap { hasSet = false; Task { await dressSet() } }
    }

    private func again() {
        book = DayBook(shift)
        round += 1
        beat = 0
        phase = .sheet
    }

    /// Runs only while somebody can see it. Whoever has the screen read aloud gets all the time they need.
    private func runClock() async {
        guard phase == .working else { return }
        full = work.map { $0.task.map(isTimed) == true ? 0 : $0.seconds } ?? { if case let .call(dilemma) = now { dilemma.seconds } else { 0 } }()
        // A remote takes longer than a finger.
        if !Device.canPoint { full *= 1.5 }
        left = full
        guard full > 0, !isReadAloud else { return }
        var last = Date(), second = 6
        while left > 0, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            let time = Date()
            if scenePhase == .active, game.guide == nil { left = max(0, left - time.timeIntervalSince(last)) }
            if work == nil, left > 0, Int(left) < min(second, 5) { second = Int(left); game.sound.play(.tick, gain: 0.5) }
            last = time
        }
        guard !Task.isCancelled, phase == .working else { return }
        if case let .call(dilemma) = now { decide(dilemma, nil) } else { isOver = true }
    }

    /// The set stands lit behind the desk, and the actors rehearse while you are on the telephone.
    private func dressSet() async {
        guard work == nil || phase == .wrap || phase == .sheet else { return }
        guard let (film, index) = try? await game.rehearsal(of: shift.scene), !Task.isCancelled, work == nil || phase == .wrap || phase == .sheet else { return }
        let scene = film.scenes[index]
        guard let play = scene.performance else { return }
        stage.open(Setup(state: scene.state), performance: play)
        stage.allowsCamera = false
        stage.monitor.view = .graded
        let eye = AutoCrew.camera(.master, base: stage.setup.camera, people: stage.people, manifest: stage.manifest), still = reduceMotion
        stage.setup.camera = AutoCrew.camera(.closeA, base: stage.setup.camera, people: stage.people, manifest: stage.manifest)
        stage.viewer = eye
        stage.isPlaying = true
        stage.onTick = { [stage] time, _ in
            var c = eye
            c.position += SIMD3(still ? 0 : Float(sin(time / 9)) * 0.22, 0, 0)
            stage.viewer = c
            if time > play.duration + 1 { stage.seek(0); stage.isPlaying = true }
        }
        game.sound.ambience(set: scene.state.set, isNight: !(6.5 ... 18.5).contains(scene.state.atmosphere.hour), gain: 0.4)
        withAnimation(.easeOut(duration: 0.5)) { hasSet = true }
    }

    /// Plays the day by itself for the photographer.
    private func demonstrate(_ guide: (String) async -> Void) async {
        for _ in 0 ..< 60 where !hasSet { try? await Task.sleep(for: .milliseconds(250)) }
        await guide("sheet")
        start()
        while phase != .wrap, !Task.isCancelled {
            await guide("beat\(beat)")
            if case let .call(dilemma) = now { decide(dilemma, dilemma.choices.indices.max { dilemma.choices[$0].effect.sum < dilemma.choices[$1].effect.sum }) } else { finish(Take(score: 84, notes: [], picture: nil)) }
            await guide("beat\(beat)-after")
            goOn()
            try? await Task.sleep(for: .seconds(1))
        }
        await guide("wrap")
    }
}
