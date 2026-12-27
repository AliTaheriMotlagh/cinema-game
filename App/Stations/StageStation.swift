import FilmScience
import SoundLab
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A live set. The player works until the goals are met, then rolls a take.
struct StageStation: View {
    @Environment(\.room) private var size
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var floor
    @Environment(\.timeIsUp) private var timeIsUp
    var lesson: Lesson
    var stage: StageLesson
    var isLive: Bool
    var finish: (Take) -> Void

    private enum Phase: Equatable { case working, showing, slate, rolling }

    @State private var tool = Tool.move
    @State private var phase = Phase.working
    @State private var helps = 0
    @State private var showsSteps = false
    @State private var refusals = 0
    @State private var job: Task<Void, Never>?

    private var isTight: Bool { size.isSnug }
    private var results: [Goal.Result] { floor.reading.map { r in stage.goals.map { $0.check(r) } } ?? stage.goals.map { _ in Goal.Result(isMet: false, closeness: 0, reading: "…") } }
    private var isReady: Bool { floor.reading != nil && results.allSatisfy(\.isMet) }

    var body: some View {
        let hasPanel = tool.hasPanel && phase != .showing
        SetScreen(canLook: stage.tools.contains(.move) && phase == .working && isLive, showsThirds: lesson.role == "operator", isRolling: phase == .rolling, hasPanel: hasPanel) { _ in
            EmptyView()
        } top: {
            HStack(alignment: .top, spacing: px(8)) {
                BackButton(symbol: "xmark")
                if isTight { GoalStrip(goals: stage.goals, results: results, refusals: refusals) } else { TakeInfo(isRolling: phase == .rolling); Spacer(minLength: 0) }
                if isTight { Spacer(minLength: 0) }
                MonitorButton(symbol: "lightbulb", label: say("Show me. Costs \(Scoring.helpCost) points"), isOn: phase == .showing) { show() }.accessibilityIdentifier("showMe").comesLast()
                MonitorButton(symbol: "list.number", label: "Steps", isOn: showsSteps) { showsSteps.toggle() }.accessibilityIdentifier("steps").comesLast()
            }
        } leading: {
            if hasPanel { SetPanel(tool: tool).frame(width: px(isTight ? 250 : 300)) }
        } trailing: {
            if !isTight { GoalList(goals: stage.goals, results: results, refusals: refusals).frame(width: px(250)) }
            if !isTight, showsScope, size.height > px(720) { WaveformView().frame(width: px(250), height: px(110)) }
            if !size.isHandheld { Spacer(minLength: 0) }
            monitorButtons
        } bottom: {
            ToolDesk(tools: stage.tools, selection: $tool)
        } stick: {
            if stage.tools.contains(.move) { walk }
        } shutter: {
            takeButton
        }
        .overlay { if showsSteps { StepsCard(lesson: lesson) { showsSteps = false } } }
        .overlay { banner }
        .disabled(phase != .working || !isLive)
        .onAppear(perform: open)
        .onDisappear { job?.cancel() }
        .onChange(of: timeIsUp) { if timeIsUp { stopHere() } }
        .onChange(of: isReady) { if isReady, phase == .working, isLive { Haptics.success(); game.sound.play(Foley.cut(), gain: 0.5) } }
        .animation(.easeOut(duration: 0.2), value: tool)
        .animation(.easeOut(duration: 0.2), value: phase)
    }

    // MARK: Pieces

    @ViewBuilder private var walk: some View {
        #if os(tvOS)
        OperateButton()
        #else
        @Bindable var floor = floor
        ThumbStick(vector: $floor.stick, size: px(isTight ? 96 : 116))
        #endif
    }

    private var isAboutExposure: Bool { stage.showsFalseColour || stage.tools.contains { [.iris, .filter, .sensitivity, .lights, .grip].contains($0) } }
    private var showsScope: Bool { isAboutExposure || stage.tools.contains(.grade) }

    private var monitorButtons: some View {
        SideButtons {
            if isAboutExposure {
                MonitorButton(symbol: "circle.lefthalf.filled", label: "False colour", isOn: floor.monitor.view == .falseColour) { floor.monitor.view = floor.monitor.view == .falseColour ? .graded : .falseColour }.accessibilityIdentifier("falseColour")
                if !isTight { MonitorButton(symbol: "line.diagonal", label: "Zebra", isOn: floor.monitor.zebra != nil) { floor.monitor.zebra = floor.monitor.zebra == nil ? 0.95 : nil } }
            }
            if stage.tools.contains(.focus) {
                MonitorButton(symbol: "scope", label: "Focus peaking", isOn: floor.monitor.peaking) { floor.monitor.peaking.toggle() }.accessibilityIdentifier("peaking")
            }
            if stage.tools.contains(.move), Device.canHold {
                MonitorButton(symbol: "iphone.gen3.radiowaves.left.and.right", label: "Move the camera with your hands", isOn: floor.usesMotion) { floor.usesMotion.toggle() }
            }
        }
    }

