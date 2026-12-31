import Foundation
import Observation
import SoundLab
import StageEngine
import StageModel
import StudioCore

/// The acting company: bodies, and the voices that go with them.
@Observable
final class Company {
    @ObservationIgnored private let content: StageContent
    @ObservationIgnored private var troupes: [Set<String>: Troupe] = [:]
    @ObservationIgnored private let booth: VoiceBooth

    init(content: StageContent, booth: VoiceBooth) {
        self.content = content
        self.booth = booth
    }

    func troupe(_ cast: [String]) throws -> Troupe {
        let key = Set(cast)
        if let ready = troupes[key] { return ready }
        let made = try Troupe(content: content.folder, cast: Array(key))
        // A couple of casts in memory is plenty.
        if troupes.count > 2 { troupes.removeAll() }
        troupes[key] = made
        return made
    }

    /// Everybody goes home. Whoever is needed again is called in again.
    func rest() { troupes = [:] }

    /// A crowd takes a moment to read in, so it is done aside.
    func gathered(_ cast: [String]) async throws -> Troupe {
        let key = Set(cast)
        if let ready = troupes[key] { return ready }
        let folder = content.folder
        let made = try await Task.detached(priority: .userInitiated) { try Troupe(content: folder, cast: Array(key)) }.value
        if troupes.count > 2 { troupes.removeAll() }
        troupes[key] = made
        return made
    }

    func call(_ work: SceneWork) throws -> CrewCall { try CrewCall(troupe: troupe(work.state.actors.map(\.cast)), manifest: content.manifest(work.state.set)) }

    /// Lines spoken by the player and their friends. They come before any voice of the company.
    let tape = VoiceTape()

    /// Records every line of a scene as it is played now. A film that was cut to its lines already gets them at the
    /// length they had: `isNew` leaves the actors their own time.
    func record(_ work: SceneWork, manifest: SetManifest, isNew: Bool = false) async -> [Int: VoiceBooth.Recording] {
        // Nobody is heard in a silent film.
        guard !work.isSilent else { return [:] }
        var out: [Int: VoiceBooth.Recording] = [:]
        let played = isNew ? [:] : Dictionary((work.performance?.lines ?? []).map { ($0.line.index, $0.line.duration) }) { a, _ in a }
        for (index, cue) in work.cues(manifest: manifest).enumerated() {
            guard case let .speak(text) = cue.action, let actor = work.state.actor(cue.actor) else { continue }
            if let page = work.page, let own = tape.recording(of: text, by: page.character(cue.actor), in: page.id) {
                out[index] = await booth.lips(for: own, saying: text)
                continue
            }
            let way = Delivery.feeling(cue.emotion.rawValue).played(0.4 + 0.6 * work.intensity)
            out[index] = await booth.record(VoiceRequest(work.spoken(text), as: .named(actor.cast), way, lasts: played[index]))
        }
        LaunchPlan.log("voices \(work.scene): \(out.count) lines, \(out.sorted { $0.key < $1.key }.map { String(format: "%.1f", $0.value.audio.duration) }.joined(separator: " ")) seconds, \(out.values.count { !$0.mouth.isEmpty }) with lips")
        return out
    }

    /// Rehearses a scene. The voices decide how long it takes, and the lips follow them.
    func rehearse(_ work: SceneWork) async throws -> Performance {
        let call = try call(work)
        let voices = await record(work, manifest: call.manifest, isNew: true)
        return call.rehearse(work, recordings: voices.mapValues { .init(duration: $0.audio.duration, visemes: $0.mouth.isEmpty ? nil : LipSync.keys(for: $0.mouth)) })
    }
}
