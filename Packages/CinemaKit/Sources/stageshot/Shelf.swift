import StudioCore
import Wording

/// stageshot shelf: the famous films as the tables of Docs/Films.md, so that nobody has to write them by hand.
enum Shelf {
    static func write() {
        print("## Films that play in the game\n\nTheir words, pictures and cuts are those of the film, and why nobody has to be asked stands beside each of them.\n")
        print("| Film | Year | Director | Scenes | Why it is free |\n|---|---|---|---|---|")
        var sources: [FilmSource] = []
        for source in Story.films.compactMap(\.source) where !sources.contains(where: { $0.film == source.film }) { sources.append(source) }
        for source in sources.sorted(by: { $0.film.year < $1.film.year }) {
            let scenes = Story.films.filter { $0.source?.film == source.film }.map { "“\(plain($0.title))”" }.joined(separator: ", ")
            print("| \(title(source.film)) | \(source.film.year) | \(source.film.director) | \(scenes) | \(source.freedom) |")
        }
        for (name, films) in [("Iranian films", Classic.iranian), ("Films of the world", Classic.world)] {
            print("\n## \(name)\n\n| Film | Year | Director | In the game |\n|---|---|---|---|")
            for film in films { print("| \(title(film)) | \(film.year) | \(film.director) | \(film.places.map(place).joined(separator: "; ")) |") }
        }
    }

    /// A title without the note for whoever translates it.
    private static func plain(_ text: String) -> String { text.split(separator: "|").first.map(String.init) ?? text }
    private static func title(_ film: Classic) -> String { "\(plain(film.title)) (\(film.title.said(in: .persian)))" }

    private static func place(_ place: Homage.Place) -> String {
        switch place {
        case let .lesson(id): return Lesson.named(id).map { "lesson “\(plain($0.title))” (\(plain(Role.named($0.role).title)))" } ?? id
        case let .scene(id):
            let story = Story.of(id), number = story.scenes.firstIndex { $0.id == id } ?? 0, isReal = story.source != nil
            return "\(isReal ? "scene" : "film to practise on") “\(plain(story.title))”" + (story.scenes.count > 1 ? ", scene \(number + 1)" : "")
        case let .day(role): return "working day of the \(plain(Role.named(role).title))"
        case let .call(job): return "decision in every film: \(FilmProject.Job(rawValue: job).map { plain($0.title) } ?? job)"
        case let .floor(work): return "job on the set: \(FloorTask.named(work).map { plain($0.title) } ?? work)"
        case let .rule(rule): return "rule for a film: \(Rule(rawValue: rule).map { plain($0.name) } ?? rule)"
        case .dubbing: return "the dubbing room"
        }
    }
}