    private var takeButton: some View {
        let met = results.count { $0.isMet }
        return Button { take() } label: {
            VStack(spacing: 0) {
                ZStack {
                    Circle().stroke(.white.opacity(0.9), lineWidth: px(3))
                    Circle().trim(from: 0, to: CGFloat(met) / CGFloat(max(results.count, 1))).stroke(Theme.good, style: StrokeStyle(lineWidth: px(3), lineCap: .round)).rotationEffect(.degrees(-90))
                    Circle().fill(isReady ? Theme.record : .white.opacity(0.16)).padding(px(7))
                    if !isReady { Text(numerals("\(met)/\(results.count)")).font(.gear(18)).foregroundStyle(.white) }
                }
                .frame(width: px(62), height: px(62))
                Text(isReady ? say("Roll|the command") : say("Goals")).font(.label(12)).foregroundStyle(isReady ? .white : Theme.dim)
            }
            .contentShape(.rect)
        }
        .buttonStyle(Press(shape: .circle))
        .accessibilityLabel(isReady ? say("Take") : say("\(met) of \(results.count) goals met")).accessibilityIdentifier("take")
    }

    @ViewBuilder private var banner: some View {
        switch phase {
        case .working: EmptyView()
        case .showing: Text(say("One good answer. Yours comes back in a moment.")).font(.label(16)).monitorPanel().frame(maxHeight: .infinity, alignment: .top).padding(.top, px(60))
        case .slate: Slate(scene: lesson.title, take: helps + 1).transition(.scale(scale: 0.9).combined(with: .opacity))
        case .rolling:
            HStack(spacing: px(8)) { Circle().fill(Theme.record).frame(width: px(12), height: px(12)); Text(say("Rolling. Hold it.")).font(.gear(24)) }.monitorPanel(9).frame(maxHeight: .infinity, alignment: .top).padding(.top, px(60))
        }
    }

    // MARK: Work

    private func open() {
        floor.open(stage.start)
        stage.prepare(&floor.setup, floor.people)
        floor.refreshCast()
        floor.allowsCamera = stage.tools.contains(.move)
        floor.showsFlicker = stage.tools.contains(.shutter)
        floor.monitor.view = stage.showsFalseColour ? .falseColour : .graded
        floor.monitor.peaking = stage.tools == [.focus]
        tool = stage.tools.first { $0 != .move } ?? .move
        game.sound.ambience(set: floor.setup.state.set, isNight: !(6.5 ... 18.5).contains(floor.setup.state.atmosphere.hour), gain: 0.5)
    }

    /// Builds a good answer in front of the player, then gives them back their own work.
    private func show() {
        guard phase == .working else { return }
        helps += 1
        let mine = floor.setup, canMove = floor.allowsCamera
        var answer = mine
        stage.solve(&answer, floor.people)
        phase = .showing
        floor.allowsCamera = false
        job = Task {
            await floor.glide(to: answer, seconds: 1.4)
            try? await Task.sleep(for: .seconds(2.6))
            await floor.glide(to: mine, seconds: 0.8)
            floor.allowsCamera = canMove
            phase = .working
        }
    }

    /// The clock has run out: whatever stands now is what gets filmed.
    private func stopHere() {
        job?.cancel()
        let left = results
        floor.monitor.view = .graded
        finish(Take(score: Scoring.helped(Scoring.stage(left), helps: helps), notes: Review.stage(stage.goals, left, helps: helps), picture: floor.photograph(floor.setup)))
        phase = .working
    }

    private func take() {
        guard phase == .working else { return }
        guard isReady else { refusals += 1; Haptics.failure(); return }
        phase = .slate
        floor.stick = .zero
        floor.remote = nil
        game.sound.play(Foley.clap())
        Haptics.thump()
        job = Task {
            try? await Task.sleep(for: .milliseconds(800))
            phase = .rolling
            var samples: [[Goal.Result]] = []
            for _ in 0 ..< 22 {
                try? await Task.sleep(for: .milliseconds(100))
                if Task.isCancelled { return }
                samples.append(results)
            }
            game.sound.play(Foley.cut())
            let view = floor.monitor.view
            floor.monitor.view = .graded
            let picture = floor.photograph(floor.setup)
            floor.monitor.view = view
            finish(Take(score: Scoring.helped(Scoring.take(samples), helps: helps), notes: Review.stage(stage.goals, Scoring.worst(samples), helps: helps), picture: picture))
            phase = .working
        }
    }
}

