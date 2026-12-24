import Foundation
import Observation
import SoundLab
import StageEngine
import StageModel
import StudioCore

/// The acting company: bodies, and voices recorded with the speech synthesiser on the device.
@Observable
final class Company {
    @ObservationIgnored private let content: StageContent
    @ObservationIgnored private var troupes: [Set<String>: Troupe] = [:]
    @ObservationIgnored private let booth = VoiceBooth()
    /// Recorded voices by scene, cast and intensity, then by cue.
    @ObservationIgnored private var recordings: [String: [Int: VoiceBooth.Recording]] = [:]
    /// Scenes with lines still missing, and when to ask for them again.
    @ObservationIgnored private var unfinished: Set<String> = []
    @ObservationIgnored private var silentUntil = Date.distantPast

    init(content: StageContent) { self.content = content }

    func troupe(_ cast: [String]) throws -> Troupe {
        let key = Set(cast)
        if let ready = troupes[key] { return ready }
        let made = try Troupe(content: content.folder, cast: Array(key))
        // A couple of casts in memory is plenty.
        if troupes.count > 2 { troupes.removeAll() }
        troupes[key] = made
        return made
    }

    func call(_ work: SceneWork) throws -> CrewCall { try CrewCall(troupe: troupe(work.state.actors.map(\.cast)), manifest: content.manifest(work.state.set)) }

    private func key(_ work: SceneWork) -> String { work.scene + work.state.actors.map { "\($0.id)\($0.cast)" }.joined() + "\(Int(work.intensity * 10))" }

    func voices(for work: SceneWork) -> [Int: VoiceBooth.Recording] { recordings[key(work)] ?? [:] }

    /// Records every line of a scene, once.
    func record(_ work: SceneWork, manifest: SetManifest) async -> [Int: VoiceBooth.Recording] {
        let key = key(work)
        if let done = recordings[key], !unfinished.contains(key) || Date() < silentUntil { return done }
        var out: [Int: VoiceBooth.Recording] = [:]
        unfinished.remove(key)
        for (index, cue) in work.script.cues(manifest: manifest).enumerated() {
            guard case let .speak(text) = cue.action, let member = work.state.actor(cue.actor).map({ CastMember.named($0.cast) }) else { continue }
            let peers = CastMember.all.filter { $0.isFemale == member.isFemale }, part = peers.firstIndex { $0.id == member.id } ?? 0
            // Older actors speak lower and slower; big playing speeds up and lifts.
            let age = Double(member.playingAge.lowerBound + member.playingAge.upperBound) / 2
            let request = VoiceRequest(
                id: index, text: text, isFemale: member.isFemale, part: part, pace: cue.emotion.pace * (1.06 - (age - 30) * 0.003), pitch: cue.emotion.pitch * (1.1 - (age - 24) * 0.0075)
            )
            out[index] = await booth.record(request)
            if out[index] == nil {
                // The voices are not there, or still loading. The scene plays on without them, and asks again later.
                unfinished.insert(key)
                silentUntil = Date().addingTimeInterval(30)
                break
            }
        }
        recordings[key] = out
        LaunchPlan.log("voices \(work.scene): \(out.count) lines, \(out.values.map { String(format: "%.1f", $0.audio.duration) }.joined(separator: " ")) seconds, \(out.values.count { !$0.words.isEmpty }) with word times")
        return out
    }

    /// Rehearses a scene with recorded voices when the device has them.
    func rehearse(_ work: SceneWork) async throws -> Performance {
        let call = try call(work)
        let voices = await record(work, manifest: call.manifest)
        let script = work.script.cues(manifest: call.manifest)
        var timed: [Int: PerformanceBuilder.Recording] = [:]
        for (index, voice) in voices {
            guard case let .speak(text) = script[index].action else { continue }
            timed[index] = .init(duration: voice.audio.duration, visemes: voice.words.isEmpty ? nil : LipSync.keys(for: text, wordTimes: voice.words))
        }
        return call.rehearse(work, recordings: timed)
    }
}
