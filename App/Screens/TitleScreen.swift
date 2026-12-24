import FilmScience
import QuartzCore
import simd
import StageModel
import StudioCore
import SwiftUI

/// Opens on a lit set, with the camera already moving.
struct TitleScreen: View {
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    @FocusState private var isTyping: Bool

    /// Where the camera looks: left of the desk, so the title has the dark side of the room to itself.
    private static let heart = SIMD3<Float>(-0.85, 1.25, -1.2)

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            StageView().ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(stops: [.init(color: .black.opacity(0.9), location: 0), .init(color: .black.opacity(0.62), location: 0.4), .init(color: .clear, location: 0.78)], startPoint: .bottomLeading, endPoint: .topTrailing).ignoresSafeArea().allowsHitTesting(false)
            VStack(alignment: .leading, spacing: px(18)) {
                VStack(alignment: .leading, spacing: px(4)) {
                    Text("Roll Credits").font(.title(52)).kerning(1).accessibilityAddTraits(.isHeader)
                    Text("Learn every job on a film. Earn your name at the end of it.").font(.label(18)).foregroundStyle(.white.opacity(0.85)).shadow(color: .black, radius: 5)
                }
                if game.progress.hasSeenWelcome { menu } else { welcome }
            }
            .padding(.horizontal, px(28)).padding(.bottom, px(24))
        }
        .onAppear(perform: open)
    }

    private var menu: some View {
        HStack(spacing: px(12)) {
            if let next = game.progress.next {
                ActionButton(title: game.progress.records.isEmpty ? "Start learning" : "Continue: \(next.title)", symbol: "play.fill") { game.path = [.career, .lesson(next.id)] }.accessibilityIdentifier("continue")
            }
            QuietButton(title: "The crew", symbol: "list.bullet") { game.path = [.career] }.accessibilityIdentifier("career")
            QuietButton(title: "Make a film", symbol: "film") { game.path = [.films] }.accessibilityIdentifier("films")
            MonitorButton(symbol: "info.circle", label: "Whose work this stands on") { game.path = [.notices] }.accessibilityIdentifier("notices")
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: px(10)) {
            Text("Whose name goes in the credits?").font(.label(16))
            HStack(spacing: px(12)) {
                TextField("Your name", text: $name).font(.title(20)).namesOnly().focused($isTyping).inkWhenLit(isTyping).submitLabel(.done)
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
        game.sound.ambience(set: "office", isNight: true, gain: 0.7)
    }
}
