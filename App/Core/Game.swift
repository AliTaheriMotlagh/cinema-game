import FilmScience
import Metal
import Observation
import SoundLab
import StageEngine
import StageModel
import StudioCore
import SwiftUI
import Wording

nonisolated enum Route: Hashable, Codable {
    case career
    case role(String)
    case lesson(String)
    case shift(String)
    case films
    case film(UUID)
    case job(UUID, FilmProject.Job)
    /// The lines of a film, to be spoken again.
    case dub(UUID)
    case call(UUID, FilmProject.Job)
    case premiere(UUID)
    /// A scene of a real film, to be watched with an editor's eyes. By its story.
    case cuts(String)
    /// What had to be decided while a famous film was made. By the film.
    case crossroads(String)
    /// Practice for the eye: what is not as in the film?
    case eye
    /// The script of a player's own film, one page of it, and the plan for shooting it.
    case script(UUID)
    case page(UUID, String)
    case plan(UUID)
    case cameras(UUID)
    /// A place that somebody measured for a film.
    case location(UUID, String)
    /// The rental house, one thing in it, that thing in pieces, and a quick game with all of them.
    case house
    case item(String)
    case assembly(String, String)
    case rental(RentalGame)
    /// A camera of the house, switched on.
    case menu(String)
    /// Every set to walk about on, and one of them by the scene that is shot there today.
    case sets
    case floor(String)
    /// The same set, to walk about in the scene while it is played.
    case inside(String)
    /// The dubbing room, and one of its games.
    case voices
    case voice(VoiceGame)
    /// The shelf of famous films, and one of them.
    case classics
    case classic(String)
    case notices

    /// Something plays there, on a set and with its sound. The device stays awake, and the sound ends where somebody leaves.
    var isOnSet: Bool {
        switch self {
        case .lesson, .shift, .job, .dub, .premiere, .voice, .menu, .floor, .inside, .cameras, .cuts, .crossroads, .eye: true
        default: false
        }
    }
}

/// The game's memory and its one set of heavy machinery: a renderer, a sound stage and the acting company.
@Observable
final class Game {
    let vault: Vault
    private(set) var progress: StudioCore.Progress
    private(set) var films: [FilmProject]
    var path: [Route] = [] {
        didSet {
            mark(oldValue)
            setAtHand = stage.openings
            if oldValue.last?.isOnSet == true { sound.silence() }
            // The rain belongs to the title. Whatever comes next brings its own sound, or none.
            if oldValue.isEmpty, !path.isEmpty { sound.ambience(set: nil) }
        }
    }

    /// Which set stood there when the last screen was left.
    @ObservationIgnored private var setAtHand = 0

    /// What a screen puts away when it has gone. It fades out for a moment while the next one is already there, so what stands on the stage and what is
    /// heard may be the work of that one, and then it stays.
    func clear(_ work: (Stage) -> Void) {
        guard stage.openings == setAtHand else { return }
        work(stage)
        sound.silence()
    }

    /// Which page somebody went to from each place, so that they come back to where they stood. The title forgets it all.
    @ObservationIgnored private(set) var marks: [[Route]: Route] = [:]
    /// What the shelf of famous films shows, until the title is reached.
    var look = ClassicsLook()
    /// What the game speaks. Every screen is made afresh when it changes.
    private(set) var language: Language

    @ObservationIgnored let content: StageContent
    @ObservationIgnored let renderer: StageRenderer
    @ObservationIgnored let sound = SoundStage()
    let voices: Voices
    @ObservationIgnored let company: Company
    let stage: Stage
    var problem: String?
    /// Goes straight on set. Only tests and tours do.
    @ObservationIgnored var skipsBriefs = LaunchPlan.current.skipsBrief
    /// Set by the tour: a station that takes long to play shows itself, and waits here for its picture to be taken.
    @ObservationIgnored var guide: ((String) async -> Void)?
    /// Set by the tour: the sheet, or the card, that a screen with several of them shows.
    var sheet: String?
    /// Posters and headshots already developed, so lists scroll without waiting for the lab.
    @ObservationIgnored var posters: [String: CGImage] = [:]
    @ObservationIgnored var headshots: [String: CGImage] = [:]
    /// The scene that somebody wants to work on next. The first job that opens takes it.
    @ObservationIgnored var sceneInHand = 0

    // While the player is in another app. See Away.
    @ObservationIgnored var isAway = false
    /// How often they have been away, so that whoever takes long knows whether something came between.
    @ObservationIgnored var absences = 0
    @ObservationIgnored var wasPlaying = false
    /// The film that runs just now.
    @ObservationIgnored weak var player: FilmPlayer?
    /// What the screens in front do with their work when the player goes away.
    @ObservationIgnored var keepers: [UUID: () -> Void] = [:]
    /// The scene that is being worked on.
    @ObservationIgnored var sceneAtHand = 0

