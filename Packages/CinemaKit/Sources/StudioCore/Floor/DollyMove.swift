import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// A way for the camera in a scene: to whom it goes, with which word it begins and with which one it is there, and why it moves at all.
struct DollyMove: Sendable {
    let part: String
    /// The beats of the script at which it begins and ends.
    let from: Int
    let to: Int
    /// The reason, as Bruno gives it.
    let why: String

    private init(_ part: String, _ from: Int, _ to: Int, _ why: String) { (self.part, self.from, self.to, self.why) = (part, from, to, why) }

    static let all: [String: DollyMove] = [
        "subject1": .init("a", 9, 11, "He has looked for an idea all day, and now somebody else has one. Watch how it comes to his face."),
        "secret1": .init("a", 5, 6, "He promises her the impossible, and we go to the one who has to believe it."),
        "screen1": .init("a", 0, 2, "Everybody looks at the screen, and we look at him. Be there when he understands who that is."),
        "cure1": .init("b", 1, 3, "One of them makes a speech, and the other one has been waiting for it for a whole film. Come to him slowly."),
        "suitor1": .init("b", 5, 6, "He says what he believes in, and nobody wants to hear it. So at least we come nearer."),
        "lesson1": .init("b", 1, 3, "The teacher speaks, and we go to the one who does not believe him. Then everybody knows that a question is coming."),
        "enlist1": .init("a", 4, 6, "He knows the reason, and he will not say it. Come so near that we see him hiding something."),
        "uniform1": .init("b", 4, 6, "He tells her the truth, and only we know it. That has to be a close picture."),
        "author1": .init("a", 2, 4, "He has his answer already, and he enjoys it. Come nearer until he cannot keep it to himself any longer."),
        "park1": .init("b", 9, 11, "He needs four seconds until he can lie to her. We want to be there when he begins."),
        "murder1": .init("b", 5, 8, "Two words turn this film round. Be there before he says them, and stand still when he does."),
        "ring1": .init("a", 5, 6, "She talks, and we look at the one whom it hits."),
        "thousand1": .init("a", 1, 3, "He offers a fortune, and nobody answers. The nearer we come, the louder that silence is."),
        "mask1": .init("a", 2, 5, "He plays, and he looks at his keys. We go to the one who looks at him, and we arrive when she makes up her mind."),
        "oath1": .init("b", 1, 3, "He gives her the world back, and he takes it away again in the next sentence. Be near him when he changes."),
        "rooftop1": .init("a", 3, 5, "Fear makes a face small. Come to it slowly, as if somebody were listening."),
        "arrival1": .init("b", 15, 17, "He stands high on the stairs, and we look up at him. Come nearer from below: with every step he grows, and we get smaller."),
        "alive1": .init("a", 4, 10, "He whispers it, and in the end he screams it. Come to him as his voice does: slowly at first, and then you are quite near."),
        "star1": .init("a", 10, 13, "She says two sentences, and they change everything. Begin when she begins, and do not stop before she has stopped smiling."),
        "flower1": .init("a", 3, 9, "She laughs, and then she does not laugh any more. Come to her so slowly that nobody can say when that was."),
        "cemetery1": .init("a", 4, 8, "He is playing, and she is not. With every step nearer it is less of a joke."),
    ]

    /// For a scene without one of its own: the longest stretch in which nobody walks, towards whoever listens at its end.
    static func of(_ script: ScriptScene) -> DollyMove {
        if let known = all[script.id] { return known }
        var best = 0 ..< 1, start = 0
        for i in 0 ... script.beats.count {
            if i < script.beats.count, case .walk = script.beats[i].kind {} else if i < script.beats.count { continue }
            if i - start > best.count { best = start ..< i }
            start = i + 1
        }
        let lines = best.filter { i in if script.beats.indices.contains(i), case .line = script.beats[i].kind { true } else { false } }
        let from = lines.dropFirst(lines.count / 3).first ?? best.lowerBound, to = lines.first { $0 > from + 1 } ?? lines.last ?? from
        return DollyMove(script.beats[to].part, from, to, "We come nearer, because something changes here.")
    }

