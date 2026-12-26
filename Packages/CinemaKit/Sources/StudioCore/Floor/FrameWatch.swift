import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// What a director wants to see in a picture, and what is wrong with the one they get.
struct FrameWish: Sendable {
    enum Fault: String, Hashable, Sendable { case lost, covered, line, shoulder, small, big, high, low, nose, away }

    let angle: AutoCrew.Angle
    /// How much of the height of the picture the face has, and where the eyes are.
    let size: Double
    let eyes: SIMD2<Double>
    /// The side of the line between the two that everybody works from.
    let side: Float?
    /// What even the best picture from here has to live with, because the room is as big as it is.
    private var given: Set<Fault> = []

    init(_ angle: AutoCrew.Angle, _ camera: CameraState, _ people: People, side: Float?) {
        (self.angle, self.side) = (angle, side)
        let seen = people[Self.part(angle, people)]?.framed(by: camera)
        size = seen?.headHeight ?? 0.2
        eyes = seen?.eyes ?? SIMD2(0.5, 0.36)
        given = Set(faults(people, camera, margin: 0))
    }

    /// Whether somebody's shoulder is in the picture that is wanted.
    var hasShoulder: Bool { !given.contains(.shoulder) }

    /// The face that a picture is for. A picture of two people is for whoever comes first in the script.
    static func part(_ angle: AutoCrew.Angle, _ people: People) -> String { angle.favours ?? people.keys.min() ?? "a" }

    /// Everybody whose face has to be in it.
    func faces(_ people: People) -> [Landmarks] { angle.favours.map { [people[$0]].compactMap(\.self) } ?? people.sorted { $0.key < $1.key }.map(\.value) }

    /// 1 where the eyes belong, and less the further away they are.
    func place(_ people: People, _ camera: CameraState) -> Double {
        let seen = faces(people).compactMap { $0.framed(by: camera) }
        guard !seen.isEmpty, seen.allSatisfy(\.isInFront) else { return 0 }
        if angle.favours == nil {
            // Two people: both inside, and as much air on the left as on the right.
            let low = seen.map(\.eyes.x).min() ?? 0, high = seen.map(\.eyes.x).max() ?? 1
            guard low > 0.02, high < 0.98 else { return 0 }
            return TakeSheet.near(low, 1 - high, within: 0.2, gone: 0.7)
        }
        return TakeSheet.near(seen[0].eyes.x, eyes.x, within: 0.09, gone: 0.36)
    }

    /// Air over the hair: a finger in a close-up, a hand in a wide shot, and never half of the picture.
    func headroom(_ people: People, _ camera: CameraState) -> Double {
        let seen = faces(people).compactMap { $0.framed(by: camera) }
        guard let top = seen.map(\.headTop.y).min(), let eyes = seen.map(\.eyes.y).min(), eyes > 0.02, eyes < 0.98 else { return 0 }
        let wanted: Double = angle == .master ? 0.2 : angle.favours == nil ? 0.16 : angle == .overA || angle == .overB ? 0.1 : 0.02
        return TakeSheet.near(top, wanted, within: angle == .master ? 0.13 : 0.08, gone: 0.34)
    }

    /// The other one stands in front of the face.
    static func isCovered(_ face: FrameSubject, by other: FrameSubject?, aspect: Double) -> Bool {
        guard let other, other.distance < face.distance - 0.2 else { return false }
        let width = (other.headHeight * 0.33 + face.headHeight * 0.1) / aspect
        return abs(other.eyes.x - face.eyes.x) < width && other.headTop.y < face.eyes.y && other.eyes.y + other.headHeight > face.eyes.y
    }

    /// The first thing that a director would say about it. Nil when there is nothing to say.
    func fault(_ people: People, _ camera: CameraState) -> Fault? { faults(people, camera).first { !given.contains($0) } }

    /// Everything that is wrong with a picture, the worst thing first.
    private func faults(_ people: People, _ camera: CameraState, margin: Double = 0.14) -> [Fault] {
        let name = Self.part(angle, people), inside = 0.03 ... 0.97
        guard let face = people[name], let seen = face.framed(by: camera), seen.isInFront, inside.contains(seen.eyes.x), inside.contains(seen.eyes.y) else { return [.lost] }
        var out: [Fault] = []
        let other = people.first { $0.key != name }?.value, theirs = other?.framed(by: camera)
        if let side, let a = people["a"], let b = people["b"] {
            let across = AutoCrew.across(a, b) * side, middle = (a.eyes + b.eyes) / 2
            if simd_dot(across, camera.position - middle) < -0.12 { out.append(.line) }
        }
        if Self.isCovered(seen, by: theirs, aspect: camera.aspect.rawValue) { out.append(.covered) }
        if angle == .master, let theirs, !(0.02 ... 0.98).contains(theirs.eyes.x) { out.append(.lost) }
        // From behind there is no face.
        if simd_dot(face.facing, simd_normalize(camera.position - face.eyes)) < 0.15 { out.append(.away) }
        if angle == .overA || angle == .overB, let theirs {
            let isThere = theirs.isInFront && theirs.distance < seen.distance && (-margin ... 1 + margin).contains(theirs.eyes.x)
            if !isThere { out.append(.shoulder) }
        }
        let share = seen.headHeight / max(size, 1e-3)
        if share < 0.66 { out.append(.small) }
        if share > 1.55 { out.append(.big) }
        if headroom(people, camera) < 0.55 { out.append(seen.headTop.y < (angle == .closeA || angle == .closeB ? -0.02 : 0.05) ? .low : .high) }
        if place(people, camera) < 0.55 { out.append(.nose) }
        return out
    }
}