/// Goals as a list, for screens with room.
struct GoalList: View {
    var goals: [Goal]
    var results: [Goal.Result]
    var refusals: Int

    var body: some View {
        VStack(alignment: .leading, spacing: px(9)) {
            ForEach(Array(zip(goals, results).enumerated()), id: \.offset) { _, item in
                let (goal, result) = item
                HStack(alignment: .firstTextBaseline, spacing: px(9)) {
                    GoalMark(result: result)
                    VStack(alignment: .leading, spacing: px(1)) {
                        Text(goal.phrase.said).font(.label(15)).foregroundStyle(result.isMet ? .white.opacity(0.7) : .white)
                        Text(result.isMet ? result.reading : say("now \(result.reading)")).font(.gear(17)).foregroundStyle(result.isMet ? Theme.good : Theme.lamp)
                    }
                }
                .modifier(GoalWords(goal: goal, result: result))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).monitorPanel()
        .modifier(Refusal(count: refusals))
    }
}

/// Goals as chips, for phones.
struct GoalStrip: View {
    var goals: [Goal]
    var results: [Goal.Result]
    var refusals: Int

    var body: some View {
        // Up to three goals can be as large as the rest of the monitor. More have to share the room.
        let isRoomy = goals.count < 4
        Flow(spacing: px(5)) {
            ForEach(Array(zip(goals, results).enumerated()), id: \.offset) { _, item in
                let (goal, result) = item
                HStack(spacing: px(5)) {
                    GoalMark(result: result)
                    Text(goal.phrase.said).font(.label(isRoomy ? 13.5 : 12.5)).foregroundStyle(result.isMet ? .white.opacity(0.7) : .white)
                    // What is done needs no number any more. What is not, says how things stand.
                    if !result.isMet { Text(say("now \(result.reading)")).font(.gear(isRoomy ? 16 : 14.5)).foregroundStyle(Theme.lamp) }
                }
                .lineLimit(1).padding(.horizontal, px(9)).frame(height: px(isRoomy ? 32 : 26)).background(Theme.key, in: .rect(cornerRadius: px(6)))
                .modifier(GoalWords(goal: goal, result: result))
            }
        }
        .reads()
        .modifier(Refusal(count: refusals))
    }
}

private struct GoalMark: View {
    var result: Goal.Result
    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.3), lineWidth: px(2))
            Circle().trim(from: 0, to: result.closeness).stroke(result.isMet ? Theme.good : Theme.lamp, style: StrokeStyle(lineWidth: px(2), lineCap: .round)).rotationEffect(.degrees(-90))
            if result.isMet { Image(systemName: "checkmark").font(.symbol(7, .black)).foregroundStyle(Theme.good) }
        }
        .frame(width: px(14), height: px(14))
        .animation(.easeOut(duration: 0.15), value: result.closeness)
    }
}

private struct GoalWords: ViewModifier {
    var goal: Goal
    var result: Goal.Result
    func body(content: Content) -> some View {
        content.accessibilityElement(children: .ignore).accessibilityLabel(goal.phrase.said).accessibilityValue(result.isMet ? say("\(result.reading), met") : say("\(result.reading), not yet")).accessibilityIdentifier("goal.\(goal.label)")
    }
}

/// A shake of the head from the camera assistant.
struct Refusal: ViewModifier {
    var count: Int
    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, trigger: count) { view, x in view.offset(x: x) } keyframes: { _ in
            KeyframeTrack { CubicKeyframe(-7, duration: 0.07); CubicKeyframe(6, duration: 0.09); CubicKeyframe(-4, duration: 0.08); CubicKeyframe(0, duration: 0.09) }
        }
    }
}

/// What the camera is set to, along the top of the monitor.
struct TakeInfo: View {
    @Environment(Stage.self) private var stage
    var isRolling = false

    var body: some View {
        let c = stage.setup.camera
        HStack(spacing: px(14)) {
            HStack(spacing: px(5)) { Circle().fill(isRolling ? Theme.record : .white.opacity(0.35)).frame(width: px(9), height: px(9)); Text(isRolling ? say("REC") : say("STBY")) }
            Text(String(format: "%.0f mm", c.focalLength))
            Text(Exposure.name(ofStop: c.exposure.tStop))
            Text(String(format: "%.4g°", c.exposure.shutterAngle))
            Text(String(format: "%.0f EI", c.exposure.exposureIndex))
            Text(String(format: "%.0f K", c.whiteBalance))
            if c.exposure.neutralDensity > 0 { Text(String(format: "ND %.0f", c.exposure.neutralDensity)) }
        }
        .font(.gear(18)).foregroundStyle(.white.opacity(0.9)).lineLimit(1).fixedSize().padding(.horizontal, px(12)).frame(minHeight: px(44)).background(.black.opacity(0.45), in: .rect(cornerRadius: px(6)))
        .accessibilityElement(children: .combine)
    }
}

