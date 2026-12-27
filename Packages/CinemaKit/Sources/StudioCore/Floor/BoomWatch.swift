import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// What a microphone hears of a mouth, and what a sound mixer writes down about a whole take.
enum BoomScience {
    /// Louder and quieter, in decibels, against a mouth that speaks straight into it from an arm away.
    static func level(of mouth: SIMD3<Float>, facing: SIMD3<Float>, tip: SIMD3<Float>, target: SIMD3<Float>) -> Double {
        let gap = mouth - tip, far = Double(max(0.15, simd_length(gap)))
        let way = gap / Float(far), aim = target - tip
        let axis = simd_length(aim) > 0.01 ? simd_normalize(aim) : way
        // Off the axis it gets dull, and behind a head it gets quiet.
        let off: Double = 1 - Double(simd_dot(axis, way))
        let behind: Double = max(0, 0.5 + Double(simd_dot(facing, way)))
        let distance: Double = -20 * log10(far / 0.45)
        return distance - 10 * min(1.2, off) - 5 * behind
    }

    /// The shadow of the microphone, or of the pole, on a face: the share of the light that is missing there.
    static func shadow(on face: Landmarks, tip: SIMD3<Float>, end: SIMD3<Float>, lamps: [FilmLight]) -> Double {
        var all = 0.0, lost = 0.0
        for lamp in lamps where lamp.isOn {
            let reach = Double(simd_distance(lamp.position, face.eyes)), light = lamp.illuminance(at: reach)
            // Light from behind makes no shadow on a face.
            guard light > 0, simd_dot(lamp.position - face.eyes, face.facing) > 0 else { continue }
            all += light
            let points = [face.eyes, face.mouth, (face.eyes + face.headTop) / 2]
            let hit = points.count { point in
                let edge = point + (lamp.position - point) * 0.03
                return Rods.gap(lamp.position, edge, tip, end) < 0.05
            }
            lost += light * Double(hit) / Double(points.count)
        }
        return all > 0 ? lost / all : 0
    }
}

/// One take through the headphones: how near, how early, how quiet, and what the lens saw of it.
struct BoomWatch: Sendable {
    /// Something that was in the air while somebody spoke.
    private(set) var isSpoilt = false
    private(set) var near: [Double] = []
    /// Seconds from the first word of a line until the microphone was over whoever said it.
    private(set) var late: [Double] = []
    private(set) var dips = 0
    private(set) var dipped = 0.0
    private(set) var shaded = 0.0
    private(set) var spoken = 0.0
    private(set) var knocks = 0
    /// The player themselves were in the picture.
    private(set) var strayed = 0.0
    private var open: (since: Double, cue: Int)?
    private var cues = 0
    private var isIn = false
    private var knocked = -9.0
    private var due = 0.0

    /// One moment of a take. Says whether the lens has just caught the microphone, and whether the hands knocked on the pole.
    mutating func look(_ world: FloorWorld, _ run: SceneRun, pull: Float, plane: Bool) -> (dip: Bool, knock: Bool) {
        guard let boom = world.boom else { return (false, false) }
        let now = world.time
        var out = (dip: false, knock: false)
        if pull > 30, now - knocked > 0.7 {
            knocked = now
            knocks += 1
            out.knock = true
        }
        guard now >= due else { return out }
        due = now + 0.1
        let frame = FilmFrame(world.camera), seen = Self.isSeen(boom, frame)
        if seen {
            dipped += 0.1
            if !isIn {
                dips += 1
                out.dip = true
            }
        }
        isIn = seen
        if world.sees(world.place, frame) { strayed += 0.1 }
        guard let play = run.play else { return out }
        if play.cues.count > cues {
            if let open { late.append(now - open.since) }
            cues = play.cues.count
            open = (now, cues)
        }
        guard let speaking = world.inScene.first(where: { world.floor.isSpeaking($0) }), let face = world.people[speaking] else { return out }
        spoken += 0.1
        if plane { isSpoilt = true }
        let share = Self.share(boom, face, world.camera)
        near.append(share)
        if let since = open?.since, share > 0.55 {
            late.append(max(0, now - since - 0.1))
            open = nil
        }
        if BoomScience.shadow(on: face, tip: boom.tip, end: boom.end ?? boom.tip, lamps: world.lamps) > 0.3 { shaded += 0.1 }
        return out
    }

