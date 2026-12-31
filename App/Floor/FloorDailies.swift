import StageModel
import StudioCore
import SwiftUI
import Wording

/// The scene on the director's monitor, with everything in it that the player has done: their part, their picture, or their
/// whole direction.
struct FloorDailies: View {
    @Environment(Game.self) private var game
    var host: FloorHost
    @State private var player: FilmPlayer?
    @State private var film: FilmProject?
    @State private var isOver = false

    var body: some View {
        ZStack {
            if let player, let film {
                Subtitles(lines: player.isPlaying ? subtitle(film, at: player.time) : [])
                VStack {
                    Spacer()
                    HStack(spacing: px(10)) {
                        QuietButton(title: "Back to the set", symbol: "arrow.uturn.backward") { host.closeRequest() }.accessibilityIdentifier("backToSet")
                        if isOver { QuietButton(title: "Once more", symbol: "play.fill") { isOver = false; player.play(from: 0) }.accessibilityIdentifier("again") }
                    }
                }
                .padding(px(18))
            } else {
                Theme.black.ignoresSafeArea()
                Working(text: "The take is cut together")
            }
        }
        .reads()
        .task { await prepare() }
        .onDisappear { player?.stop() }
    }

    private func subtitle(_ film: FilmProject, at time: Double) -> [String] {
        guard film.scenes.indices.contains(host.index), let line = film.scenes[host.index].performance?.lines.last(where: { $0.line.time <= time })?.line, time < line.time + line.duration + 0.4 else { return [] }
        return [film.scenes[host.index].spoken(line.text)]
    }

    private func prepare() async {
        guard let footage = host.footage, let done = await game.finished(footage, of: host) else { host.closeRequest(); return }
        let new = FilmPlayer(game: game, film: done, only: host.index)
        new.onEnd = { isOver = true }
        await new.prepare(hasMusic: true)
        guard !Task.isCancelled else { return }
        (film, player) = (done, new)
        game.stage.insets = EdgeInsets()
        new.play(from: 0)
        game.stage.monitor.outsideDim = 0
        if let guide = game.guide {
            try? await Task.sleep(for: .seconds(5))
            await guide("dailies")
            host.hasScreened = true
        }
    }
}

private struct Subtitles: View {
    var lines: [String]

    var body: some View {
        VStack(spacing: px(3)) { ForEach(lines, id: \.self) { Text($0) } }
            .font(.label(20)).multilineTextAlignment(.center).shadow(color: .black, radius: 2).shadow(color: .black.opacity(0.8), radius: 6)
            .frame(maxWidth: px(720), maxHeight: .infinity, alignment: .bottom).padding(.bottom, px(76)).padding(.horizontal, px(30)).allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension FloorHost {
    /// What can be watched right now: the last take, or what is left of the whole job.
    var footage: FloorPrint? { day?.footage ?? day?.kept }
}

extension Game {
    /// A take with everything that a film needs round it: angles, cuts, and light that has been measured. In a film the
    /// company adds the pictures that somebody with one camera on the shoulder could not make.
    func finished(_ footage: FloorPrint, of host: FloorHost, isForFilm: Bool = false) async -> FilmProject? {
        guard var film = host.film, let base = host.day?.film, film.scenes.indices.contains(host.index) else { return nil }
        do {
            let call = try company.call(footage.take.work(from: base))
            var work = await Task.detached(priority: .userInitiated) { call.assemble(footage, into: base, isForFilm: isForFilm) }.value
            await whenPresent()
            call.measure(&work, meter: stage.meter)
            film.insert(work, at: host.index, from: footage)
            return film
        } catch {
            problem = error.localizedDescription
            return nil
        }
    }

    /// The scene goes into the film on the desk that is made from the same script, or into a new one.
    func putIntoFilm(_ footage: FloorPrint, of host: FloorHost) async -> UUID? {
        guard let done = await finished(footage, of: host, isForFilm: true) else { return nil }
        var film = films.first { $0.own == nil && $0.story == host.story.id && $0.premiere == nil && $0.tongue == done.tongue } ?? FilmProject(story: host.story) { try? self.content.manifest($0) }
        guard let i = film.scenes.firstIndex(where: { $0.script.id == host.scene.id }) else { return nil }
        film.insert(done.scenes[host.index], at: i, from: footage)
        store(film)
        return film.id
    }

    /// A version that somebody has made while they walked about in a scene becomes a film among their own.
    func takeHome(_ mine: Keepsake, of host: FloorHost) async -> UUID? {
        guard let day = host.day, let inside = day.inside else { return nil }
        let troupe = day.world.floor.troupe
        let work = await Task.detached(priority: .userInitiated) { inside.kept(mine, troupe: troupe) }.value
        let film = FilmProject(mine, work, story: host.story, title: say("\(host.story.title.said), my way")) { try? self.content.manifest($0) }
        store(film)
        return film.id
    }

    func wear(_ member: String) { change { $0.body = member } }
}