/// The brief again, for a player who wants to read a step twice.
struct StepsCard: View {
    var lesson: Lesson
    var close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea().onTapGesture(perform: close)
            Paper(colour: Theme.paper(Role.named(lesson.role).department)) {
                VStack(alignment: .leading, spacing: px(10)) {
                    ForEach(Array(lesson.steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .firstTextBaseline, spacing: px(12)) {
                            Text(numeral(i + 1)).font(.gear(20)).frame(width: px(18), alignment: .leading)
                            Text(step.said).font(.label(17)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button(say("Back to work"), action: close).font(.label(16)).buttonStyle(Press()).foregroundStyle(Theme.ink).frame(minHeight: px(44)).accessibilityIdentifier("closeSteps")
                }
            }
            .frame(maxWidth: px(520)).padding(px(20))
        }
        .transition(.opacity)
    }
}

/// The slate that opens every take.
struct Slate: View {
    var scene: String
    var take: Int
    @State private var isShut = false

    var body: some View {
        VStack(spacing: px(3)) {
            Stripes().frame(height: px(20)).rotationEffect(.degrees(isShut ? 0 : -16), anchor: .bottomLeading)
            Stripes(isFlipped: true).frame(height: px(20))
            VStack(alignment: .leading, spacing: px(6)) {
                Text(say("ROLL CREDITS")).font(.title(19, heavy: true))
                Rectangle().fill(.white.opacity(0.5)).frame(height: 1)
                HStack(alignment: .firstTextBaseline) { Text(scene.said).font(.gear(24)).lineLimit(1).minimumScaleFactor(0.6); Spacer(); Text(say("TAKE \(take)")).font(.gear(24)) }
            }
            .padding(px(12)).background(Color(white: 0.09))
        }
        .foregroundStyle(.white).frame(width: px(290)).background(Color(white: 0.09), in: .rect(cornerRadius: px(4))).shadow(radius: 24)
        .onAppear { withAnimation(.easeIn(duration: 0.11).delay(0.08)) { isShut = true } }
        .accessibilityHidden(true)
    }

    private struct Stripes: View {
        var isFlipped = false
        var body: some View {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                let w = size.height * 1.5, lean = size.height * (isFlipped ? -1 : 1)
                for x in stride(from: -w * 2, to: size.width + w * 2, by: w * 2) {
                    context.fill(Path { $0.move(to: CGPoint(x: x, y: size.height)); $0.addLine(to: CGPoint(x: x + lean, y: 0)); $0.addLine(to: CGPoint(x: x + lean + w, y: 0)); $0.addLine(to: CGPoint(x: x + w, y: size.height)); $0.closeSubpath() }, with: .color(.white))
                }
            }
        }
    }
}

/// Brightness across the picture, column by column: how a lab checks a shot without trusting anybody's screen.
struct WaveformView: View {
    @Environment(Stage.self) private var stage

    var body: some View {
        Canvas { context, size in
            for level in [0.0, 0.25, 0.5, 0.75, 1.0] {
                var line = Path()
                line.move(to: CGPoint(x: 0, y: size.height * (1 - level)))
                line.addLine(to: CGPoint(x: size.width, y: size.height * (1 - level)))
                context.stroke(line, with: .color(.white.opacity(level == 0.5 ? 0.3 : 0.12)), lineWidth: 0.7)
            }
            if let scope = stage.reading?.scope { context.fill(Self.trace(scope, in: size), with: .color(Theme.good.opacity(0.5))) }
        }
        .padding(px(6)).background(.black.opacity(0.66), in: .rect(cornerRadius: px(8))).overlay(RoundedRectangle(cornerRadius: px(8)).stroke(Theme.line))
        .accessibilityElement().accessibilityLabel(say("Waveform")).accessibilityHidden(true)
    }

    /// One dot for every second column and third row, at the height of its brightness.
    private static func trace(_ scope: ScopeImage, in size: CGSize) -> Path {
        let columns = ScopeImage.width, cell = Double(size.width) / Double(columns), tall = Double(size.height)
        var dots = Path()
        for x in stride(from: 0, to: columns, by: 2) {
            for y in stride(from: 0, to: scope.height, by: 3) {
                let i = (y * columns + x) * 4
                guard i + 2 < scope.graded.count else { continue }
                let red = Double(scope.graded[i]), green = Double(scope.graded[i + 1]), blue = Double(scope.graded[i + 2])
                let level = (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255
                dots.addRect(CGRect(x: Double(x) * cell, y: tall * (1 - level), width: cell * 1.6, height: 1.4))
            }
        }
        return dots
    }
}
