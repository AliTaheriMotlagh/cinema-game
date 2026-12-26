import Foundation
import Observation
import SoundLab
import StudioCore
import SwiftUI
import Wording

/// Everybody who speaks outside of a film: the crew on the set, a producer on the telephone, somebody who reads to the player.
@Observable
final class Voices {
    struct Part: Sendable {
        var text: String
        var voice: Timbre
        var way: Delivery
        var line: Line
        /// Seconds of silence after it.
        var rest: Double

        init(_ text: String, _ voice: String, _ feeling: String = "neutral", size: Double = 1, line: Line = .room, rest: Double = 0.25) {
            self.text = text
            self.voice = .named(voice)
            way = Delivery.feeling(feeling).played(size)
            self.line = line
            self.rest = rest
        }
    }

    /// What is being said, so that a button knows whether it is its own text.
    private(set) var saying: String?

    @ObservationIgnored let booth: VoiceBooth
    @ObservationIgnored private let sound: SoundStage
    @ObservationIgnored private var job: Task<Void, Never>?

    init(folder: URL, sound: SoundStage) {
        booth = VoiceBooth(folder: folder)
        self.sound = sound
    }

    /// Says some lines one after another. Whoever was speaking stops.
    /// - Parameters:
    ///   - wait: Seconds before the first word, while a telephone rings.
    ///   - isWished: The player asked for it, so it is heard on a silent phone too.
    func say(_ parts: [Part], as name: String, after wait: Double = 0, isWished: Bool = false) {
        hush()
        let parts = parts.filter { !$0.text.isEmpty }
        guard !parts.isEmpty else { return }
        saying = name
        job = Task { [booth, sound] in
            func take(_ part: Part) async -> Audio? {
                guard let voice = await booth.record(VoiceRequest(part.text, as: part.voice, part.way)) else { return nil }
                return await Task.detached(priority: .userInitiated) { part.line.carries(voice.audio) }.value
            }
            // The next line is made while this one is heard.
            var next = Task { await take(parts[0]) }
            try? await Task.sleep(for: .seconds(wait))
            for (i, part) in parts.enumerated() {
                let audio = await next.value
                guard !Task.isCancelled else { return }
                if i + 1 < parts.count { next = Task { await take(parts[i + 1]) } }
                guard let audio else { continue }
                sound.speak(audio, isWished: isWished)
                try? await Task.sleep(for: .seconds(audio.duration + part.rest))
                guard !Task.isCancelled else { return }
            }
            sound.hush()
            saying = nil
        }
    }

    func hush() {
        guard saying != nil else { return }
        job?.cancel()
        job = nil
        saying = nil
        sound.hush()
    }
}

extension Voices {
    /// Whoever wants something says so themselves. The telephone rings first.
    func say(_ dilemma: Dilemma) {
        let parts = dilemma.speech.map { Part($0.text, $0.caller.voice, $0.caller.feeling, line: Line($0.caller.way), rest: 0.5) }
        say(parts, as: dilemma.who, after: dilemma.channel == .telephone ? 1.7 : 0.6)
    }

    /// Reads a page to somebody, in the language of the game.
    func read(_ lines: [String], as name: String, by voice: String = "narrator") {
        say(lines.map { Part($0.said(in: Wording.language), voice, "warm", size: 0.5, rest: 0.45) }, as: name, isWished: true)
    }
}

extension Line {
    init(_ way: Caller.Way) {
        self = switch way {
        case .room: .room
        case .telephone: .telephone
        case .radio: .radio
        case .shouting: .loudhailer
        }
    }
}

/// For whoever would rather listen than read.
struct ReadAloud: View {
    @Environment(Game.self) private var game
    @Environment(\.accessibilityVoiceOverEnabled) private var isReadAloud
    var name: String
    var lines: [String]
    var voice = "narrator"
    /// On paper the button is ink, and on glass it is light.
    var isOnPaper = false

    var body: some View {
        let isReading = game.voices.saying == name
        if !isReadAloud {
            Button { if isReading { game.voices.hush() } else { game.voices.read(lines, as: name, by: voice) }; Haptics.click() } label: {
                Image(systemName: isReading ? "stop.fill" : "headphones").font(.symbol(16, .semibold)).foregroundStyle(isOnPaper ? Theme.ink : .white)
                    .frame(width: px(44), height: px(44)).background(isOnPaper ? Theme.ink.opacity(0.1) : Theme.key, in: .circle).contentShape(.circle)
            }
            .buttonStyle(Press(shape: .circle)).accessibilityLabel(isReading ? say("Stop") : say("Read it to me")).accessibilityIdentifier("readAloud")
            .onChange(of: name) { game.voices.hush() }
            .onDisappear { if game.voices.saying == name { game.voices.hush() } }
        }
    }
}
