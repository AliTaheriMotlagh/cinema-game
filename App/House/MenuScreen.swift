import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// A camera on its tripod, switched on, and somebody who needs something from it. Whatever is set in the menu happens to the
/// picture beside it.
struct MenuScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var menu: CameraMenu

    @State private var tasks: [MenuTask] = []
    @State private var place = 0
    @State private var setup: CameraSetup
    @State private var scores: [Int] = []
    @State private var misses = 0
    @State private var helps = 0
    @State private var isDone = false
    @State private var word: String?
    @State private var score: Int?
    @State private var page: String
    @State private var open: CameraSetup.Setting?
    @State private var window = CGRect.zero
    @State private var whole = CGRect.zero

    init(menu: CameraMenu) {
        self.menu = menu
        _setup = State(initialValue: CameraSetup(menu))
        _page = State(initialValue: menu.pages[0].id)
    }

    private var task: MenuTask? { tasks.indices.contains(place) ? tasks[place] : nil }
    private var isWide: Bool { room.width > room.height * 1.15 }
    private var pictureHeight: CGFloat {
        guard isWide else { return room.height * 0.27 }
        return min(room.width * 0.46 / 1.85, room.height * (room.isShallow && score == nil ? 0.3 : 0.52))
    }

    private var colour: Color {
        switch menu.layout {
        case .tiles: Theme.lamp
        case .tabs: Theme.sky
        case .tree: Theme.good
        case .roll: Color(red: 1, green: 0.5, blue: 0.36)
        }
    }

    var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: px(18))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(12)))
        ZStack(alignment: .topLeading) {
            StageView().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { whole = $0; frame() }.ignoresSafeArea().accessibilityHidden(true)
            layout {
                VStack(alignment: .leading, spacing: px(10)) {
                    Color.clear.frame(height: pictureHeight).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { window = $0; frame() }
                    if score == nil {
                        call
                        answers
                    } else if let score, !isWide { result(score) }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: isWide ? room.width * 0.46 : .infinity, alignment: .leading)
                if let score {
                    if isWide { result(score).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading) }
                } else {
                    display.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(.horizontal, px(isWide ? 26 : 16)).padding(.vertical, px(12))
            BackButton(symbol: "xmark").inCorner()
        }
        .background(Theme.black)
        .onAppear(perform: start)
        .onChange(of: setup) { show() }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    // MARK: The call

    private var call: some View {
        ScrollViewReader { page in
            PanelScroll {
                VStack(alignment: .leading, spacing: px(10)) {
                    // On a phone the two share a line, and the words get the one that is saved.
                    if room.isShallow {
                        HStack(spacing: px(12)) { progress; Spacer(minLength: 0); asker }
                    } else {
                        progress
                        asker
                    }
                    if let task {
                        // Once it is done, what it was good for takes the place of the request, where there is no room for both.
                        if !isDone || !room.isShallow { Text(task.call.said).font(.script(17)).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
                        ForEach(task.goals, id: \.self) { goal in
                            let isMet = goal.isMet(setup)
                            // Whether it is right is seen in the picture. The list only tells once somebody has called the camera ready.
                            Label { Text(goal.text.said).font(.label(15)).fixedSize(horizontal: false, vertical: true) } icon: {
                                Image(systemName: misses > 0 || isDone ? (isMet ? "checkmark.circle.fill" : "xmark.circle") : "circle").foregroundStyle(misses > 0 || isDone ? (isMet ? Theme.good : Theme.record) : Theme.dim)
                            }
                        }
                        if isDone { Text(task.lesson.said).font(.label(15)).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true) }
                        if let word { Text(word).font(.label(15)).foregroundStyle(Theme.lamp).fixedSize(horizontal: false, vertical: true).id("word") }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: word) { if word != nil { withAnimation(.easeOut(duration: 0.25)) { page.scrollTo("word", anchor: .bottom) } } }
        }
        .id(place)
    }

    private var progress: some View {
        HStack(spacing: px(6)) {
            ForEach(tasks.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5).fill(scores.indices.contains(i) ? (scores[i] >= Scoring.pass ? Theme.good : Theme.record) : .white.opacity(i == place ? 0.75 : 0.18)).frame(width: px(24), height: px(5))
            }
        }
        .accessibilityElement().accessibilityLabel(say("Task \(place + 1) of \(tasks.count)"))
    }

    /// Whoever wants something of the camera.
    @ViewBuilder private var asker: some View {
        if let task {
            let role = Role.named(task.role)
            Text(role.title.said).font(.label(14)).lineLimit(1).foregroundStyle(Theme.paper(role.department))
        }
    }

    /// Always in sight, however long the call is.
    private var answers: some View {
        Flow(spacing: px(10)) {
            if isDone {
                ActionButton(title: place + 1 < tasks.count ? say("The next task") : say("How did I do?"), symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn")
            } else {
                ActionButton(title: "Camera ready", symbol: "checkmark", action: ready).accessibilityIdentifier("ready")
                MonitorButton(symbol: "lightbulb", label: say("Show me where to look. Costs \(MenuTask.helpCost) points"), action: help).accessibilityIdentifier("help")
            }
        }
    }

    // MARK: The display

    private var display: some View {
        VStack(spacing: 0) {
            status
            Rectangle().fill(colour.opacity(0.5)).frame(height: 1)
            Group {
                switch menu.layout {
                case .tiles: tiles
                case .tabs: tabs
                case .tree: tree
                case .roll: roll
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if let open {
                Text(open.note.said).font(.label(13.5)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(px(12)).background(.white.opacity(0.06))
            }
        }
        .background(Color(red: 0.035, green: 0.04, blue: 0.05)).clipShape(.rect(cornerRadius: px(12)))
        .overlay(RoundedRectangle(cornerRadius: px(12)).stroke(.white.opacity(0.22), lineWidth: px(1.5)))
        .padding(px(9)).background(Color(white: 0.11), in: .rect(cornerRadius: px(20))).overlay(RoundedRectangle(cornerRadius: px(20)).stroke(.white.opacity(0.12)))
        .disabled(isDone).remoteRegion()
        .accessibilityElement(children: .contain).accessibilityIdentifier("display")
    }

    /// What the settings come to. Every camera shows this somewhere.
    private var status: some View {
        let isPulsing = task?.id == "tubes" && setup.flicker(mains: 50) >= 0.02
        return Flow(spacing: px(12)) {
            Text(say("\(Int(setup.minutes.rounded())) minutes on the card")).foregroundStyle(setup.minutes < 10 ? Theme.record : .white)
            if setup.slowness > 1.05 { Text(say("\(numeral(setup.slowness, digits: setup.slowness == setup.slowness.rounded() ? 0 : 1)) times slower")).foregroundStyle(colour) }
            Text(setup.index == menu.bases[0] ? say("Lower base") : setup.index == menu.bases.last ? say("Upper base") : say("More noise")).foregroundStyle(menu.bases.contains(setup.index) ? .white : Theme.dim)
            if isPulsing { Label(say("The light pulses"), systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.record) }
        }
        .font(.label(13)).padding(.horizontal, px(14)).padding(.vertical, px(9)).frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Everything that matters on one screen.
    @ViewBuilder private var tiles: some View {
        if let open { values(open) } else {
            ScrollView {
                VStack(alignment: .leading, spacing: px(10)) {
                    ForEach(menu.pages) { page in
                        Text(page.name.said).font(.label(13)).foregroundStyle(Theme.dim)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: px(104)), spacing: px(8))], spacing: px(8)) {
                            ForEach(page.settings) { setting in
                                Button { choose(setting) } label: {
                                    VStack(alignment: .leading, spacing: px(2)) {
                                        Text(setting.name.said).font(.label(11.5)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7)
                                        Text(setup.value(setting).said).font(page.id == "main" ? .gear(21) : .label(15)).foregroundStyle(setup.gaveWay == setting ? Theme.record : colour).lineLimit(1).minimumScaleFactor(0.5)
                                    }
                                    .padding(px(10)).frame(maxWidth: .infinity, minHeight: px(58), alignment: .leading).background(.white.opacity(0.07), in: .rect(cornerRadius: px(6))).contentShape(.rect)
                                }
                                .buttonStyle(Press()).modifier(Line(setting: setting, setup: setup))
                            }
                        }
                    }
                }
                .padding(px(12))
            }
        }
    }

    /// Tabs on top, and a line with two arrows for everything.
    private var tabs: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(menu.pages) { page in
                    Button { self.page = page.id; open = nil; Haptics.click() } label: {
                        Text(page.name.said).font(.label(15)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(self.page == page.id ? Theme.black : .white).frame(maxWidth: .infinity, minHeight: px(44)).background(self.page == page.id ? colour : .clear).contentShape(.rect)
                    }
                    .buttonStyle(Press()).accessibilityAddTraits(self.page == page.id ? .isSelected : []).accessibilityIdentifier("page.\(page.id)")
                }
            }
            ScrollView { VStack(spacing: 0) { ForEach(menu.pages.first { $0.id == page }?.settings ?? []) { stepper($0) } } }
        }
    }

    /// One long list. The wheel stands still where the hand is.
    private var roll: some View {
        ScrollViewReader { list in
            ScrollView { VStack(spacing: 0) { ForEach(menu.settings) { setting in stepper(setting).id(setting) } } }
                .onChange(of: open) { if let open { withAnimation { list.scrollTo(open, anchor: .center) } } }
        }
    }

    private func stepper(_ setting: CameraSetup.Setting) -> some View {
        let count = menu.values(setting).count, now = setup[setting]
        return HStack(spacing: px(6)) {
            Button { open = open == setting ? nil : setting; Haptics.click() } label: {
                Text(setting.name.said).font(.label(15)).foregroundStyle(open == setting ? colour : .white).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: px(48), alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityIdentifier("line.\(setting.rawValue)")
            arrow("chevron.backward", setting, now - 1, isOn: now > 0, "Less")
            Text(setup.value(setting).said).font(.label(15)).foregroundStyle(setup.gaveWay == setting ? Theme.record : colour).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7).frame(width: px(106))
            arrow("chevron.forward", setting, now + 1, isOn: now < count - 1, "More")
        }
        .padding(.horizontal, px(12)).background(open == setting ? .white.opacity(0.08) : .clear).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }

    private func arrow(_ symbol: String, _ setting: CameraSetup.Setting, _ pick: Int, isOn: Bool, _ name: String) -> some View {
        Button { open = setting; set(setting, pick) } label: { Image(systemName: symbol).font(.symbol(15, .bold)).frame(width: px(40), height: px(44)).contentShape(.rect) }
            .buttonStyle(Press()).disabled(!isOn).opacity(isOn ? 1 : 0.25).accessibilityLabel("\(setting.name.said), \(name.said)").accessibilityValue(setup.value(setting).said).accessibilityIdentifier("\(name == "More" ? "more" : "less").\(setting.rawValue)")
    }

    /// Lists in lists, and always a way back.
    @ViewBuilder private var tree: some View {
        if let open { values(open) } else if let page = menu.pages.first(where: { $0.id == page }), isInside {
            ScrollView {
                VStack(spacing: 0) {
                    back(page.name.said) { isInside = false }
                    ForEach(page.settings) { setting in
                        row(setting.name.said, setup.value(setting).said, isRed: setup.gaveWay == setting) { choose(setting) }.modifier(Line(setting: setting, setup: setup))
                    }
                }
            }
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(menu.pages.enumerated()), id: \.element.id) { i, page in
                        row("\(numeral(i + 1))  \(page.name.said)", "", isRed: false) { self.page = page.id; isInside = true; Haptics.click() }.accessibilityIdentifier("page.\(page.id)")
                    }
                }
            }
        }
    }

    @State private var isInside = false

    private func row(_ name: String, _ value: String, isRed: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: px(8)) {
                Text(name).font(.label(16)).foregroundStyle(.white).multilineTextAlignment(.leading)
                Spacer(minLength: px(6))
                Text(value).font(.label(15)).foregroundStyle(isRed ? Theme.record : colour).lineLimit(1).minimumScaleFactor(0.6)
                Image(systemName: "chevron.forward").font(.symbol(12, .bold)).foregroundStyle(Theme.dim)
            }
            .padding(.horizontal, px(14)).frame(maxWidth: .infinity, minHeight: px(50)).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }.contentShape(.rect)
        }
        .buttonStyle(Press())
    }

    private func back(_ title: String, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.click() } label: {
            HStack(spacing: px(10)) {
                Image(systemName: "arrow.uturn.backward").font(.symbol(15, .bold))
                Text(title).font(.label(16))
                Spacer(minLength: 0)
            }
            .foregroundStyle(colour).padding(.horizontal, px(14)).frame(maxWidth: .infinity, minHeight: px(46)).background(.white.opacity(0.05)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityIdentifier("menuBack")
    }

    /// All the values of one line, the way a wheel or a finger runs through them.
    private func values(_ setting: CameraSetup.Setting) -> some View {
        VStack(spacing: 0) {
            back(setting.name.said) { open = nil }
            ScrollViewReader { list in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(menu.values(setting).enumerated()), id: \.offset) { i, value in
                            let isOn = setup[setting] == i
                            Button { set(setting, i) } label: {
                                HStack {
                                    Text(value.said).font(.label(17)).foregroundStyle(isOn ? Theme.black : .white)
                                    Spacer(minLength: 0)
                                    if setting == .index, menu.isBase(i) { Image(systemName: "drop.fill").font(.symbol(12)).foregroundStyle(isOn ? Theme.black : colour).accessibilityHidden(true) }
                                }
                                .padding(.horizontal, px(14)).frame(maxWidth: .infinity, minHeight: px(46)).background(isOn ? colour : .clear).contentShape(.rect)
                            }
                            .buttonStyle(Press()).id(i).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("value.\(i)")
                        }
                    }
                }
                .onAppear { list.scrollTo(setup[setting], anchor: .center) }
            }
        }
    }

    private func choose(_ setting: CameraSetup.Setting) { open = setting; Haptics.click() }

    private func set(_ setting: CameraSetup.Setting, _ pick: Int) {
        setup.set(setting, pick)
        word = setup.gaveWay.map { say("The camera changed this by itself: \($0.name.said)") }
        game.sound.play(.tick, gain: 0.35)
        Haptics.click()
    }

    // MARK: The picture

    /// The picture stands above the words, or beside the display.
    private func lay() {
        guard score == nil else { return }
        VoiceSet.open(stage, game.content, cast: ["mara", "ines", "ruth", "theo", "sam"][place % 5], isWide: isWide, isMirrored: false, room: room, isFramed: true)
        stage.monitor.outsideDim = 0
        frame()
        stage.showsFlicker = task?.id == "tubes"
        show()
    }

    private func frame() {
        guard whole.width > 0, window.width > 0 else { return }
        stage.insets = EdgeInsets(top: window.minY - whole.minY, leading: window.minX - whole.minX, bottom: whole.maxY - window.maxY, trailing: whole.maxX - window.maxX)
    }

    private func show() {
        guard !stage.setup.state.actors.isEmpty else { return }
        var camera = stage.setup.camera
        // The light is set for the lower base and for 24 pictures. Everything else has to be paid for, up to a point: nobody learns from a black picture.
        camera.exposure.exposureIndex = (task?.id == "candle" ? 180 : 800) * setup.index / menu.bases[0]
        camera.exposure.shutterAngle = setup.angle
        camera.exposure.frameRate = min(setup.rate, 150)
        camera.whiteBalance = setup.kelvin
        camera.aspect = [.television, .wide, .scope][setup[.lines]]
        stage.setup.camera = camera
        stage.setup.grade = setup[.look] == 0 ? Grade() : Grade(look: setup[.look] == 2 ? "harbour" : "ember", lookStrength: 1)
        stage.monitor.view = setup[.view] == 1 ? .falseColour : setup[.look] == 3 ? .blackAndWhite : .graded
        stage.monitor.peaking = setup[.view] == 2
        stage.monitor.zebra = setup[.zebra] == 1 ? 0.9 : nil
        stage.monitor.isSqueezed = task?.id == "scope" && setup[.squeeze] != 2
    }

    // MARK: The day

    private func start() {
        tasks = MenuTask.day(menu, seed: game.progress.attempts(MenuTask.record(menu.id)) + 1)
        (place, scores, score) = (0, [], nil)
        game.sound.ambience(set: "stage", gain: 0.3)
        begin()
    }

    private func begin() {
        guard let task else { return }
        (misses, helps, isDone, word, open, isInside, page) = (0, 0, false, nil, nil, false, menu.pages[0].id)
        setup = task.setup(menu)
        lay()
        game.voices.say([.init(task.words, task.voice.name, task.voice.feeling, line: .radio)], as: "menu.\(task.id)", after: 0.6)
    }

    private func ready() {
        guard let task, !isDone else { return }
        if task.isDone(setup) {
            isDone = true
            word = nil
            open = nil
            scores.append(MenuTask.score(misses: misses, helps: helps, changes: setup.changes, goals: task.goals.count))
            game.sound.play(.stamp, gain: 0.5)
        } else {
            misses += 1
            word = task.goals.first { !$0.isMet(setup) }.map { say("Not yet. \($0.text.said)") }
        }
        Haptics.verdict(isDone)
    }

    /// Opens the page where it is. Finding the value is still up to the player.
    private func help() {
        guard let goal = task?.goals.first(where: { !$0.isMet(setup) }) else { return }
        helps += 1
        page = menu.pages.first { $0.settings.contains(goal.setting) }?.id ?? page
        isInside = true
        open = goal.setting
        word = say("Look here: \(goal.setting.name.said)")
    }

    private func goOn() {
        guard isDone else { return }
        game.voices.hush()
        if place + 1 < tasks.count { place += 1; begin(); return }
        let points = VoiceGame.score(scores)
        game.record(MenuTask.record(menu.id), score: points)
        score = points
        Haptics.verdict(points >= Scoring.pass)
    }

    private func result(_ score: Int) -> some View {
        VStack(alignment: .leading, spacing: px(18)) {
            Text(score >= Scoring.pass ? say("You could find this menu in the dark.") : say("They would rather ask somebody else. Try the menu again, there is time.")).font(.title(28)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
            HStack(spacing: px(18)) {
                Text(numeral(score)).font(.gear(64)).foregroundStyle(score >= Scoring.pass ? .white : Theme.record).accessibilityLabel(say("Score \(score) of 100"))
                Stars(count: Scoring.stars(score), size: 22)
            }
            Flow(spacing: px(10)) {
                ActionButton(title: "Another round", symbol: "arrow.counterclockwise", action: start).accessibilityIdentifier("again")
                QuietButton(title: "Back to the shelves") { game.path.removeLast() }.accessibilityIdentifier("leave")
            }
        }
        .padding(px(18)).background(.black.opacity(0.6), in: .rect(cornerRadius: px(12)))
    }

    // MARK: The tour

    private func demonstrate(_ guide: (String) async -> Void) async {
        for i in 0 ..< tasks.count {
            guard let task else { return }
            try? await Task.sleep(for: .seconds(1))
            if i == 0 { await guide("start") }
            if i < 3, let goal = task.goals.first { page = menu.pages.first { $0.settings.contains(goal.setting) }?.id ?? page; isInside = true; open = goal.setting }
            // Whoever knows the answer finds it one line at a time.
            for _ in 0 ..< 4 {
                for goal in task.goals where !goal.isMet(setup) {
                    for pick in menu.values(goal.setting).indices.reversed() {
                        var tried = setup
                        tried.set(goal.setting, pick)
                        if goal.isMet(tried) { set(goal.setting, pick); break }
                    }
                }
            }
            if i < 3 { try? await Task.sleep(for: .seconds(1.2)); await guide("set\(i)") }
            ready()
            // A knot that needs a second hand. The tour goes on without it.
            if !isDone { LaunchPlan.log("problem \(menu.id) \(task.id) was not solved"); isDone = true; scores.append(0) }
            if i == 0 { try? await Task.sleep(for: .seconds(0.6)); await guide("done") }
            goOn()
        }
        try? await Task.sleep(for: .seconds(0.5))
        await guide("verdict")
    }
}

/// What a line says to somebody who does not see it.
private struct Line: ViewModifier {
    var setting: CameraSetup.Setting
    var setup: CameraSetup

    func body(content: Content) -> some View {
        content.accessibilityElement(children: .ignore).accessibilityLabel(setting.name.said).accessibilityValue(setup.value(setting).said).accessibilityAddTraits(.isButton).accessibilityIdentifier("line.\(setting.rawValue)")
    }
}
