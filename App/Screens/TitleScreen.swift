import FilmScience
import QuartzCore
import simd
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Opens on a lit set, with the camera already moving.
struct TitleScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.room) private var room
    @State private var name = ""
    @FocusState private var isTyping: Bool

    /// Where the camera looks: left of the desk, so the title has the dark side of the room to itself.
    private static let heart = SIMD3<Float>(-0.85, 1.25, -1.2)

    /// The words stand on the side where reading begins, and the picture makes room for them there.
    private var isMirrored: Bool { game.language.isRightToLeft }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            StageView().ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(stops: [.init(color: .black.opacity(0.9), location: 0), .init(color: .black.opacity(0.62), location: 0.4), .init(color: .clear, location: 0.78)], startPoint: isMirrored ? .bottomTrailing : .bottomLeading, endPoint: isMirrored ? .topLeading : .topTrailing).keepsItsSides().ignoresSafeArea().allowsHitTesting(false)
            VStack(alignment: .leading, spacing: px(18)) {
                VStack(alignment: .leading, spacing: px(4)) {
                    Text(say("Roll Credits")).font(.title(52)).kerning(Typeface.tracking(1)).accessibilityAddTraits(.isHeader)
                    Text(say("Learn every job on a film. Earn your name at the end of it.")).font(.label(18)).foregroundStyle(.white.opacity(0.85)).shadow(color: .black, radius: 5)
                }
                if game.progress.hasSeenWelcome { menu } else { welcome }
            }
            .padding(.horizontal, px(28)).padding(.bottom, px(24))
            LanguagePicker().padding(px(14)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .onAppear(perform: open)
        .onChange(of: game.path.isEmpty) { if !game.path.isEmpty { game.sound.theme(isOn: false) } }
    }

    private var menu: some View {
        VStack(alignment: .leading, spacing: px(8)) {
            // A phone on its side has width and no height.
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: px(430)), spacing: px(8)), count: room.isShallow && room.width > px(620) ? 2 : 1), alignment: .leading, spacing: px(8)) { ways }
            Flow(spacing: px(10)) {
                QuietButton(title: "The whole crew", symbol: "list.bullet") { game.path = [.career] }.accessibilityIdentifier("career")
                QuietButton(title: "The rental house", symbol: "camera.fill") { game.path = [.house] }.accessibilityIdentifier("house")
                QuietButton(title: "The dubbing room", symbol: "waveform") { game.path = [.voices] }.accessibilityIdentifier("voices")
                MonitorButton(symbol: game.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: game.isMuted ? "Music on" : "Music off") { game.isMuted.toggle(); game.sound.theme(isOn: !game.isMuted) }.accessibilityIdentifier("music")
                MonitorButton(symbol: "info.circle", label: "Whose work this stands on") { game.path = [.notices] }.accessibilityIdentifier("notices")
            }
            .padding(.top, px(2))
        }
    }

    @ViewBuilder private var ways: some View {
        let work = game.progress.nextOnSet, story = Story.all.first { $0.scenes.contains(work.scene) }
        Way(symbol: "figure.walk", kind: say("On set|the walkable set"), title: game.progress.knowsTheSet ? work.task.title.said : say("Walk in and look round"), detail: story?.title.said ?? "", isFirst: true) { game.path = [.sets, .floor(work.scene.id)] }.accessibilityIdentifier("onSet")
        if let next = game.progress.next {
            Way(symbol: "play.fill", kind: say("Learn"), title: next.title.said, detail: Role.named(next.role).title.said) { game.path = [.career, .lesson(next.id)] }.accessibilityIdentifier("continue")
        }
        let day = game.progress.nextShift
        Way(symbol: "sun.horizon.fill", kind: say("A day on the job"), title: day.title.said, detail: Role.named(day.role).title.said) { game.path = [.career, .role(day.role), .shift(day.role)] }.accessibilityIdentifier("shift")
        // Straight back to the film on the desk, if there is one.
        let film = game.films.first { $0.premiere == nil }
        Way(symbol: "film", kind: say("Make a film"), title: film?.title.said ?? say("Pick a script or write one"), detail: film.map { say("\($0.done.count) of \(FilmProject.Job.allCases.count) jobs yours") } ?? say("Five to choose from")) { game.path = film.map { [.films, .film($0.id)] } ?? [.films] }.accessibilityIdentifier("films")
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            Text(say("Whose name goes in the credits?")).font(.label(16))
            HStack(spacing: px(12)) {
                TextField(say("Your name"), text: $name).font(.title(20)).namesOnly().fieldInABox().focused($isTyping).inkWhenLit(isTyping).submitLabel(.done)
                    .padding(.horizontal, px(Device.canPoint ? 14 : 0)).frame(width: px(260), height: px(46)).background(.black.opacity(0.5), in: .rect(cornerRadius: px(5)))
                    // A television draws its own field.
                    .overlay(RoundedRectangle(cornerRadius: px(5)).stroke(.white.opacity(Device.canPoint ? 0.4 : 0))).onSubmit(begin).accessibilityIdentifier("name")
                ActionButton(title: "Begin", action: begin).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty).opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1).accessibilityIdentifier("begin")
            }
        }
    }

    private func begin() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isTyping = false
        game.setName(name)
        if let first = Curriculum.path.first { game.path = [.career, .lesson(first.id)] }
    }

    private func open() {
        let script = ScriptScene.named("reel1")
        guard let manifest = try? game.content.manifest(script.set) else { return }
        var state = StageState(set: script.set, camera: AutoCrew.stock(for: script), actors: script.actors(cast: ScriptScene.defaultCast[script.id]!, manifest: manifest), atmosphere: script.atmosphere())
        state.camera.focalLength = 32
        state.camera.position = SIMD3(-1.35, 1.35, 3.6)
        state.camera.aim(at: Self.heart)
        state.camera.focusDistance = 5
        stage.open(Setup(state: state, grade: Grade(look: "ember", lookStrength: 1)))
        AutoCrew.light(&stage.setup.state, people: stage.people, manifest: manifest, mood: .night)
        stage.hidesGear = true
        stage.allowsCamera = false
        // Fill the screen: this is a window on the set, not a film frame.
        stage.setup.camera.aspect = .wide
        stage.insets = EdgeInsets(top: -60, leading: -60, bottom: -60, trailing: -60)
        let from = stage.setup.camera, still = reduceMotion
        let started = CACurrentMediaTime()
        stage.pilot = { _, _ in
            var c = from
            let t = still ? 0 : Float(sin((CACurrentMediaTime() - started) / 14))
            c.position += SIMD3(t * 0.55, 0, -abs(t) * 0.35)
            c.aim(at: Self.heart)
            return (c, false)
        }
        // Whoever comes in by another door, like a shortcut, has the title only behind them.
        guard game.path.isEmpty else { return }
        game.sound.ambience(set: "office", isNight: true, gain: 0.5)
        if !game.isMuted, game.guide == nil { game.sound.theme(isOn: true) }
    }
}