    /// Any of the pole that the lens can see.
    static func isSeen(_ boom: Boom, _ frame: FilmFrame) -> Bool {
        let end = boom.end ?? boom.tip
        for i in 0 ..< 6 {
            let point = boom.tip + (end - boom.tip) * (Float(i) / 6)
            guard let seen = frame.view.project(point)?.frame else { continue }
            if (0 ... 1).contains(seen.x), (0 ... 1).contains(seen.y) { return true }
        }
        return false
    }

    /// 1 when it is as near as this picture allows, and less for every hand further away.
    static func share(_ boom: Boom, _ face: Landmarks, _ camera: CameraState) -> Double {
        let over = face.mouth + face.facing * 0.22, best = Double(Booming.height(over: over, camera))
        let far = Double(simd_distance(boom.tip, face.mouth)), least = (best * best + 0.05).squareRoot()
        return TakeSheet.near(max(far, least), least, within: 0.3, gone: 1.35)
    }

    // MARK: What there is to say about it

    func notes(microphone wrong: Int, report: Double) -> [SheetNote] {
        let close = TakeSheet.mean(near), first = late.isEmpty ? 0 : TakeSheet.mean(late)
        let early = TakeSheet.mean(late.map { TakeSheet.near($0, 0, within: 0.25, gone: 1.7) })
        let clean = max(0, 1 - Double(dips) * 0.3 - dipped * 0.18 - strayed * 0.25)
        let quiet = max(0, 1 - Double(knocks) * 0.2), dark = spoken > 0 ? max(0, 1 - shaded / spoken * 2.5) : 1
        let seen = dips > 0 ? say("\(dips) times in the frame") : strayed > 0.05 ? say("\(strayed, digits: 1) seconds of you in the frame") : "Never seen".said
        var out = [
            SheetNote("Near the mouth", close, say("\(close * 100, digits: 0)% of what this frame allows"), weight: 2.5, good: "I heard them breathe. That is where the acting is.", bad: "You were a room away from them. Nearer, until Bruno complains, and then a finger back."),
            SheetNote("Out of the picture", clean, seen, weight: 2.5, good: "Bruno never saw you, and the cinema will not either.", bad: strayed > 0.4 ? "You were in the picture yourself. Look where the lens looks before you look where they speak." : "The microphone was in the picture. The best sound in the world, and nobody can use it."),
        ]
        if !late.isEmpty {
            out.append(SheetNote("On the word", early, say("\(first, digits: 1) seconds behind a line"), weight: 2, good: "You were there before they spoke. You know the scene.", bad: "You follow the voices. Learn who comes next, and be there before the word."))
        }
        out += [
            SheetNote("Quiet hands", quiet, knocks == 0 ? "Not a sound".said : say("\(knocks) knocks on the pole"), weight: 1.5, good: "Not one knock on the pole. Good hands.", bad: "I hear your hands. Swing it slowly, and do not change your grip on a word."),
            SheetNote("No shadow", dark, dark > 0.98 ? "The light is clean".said : say("\(shaded, digits: 1) seconds of shadow"), weight: 1, good: "No shadow anywhere. You came from the right side.", bad: "The pole was in front of the key, and its shadow was on a face. Come from the other side."),
            SheetNote("The right microphone", max(0, 1 - Double(wrong) * 0.5), wrong == 0 ? "At once".said : say("\(wrong) wrong ones first"), weight: 0.5, good: "The right one, without asking.", bad: "The room decides about the microphone. Listen to the room first."),
            SheetNote("An honest report", report, report > 0.9 ? "As it was".said : "Not as it was".said, weight: 1.5, good: "You told them the truth about the take. That is half of this job.", bad: "You heard it and did not say it. In the cutting room everybody will hear it."),
        ]
        return out
    }
}
