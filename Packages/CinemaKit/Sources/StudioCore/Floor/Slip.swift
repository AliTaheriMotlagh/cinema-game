import FilmScience
import StageModel
import Wording

public extension Emotion {
    /// What somebody says who wants to see a feeling. Nobody can play it, and it is the note that beginners give first.
    var result: String {
        switch self {
        case .neutral: "Be more natural, please."
        case .warm: "Be nicer, please."
        case .amused: "Be funnier, please."
        case .tender: "Softer. With more feeling."
        case .sad: "Be sadder, please."
        case .angry: "Be angrier, please."
        case .nervous: "Be more nervous, please."
        case .afraid: "More fear in your face."
        case .determined: "Stronger. With more energy."
        case .suspicious: "Look more suspicious, please."
        }
    }
}

/// Something that goes wrong in a take, as something always does. Whoever directs has to see it, and to know what helps.
struct Slip: Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        /// The words come, and nobody wants anything with them.
        case flat
        /// It is far too much, far too early.
        case loud
        /// Somebody waits until it is their turn.
        case hole
        /// Somebody speaks into a silence that belongs to the scene.
        case rush
        /// The microphone hangs in the picture.
        case mic
    }

    var kind: Kind
    /// Whose it is, and the beat of the script in which one can see or hear it.
    var part: String
    var beat: Int

    /// Everything that can go wrong in a scene.
    static func all(in script: ScriptScene, hasPole: Bool) -> [Slip] {
        var out: [Slip] = [], before: String?, silence = 0.0
        for (i, beat) in script.beats.enumerated() {
            switch beat.kind {
            case .line:
                let push = beat.emotion.push
                if abs(push) >= 0.4 { out.append(Slip(kind: .flat, part: beat.part, beat: i)) }
                if push < 0.5 { out.append(Slip(kind: .loud, part: beat.part, beat: i)) }
                if let before, before != beat.part, silence == 0 { out.append(Slip(kind: .hole, part: beat.part, beat: i)) }
                if before != nil, silence >= 0.5 { out.append(Slip(kind: .rush, part: beat.part, beat: i)) }
                if hasPole { out.append(Slip(kind: .mic, part: beat.part, beat: i)) }
                (before, silence) = (beat.part, 0)
            case let .pause(seconds): silence += seconds
            case .lookAway: silence += 0.5
            case .walk: before = nil
            }
        }
        return out
    }

    /// How the line is played with it.
    var verb: Emotion? {
        switch kind {
        case .flat: .neutral
        case .loud: .angry
        default: nil
        }
    }

    /// How long somebody waits before the line with it, in seconds.
    var wait: Double? {
        switch kind {
        case .hole: 3.1
        case .rush: 0.04
        default: nil
        }
    }

    // MARK: Words

    /// What there was to see, said by whoever saw it.
    func seen(_ name: String) -> String {
        switch kind {
        case .flat: say("\(name) said it and wanted nothing")
        case .loud: say("\(name) got loud, and it was not time for that")
        case .hole: say("\(name) left a hole before the answer")
        case .rush: say("\(name) ran over the silence")
        case .mic: "The microphone was in the picture".said
        }
    }

    /// Ways to talk about it. The first one can be played, the second one asks for a result, and the third one takes the work away.
    func notes(_ script: ScriptScene, words: String) -> [String] {
        let page = script.beats[beat].emotion
        switch kind {
        case .flat, .loud: return [say("With “\(words)”: \(page.direction.said)"), (kind == .flat ? page.result : "Less. Just less.").said, say("Say it the way I say it: “\(words)”")]
        case .hole: return ["You know the answer before they have finished. Let it out.".said, "Faster, please.".said, "Count to one, and then speak.".said]
        case .rush: return ["Look at them first. See whether they can take it, and then say it.".said, "Slower, please.".said, "Count to three, and then speak.".said]
        case .mic: return ["Leo, a hand higher, please. The rest was right.".said, "Who was that, up there in my picture?".said, "Leave it. Nobody looks up there.".said]
        }
    }

    /// What comes of the same mistake when somebody was told the wrong thing about it.
    func after(copying: Bool) -> Slip? {
        switch kind {
        case .flat: copying ? self : Slip(kind: .loud, part: part, beat: beat)
        case .loud: Slip(kind: .flat, part: part, beat: beat)
        case .hole: Slip(kind: .rush, part: part, beat: beat)
        case .rush: Slip(kind: .hole, part: part, beat: beat)
        case .mic: copying ? self : nil
        }
    }

    /// What Frank whispers to whoever gave a note that nobody can play.
    func lesson(copying: Bool) -> String {
        switch kind {
        case .flat, .loud: copying ? "Now you will get your own voice back, only worse." : "That is what comes out of it, not what they can do. Tell them what to do to the other one."
        case .hole, .rush: copying ? "Now they count. You can see it in their eyes." : "Fast and slow is for trains. Give them a reason."
        case .mic: copying ? "The audience looks up there. Always." : "He knows that it was him. Now his arms shake."
        }
    }
}
