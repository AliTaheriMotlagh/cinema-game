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
    /// Recorded lines by voice, verb and words. A new note only needs the lines it touches.
    @ObservationIgnored private var recordings: [String: VoiceBooth.Recording] = [:]
    /// The voices may still be loading. Until then the scene plays without them, and this is when to ask again.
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

    private static func key(_ member: CastMember, _ cue: SceneCue, _ text: String) -> String { "\(member.id) \(cue.emotion.rawValue) \(text)" }

    /// Lines spoken by the player and their friends. They come before any voice of the device.
    let tape = VoiceTape()

    /// Records every line of a scene as it is played now, each of them once.
    func record(_ work: SceneWork, manifest: SetManifest) async -> [Int: VoiceBooth.Recording] {
        var out: [Int: VoiceBooth.Recording] = [:], used: Set<String> = [], fresh = 0
        for (index, cue) in work.cues(manifest: manifest).enumerated() {
            guard case let .speak(text) = cue.action, let member = work.state.actor(cue.actor).map({ CastMember.named($0.cast) }) else { continue }
            if let page = work.page, let own = tape.recording(of: text, by: page.character(cue.actor), in: page.id) {
                out[index] = own
                continue
            }
            let key = Self.key(member, cue, text)
            used.insert(key)
            if recordings[key] == nil, Date() >= silentUntil {
                let peers = CastMember.all.filter { $0.isFemale == member.isFemale }, part = peers.firstIndex { $0.id == member.id } ?? 0
                // Older actors speak lower and slower.
                let age = Double(member.playingAge.lowerBound + member.playingAge.upperBound) / 2
                let request = VoiceRequest(
                    id: index, text: text, isFemale: member.isFemale, part: part, pace: cue.emotion.pace * (1.06 - (age - 30) * 0.003), pitch: cue.emotion.pitch * (1.1 - (age - 24) * 0.0075)
                )
                recordings[key] = await booth.record(request)
                if recordings[key] == nil, !VoiceBooth.speaks(request.language) { continue }
                if recordings[key] == nil { silentUntil = Date().addingTimeInterval(30) } else { fresh += 1 }
            }
            out[index] = recordings[key]
        }
        // An evening of changed minds is a lot of tape.
        if recordings.count > 80 { recordings = recordings.filter { used.contains($0.key) } }
        LaunchPlan.log("voices \(work.scene): \(out.count) lines, \(fresh) new, \(out.sorted { $0.key < $1.key }.map { String(format: "%.1f", $0.value.audio.duration) }.joined(separator: " ")) seconds, \(out.values.count { !$0.words.isEmpty }) with word times")
        return out
    }

    /// Rehearses a scene with recorded voices when the device has them.
    func rehearse(_ work: SceneWork) async throws -> Performance {
        let call = try call(work)
        let voices = await record(work, manifest: call.manifest)
        let script = work.cues(manifest: call.manifest)
        var timed: [Int: PerformanceBuilder.Recording] = [:]
        for (index, voice) in voices {
            guard case let .speak(text) = script[index].action else { continue }
            timed[index] = .init(duration: voice.audio.duration, visemes: voice.words.isEmpty ? nil : LipSync.keys(for: text, wordTimes: voice.words))
        }
        return call.rehearse(work, recordings: timed)
    }
}