    // MARK: Words

    private static func opening(_ line: String) -> String {
        let words = line.split(separator: " ")
        return words.count > 6 ? words.prefix(5).joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ",.;:—–")) + "…" : line
    }

    private func line(_ i: Int, _ script: ScriptScene) -> String? {
        guard script.beats.indices.contains(i), case let .line(text) = script.beats[i].kind else { return nil }
        return Self.opening(text.said)
    }

    /// With what it begins, and where it has to be when.
    func cue(_ script: ScriptScene) -> String {
        // Somebody's first step can be seen from far away, and it is nearer than the last word may be.
        if script.beats.indices.contains(from), case .walk = script.beats[from].kind {
            return say("Begin when \(Story.of(script.id).character(script.beats[from].part)) starts to walk.") + " " + arrival(script)
        }
        let first = line(from, script).map { say("Begin with “\(Self.bare($0))”.") } ?? (0 ..< from).reversed().lazy.compactMap { line($0, script) }.first.map { say("Begin as soon as “\(Self.bare($0))” is said.") } ?? "Begin with the first word.".said
        return first + " " + arrival(script)
    }

    private func arrival(_ script: ScriptScene) -> String { say("Be on the second mark at “\(Self.bare(line(to, script) ?? ""))”.") }

    /// The words without the full stop, because the sentence round them has one of its own.
    private static func bare(_ words: String) -> String { words.last == "." && !words.hasSuffix("..") ? String(words.dropLast()) : words }

    /// About how long there is for it.
    func seconds(_ script: ScriptScene) -> Double {
        let all = (from ..< max(to, from + 1)).reduce(0.0) { sum, i in
            switch script.beats[i].kind {
            case let .line(text): sum + LipSync.estimatedDuration(text.said) + 0.35
            case let .pause(seconds): sum + seconds
            case .walk: sum + 2.4
            case .lookAway: sum
            }
        }
        return min(14, max(3.4, all))
    }
}