    static func start() -> Game? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        var vault = Vault.standard()
        if LaunchPlan.current.startsFresh {
            vault = Vault(folder: FileManager.default.temporaryDirectory.appending(path: "RollCredits-\(UUID().uuidString)"))
        } else if let name = LaunchPlan.current.vault {
            vault = Vault(folder: FileManager.default.temporaryDirectory.appending(path: "RollCredits-\(name)"))
        }
        return try? Game(device: device, vault: vault)
    }

    private init(device: MTLDevice, vault: Vault) throws {
        self.vault = vault
        let past = vault.loadProgress(), spoken = LaunchPlan.current.language ?? past.language ?? .ofTheDevice
        // First the words: a film's title is said while the films are read.
        Wording.language = spoken
        progress = past
        language = spoken
        films = vault.loadFilms()
        content = StageContent(device: device, folder: StageContent.locate())
        renderer = try StageRenderer(content: content)
        renderer.adaptsResolution = true
        voices = Voices(folder: content.folder.appending(path: "voices"), sound: sound)
        company = Company(content: content, booth: voices.booth)
        stage = Stage(content: content, renderer: renderer, company: company)
        for place in films.flatMap({ $0.own?.locations ?? [] }) { content.add(place) }
        if let place = Self.placeLeft(in: vault, films: films), !LaunchPlan.current.goesSomewhere, LaunchPlan.current.tour == nil {
            (path, sceneInHand) = (place.path, place.scene)
        }
        sound.isBackdropOff = isMuted
        watchTheDoor()
    }

    private func mark(_ past: [Route]) {
        if path.isEmpty { marks = [:]; look = ClassicsLook() } else if path.count > past.count, path.starts(with: past) { marks[past] = path[past.count] } else if path.count == past.count, let now = path.last { marks[Array(path.dropLast())] = now }
    }

    // MARK: Progress

    func setName(_ name: String) {
        progress.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        progress.hasSeenWelcome = true
        save()
    }

    @discardableResult
    func finish(_ lesson: Lesson, score: Int) -> Bool {
        let had = progress.hasEarned(lesson.role)
        progress.record(lesson.id, score: score)
        save()
        return !had && progress.hasEarned(lesson.role)
    }

    func record(_ shift: Shift, score: Int) {
        progress.record(shift.id, score: score)
        save()
    }

    /// Something that is neither a lesson nor a day: a thing put together, a round in the rental house.
    func record(_ id: String, score: Int) {
        progress.record(id, score: score)
        save()
    }

    func speak(_ language: Language) {
        guard language != self.language else { return }
        // First the words, then the screens that show them.
        Wording.language = language
        self.language = language
        progress.language = language
        save()
    }

    /// The game's own tune can be turned off, and with it the rain, the traffic or the room behind a screen. Films, lessons and
    /// voices keep their sound, because sound is half of them.
    var isMuted: Bool {
        get { progress.isMuted ?? false }
        set {
            progress.isMuted = newValue
            sound.isBackdropOff = newValue
            save()
        }
    }

    /// Changes something the player has chosen for themselves.
    func change(_ change: (inout StudioCore.Progress) -> Void) {
        change(&progress)
        save()
    }

    var playerName: String { progress.name.isEmpty ? say("You") : progress.name }

    private func save() {
        do { try vault.save(progress) } catch { problem = say("Your progress could not be saved. \(error.localizedDescription)") }
    }

    // MARK: Films

    func newFilm(_ story: Story) -> FilmProject {
        let film = FilmProject(story: story) { try? self.content.manifest($0) }
        store(film)
        return film
    }

    /// The film of a script that nobody has touched yet, or a new one. Whoever only looks into scripts leaves no films behind.
    func begin(_ story: Story) -> FilmProject { films.first { $0.story == story.id && !$0.isOwn && $0.isUntouched } ?? newFilm(story) }

    func film(_ id: UUID) -> FilmProject? { films.first { $0.id == id } }

    func store(_ film: FilmProject) {
        if let i = films.firstIndex(where: { $0.id == film.id }) { films[i] = film } else { films.insert(film, at: 0) }
        do { try vault.save(film) } catch { problem = say("The film could not be saved. \(error.localizedDescription)") }
    }

    func delete(_ film: FilmProject) {
        films.removeAll { $0.id == film.id }
        company.tape.erase(scenes: (film.own?.scenes.map(\.id) ?? []) + [DubBooth.shelf(film.id)])
        do { try vault.delete(film) } catch { problem = say("The film could not be deleted. \(error.localizedDescription)") }
    }
}
