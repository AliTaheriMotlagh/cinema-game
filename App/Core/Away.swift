import SoundLab
import StageEngine
import StudioCore
import SwiftUI
import SystemCalls
#if canImport(UIKit)
import UIKit
#endif

/// Where the player was when they went to another app. A phone may close a game that lies behind another one at any moment,
/// and does not say so. Whoever comes back finds the same screen with their work on it.
nonisolated struct Place: Codable, Equatable {
    var path: [Route]
    var scene: Int
    var date: Date

    static let name = "place"
    /// After an evening somewhere else, the first screen is the better place to begin.
    static let patience: TimeInterval = 3 * 3600
}

extension Game {
    /// Another app came to the front. The work is put away, everything that can be made again is let go, and nothing is
    /// drawn or heard until the player is back.
    func leave() {
        guard !isAway else { return }
        isAway = true
        absences += 1
        let before = memoryInUse()
        sceneAtHand = 0
        for keep in Array(keepers.values) { keep() }
        // The player asked for a film, and it goes on when they are back.
        wasPlaying = player?.isPlaying == true
        player?.pause()
        company.tape.cut(sound: sound)
        sound.rest()
        renderer.rest()
        company.rest()
        SoundKit.shared.rest()
        Task { [voices] in await voices.booth.rest() }
        keepPlace()
        LaunchPlan.log("away with \(before) MB, \(memoryInUse()) MB left")
    }

    /// The player is back.
    func comeBack() {
        guard isAway else { return }
        isAway = false
        _ = vault.take(Place.self, named: Place.name)
        renderer.wake()
        stage.cut()
        sound.wake()
        if wasPlaying { player?.play() }
        wasPlaying = false
        LaunchPlan.log("back on \(path.last.map { "\($0)" } ?? "the title")")
    }

    /// Work that needs the graphics waits here while the player is elsewhere. The system would throw it away half done.
    func whenPresent() async {
        while isAway, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
    }

    private func keepPlace() {
        guard !path.isEmpty, guide == nil else { return }
        try? vault.keep(Place(path: path, scene: sceneAtHand, date: .now), as: Place.name)
    }

    /// The screens that led to where the player was, as far as they still exist. Read once: if something is wrong with that
    /// place, the next start begins on the title.
    static func placeLeft(in vault: Vault, films: [FilmProject]) -> Place? {
        guard var place = vault.take(Place.self, named: Place.name), Date.now.timeIntervalSince(place.date) < Place.patience else { return nil }
        if let gone = place.path.firstIndex(where: { !$0.exists(among: films) }) { place.path = Array(place.path[..<gone]) }
        return place.path.isEmpty ? nil : place
    }

    /// Listens to the system. A Mac goes on in the background, as every app there does.
    func watchTheDoor() {
        #if !os(macOS)
        let post = NotificationCenter.default
        // Before this call returns the system still lets the game draw and write. Afterwards it may not come to either.
        _ = post.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.leave() } }
        _ = post.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.comeBack() } }
        // Somebody who is still here gives back what they can spare.
        _ = post.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.spare() } }
        #endif
    }

    private func spare() {
        LaunchPlan.log("the system asks for memory, \(memoryInUse()) MB in use")
        guard !isAway else { return }
        SoundKit.shared.rest()
        company.rest()
        posters = [:]
        headshots = [:]
    }
}

extension Route {
    /// The film a screen belongs to.
    nonisolated var film: UUID? {
        switch self {
        case let .film(id), let .dub(id), let .job(id, _), let .call(id, _), let .premiere(id), let .script(id), let .page(id, _), let .plan(id), let .cameras(id), let .location(id, _): id
        default: nil
        }
    }

    /// A film can be deleted, and a newer game can have lost a lesson.
    nonisolated func exists(among films: [FilmProject]) -> Bool {
        if let film { return films.contains { $0.id == film } }
        return switch self {
        case let .lesson(id): Lesson.named(id) != nil
        case let .shift(id): Shift.named(id) != nil
        case let .item(id), let .assembly(id, _): Equipment.named(id) != nil
        default: true
        }
    }
}

extension View {
    /// Puts the work on this screen away when the player goes to another app.
    func keepsWork(_ keep: @escaping () -> Void) -> some View { modifier(KeptWork(keep: keep)) }
}

private struct KeptWork: ViewModifier {
    @Environment(Game.self) private var game
    @State private var id = UUID()
    var keep: () -> Void

    func body(content: Content) -> some View {
        content.onAppear { game.keepers[id] = keep }.onDisappear { game.keepers[id] = nil }
    }
}