/// One of the ways into the studio: what kind of thing it is, what comes next there, and whose job it is.
private struct Way: View {
    var symbol: String
    var kind: String
    var title: String
    var detail: String
    var isFirst = false
    var action: () -> Void

    var body: some View {
        Button { action(); Haptics.click() } label: {
            HStack(spacing: px(13)) {
                Image(systemName: symbol).font(.symbol(17, .semibold)).frame(width: px(26))
                VStack(alignment: .leading, spacing: 0) {
                    Text(kind).font(.label(12)).opacity(0.72)
                    Text(title).font(.label(18)).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: px(10))
                Text(detail).font(.label(13)).opacity(0.72).lineLimit(1)
            }
            .foregroundStyle(isFirst ? Theme.black : .white).padding(.horizontal, px(15)).frame(height: px(52)).frame(maxWidth: px(430))
            .background(isFirst ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.key), in: .rect(cornerRadius: px(7)))
            .overlay(RoundedRectangle(cornerRadius: px(7)).stroke(isFirst ? .clear : Theme.line)).contentShape(.rect)
        }
        .buttonStyle(Press()).accessibilityElement(children: .combine)
    }
}

/// Both languages by their own names, so whoever cannot read this screen finds the way out of it.
struct LanguagePicker: View {
    @Environment(Game.self) private var game

    var body: some View {
        HStack(spacing: px(3)) {
            ForEach(Language.allCases, id: \.self) { language in
                let isOn = game.language == language
                Button { withAnimation(.easeInOut(duration: 0.25)) { game.speak(language) }; Haptics.click() } label: {
                    Text(language.name).font(.label(15)).lineLimit(1).fixedSize().foregroundStyle(isOn ? Theme.black : .white).padding(.horizontal, px(13)).frame(height: px(34))
                        .background(isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.clear), in: .rect(cornerRadius: px(4))).frame(minHeight: px(44)).contentShape(.rect)
                }
                .buttonStyle(Press()).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("language.\(language.rawValue)")
            }
        }
        .keepsItsSides()
        .padding(.horizontal, px(5)).background(Theme.key, in: .rect(cornerRadius: px(7))).comesLast()
        .accessibilityElement(children: .contain).accessibilityLabel(say("Language"))
    }
}
