import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Two cameras in front of the player's own scene. Whatever is changed on one of them happens to its picture at once, and the
/// better one shoots the whole film.
struct CameraTestScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.room) private var room
    var film: FilmProject

    /// What the window shows.
    private enum Showing: Hashable { case first, second, both }

    @State private var packages: [CameraPackage] = []
    @State private var shown = Showing.first
    /// The camera in the player's hands. Beside each other, both can be seen and one is still held.
    @State private var hand = 0
    @State private var scene = 0
    @State private var angle = AutoCrew.Angle.closeA
    /// The camera as the crew would put it, before anybody changes what is on it.
    @State private var base: CameraState?
    @State private var note: CameraPackage.Part?
    @State private var pictures: [CGImage] = []
    /// One of the two pictures on its own, as large as the window. Whoever switches between them sees what is different.
    @State private var single: Int?
    @State private var word: String?
    @State private var isAsking = false
    @State private var window = CGRect.zero
    @State private var whole = CGRect.zero

    // The game with two pictures.
    @State private var blind: BlindTest?
    @State private var place = 0
    @State private var picked: CameraPackage.Part?
    @State private var right = 0
    @State private var score: Int?

    private var isWide: Bool { room.width > room.height * 1.15 }
    /// One picture leaves room for what there is to say about it. Two of them have to be large enough to compare them.
    private var pictureHeight: CGFloat {
        guard isWide else {
            let part: CGFloat = blind != nil ? 0.4 : shown == .both ? 0.36 : 0.27
            return room.height * part
        }
        let one: CGFloat = room.width * share / 1.85, two: CGFloat = one * 2 + px(6)
        if blind != nil { return min(two, room.height - px(24)) }
        let part: CGFloat = shown == .both ? (room.isShallow ? 0.6 : 0.62) : (room.isShallow ? 0.44 : 0.5)
        return min(shown == .both ? two : one, room.height * part)
    }

    /// How much of the width the pictures get.
    private var share: CGFloat { blind == nil ? 0.46 : 0.5 }

    private var current: FilmProject { game.film(film.id) ?? film }
    private var work: SceneWork? { current.scenes.indices.contains(scene) ? current.scenes[scene] : nil }
    private var showsStills: Bool { shown == .both || blind != nil }

    var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: px(18))) : AnyLayout(VStackLayout(alignment: .leading, spacing: px(10)))
        ZStack(alignment: .topLeading) {
            StageView().onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { whole = $0; frame() }.ignoresSafeArea().accessibilityHidden(true)
            layout {
                VStack(alignment: .leading, spacing: px(8)) {
                    picture
                    if blind == nil { places }
                    if isWide, blind == nil, shown != .both || !room.isShallow { PanelScroll { findings } }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: isWide ? room.width * share : .infinity, alignment: .leading)
                .frame(maxHeight: isWide ? .infinity : nil)
                Group { if let blind { round(blind) } else { desk } }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .padding(.horizontal, px(isWide ? 26 : 16)).padding(.vertical, px(12))
            BackButton(symbol: "xmark").inCorner()
        }
        .background(Theme.black)
        .onAppear(perform: start)
        .onChange(of: packages) { show() }
        .onChange(of: shown) { show() }
        .onChange(of: angle) { lay() }
        .onChange(of: scene) { lay() }
        .confirmationDialog(say("Shoot the whole film with this camera? Your own shots and cuts go away, because pictures from two cameras do not match."), isPresented: $isAsking, titleVisibility: .visible) {
            Button(say("Shoot it again with this camera"), role: .destructive, action: adopt)
        }
        .task { if let guide = game.guide { await demonstrate(guide) } }
    }

    // MARK: The picture

    private var picture: some View {
        Color.clear.frame(height: pictureHeight)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { window = $0; frame() }
            .overlay { if showsStills { stills } }
            .overlay(alignment: .bottomLeading) { if !showsStills { tag(hand).padding(px(8)) } }
    }

    /// Two still pictures, side by side or one above the other, whichever makes them larger.
    private var stills: some View {
        GeometryReader { g in
            let shape: CGFloat = pictures.first.map { CGFloat($0.width) / CGFloat($0.height) } ?? 1.85
            let beside: CGFloat = min(g.size.width / 2, g.size.height * shape), above: CGFloat = min(g.size.width, g.size.height / 2 * shape)
            let layout = beside >= above ? AnyLayout(HStackLayout(spacing: px(6))) : AnyLayout(VStackLayout(spacing: px(6)))
            Button { single = single == nil ? 0 : single == 0 ? 1 : nil; Haptics.click() } label: {
                layout {
                    ForEach(Array(pictures.enumerated()), id: \.offset) { i, made in
                        if single == nil || single == i { Image(decorative: made, scale: 1).resizable().scaledToFit().overlay(alignment: .bottomLeading) { tag(i).padding(px(5)) } }
                    }
                }
                .frame(width: g.size.width, height: g.size.height).contentShape(.rect)
            }
            .buttonStyle(Press())
        }
        .background(Theme.black)
        .accessibilityElement(children: .ignore).accessibilityLabel(single.map { say("Picture \($0 + 1) alone") } ?? say("Two pictures, side by side")).accessibilityHint(say("Tap to see one of them large, and then the other"))
        .accessibilityAddTraits(.isButton).accessibilityAction { single = single == nil ? 0 : single == 0 ? 1 : nil }.accessibilityIdentifier("stills")
    }

    /// The letter of a camera, on its picture. In the game the pictures only have numbers.
    private func tag(_ i: Int) -> some View {
        Text(blind == nil ? letter(i) : numeral(i + 1)).font(.gear(15)).foregroundStyle(Theme.black).frame(width: px(24), height: px(24)).background(blind == nil ? colour(i) : .white, in: .rect(cornerRadius: px(4)))
    }

    private func letter(_ i: Int) -> String { i == 0 ? say("A|a camera") : say("B|a camera") }
    private func name(_ i: Int) -> String { i == 0 ? say("Camera A") : say("Camera B") }
    private func colour(_ i: Int) -> Color { i == 0 ? Theme.lamp : Theme.sky }

    private var places: some View {
        VStack(alignment: .leading, spacing: px(4)) {
            if current.scenes.count > 1 { Choices(options: current.scenes.indices.map { ($0, say("Scene \($0 + 1)")) }, selection: $scene) }
            Choices(options: angles.map { ($0, $0.name) }, selection: $angle)
        }
    }

    private var angles: [AutoCrew.Angle] { (work?.state.actors.count ?? 0) > 1 ? [.master, .closeA, .closeB, .overA, .overB] : [.master, .closeA, .insert] }

    // MARK: The desk

    private var desk: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            HStack(spacing: px(6)) {
                tab(name(0), .first, colour(0), id: "camera.a")
                tab(name(1), .second, colour(1), id: "camera.b")
                tab(say("Both|cameras"), .both, .white, id: "camera.both")
            }
            PanelScroll {
                VStack(alignment: .leading, spacing: px(12)) {
                    if packages.count == 2 { VStack(spacing: 0) { ForEach(CameraPackage.Part.allCases) { stepper($0) } }.background(.white.opacity(0.04), in: .rect(cornerRadius: px(6))) }
                    if !isWide { findings }
                }
            }
            if let word { Text(word).font(.label(14)).foregroundStyle(Theme.good).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("word") }
            Flow(spacing: px(8)) {
                ActionButton(title: room.isShallow ? say("Use \(name(hand))") : say("Shoot the film with \(name(hand))"), symbol: "video.fill") { if current.hasPlayersShots { isAsking = true } else { adopt() } }.accessibilityIdentifier("adopt")
                QuietButton(title: room.isShallow ? "Eye test" : "Guess the difference", symbol: "eye", action: play).accessibilityIdentifier("blind")
            }
        }
    }

    private func tab(_ title: String, _ what: Showing, _ colour: Color, id: String) -> some View {
        let isOn = shown == what
        return Button {
            shown = what
            if what != .both { hand = what == .first ? 0 : 1 }
            Haptics.click()
        } label: {
            Text(title).font(.label(15)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(isOn ? Theme.black : colour).frame(maxWidth: .infinity, minHeight: px(44))
                .background(isOn ? colour : Theme.key, in: .rect(cornerRadius: px(5))).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier(id)
    }

    private func stepper(_ part: CameraPackage.Part) -> some View {
        let mine = packages[hand], now = mine[part], values = CameraPackage.values(part), isDifferent = packages[0][part] != packages[1][part]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: px(4)) {
                Button { note = note == part ? nil : part; Haptics.click() } label: {
                    HStack(spacing: px(7)) {
                        Circle().fill(isDifferent ? colour(hand) : .clear).frame(width: px(6), height: px(6))
                        Text(part.name.said).font(.label(15)).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(note == part ? colour(hand) : .white).frame(maxWidth: .infinity, minHeight: px(44)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityHint(part.note.said).accessibilityIdentifier("part.\(part.rawValue)")
                arrow("chevron.backward", part, now - 1, isOn: now > 0, "Less")
                Text(values[now]).font(.label(14)).foregroundStyle(colour(hand)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.65).frame(width: px(104))
                arrow("chevron.forward", part, now + 1, isOn: now < values.count - 1, "More")
            }
            if note == part { Text(part.note.said).font(.label(13)).foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true).padding(.leading, px(13)).padding(.bottom, px(8)) }
        }
        .padding(.horizontal, px(8)).overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.08)).frame(height: 1) }
    }

    private func arrow(_ symbol: String, _ part: CameraPackage.Part, _ pick: Int, isOn: Bool, _ name: String) -> some View {
        let id: String = (name == "More" ? "more." : "less.") + part.rawValue, label: String = part.name.said + ", " + name.said
        let value: String = CameraPackage.values(part)[packages[hand][part]]
        return Button { set(part, pick) } label: { Image(systemName: symbol).font(.symbol(15, .bold)).frame(width: px(38), height: px(44)).contentShape(.rect) }
            .buttonStyle(Press()).disabled(!isOn).opacity(isOn ? 1 : 0.25).accessibilityLabel(label).accessibilityValue(value).accessibilityIdentifier(id)
    }

    private func set(_ part: CameraPackage.Part, _ pick: Int) {
        packages[hand][part] = pick
        note = part
        word = nil
        game.sound.play(.tick, gain: 0.35)
        Haptics.click()
    }

    /// What this camera would mean for the people who have to work with it.
    @ViewBuilder private var findings: some View {
        if let base, packages.count == 2 {
            VStack(alignment: .leading, spacing: px(6)) {
                Text(name(hand)).font(.label(13)).foregroundStyle(colour(hand))
                ForEach(CameraReport(packages[hand], on: base).lines, id: \.self) { line in
                    Text(line).font(.label(14)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine).accessibilityIdentifier("findings")
        }
    }

    private func adopt() {
        var new = current
        new.adopt(packages[hand])
        game.store(new)
        word = say("From now on every scene is shot with \(name(hand)).")
        game.sound.play(.stamp, gain: 0.5)
        Haptics.verdict(true)
    }

    // MARK: The scene

    private func start() {
        guard packages.isEmpty, let work else { return }
        let mine = current.package ?? CameraPackage(work.state.camera, look: current.grade.look)
        // The second one is different from the start, so that there is something to see.
        var other = mine
        other.sensor = mine.sensor == SensorFormat.largeFormat.id ? SensorFormat.super35.id : SensorFormat.largeFormat.id
        other.family = mine.family == .vintage ? .modern : .vintage
        packages = [mine, other]
        lay()
    }

    /// Puts the scene on the stage as the crew would light and frame it.
    private func lay() {
        guard let work, let manifest = try? game.content.manifest(work.state.set) else { return }
        if !angles.contains(angle) { angle = .closeA }
        stage.open(Setup(state: work.state, grade: current.grade))
        if work.needsLight { AutoCrew.light(&stage.setup.state, people: stage.people, manifest: manifest, mood: work.script.mood) }
        settle()
        base = AutoCrew.camera(angle, base: stage.setup.camera, people: stage.people, manifest: manifest)
        frame()
        show()
    }

    /// Nothing but the picture, and nobody moves the camera by hand.
    private func settle() {
        stage.hidesGear = true
        stage.allowsCamera = false
        stage.monitor = Monitor()
        stage.monitor.outsideDim = 0
    }

    private func frame() {
        guard whole.width > 0, window.width > 0 else { return }
        stage.insets = EdgeInsets(top: window.minY - whole.minY, leading: window.minX - whole.minX, bottom: whole.maxY - window.maxY, trailing: whole.maxX - window.maxX)
    }

    private func setup(_ package: CameraPackage) -> Setup? {
        guard let base else { return nil }
        var setup = stage.setup
        setup.camera = package.load(base, isLit: blind != nil)
        setup.grade = current.grade
        setup.grade.look = package.look
        return setup
    }

    private func show() {
        guard packages.count == 2, base != nil else { return }
        single = nil
        if let blind, blind.rounds.indices.contains(place) {
            pictures = develop([blind.rounds[place].first, blind.rounds[place].second])
        } else if shown == .both {
            pictures = develop(packages)
        } else if let mine = setup(packages[hand]) {
            stage.setup = mine
        }
    }

    private func develop(_ packages: [CameraPackage]) -> [CGImage] {
        packages.compactMap { setup($0) }.compactMap { stage.photograph($0, width: 960) }
    }

    // MARK: Guess the difference

    private func play() {
        guard packages.count == 2 else { return }
        blind = BlindTest(packages[0], seed: game.progress.attempts(BlindTest.record) + 1)
        (place, picked, right, score, word) = (0, nil, 0, nil, nil)
        guard let manifest = try? game.content.manifest(BlindTest.place.set) else { return }
        stage.open(Setup(state: BlindTest.stage(cast: work?.state.actors.first?.cast ?? "walter", in: manifest), grade: current.grade))
        BlindTest.prepare(&stage.setup.state, people: stage.people, manifest: manifest)
        settle()
        base = stage.setup.camera
        show()
    }

    /// Back to the player's own scene, with the camera that was in hand.
    private func endBlind() {
        blind = nil
        lay()
    }

    private func round(_ test: BlindTest) -> some View {
        ScrollViewReader { page in
            PanelScroll { answers(test) }
                // What there was to see is the best of it. Nobody should have to look for it.
                .onChange(of: picked) { if picked != nil { withAnimation(.easeOut(duration: 0.25)) { page.scrollTo("proof", anchor: .bottom) } } }
        }
        .id(place)
    }

    private func answers(_ test: BlindTest) -> some View {
        VStack(alignment: .leading, spacing: px(room.isShallow ? 9 : 14)) {
            if let score { verdict(score, of: test.rounds.count) } else {
                let round = test.rounds[place]
                Text(say("Picture \(place + 1) of \(test.rounds.count)") + "  ·  " + say("Tap the pictures to see them large.")).font(.label(13)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                Text(say("The camera team changed one thing between the two pictures. What was it?")).font(.script(17)).fixedSize(horizontal: false, vertical: true)
                ForEach(Array(round.options.enumerated()), id: \.element) { i, option in
                    let isRight = option == round.answer
                    Button { answer(option) } label: {
                        HStack(spacing: px(10)) {
                            Text(option.name.said).font(.label(17))
                            Spacer(minLength: 0)
                            if picked != nil, isRight || option == picked { Image(systemName: isRight ? "checkmark" : "xmark").font(.symbol(15, .bold)) }
                        }
                        .foregroundStyle(.white).padding(.horizontal, px(14)).frame(maxWidth: .infinity, minHeight: px(48))
                        .background(ground(option, isRight: isRight), in: .rect(cornerRadius: px(6))).contentShape(.rect)
                    }
                    .buttonStyle(Press()).disabled(picked != nil).accessibilityIdentifier("option.\(i)")
                }
                if picked != nil {
                    Text(BlindTest.proof(round.answer).said).font(.label(15)).fixedSize(horizontal: false, vertical: true)
                    ActionButton(title: place + 1 < test.rounds.count ? say("The next pictures") : say("How did I do?"), symbol: "arrow.forward", action: goOn).accessibilityIdentifier("goOn")
                    Color.clear.frame(height: 1).id("proof")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Green for the right answer, once there is one, and red for a wrong one that was given.
    private func ground(_ option: CameraPackage.Part, isRight: Bool) -> Color {
        guard picked != nil else { return Theme.key }
        if isRight { return Theme.good.opacity(0.5) }
        return option == picked ? Theme.record.opacity(0.6) : Theme.key
    }

    private func answer(_ part: CameraPackage.Part) {
        guard let blind, picked == nil else { return }
        picked = part
        let isRight = part == blind.rounds[place].answer
        if isRight { right += 1 }
        game.sound.play(isRight ? .stamp : .tick, gain: 0.5)
        Haptics.verdict(isRight)
    }

    private func goOn() {
        guard let blind, picked != nil else { return }
        if place + 1 < blind.rounds.count {
            place += 1
            picked = nil
            show()
        } else {
            let points = BlindTest.score(right: right, of: blind.rounds.count)
            game.record(BlindTest.record, score: points)
            score = points
            Haptics.verdict(points >= Scoring.pass)
        }
    }

    private func verdict(_ score: Int, of count: Int) -> some View {
        VStack(alignment: .leading, spacing: px(14)) {
            Text(say("You saw \(right) of \(count) differences.")).font(.title(26)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("verdict")
            Stars(count: Scoring.stars(score), size: 22)
            Flow(spacing: px(10)) {
                ActionButton(title: "Another round", symbol: "arrow.counterclockwise", action: play).accessibilityIdentifier("again")
                QuietButton(title: "Back to the cameras", action: endBlind).accessibilityIdentifier("leave")
            }
        }
    }

    // MARK: The tour

    private func demonstrate(_ guide: (String) async -> Void) async {
        try? await Task.sleep(for: .seconds(1.5))
        await guide("a")
        (shown, hand) = (.second, 1)
        set(.stop, 0)
        set(.look, 1)
        try? await Task.sleep(for: .seconds(1))
        await guide("b")
        shown = .both
        try? await Task.sleep(for: .seconds(1))
        await guide("both")
        adopt()
        await guide("adopted")
        play()
        for i in 0 ..< (blind?.rounds.count ?? 0) {
            guard let round = blind?.rounds[i] else { break }
            try? await Task.sleep(for: .seconds(0.8))
            answer(i == 1 ? round.options.first { $0 != round.answer } ?? round.answer : round.answer)
            await guide("blind\(i)")
            goOn()
        }
        try? await Task.sleep(for: .seconds(0.5))
        await guide("verdict")
    }
}
