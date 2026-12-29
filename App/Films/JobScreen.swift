import Observation
import StudioCore
import SwiftUI
import Wording

/// Work on one job of a film. Whatever changes here is the player's, and is kept when they leave.
struct JobScreen: View {
    @Environment(Game.self) private var game
    var job: FilmProject.Job
    @State private var bench: Bench
    @State private var crew = CrewRoom()
    @State private var isReady = false

    init(film: FilmProject, job: FilmProject.Job) {
        self.job = job
        _bench = State(initialValue: Bench(film: film))
    }

    var body: some View {
        ZStack {
            Theme.black.ignoresSafeArea()
            if isReady {
                work.environment(bench)
            } else {
                VStack(spacing: px(18)) {
                    Text(job.title.said).font(.title(30)).accessibilityAddTraits(.isHeader)
                    Text(job.brief.said).font(.script(16)).foregroundStyle(Theme.dim).multilineTextAlignment(.center)
                    Working(text: crew.note.isEmpty ? say("Opening the set") : crew.note, share: crew.share)
                }
                .padding(px(24)).frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topLeading) { BackButton(symbol: "xmark").inCorner() }
            }
        }
        .task { await prepare() }
        .keepsWork {
            guard isReady else { return }
            bench.collect?()
            game.sceneAtHand = bench.scene
            guard bench.hasChanged else { return }
            var film = bench.film
            film.finish(job)
            game.store(film)
        }
        .onDisappear { game.sound.silence(); game.stage.pilot = nil; game.stage.clock = nil }
    }

    @ViewBuilder private var work: some View {
        switch job {
        case .casting: CastingJob(leave: leave)
        case .design: DesignJob(leave: leave)
        case .direction: DirectionJob(leave: leave)
        case .lighting: LightingJob(leave: leave)
        case .camera: CameraJob(leave: leave)
        case .editing: EditingJob(leave: leave)
        case .sound: SoundJob(leave: leave)
        case .music: MusicJob(leave: leave)
        case .colour: ColourJob(leave: leave)
        case .release: ReleaseJob(leave: leave)
        }
    }

    /// What has to exist before this job can start.
    private var need: CrewRoom.Need? {
        switch job {
        case .casting, .design, .direction: nil
        case .lighting, .camera: .light
        case .editing, .sound, .music, .colour, .release: .shots
        }
    }

    private func prepare() async {
        guard !isReady else { return }
        if bench.film.scenes.indices.contains(game.sceneInHand) { bench.scene = game.sceneInHand }
        game.sceneInHand = 0
        if let need {
            do {
                let film = try await crew.prepare(bench.film, for: need, game: game)
                bench.start(with: film)
                // The crew's work is kept, so nobody waits for it twice.
                game.store(film)
            } catch is CancellationError { return } catch {
                game.problem = say("The set could not be prepared. \(error.localizedDescription)")
                if !game.path.isEmpty { game.path.removeLast() }
                return
            }
        }
        withAnimation(.easeOut(duration: 0.25)) { isReady = true }
    }

    /// Keeps the work. The job counts as the player's once something changed, or when they say it is finished.
    private func leave(isFinished: Bool) {
        var film = bench.film
        if isFinished || bench.hasChanged { film.finish(job); game.store(film); Haptics.success() }
        if !game.path.isEmpty { game.path.removeLast() }
    }
}

/// The film as it lies on the bench while somebody works on it.
@Observable
final class Bench {
    var film: FilmProject
    var scene = 0
    @ObservationIgnored private var before: FilmProject
    /// Brings in what a job keeps on the set while somebody works there.
    @ObservationIgnored var collect: (() -> Void)?

    init(film: FilmProject) {
        self.film = film
        before = film
    }

    var hasChanged: Bool { film != before }
    var work: SceneWork {
        get { film.scenes[scene] }
        set { film.scenes[scene] = newValue }
    }

    /// Everybody in this scene, by the name they have in the story.
    var names: [String: String] { film.names(in: work) }

    func start(with film: FilmProject) {
        self.film = film
        before = film
    }
}

/// The line along the top of every job: leave, which scene, and finished.
struct JobBar<Middle: View>: View {
    @Environment(Bench.self) private var bench
    var title: String
    var picksScene = true
    var leave: (Bool) -> Void
    @ViewBuilder var middle: Middle

    var body: some View {
        @Bindable var bench = bench
        HStack(spacing: px(8)) {
            MonitorButton(symbol: "xmark", label: say("Leave \(title)")) { leave(false) }.accessibilityIdentifier("back").comesLast()
            Text(title.said).font(.label(17)).lineLimit(1).padding(.horizontal, px(10)).frame(minHeight: px(36)).background(.black.opacity(0.45), in: .rect(cornerRadius: px(5))).accessibilityAddTraits(.isHeader)
            if picksScene, bench.film.scenes.count > 1 {
                Choices(options: bench.film.scenes.indices.map { ($0, bench.film.scenes.count > 2 ? numeral($0 + 1) : say("Scene \($0 + 1)")) }, selection: $bench.scene).frame(maxWidth: px(210)).accessibilityIdentifier("scenes")
            }
            middle
            Spacer(minLength: 0)
            ActionButton(title: "Done", symbol: "checkmark") { leave(true) }.accessibilityIdentifier("jobDone")
        }
    }
}

extension JobBar where Middle == EmptyView {
    init(title: String, picksScene: Bool = true, leave: @escaping (Bool) -> Void) {
        self.init(title: title, picksScene: picksScene, leave: leave) { EmptyView() }
    }
}
