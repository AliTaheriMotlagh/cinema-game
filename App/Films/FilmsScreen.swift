import FilmScience
import StageModel
import StudioCore
import SwiftUI
import Wording

/// Scripts waiting for a crew, and the films already in the works.
struct FilmsScreen: View {
    @Environment(Game.self) private var game

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: px(22)) {
                    Text(say("Make a film")).font(.title(34)).padding(.leading, px(58)).accessibilityAddTraits(.isHeader)
                    if !game.films.isEmpty {
                        Text(say("In the works")).font(.label(16)).foregroundStyle(Theme.dim)
                        ScrollView(.horizontal) {
                            LazyHStack(spacing: px(14)) {
                                ForEach(game.films) { film in
                                    Button { game.path.append(.film(film.id)) } label: { FilmCard(film: film) }.buttonStyle(Press()).accessibilityIdentifier("film.\(film.story)")
                                }
                            }
                        }
                        .scrollIndicators(.never).scrollClipDisabled()
                    }
                    Button { beginOwn() } label: { OwnCover() }.buttonStyle(Press()).accessibilityIdentifier("ownFilm")
                    VStack(alignment: .leading, spacing: px(3)) {
                        Text(say("Or take a script that is ready")).font(.title(24)).accessibilityAddTraits(.isHeader)
                        Text(say("Each of them does what a famous scene has done, with people and words of its own.")).font(.label(15)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    }
                    scripts("After Iranian films", Story.all.filter { $0.homage?.film.isIranian == true })
                    scripts("After films of the world", Story.all.filter { $0.homage?.film.isIranian != true })
                }
                .padding(.horizontal, px(20)).padding(.top, px(20)).padding(.bottom, px(40))
            }
            BackButton().inCorner()
        }
        .background(Theme.black)
        .onAppear { game.sound.ambience(set: nil) }
    }

    @ViewBuilder private func scripts(_ title: String, _ stories: [Story]) -> some View {
        Text(title.said).font(.label(17)).foregroundStyle(Theme.lamp).padding(.bottom, -px(10)).accessibilityAddTraits(.isHeader)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: px(230)), spacing: px(14), alignment: .top)], spacing: px(14)) {
            ForEach(stories) { story in
                Button { begin(story) } label: { ScriptCover(story: story) }.buttonStyle(Press()).accessibilityIdentifier("story.\(story.id)")
            }
        }
        .remoteRegion()
    }

    private func begin(_ story: Story) { game.path.append(.film(game.begin(story).id)) }

    /// An empty page. The film's own board is right behind it.
    private func beginOwn() {
        let film = game.newFilm(.blank(title: say("My film")))
        game.path = [.films, .film(film.id), .script(film.id)]
    }
}

/// The way in for somebody with a film in their head.
private struct OwnCover: View {
    @Environment(\.room) private var room

