import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Headshots on the table, a part in the hand, and an audition to settle it.
struct CastingJob: View {
    @Environment(\.room) private var room
    @Environment(Game.self) private var game
    @Environment(Stage.self) private var stage
    @Environment(Bench.self) private var bench
    var leave: (Bool) -> Void
    @State private var part = "a"
    @State private var player: FilmPlayer?
    @State private var isCalling = false
    @State private var job: Task<Void, Never>?

    private var parts: [String] { bench.film.script.parts.keys.sorted() }

    private var isTight: Bool { room.isNarrow }

    var body: some View {
        if let player { audition(player) } else { table }
    }

    private var table: some View {
        VStack(alignment: .leading, spacing: px(12)) {
            JobBar(title: "Casting", picksScene: false, leave: leave) { if room.isShallow { tongues.frame(maxWidth: px(230)) } }.remoteRegion()
            let layout = isTight ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(12))) : AnyLayout(HStackLayout(alignment: .top, spacing: px(18)))
            layout {
                // On a phone that lies on its side a long note does not push the line along the top out of the picture.
                Group { if room.isShallow { ScrollView { sides }.scrollBounceBehavior(.basedOnSize) } else { sides } }
                    .frame(maxWidth: isTight ? .infinity : px(270)).remoteRegion(fills: false)
                ScrollViewReader { table in
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: px(132)), spacing: px(10), alignment: .top)], spacing: px(10)) {
                            ForEach(CastMember.all) { member in
                                Headshot(member: member, playing: bench.film.cast.filter { $0.value == member.id }.keys.sorted().map(bench.film.script.character), isPicked: bench.film.cast[part] == member.id) { choose(member) }
                            }
                        }
                        .padding(px(4))
                    }
                    .onAppear { table.scrollTo(bench.film.cast[part]) }
                    .onChange(of: part) { withAnimation { table.scrollTo(bench.film.cast[part]) } }
                }
            }
        }
        .padding(.horizontal, px(14)).padding(.top, px(8))
        .background(Theme.slate.ignoresSafeArea())
        .overlay { if isCalling { Working(text: say("\(CastMember.named(bench.film.cast[part] ?? "").name) reads the scene")) } }
        .disabled(isCalling)
        .onDisappear { job?.cancel() }
    }

    /// The part on script paper, with whoever has it now.
    private var sides: some View {
        let member = CastMember.named(bench.film.cast[part] ?? "")
        return VStack(alignment: .leading, spacing: px(10)) {
            Choices(options: parts.map { ($0, bench.film.script.character($0)) }, selection: $part)
            Paper(colour: Theme.paper(.story)) {
                VStack(alignment: .leading, spacing: px(8)) {
                    Text((bench.film.script.parts[part] ?? "").said).font(.script(16, bold: true))
                    Text(firstLine).font(.script(14)).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(member.name.said).font(.label(19)).foregroundStyle(.white)
            Text(member.note.said).font(.label(14)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            ActionButton(title: "Audition", symbol: "play.fill", action: call).accessibilityIdentifier("audition")
            if bench.film.script.source?.isSilent == true {
                Choices(options: [(false, "Silent, with cards"), (true, "With voices")], selection: Binding(get: { !bench.film.isSilent }, set: { bench.film.hear($0) })).accessibilityIdentifier("silent")
            }
            if !room.isShallow, bench.film.tongue != nil, !bench.film.isSilent {
                VStack(alignment: .leading, spacing: 0) {
                    Text(say("What do they speak?")).font(.label(14)).foregroundStyle(Theme.dim)
                    tongues
                }
            }
        }
    }

    /// English or Persian, for a film whose cast can do both.
    @ViewBuilder private var tongues: some View {
        if let tongue = bench.film.tongue {
            Choices(options: Language.allCases.map { ($0, $0 == .persian ? "Persian" : "English") }, selection: Binding(get: { tongue }, set: { bench.film.speak($0) }))
                .accessibilityLabel(say("What do they speak?"))
        }
    }

    private var firstLine: String {
        for scene in bench.film.script.scenes { for beat in scene.beats where scene.character(beat.part) == part { if case let .line(text) = beat.kind { return quoted(text.said) } } }
        return ""
    }

    private func choose(_ member: CastMember) {
        guard bench.film.cast[part] != member.id else { call(); return }
        // Nobody can play both sides of a scene, so the two swap.
        if let other = bench.film.cast.first(where: { $0.value == member.id })?.key, let now = bench.film.cast[part] { bench.film.recast(other, as: now) }
        bench.film.recast(part, as: member.id)
        Haptics.click()
    }

    /// Plays the part's first lines in close-up, on the real set and in the light of the scene.
    private func call() {
        // The first scene in which they have something to say.
        let scenes = bench.film.script.scenes
        func speaks(_ page: ScriptScene) -> Bool { page.beats.contains { if case .line = $0.kind { page.character($0.part) == part } else { false } } }
        guard let index = scenes.firstIndex(where: speaks) ?? scenes.firstIndex(where: { $0.people.contains(part) }), let part = scenes[index].marks.keys.first(where: { scenes[index].character($0) == part }) else { return }
        isCalling = true
        job = Task {
            defer { isCalling = false }
            do {
                var film = bench.film
                film.scenes[index].performance = try await game.company.rehearse(film.scenes[index])
                await game.whenPresent()
                let call = try game.company.call(film.scenes[index])
                call.light(&film.scenes[index], meter: stage.meter)
                let lines = film.scenes[index].performance?.lines.filter { $0.actor == part } ?? []
                guard let first = lines.first else { return }
                let end = (lines.count > 1 ? lines[1] : first).line, manifest = call.manifest
                let watch = FilmPlayer(game: game, film: film, only: index), angle: AutoCrew.Angle = part == "a" ? .closeA : .closeB
                watch.hand = { [stage, weak watch] t, people in
                    if t > end.time + end.duration + 0.6 { Task { @MainActor in watch?.onEnd?() } }
                    return AutoCrew.camera(angle, base: stage.setup.camera, people: people, manifest: manifest)
                }
                watch.onEnd = { stop() }
                await watch.prepare(hasMusic: false)
                guard !Task.isCancelled else { return }
                player = watch
                watch.play(from: max(0, first.line.time - 0.5))
            } catch { game.problem = say("The audition stopped. \(error.localizedDescription)") }
        }
    }

    private func stop() {
        player?.stop()
        player = nil
    }

    private func audition(_: FilmPlayer) -> some View {
        SetScreen { _ in EmptyView() } top: {
            HStack {
                MonitorButton(symbol: "xmark", label: "End the audition", action: stop).accessibilityIdentifier("endAudition")
                Text(CastMember.named(bench.film.cast[part] ?? "").name.said).font(.label(17)).monitorPanel(9)
                Spacer()
            }
        } leading: { EmptyView() } trailing: { EmptyView() } bottom: { EmptyView() }
    }
}

/// A photograph with a name under it.
private struct Headshot: View {
    @Environment(Game.self) private var game
    var member: CastMember
    var playing: [String]
    var isPicked: Bool
    var pick: () -> Void
    @State private var picture: CGImage?

    var body: some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: px(4)) {
                ZStack {
                    Color.black
                    if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill() } else { ProgressView().tint(.white) }
                }
                .frame(minWidth: 0, maxWidth: .infinity).aspectRatio(1.1, contentMode: .fit).clipped()
                VStack(alignment: .leading, spacing: px(1)) {
                    Text(member.name.said).font(.label(15)).foregroundStyle(Theme.ink).lineLimit(1)
                    Text(say("Plays \(member.playingAge.lowerBound) to \(member.playingAge.upperBound)")).font(.script(11)).foregroundStyle(Theme.ink.opacity(0.7))
                    Text(playing.first ?? " ").font(.label(13)).foregroundStyle(Theme.record)
                }
                .padding(.horizontal, px(8)).padding(.bottom, px(6))
            }
            .background(Color(white: 0.96)).clipShape(.rect(cornerRadius: px(3)))
            .overlay(RoundedRectangle(cornerRadius: px(3)).stroke(isPicked ? Theme.lamp : .clear, lineWidth: px(3)))
        }
        .buttonStyle(Press())
        .task {
            // One after another, so the table fills while it is being looked at.
            try? await Task.sleep(for: .milliseconds(40))
            picture = game.headshot(member)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(say("\(member.name), plays \(member.playingAge.lowerBound) to \(member.playingAge.upperBound). \(member.note)")).accessibilityValue(playing.joined(separator: say(", ")))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier("cast.\(member.id)")
    }
}

extension Game {
    /// A portrait from the studio, taken once.
    func headshot(_ member: CastMember) -> CGImage? {
        if let ready = headshots[member.id] { return ready }
        guard let manifest = try? content.manifest("stage") else { return nil }
        var camera = CameraState(focalLength: 85, whiteBalance: 5000, aspect: .academy)
        camera.exposure = ExposureSettings(tStop: 2.8, exposureIndex: 400)
        let state = StageState(set: "stage", camera: camera, actors: [ActorState(id: "a", cast: member.id, position: SIMD3(0, 0, 0), facing: 0)], struck: ["green screen"])
        let made = stage.photograph(Setup(state: state), frame: { setup, people in
            AutoCrew.light(&setup.state, people: people, manifest: manifest, mood: .day)
            guard let face = people["a"] else { return }
            Operator.frame(&setup.state.camera, on: face, heads: 2.6, angle: 14, raise: 0.02, eyes: SIMD2(0.5, 0.42))
        }, width: 360)
        headshots[member.id] = made
        return made
    }
}
