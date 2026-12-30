#if !os(tvOS)
import CoreSpotlight
#endif
import StudioCore
import SwiftUI
import Wording

/// The ways into the game from outside it: Siri, Shortcuts, Spotlight and the menu bar. Each leaves a wish here, and the
/// game goes there as soon as it has a window.
@Observable
final class Doors {
    enum Wish: Hashable {
        case next, crew, films, title, back
        case role(String), lesson(String), classic(String)
        /// Any other room of the studio.
        case room(Route)
    }

    static let shared = Doors()
    var wish: Wish?

    /// The screens to go through for a wish, or nil to stay.
    func path(for wish: Wish, in game: Game) -> [Route]? {
        switch wish {
        case .next: game.progress.next.map { [.career, .lesson($0.id)] } ?? [.career]
        case .crew: [.career]
        case .films: [.films]
        case .title: []
        case .back: game.path.isEmpty ? nil : Array(game.path.dropLast())
        case let .role(id): Role.all.contains { $0.id == id } ? [.career, .role(id)] : nil
        case let .lesson(id): Lesson.named(id).map { [.career, .role($0.role), .lesson(id)] }
        case let .classic(id): Classic.named(id).map { [.classics, .classic($0.id)] }
        case let .room(route): [route]
        }
    }
}

extension View {
    /// Takes a player who has a name where they asked to go. A new one gives a name first, and then goes.
    func opensDoors(_ game: Game) -> some View {
        let doors = Doors.shared, wish = game.progress.hasSeenWelcome ? doors.wish : nil
        return onChange(of: wish, initial: true) {
            guard let wish else { return }
            doors.wish = nil
            if let path = doors.path(for: wish, in: game) { game.path = path }
        }
        #if !os(tvOS)
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String else { return }
            doors.wish = SearchIndex.wish(id)
        }
        .task(id: game.language) { await SearchIndex.fill() }
        #endif
    }
}

#if !os(tvOS)
/// Every job, lesson and famous film can be found from the system's own search. The index stays on the device.
enum SearchIndex {
    /// Goes up whenever the lessons change.
    private static var edition: String { "4-\(Curriculum.all.count)-\(Classic.all.count)-\(Wording.language.rawValue)" }

    static func wish(_ id: String) -> Doors.Wish? {
        let parts = id.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        return switch parts[0] {
        case "role": .role(parts[1])
        case "classic": .classic(parts[1])
        default: .lesson(parts[1])
        }
    }

    static func fill() async {
        guard !LaunchPlan.current.startsFresh, UserDefaults.standard.string(forKey: "index") != edition else { return }
        if await write() { UserDefaults.standard.set(edition, forKey: "index") }
    }

    private nonisolated static func write() async -> Bool {
        guard CSSearchableIndex.isIndexingAvailable() else { return false }
        func item(_ id: String, _ title: String, _ text: String, _ words: [String]) -> CSSearchableItem {
            let about = CSSearchableItemAttributeSet(contentType: .content)
            (about.title, about.contentDescription, about.keywords) = (title, text, words)
            return CSSearchableItem(uniqueIdentifier: id, domainIdentifier: "career", attributeSet: about)
        }
        let roles = Role.all.map { item("role/\($0.id)", $0.title.said, $0.pitch.said, ["film", $0.title, $0.department.name.said]) }
        let lessons = Curriculum.all.map { item("lesson/\($0.id)", $0.title.said, $0.principle.said, ["film", "lesson", $0.title, Role.named($0.role).title.said]) }
        // A film is looked for by the name that somebody has heard, in either language.
        let films = Classic.all.map { film in item("classic/\(film.id)", "\(film.title.said) (\(film.year))", film.fame.said, ["film"] + Language.allCases.flatMap { [film.title.said(in: $0), film.director.said(in: $0)] }) }
        do {
            try await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: ["career"])
            try await CSSearchableIndex.default().indexSearchableItems(roles + lessons + films)
            return true
        } catch {
            return false
        }
    }
}

/// The menu bar on a Mac, and the keys on an iPad with a keyboard.
struct GoMenu: Commands {
    let game: Game?

    var body: some Commands {
        // One stage, one window.
        CommandGroup(replacing: .newItem) {
            Button(say("Next Lesson")) { Doors.shared.wish = .next }.keyboardShortcut("n")
        }
        CommandMenu(say("Go")) {
            Button(say("Back")) { Doors.shared.wish = .back }.keyboardShortcut("[").disabled(game?.path.isEmpty ?? true)
            Divider()
            Button(say("Title")) { Doors.shared.wish = .title }.keyboardShortcut("0")
            Button(say("The Crew")) { Doors.shared.wish = .crew }.keyboardShortcut("1")
            Button(say("Films")) { Doors.shared.wish = .films }.keyboardShortcut("2")
            Button(say("On set|the walkable set")) { Doors.shared.wish = .room(.sets) }.keyboardShortcut("3")
            Button(say("Famous films")) { Doors.shared.wish = .room(.classics) }.keyboardShortcut("4")
            Button(say("The dubbing room")) { Doors.shared.wish = .room(.voices) }.keyboardShortcut("5")
            Button(say("The rental house")) { Doors.shared.wish = .room(.house) }.keyboardShortcut("6")
            Divider()
            Picker(say("Language"), selection: Binding(get: { game?.language ?? .english }, set: { game?.speak($0) })) {
                ForEach(Language.allCases, id: \.self) { Text($0.name) }
            }
        }
    }
}
#endif