    var body: some View {
        let layout = room.isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: px(12))) : AnyLayout(HStackLayout(spacing: px(20)))
        layout {
            Image(systemName: "pencil.and.outline").font(.symbol(34)).foregroundStyle(Theme.lamp).frame(width: px(56))
            VStack(alignment: .leading, spacing: px(4)) {
                Text(say("Your own film")).font(.title(24))
                Text(say("Write your scenes, build your real locations to their measures, light and shoot them here, and watch the film. Then take the plan to the real set: storyboard, light, power, days and money.")).font(.script(14)).foregroundStyle(.white.opacity(0.75)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.forward").font(.symbol(18, .semibold)).foregroundStyle(Theme.lamp)
        }
        .multilineTextAlignment(.leading).foregroundStyle(.white).padding(px(room.isShallow ? 12 : 18)).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.slate, in: .rect(cornerRadius: px(5))).overlay(RoundedRectangle(cornerRadius: px(5)).stroke(Theme.lamp.opacity(0.7), lineWidth: px(1.5))).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

/// A script: a picture from its film with the title on it, what it is about, and the famous film that it has learnt from.
private struct ScriptCover: View {
    @Environment(\.room) private var room
    var story: Story

    private var names: String { story.parts.keys.sorted().map(story.character).joined(separator: say(" and ")) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Beside a card with more words a card is offered less height, and the picture would shrink away from its edge.
            StoryPicture(id: story.id, scene: story.scenes[0].id).fixedSize(horizontal: false, vertical: true)
                .overlay { LinearGradient(colors: [.black.opacity(0.35), .clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom) }
                .overlay(alignment: .topLeading) { Text(story.genre.said).font(.label(12.5)).foregroundStyle(.white.opacity(0.9)).padding(px(10)) }
                .overlay(alignment: .bottomLeading) { Text(story.title.said).font(.title(21)).foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7).padding(px(11)) }
            VStack(alignment: .leading, spacing: px(6)) {
                Text(story.logline.said).font(.script(13.5)).fixedSize(horizontal: false, vertical: true)
                if !room.isShallow { Text(story.scenes.count == 1 ? say("1 scene. \(names).") : say("\(story.scenes.count) scenes. \(names).")).font(.script(12)).opacity(0.7) }
                Spacer(minLength: 0)
                if let film = story.homage?.film { Text(say("After “\(film.title)”, \(film.year)")).font(.label(13)).opacity(0.8).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(px(12)).frame(maxWidth: .infinity, minHeight: px(room.isShallow ? 96 : 138), alignment: .topLeading)
        }
        .multilineTextAlignment(.leading).foregroundStyle(Theme.ink).background(Theme.paper(.story)).clipShape(.rect(cornerRadius: px(5))).contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// One frame of a film as the company makes it. All of them travel with the game.
struct StoryPicture: View {
    var id: String
    /// The set at work, for a film that has no frame yet.
    var scene: String
    @State private var picture: CGImage?

    var body: some View {
        Color.clear.aspectRatio(16 / 9, contentMode: .fit)
            .overlay { if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill().transition(.opacity) } }
            .background(Color(white: 0.055)).clipped()
            .task(id: id) {
                var new = await Self.album.photo(id)
                if new == nil { new = await ScenePhoto.album.photo(scene) }
                withAnimation(.easeOut(duration: 0.18)) { picture = new }
            }
    }

    private static let album = PhotoAlbum("stories")
}

private struct FilmCard: View {
    @Environment(Game.self) private var game
    @Environment(\.room) private var room
    var film: FilmProject

    var body: some View {
        // Low, so that the ways to a new film are in sight below the old ones.
        let wide = px(room.isShallow ? 52 : 72)
        HStack(spacing: px(12)) {
            Poster(film: film).frame(width: wide, height: wide * 1.5)
            VStack(alignment: .leading, spacing: px(4)) {
                Text(film.title.said).font(.label(17)).lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let report = film.premiere { Stars(count: min(3, (report.stars + 1) / 2)) } else { Text(say("\(film.done.count) of \(FilmProject.Job.allCases.count) jobs yours")).font(.label(13)).foregroundStyle(Theme.dim).lineLimit(1) }
            }
            .frame(width: px(150), alignment: .leading)
        }
        .foregroundStyle(.white).padding(px(9)).background(Theme.slate, in: .rect(cornerRadius: px(6))).contentShape(.rect).accessibilityElement(children: .combine)
    }
}

/// One frame of the film with its title set like a one-sheet.
struct Poster: View {
    @Environment(Game.self) private var game
    var film: FilmProject
    @State private var picture: CGImage?

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                Color.black
                if let picture { Image(decorative: picture, scale: 1).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped() }
                LinearGradient(colors: [.black.opacity(0.92), .black.opacity(0)], startPoint: .bottom, endPoint: .center)
                VStack(spacing: g.size.height * 0.018) {
                    Text(film.title.said.uppercased()).font(.card(.title, g.size.width * 0.115)).tracking(Typeface.tracking(g.size.width * 0.012)).multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(3)
                    Text(film.cast.keys.sorted().compactMap { film.cast[$0].map { CastMember.named($0).name.said.uppercased() } }.joined(separator: "   ")).font(.card(.gear, g.size.width * 0.075)).foregroundStyle(.white.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.5)
                    if let line = film.premiere?.reviews.max(by: { $0.stars < $1.stars }) { Text(String(repeating: "★", count: line.stars) + "  " + line.paper.said).font(.card(.gear, g.size.width * 0.07)).foregroundStyle(Theme.lamp).lineLimit(1).minimumScaleFactor(0.5) }
                }
                .foregroundStyle(.white).padding(g.size.width * 0.07)
            }
        }
        .clipShape(.rect(cornerRadius: px(3))).overlay(RoundedRectangle(cornerRadius: px(3)).stroke(Theme.line))
        .task(id: key) { await develop() }
        .accessibilityElement().accessibilityLabel(say("Poster for \(film.title)"))
    }

    private var key: String { "\(film.id)\(film.grade.hashValue)" + (film.isShot ? "\(film.posterMoment)" : "test\(film.cast.hashValue)") }

    private func develop() async {
        if let ready = game.posters[key] { picture = ready; return }
        try? await Task.sleep(for: .milliseconds(120))
        await game.whenPresent()
        guard !Task.isCancelled, let made = film.isShot ? game.frame(of: film, at: film.posterMoment, width: 1600, cut: 2.0 / 3) : game.cameraTest(for: film, width: 1600, cut: 2.0 / 3) else { return }
        game.posters = [key: made].merging(game.posters) { a, _ in a }
        picture = made
    }
}

extension Game {
    /// A test shot of the lead on the first set, for a film nobody has filmed yet.
    func cameraTest(for film: FilmProject, width: Int, cut shape: Double? = nil) -> CGImage? {
        guard let work = film.scenes.first, let manifest = try? content.manifest(work.state.set) else { return nil }
        let mood = work.script.mood
        return stage.photograph(Setup(state: work.state, grade: film.grade), frame: { setup, people in
            AutoCrew.light(&setup.state, people: people, manifest: manifest, mood: mood)
            setup.camera = AutoCrew.camera(.closeA, base: setup.camera, people: people, manifest: manifest)
        }, width: width, cut: shape)
    }

    /// One finished frame, or nil where the film has no picture.
    func frame(of film: FilmProject, at time: Double, width: Int, cut shape: Double? = nil) -> CGImage? {
        guard case let .scene(index, t, shotID, _) = film.moment(at: time), let shot = film.scenes[index].shot(shotID) else { return nil }
        return still(film.scenes[index], shot: shot, at: t, grade: film.grade, width: width, cut: shape)
    }

    /// A shot of a scene at a scene time.
    func still(_ work: SceneWork, shot: Shot, at time: Double, grade: Grade, width: Int, samples: Int = 1, cut shape: Double? = nil) -> CGImage? {
        var setup = Setup(state: work.state, grade: grade)
        setup.camera = shot.take.camera(at: time)
        return stage.photograph(setup, performance: work.performance, time: time, width: width, samples: samples, cut: shape)
    }
}