/// One take through the finder, looked at ten times a second.
struct FrameWatch: Sendable {
    private(set) var place: [Double] = []
    private(set) var headroom: [Double] = []
    private(set) var size: [Double] = []
    /// Degrees a second that the picture moved while nobody walked, and how it kept up while somebody did.
    private(set) var shake: [Double] = []
    private(set) var chase: [Double] = []
    private(set) var lost = 0.0
    private(set) var covered = 0.0
    private(set) var seconds = 0.0
    private(set) var strays: Set<String> = []
    private var last: SIMD2<Float>?
    private var due = 0.0

    mutating func look(_ world: FloorWorld, _ people: People, _ wish: FrameWish) {
        guard world.time >= due else { return }
        due = world.time + 0.1
        seconds += 0.1
        let camera = world.camera, aim = SIMD2(camera.yaw, camera.pitch)
        let speeds = world.inScene.map { world.floor[$0]?.walker.speed ?? 0 }, isWalking = (speeds.max() ?? 0) > 0.35
        let right = wish.place(people, camera)
        if let last {
            let turn = SIMD2(Walker.difference(last.x, aim.x), aim.y - last.y), speed = Double(simd_length(turn)) * 10 * 180 / .pi
            if isWalking { chase.append(right) } else { shake.append(speed) }
        }
        last = aim
        place.append(right)
        headroom.append(wish.headroom(people, camera))
        let name = FrameWish.part(wish.angle, people)
        if let seen = people[name]?.framed(by: camera), seen.isInFront, (0 ... 1).contains(seen.eyes.x), (0 ... 1).contains(seen.eyes.y) {
            let share = seen.headHeight / max(wish.size, 1e-3)
            // Who comes nearer gets bigger. That is no mistake.
            size.append(TakeSheet.near(log2(share), 0, within: isWalking ? 0.8 : 0.45, gone: 1.6))
            if FrameWish.isCovered(seen, by: people.first { $0.key != name }?.value.framed(by: camera), aspect: camera.aspect.rawValue) { covered += 0.1 }
        } else {
            lost += 0.1
            size.append(0)
        }
        strays.formUnion(world.intruders.filter { $0 != FloorWorld.player })
    }

    // MARK: What there is to say about it

    /// `glass` is how well the lens suits the picture, from 0 to 1.
    func notes(glass: Double) -> [SheetNote] {
        let inside = max(0, 1 - (lost + covered) / max(seconds, 0.1) * 2.2), room = TakeSheet.mean(place), top = TakeSheet.mean(headroom)
        let sorted = shake.sorted(), jitter = sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, sorted.count * 8 / 10)]
        let calm = TakeSheet.near(jitter, 0, within: 4, gone: 26), follow = TakeSheet.mean(chase)
        var out = [
            SheetNote(
                "Never lost them", inside, lost + covered < 0.15 ? "In the picture all the time".said : say("\(lost + covered, digits: 1) seconds without the face"), weight: 2.5,
                good: "You had them all the time. I forgot that there was a camera.", bad: covered > lost ? "One of them stood in front of the other. A small step to the side, before the word." : "You lost them. Know where they go, and be there before they are."
            ),
            SheetNote("Looking room", room, say("\(room * 100, digits: 0)% where it belongs"), weight: 2, good: "Room in front of the eyes. They look somewhere, and I want to see where.", bad: "They look against the edge of the picture. Leave them room in front of their eyes."),
            SheetNote("Headroom", top, say("\(top * 100, digits: 0)% where it belongs"), weight: 1.5, good: "The right air over the hair, all the way.", bad: "Look at the top of the picture. A finger over the hair, not a hand, and never through the forehead."),
            SheetNote("The size of it", TakeSheet.mean(size), say("\(TakeSheet.mean(size) * 100, digits: 0)% as it was asked for"), weight: 1, good: "The size that Frank wanted, to the end.", bad: "The picture was not the size that Frank asked for. Your feet decide about that, not the lens."),
            SheetNote("A quiet hand", calm, say("\(jitter, digits: 0)° a second while they stood"), weight: 2, good: "She breathed with you, and nothing shook. That is a shoulder.", bad: "Too restless. Breathe out, knees soft, and move only when they do."),
        ]
        if !chase.isEmpty {
            out.append(SheetNote("With the movement", follow, say("\(follow * 100, digits: 0)% while they walked"), weight: 1.5, good: "You went with them and not after them.", bad: "You ran after them. Start when their shoulder turns, and stop a little after them."))
        }
        out.append(SheetNote("The right lens", glass, glass > 0.9 ? "The one for this picture".said : "Another one would do more".said, weight: 0.75, good: "The right glass for it.", bad: "A picture begins with the lens. This one wanted another one."))
        return out
    }
}