/// Where the rails lie for it.
package struct DollyWay: Sendable {
    package var rails: Rails
    package var lens: Double
    /// How high the head stands over the floor.
    var height: Float

    /// The camera as it looks at somebody from a place on the way.
    func camera(at along: Float, on face: Landmarks, stock: CameraState) -> CameraState {
        var out = stock
        (out.focalLength, out.support) = (lens, .dolly)
        // The lens lies a little before the head, whichever way that looks.
        for _ in 0 ..< 3 {
            out.position = rails.lens(at: along, height: height, out)
            Operator.compose(&out, on: face.eyes, at: SIMD2(0.5, 0.38))
        }
        out.focusDistance = Operator.focusDistance(out, to: face.eyes)
        return out
    }

    /// The best line on the floor from which this face can be seen from the first mark to the second one: room for the rails and for whoever pushes,
    /// nobody who walks across them, and nobody in front of the lens.
    package static func find(to part: String, _ people: People, stages: [People], world: FloorWorld, stock: CameraState, shoulders: Float = 0.55) -> DollyWay? {
        guard let face = people[part] else { return nil }
        let eyes = face.eyes, middle = SIMD2(eyes.x, eyes.z), front = atan2(face.facing.x, face.facing.z), others = people.filter { $0.key != part }.map(\.value.eyes)
        var walks: [(a: SIMD2<Float>, b: SIMD2<Float>)] = []
        for (before, after) in zip(stages, stages.dropFirst()) {
            for (name, there) in after { if let was = before[name], simd_distance(was.feet, there.feet) > 0.3 { walks.append((SIMD2(was.feet.x, was.feet.z), SIMD2(there.feet.x, there.feet.z))) } }
        }
        for stage in stages { for person in stage.values { walks.append((SIMD2(person.feet.x, person.feet.z), SIMD2(person.feet.x, person.feet.z))) } }
        func gap(_ p: SIMD2<Float>) -> Float {
            walks.reduce(Float.infinity) { least, walk in
                let way = walk.b - walk.a, long = simd_length_squared(way), t = long < 1e-4 ? 0 : min(1, max(0, simd_dot(p - walk.a, way) / long))
                return min(least, simd_distance(p, walk.a + way * t))
            }
        }
        // Rails lie on a level floor, and not on stairs.
        func isOpen(_ p: SIMD2<Float>, _ radius: Float) -> Bool { world.isOpen(p, radius: radius) && world.floor.ground.isLevel(p, reach: radius) }
        var best: (way: DollyWay, cost: Float)?
        for step in 0 ..< 48 {
            let angle = Float(step) / 48 * 2 * .pi, out = SIMD2(sin(angle), cos(angle)), turned = abs(Walker.difference(front, angle))
            guard turned < 1.5 else { continue }
            for near in [Float(1.9), 1.6, 2.2, 2.6, 3.1, 3.7, 4.3, 5] {
                let to = middle + out * (near + CameraMount.axis.z + Rails.column)
                // From here on it is only a question of how far back the rails can go.
                var free: Float = 0
                while free < 2.1 {
                    let p = to + out * free
                    guard isOpen(p, Rails.side), gap(p) > 0.62 else { break }
                    free += 0.1
                }
                guard (0 ... 4).allSatisfy({ i in let p = to - out * (Float(i) * 0.15); return isOpen(p, Rails.side) && gap(p) > 0.5 }) else { continue }
                // Behind the first mark there are the end of the rails and somebody's feet.
                var room = free
                while room < free + 1.6, isOpen(to + out * room, 0.27) { room += 0.1 }
                let length = min(free - Rails.half, room - Rails.feet - 0.25, 1.8)
                guard length >= 0.8 else { continue }
                let from = to + out * length, high = max(world.floor.ground.height(at: from), world.floor.ground.height(at: to))
                let rails = Rails(from: SIMD3(from.x, high, from.y), facing: angle + .pi, length: length)
                var way = DollyWay(rails: rails, lens: 50, height: min(1.5, max(0.95, eyes.y - high - 0.05 + CameraMount.axis.y)))
                let last = way.camera(at: length, on: face, stock: stock), first = way.camera(at: 0, on: face, stock: stock)
                guard let seen = face.framed(by: last) else { continue }
                // Head and shoulders at the end of it.
                way.lens = min(100, max(24, (last.focalLength * 0.27 / max(seen.headHeight, 0.02)).rounded()))
                var cost: Float = max(0, turned - 0.75) * 1.6 + (turned < 0.12 ? 0.15 : 0) + abs(near - 1.9) * 0.25 - length * 0.8
                for camera in [first, last] {
                    // The timber round the open side of a set is as wide as the room, and there is nothing in the middle of it.
                    if AutoCrew.isBlocked(from: camera.position, to: eyes, world.manifest, seeing: ["flats"]) { cost += 4 }
                    let look = eyes - camera.position, far = simd_length(look)
                    for other in others {
                        // Half a metre beside the look is enough for a pair of shoulders.
                        let there = other - camera.position, away = simd_length(there), beside = abs(Walker.difference(atan2(look.x, look.z), atan2(there.x, there.z))) * away
                        if away < far + 0.2, beside < shoulders { cost += 2.5 }
                    }
                }
                if cost < best?.cost ?? 3.5 { best = (way, cost) }
            }
        }
        // Two people who hold each other's hands leave less room between them. Then a shoulder may stand at the edge of the picture.
        return best?.way ?? (shoulders > 0.5 ? find(to: part, people, stages: stages, world: world, stock: stock, shoulders: 0.4) : nil)
    }
}
