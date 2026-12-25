import AppIntents
import StudioCore
import Wording

/// A job on a film, as Siri and the Shortcuts app know it.
nonisolated struct JobEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Job on a Film"
    static let defaultQuery = JobQuery()

    let id: String
    let title: String
    let department: String

    init(_ role: Role) { (id, title, department) = (role.id, role.title.said, role.department.name.said) }

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)", subtitle: "\(department)") }
}

nonisolated struct JobQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [JobEntity] { Role.all.filter { identifiers.contains($0.id) }.map(JobEntity.init) }
    func entities(matching text: String) async throws -> [JobEntity] { Role.all.filter { $0.title.localizedCaseInsensitiveContains(text) || $0.title.said.contains(text) }.map(JobEntity.init) }
    func suggestedEntities() async throws -> [JobEntity] { Role.all.map(JobEntity.init) }
}

nonisolated struct NextLesson: AppIntent {
    static let title: LocalizedStringResource = "Take the Next Lesson"
    static let description = IntentDescription("Opens Roll Credits on the lesson that comes next.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        Doors.shared.wish = .next
        return .result()
    }
}

struct LearnJob: AppIntent {
    static let title: LocalizedStringResource = "Learn a Job"
    static let description = IntentDescription("Opens the lessons of one job on a film.")
    static let openAppWhenRun = true

    @Parameter(title: "Job") var job: JobEntity

    static var parameterSummary: some ParameterSummary { Summary("Learn to be the \(\.$job)") }

    @MainActor func perform() async throws -> some IntentResult {
        Doors.shared.wish = .role(job.id)
        return .result()
    }
}

nonisolated struct OpenFilms: AppIntent {
    static let title: LocalizedStringResource = "Work on My Films"
    static let description = IntentDescription("Opens the films you are making.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        Doors.shared.wish = .films
        return .result()
    }
}

/// Answers without opening the game.
nonisolated struct MyCredits: AppIntent {
    static let title: LocalizedStringResource = "Count My Credits"
    static let description = IntentDescription("Says which credits you have earned and what comes next.")

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        let progress = Vault.standard().loadProgress(), earned = Role.all.filter { progress.hasEarned($0.id) }
        // Siri asks without opening the game, so nobody has chosen a language yet.
        let words = Wording.$rehearsed.withValue(progress.language ?? .ofTheDevice) {
            let credits = switch earned.count {
            case 0: say("No credit yet. The first one takes a few lessons.")
            case 1: say("One credit: \(earned[0].credit).")
            default: say("\(earned.count) of \(Role.all.count) credits, the last one for \(earned[earned.count - 1].credit).")
            }
            return credits + " " + (progress.next.map { say("Next lesson: \($0.title).") } ?? say("You have passed every lesson."))
        }
        return .result(value: earned.count, dialog: "\(words)")
    }
}

nonisolated struct RollCreditsShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .grayBlue

    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextLesson(), phrases: ["Next lesson in \(.applicationName)", "Continue \(.applicationName)"], shortTitle: "Next Lesson", systemImageName: "play.fill")
        AppShortcut(intent: LearnJob(), phrases: ["Learn a job in \(.applicationName)", "Learn \(\.$job) in \(.applicationName)"], shortTitle: "Learn a Job", systemImageName: "person.crop.rectangle")
        AppShortcut(intent: OpenFilms(), phrases: ["My films in \(.applicationName)"], shortTitle: "My Films", systemImageName: "film")
        AppShortcut(intent: MyCredits(), phrases: ["Count my credits in \(.applicationName)"], shortTitle: "My Credits", systemImageName: "text.aligncenter")
    }
}
