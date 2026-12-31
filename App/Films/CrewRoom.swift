import Observation
import StageModel
import StudioCore
import Wording

/// Does whatever jobs the player left open, in the order a production would, and says what it is doing.
@Observable
final class CrewRoom {
    private(set) var note = ""
    private(set) var share = 0.0

    /// How far the work has to go before a job can start.
    enum Need { case performance, light, shots }

    func prepare(_ film: FilmProject, for need: Need, game: Game, scenes wanted: [Int]? = nil) async throws -> FilmProject {
        var film = film
        let list = wanted ?? Array(film.scenes.indices), steps = Double(list.count) * 4
        var done = 0.0
        func step(_ text: String) async {
            note = text
            share = done / steps
            done += 1
            // Let the words reach the screen before the heavy part starts.
            try? await Task.sleep(for: .milliseconds(20))
            await game.whenPresent()
        }
        for i in list {
            let names = film.scenes[i].state.players.map { CastMember.named($0.cast).firstName }.joined(separator: say(" and "))
            await step(film.scenes[i].state.players.count == 1 ? say("\(names) rehearses") : say("\(names) rehearse"))
            if film.scenes[i].performance == nil { film.scenes[i].performance = try await game.company.rehearse(film.scenes[i]) }
            try Task.checkCancellation()
            guard need != .performance else { continue }
            let call = try game.company.call(film.scenes[i])
            await step(say("The gaffer lights the set"))
            if film.scenes[i].needsLight { call.light(&film.scenes[i], meter: game.stage.meter) }
            guard need != .light else { continue }
            await step(say("The camera team covers every angle"))
            let work = film.scenes[i]
            film.scenes[i] = await Task.detached(priority: .userInitiated) {
                var work = work
                call.cover(&work)
                if work.cuts.isEmpty { work.cuts = AutoCrew.edit(work) }
                return work
            }.value
            try Task.checkCancellation()
            await step(say("The dailies come back from the lab"))
            if film.scenes[i].shots.contains(where: { $0.faceStops == nil }) { call.measure(&film.scenes[i], meter: game.stage.meter) }
        }
        share = 1
        return film
    }

    /// The press screening.
    func judge(_ film: FilmProject, player: FilmPlayer, game: Game) async -> FilmReport {
        let calls = film.scenes.compactMap { try? game.company.call($0) }, sound = player.report
        return await Task.detached(priority: .userInitiated) {
            Critics.judge(film, sound: sound) { i, t in
                guard calls.indices.contains(i), let play = film.scenes[i].performance else { return [:] }
                return calls[i].people(film.scenes[i].state, play, at: t)
            }
        }.value
    }
}
