import Foundation
import simd

/// An actor's bones, body parts and face shapes, as cooked by the asset pipeline.
public struct ActorManifest: Codable, Sendable {
    public struct Bone: Codable, Sendable {
        public var name: String
        public var parent: Int
        public var position: SIMD3<Float>
        /// Quaternion x, y, z, w.
        public var rotation: SIMD4<Float>
    }

    public struct Submesh: Codable, Sendable {
        public var name: String
        public var model: String
        public var texture: String
        public var indexStart: Int
        public var indexCount: Int
        /// What shines by itself, as a flame does: candelas per square metre in red, green and blue.
        public var glow: SIMD3<Float>?
    }

    /// Something that somebody has in the right hand all the time, a candle for one. It stands upright whatever the arm does.
    public struct Carried: Codable, Sendable {
        /// The bone that it hangs on.
        public var bone: String
        /// Where the hand holds it as long as it is not wanted elsewhere: left, up and ahead, seen from the feet.
        public var at: SIMD3<Float>
        /// Where its flame is, seen from the palm, and how much light comes from there.
        public var flame: SIMD3<Float>?
        public var lumens: Double?
    }

    public var id: String
    public var source: String
    public var height: Float
    public var bones: [Bone]
    public var submeshes: [Submesh]
    public var vertexCount: Int
    public var indexCount: Int
    public var morphCount: Int
    public var morphNames: [String]
    public var skinTone: SIMD3<Float>
    public var carries: Carried?

    /// Where the flame is that somebody carries in this pose.
    public func flame(in pose: BodyPose) -> SIMD3<Float>? {
        guard let carries, let flame = carries.flame, let bone = bones.firstIndex(where: { $0.name == carries.bone }) else { return nil }
        return pose.positions[bone] + pose.rotations[bone].act(flame)
    }
}

/// Position and direction of every bone at one moment, in set space.
public struct BodyPose: Sendable {
    public var positions: [SIMD3<Float>]
    public var rotations: [simd_quatf]
    /// Weight of each face shape, 0...1.
    public var morphs: [Float]
    /// Whose head and clothes are drawn on these bones, if it is not who plays: an actor who has taken off a mask.
    public var cast: String?
}

/// The motion-capture library: bone rotations sampled at a fixed rate.
public final class ClipLibrary: Sendable {
    public struct Clip: Codable, Sendable {
        public var name: String
        public var frames: Int
        public var speed: Float
        public var loops: Bool
        public var strikes: [Double]
        public var offset: Int
        /// When the left foot comes down, so that two gaits can walk in step.
        public var left: Double?
        /// The way over the floor that belongs to the clip: metres to the left, metres ahead, and the turn.
        public var way: [[Float]]?
    }

    struct Index: Codable {
        var rate: Double
        var bones: [String]
        var clips: [Clip]
    }

    public let rate: Double
    public let bones: [String]
    public let clips: [String: Clip]
    private let data: Data

    public init(index: Data, data: Data) throws {
        let decoded = try JSONDecoder().decode(Index.self, from: index)
        rate = decoded.rate
        bones = decoded.bones
        clips = Dictionary(uniqueKeysWithValues: decoded.clips.map { ($0.name, $0) })
        self.data = data
    }

    public convenience init(folder: URL) throws {
        try self.init(
            index: Data(contentsOf: folder.appending(path: "clips.json")),
            data: Data(contentsOf: folder.appending(path: "clips.bin"), options: .mappedIfSafe)
        )
    }

    public func duration(_ name: String) -> Double {
        guard let clip = clips[name] else { return 1 }
        return Double(clip.frames - 1) / rate
    }

    /// How far a clip that goes somewhere has gone, and how far it has turned.
    public func way(_ name: String, at time: Double) -> SIMD3<Float> {
        guard let way = clips[name]?.way, way.count > 1 else { return .zero }
        let x = min(max(time * rate, 0), Double(way.count - 1)), i = min(Int(x), way.count - 2), t = Float(x - Double(i))
        let a = SIMD3(way[i][0], way[i][1], way[i][2]), b = SIMD3(way[i + 1][0], way[i + 1][1], way[i + 1][2])
        return a + (b - a) * t
    }

    /// Seconds in which both feet come down once, and when in the clip the left one does.
    public func gait(_ name: String) -> (cycle: Double, left: Double, speed: Double) {
        guard let clip = clips[name], clip.speed > 0 else { return (1.1, 0, 1.1) }
        let pairs = max(1, clip.strikes.count / 2)
        return (Double(clip.frames - 1) / rate / Double(pairs), clip.left ?? clip.strikes.first ?? 0, Double(clip.speed))
    }

    /// Hip position and local bone rotations at a time. Clips repeat, fading over the join when they are not loops.
    public func sample(_ name: String, at time: Double) -> (root: SIMD3<Float>, rotations: [simd_quatf]) {
        guard let clip = clips[name], clip.frames > 1 else {
            return (SIMD3(0, 0.9, 0), Array(repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: bones.count))
        }
        let length = Double(clip.frames - 1) / rate
        if clip.loops {
            return raw(clip, at: time.truncatingRemainder(dividingBy: length) + (time < 0 ? length : 0))
        }
        // Whoever has sat down stays down.
        if clip.way != nil { return raw(clip, at: time) }
        let fade = min(0.8, length / 3), cycle = length - fade
        var t = time.truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        let main = raw(clip, at: t)
        guard t < fade, time >= cycle else { return main }
        let tail = raw(clip, at: t + cycle)
        let x = Float(t / fade), w = x * x * (3 - 2 * x)
        return (simd_mix(tail.root, main.root, SIMD3(repeating: w)),
                zip(tail.rotations, main.rotations).map { simd_slerp($0, $1, w) })
    }

    private func raw(_ clip: Clip, at time: Double) -> (root: SIMD3<Float>, rotations: [simd_quatf]) {
        let x = min(max(time * rate, 0), Double(clip.frames - 1))
        let i = min(Int(x), clip.frames - 2), t = Float(x - Double(i))
        return data.withUnsafeBytes { bytes in
            let base = bytes.baseAddress! + clip.offset
            func root(_ frame: Int) -> SIMD3<Float> {
                let p = base + frame * 12
                return SIMD3(p.loadUnaligned(as: Float.self), p.loadUnaligned(fromByteOffset: 4, as: Float.self),
                             p.loadUnaligned(fromByteOffset: 8, as: Float.self))
            }
            let rotationBase = base + clip.frames * 12
            func rotation(_ frame: Int, _ bone: Int) -> SIMD4<Float> {
                let p = rotationBase + (frame * bones.count + bone) * 8
                return SIMD4<Float>(p.loadUnaligned(as: SIMD4<Int16>.self)) / 32767
            }
            let rotations = bones.indices.map { bone in
                let a = rotation(i, bone), b = rotation(i + 1, bone)
                return simd_quatf(vector: simd_normalize(a + (b - a) * t))
            }
            return (simd_mix(root(i), root(i + 1), SIMD3(repeating: t)), rotations)
        }
    }
}

/// Fits the clip library to one actor's body and works out poses.
public final class ActorRig: Sendable {
    public let manifest: ActorManifest
    public let restPositions: [SIMD3<Float>]
    public let restRotations: [simd_quatf]
    let localOffsets: [SIMD3<Float>]
    let localRest: [simd_quatf]
    let clipBone: [Int]
    let legScale: Float
    public let pelvis: Int, spine: Int, chest: Int, neck: Int, head: Int, leftEye: Int, rightEye: Int, leftHand: Int, rightHand: Int
    public let leftFoot: Int, rightFoot: Int
    /// Shoulder, elbow and hand of both arms, and everything above the hips.
    let leftArm: [Int], rightArm: [Int], upper: [Bool]
    /// Hip, knee, ankle and ball of both legs.
    public let legs: [[Int]]
    /// Every joint of the fingers, from the palm outwards, and how far it bends round something as thick as a pole.
    let leftFingers: [(bone: Int, bend: Float)], rightFingers: [(bone: Int, bend: Float)]
    /// Cheek, corner of the mouth, brow and shoulder of both sides, and the middle between the brows.
    let leftFace: [Int], rightFace: [Int], brow: Int
    let carried: Int?

    public init(manifest: ActorManifest, clipBones: [String]) {
        self.manifest = manifest
        let positions = manifest.bones.map(\.position)
        let rotations = manifest.bones.map { simd_quatf(vector: simd_normalize($0.rotation)) }
        restPositions = positions
        restRotations = rotations
        localOffsets = manifest.bones.enumerated().map { i, bone in
            bone.parent < 0 ? positions[i] : rotations[bone.parent].inverse.act(positions[i] - positions[bone.parent])
        }
        localRest = manifest.bones.enumerated().map { i, bone in
            bone.parent < 0 ? rotations[i] : rotations[bone.parent].inverse * rotations[i]
        }
        let lookup = Dictionary(uniqueKeysWithValues: clipBones.enumerated().map { ($1, $0) })
        clipBone = manifest.bones.map { lookup[$0.name] ?? -1 }
        func bone(_ name: String) -> Int { manifest.bones.firstIndex { $0.name == name } ?? 0 }
        pelvis = bone("Pelvis")
        spine = bone("Spine1")
        chest = bone("Spine2")
        neck = bone("Neck")
        head = bone("Head")
        leftEye = bone("LEye")
        rightEye = bone("REye")
        leftHand = bone("L Hand")
        rightHand = bone("R Hand")
        leftFoot = bone("L Foot")
        rightFoot = bone("R Foot")
        leftArm = ["L UpperArm", "L Forearm", "L Hand"].map(bone)
        rightArm = ["R UpperArm", "R Forearm", "R Hand"].map(bone)
        legs = ["L", "R"].map { side in ["Thigh", "Calf", "Foot", "Toe0"].map { bone("\(side) \($0)") } }
        func fingers(_ side: String) -> [(bone: Int, bend: Float)] {
            var out: [(bone: Int, bend: Float)] = []
            for (i, one) in manifest.bones.enumerated() where one.parent >= 0 && one.name.hasPrefix("\(side) Finger") {
                let name = String(one.name.dropFirst("\(side) Finger".count)), isThumb = name.hasPrefix("0")
                let bend: Float = name.count == 1 ? (isThumb ? 0.2 : 1.0) : name.hasSuffix("1") ? (isThumb ? 0.55 : 1.3) : (isThumb ? 0.7 : 0.8)
                out.append((i, bend))
            }
            return out
        }
        leftFingers = fingers("L")
        rightFingers = fingers("R")
        leftFace = ["LCheek", "LMouthCorner", "LInnerEyebrow", "L UpperArm"].map(bone)
        rightFace = ["RCheek", "RMouthCorner", "RInnerEyebrow", "R UpperArm"].map(bone)
        brow = bone("MMiddleEyebrow")
        carried = manifest.carries.map { bone($0.bone) }
        let first = bone("Spine1")
        var above = [Bool](repeating: false, count: manifest.bones.count)
        for (i, bone) in manifest.bones.enumerated() { above[i] = i == first || (bone.parent >= 0 && above[bone.parent]) }
        upper = above
        legScale = positions[pelvis].y / 0.895
    }

    public struct Blend: Sendable {
        public var clip: String
        public var time: Double
        public var weight: Float

        public init(clip: String, time: Double, weight: Float) {
            self.clip = clip
            self.time = time
            self.weight = weight
        }
    }

    /// Where a hand has to be, in the space of the set, and how firmly.
    public struct Reach: Sendable {
        public var hand: ActorTrack.Grasp.Hand
        public var target: SIMD3<Float>
        public var weight: Float
        /// Which way the thing runs that the hand closes round. Nil for a hand that only lies on it.
        public var along: SIMD3<Float>?
        /// How far the hand is closed round it: 0 while it is still open.
        public var grip: Float

        public init(hand: ActorTrack.Grasp.Hand, target: SIMD3<Float>, weight: Float, along: SIMD3<Float>? = nil, grip: Float = 1) {
            self.hand = hand
            self.grip = grip
            self.target = target
            self.weight = weight
            self.along = along
        }
    }

    /// Where the actor looks, and how strongly the head follows the eyes.
    public struct Look: Sendable {
        public var target: SIMD3<Float>
        public var headWeight: Float
        public var eyeWeight: Float

        public init(target: SIMD3<Float>, headWeight: Float, eyeWeight: Float) {
            self.target = target
            self.headWeight = headWeight
            self.eyeWeight = eyeWeight
        }
    }

    /// From the space of a body into the room. Whoever lies on their back looks up, and their head is where their back was.
    static func turn(_ facing: Float, lies: Bool) -> simd_quatf {
        let upright = simd_quatf(angle: facing, axis: SIMD3(0, 1, 0))
        return lies ? upright * simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0)) : upright
    }

    public func pose(
        blends: [Blend], over gestures: [Blend] = [], library: ClipLibrary, position: SIMD3<Float>, facing: Float, lean: Float = 0, lies: Bool = false, look: Look?, reaches: [Reach] = [], grip: Float? = nil, treads: [Tread] = [], footing: Footing? = nil, morphs: [Float]
    ) -> BodyPose {
        var root = SIMD3<Float>.zero
        var local: [simd_quatf]?
        var total: Float = 0
        for blend in blends where blend.weight > 0.001 {
            let s = library.sample(blend.clip, at: blend.time)
            total += blend.weight
            let w = blend.weight / total
            if let current = local {
                local = zip(current, s.rotations).map { simd_slerp($0, $1, w) }
                root = simd_mix(root, s.root, SIMD3(repeating: w))
            } else {
                local = s.rotations
                root = s.root
            }
        }
        // What the arms do while the legs walk on.
        for gesture in gestures where gesture.weight > 0.001 {
            guard var current = local else { continue }
            let s = library.sample(gesture.clip, at: gesture.time)
            for (i, slot) in clipBone.enumerated() where upper[i] && slot >= 0 { current[slot] = simd_slerp(current[slot], s.rotations[slot], gesture.weight) }
            local = current
        }
        let turn = Self.turn(facing, lies: lies)
        let count = manifest.bones.count
        var positions = [SIMD3<Float>](repeating: .zero, count: count)
        var rotations = [simd_quatf](repeating: turn, count: count)
        let source = local ?? []

        func resolve(_ i: Int, _ rotation: simd_quatf? = nil) {
            let parent = manifest.bones[i].parent
            let own = rotation ?? (clipBone[i] >= 0 && !source.isEmpty ? source[clipBone[i]] : localRest[i])
            if parent < 0 {
                rotations[i] = turn * own
                positions[i] = position + turn.act(root * legScale)
            } else {
                rotations[i] = rotations[parent] * own
                positions[i] = positions[parent] + rotations[parent].act(localOffsets[i])
            }
        }
        for i in 0 ..< count { resolve(i) }

        if !treads.isEmpty { stand(on: treads, footing, position: position, ahead: turn.act(SIMD3(0, 0, 1)), positions: &positions, rotations: &rotations) }

        // Whoever leans forward bends a little in every joint of the back.
        if abs(lean) > 0.001 {
            for (bone, share) in [(spine, Float(0.55)), (chest, 0.35), (neck, 0.1)] { turnOver(bone, by: simd_quatf(angle: lean * share, axis: turn.act(SIMD3(1, 0, 0))), positions: &positions, rotations: &rotations) }
        }
        if let look {
            aim(bones: [(spine, 0.12), (chest, 0.14), (neck, 0.35), (head, 1)], look: look, positions: &positions, rotations: &rotations)
            for eye in [leftEye, rightEye] {
                let forward = rotations[eye].act(restRotations[eye].inverse.act(SIMD3(0, 0, 1)))
                let wanted = simd_normalize(look.target - positions[eye])
                rotations[eye] = Self.turn(from: forward, to: wanted, limit: 0.5, weight: look.eyeWeight) * rotations[eye]
            }
        }
        var reaches = reaches
        if let carries = manifest.carries {
            // The hand that has something in it never lets go of it. It only goes elsewhere with it. Whoever has just been given it closes the hand first.
            let own = position + turn.act(carries.at), other = reaches.first { $0.hand == .right }
            if other?.along == nil {
                reaches.removeAll { $0.hand == .right }
                reaches.append(Reach(hand: .right, target: own + ((other?.target ?? own) - own) * (other?.weight ?? 0), weight: max(grip ?? 1, other?.weight ?? 0), along: SIMD3(0, 1, 0), grip: grip ?? 1))
            }
        } else if let grip, grip > 0, let i = reaches.firstIndex(where: { $0.hand == .right && $0.along == nil }) {
            // And whoever has just given it away opens the hand again.
            (reaches[i].along, reaches[i].grip) = (SIMD3(0, 1, 0), grip)
        }
        for reach in reaches where reach.weight > 0.001 { hold(reach, positions: &positions, rotations: &rotations, turn: turn) }
        if let carried { (positions[carried], rotations[carried]) = (positions[rightHand] + rotations[rightHand].act(Self.palm), turn * restRotations[carried]) }
        return BodyPose(positions: positions, rotations: rotations, morphs: morphs)
    }

    /// The middle of what a closed hand holds, seen from the wrist: along the fingers, and out of the palm.
    private static let palm = SIMD3<Float>(0.082, 0.024, 0)

    /// A hand goes to a thing. When the thing runs through it, the palm comes to lie on it and the fingers close.
    private func hold(_ reach: Reach, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf], turn: simd_quatf) {
        let hand = reach.hand == .left ? leftHand : rightHand, from = positions[hand]
        stretch(reach.hand, to: from + (reach.target - from) * reach.weight, positions: &positions, rotations: &rotations, turn: turn)
        guard let along = reach.along, simd_length(along) > 1e-4 else { return }
        let first = palm(reach.hand, on: simd_normalize(along), positions, rotations)
        // From the wrist to the middle of the palm, and half as thick as the thing is.
        let wrist = reach.target - first * Self.palm * reach.grip
        stretch(reach.hand, to: from + (wrist - from) * reach.weight, positions: &positions, rotations: &rotations, turn: turn)
        let lie = simd_quatf(palm(reach.hand, on: simd_normalize(along), positions, rotations)), fingers = reach.hand == .left ? leftFingers : rightFingers
        let bends = fingers.map { rotations[manifest.bones[$0.bone].parent].inverse * rotations[$0.bone] }
        rotations[hand] = simd_slerp(rotations[hand], lie, reach.weight * reach.grip)
        for (finger, bend) in zip(fingers, bends) {
            let parent = manifest.bones[finger.bone].parent
            let closed = localRest[finger.bone] * simd_quatf(angle: finger.bend, axis: SIMD3(0, 0, 1))
            rotations[finger.bone] = rotations[parent] * simd_slerp(bend, closed, reach.weight * reach.grip)
            positions[finger.bone] = positions[parent] + rotations[parent].act(localOffsets[finger.bone])
        }
    }

    /// How a hand lies on something that runs along a line: the fingers go on from the arm as straight as that allows, and the
    /// palm stays on the side where it is. Fingers, palm and the edge of the hand are the axes of every hand here.
    private func palm(_ hand: ActorTrack.Grasp.Hand, on line: SIMD3<Float>, _ positions: [SIMD3<Float>], _ rotations: [simd_quatf]) -> simd_float3x3 {
        let arm = hand == .left ? leftArm : rightArm, now = rotations[arm[2]]
        let edge = simd_dot(now.act(SIMD3(0, 0, 1)), line) < 0 ? -line : line
        var ahead = positions[arm[2]] - positions[arm[1]]
        ahead -= edge * simd_dot(ahead, edge)
        if simd_length(ahead) < 0.04 {
            ahead = now.act(SIMD3(1, 0, 0))
            ahead -= edge * simd_dot(ahead, edge)
        }
        ahead = simd_length(ahead) > 1e-4 ? simd_normalize(ahead) : simd_normalize(simd_cross(SIMD3(0, 1, 0.01), edge))
        return simd_float3x3(ahead, simd_cross(edge, ahead), edge)
    }

    /// Bends an arm so that its hand gets where it has to be. The elbow stays low and a little out, as elbows do.
    private func stretch(_ hand: ActorTrack.Grasp.Hand, to wanted: SIMD3<Float>, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf], turn: simd_quatf) {
        let arm = hand == .left ? leftArm : rightArm, side: Float = hand == .left ? 1 : -1
        let shoulder = positions[arm[0]], elbow = positions[arm[1]], hand = positions[arm[2]]
        let upperLength = simd_distance(shoulder, elbow), lowerLength = simd_distance(elbow, hand)
        var way = wanted - shoulder
        let far = min(max(simd_length(way), abs(upperLength - lowerLength) + 0.02), (upperLength + lowerLength) * 0.995)
        guard simd_length(way) > 1e-4 else { return }
        way = simd_normalize(way)
        // Two sides and the third: how far along the way the elbow lies, and how far beside it.
        let along = (upperLength * upperLength - lowerLength * lowerLength + far * far) / (2 * far)
        let beside = max(0, upperLength * upperLength - along * along).squareRoot()
        let low = turn.act(SIMD3(side * 0.55, -1, -0.25))
        var out = low - way * simd_dot(low, way)
        out = simd_length(out) > 1e-4 ? simd_normalize(out) : SIMD3(0, -1, 0)
        let newElbow = shoulder + way * along + out * beside, newHand = shoulder + way * far
        swing(arm[0], from: elbow - shoulder, to: newElbow - shoulder, positions: &positions, rotations: &rotations)
        swing(arm[1], from: positions[arm[2]] - positions[arm[1]], to: newHand - positions[arm[1]], positions: &positions, rotations: &rotations)
    }

    /// Puts both feet on the steps under them. Whoever goes up or down bends their knees a little more than on level floor.
    private func stand(on treads: [Tread], _ footing: Footing?, position: SIMD3<Float>, ahead: SIMD3<Float>, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf]) {
        let share = footing?.weight ?? 0
        let wanted = legs.enumerated().map { i, leg -> SIMD3<Float> in
            let ankle = positions[leg[2]], ball = simd_mix(ankle, positions[leg[3]], SIMD3(repeating: 0.5))
            // A foot in the air is on its way from one step to the next. One that carries somebody is on one of them.
            let lift = max(0, ankle.y - position.y - restPositions[leg[2]].y)
            let ground = treads.slope(at: SIMD2(ball.x, ball.z), along: SIMD2(ahead.x, ahead.z), over: min(0.3, lift * 3))
            let own = SIMD3(ankle.x, ground + ankle.y - position.y, ankle.z)
            return footing.map { simd_mix(own, (i == 0 ? $0.left : $0.right).ankle, SIMD3(repeating: share)) } ?? own
        }
        for i in positions.indices { positions[i].y -= 0.07 * legScale * share }
        for (i, leg) in legs.enumerated() where simd_distance(positions[leg[2]], wanted[i]) > 1e-4 {
            bend(leg, to: wanted[i], ahead: ahead, positions: &positions, rotations: &rotations)
            guard let footing, share > 0.01 else { continue }
            // The sole lies flat on the step, or stands on its toes.
            let heel = (i == 0 ? footing.left : footing.right).heel, flat = simd_quatf(angle: atan2(ahead.x, ahead.z), axis: SIMD3(0, 1, 0)) * restRotations[leg[2]]
            let tipped = simd_quatf(angle: asin(min(heel / 0.14, 0.8)), axis: simd_normalize(simd_cross(SIMD3(0, 1, 0), ahead))) * flat
            turnOver(leg[2], by: simd_slerp(rotations[leg[2]], tipped, share) * rotations[leg[2]].inverse, positions: &positions, rotations: &rotations)
        }
    }

    /// Bends a leg so that its ankle gets where it has to be. The knee stays on the side where it was, and the sole as it lay.
    private func bend(_ leg: [Int], to wanted: SIMD3<Float>, ahead: SIMD3<Float>, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf]) {
        let hip = positions[leg[0]], knee = positions[leg[1]], sole = rotations[leg[2]]
        let thigh = simd_distance(hip, knee), shin = simd_distance(knee, positions[leg[2]])
        guard simd_distance(wanted, hip) > 1e-4 else { return }
        let far = min(max(simd_distance(wanted, hip), abs(thigh - shin) + 0.02), (thigh + shin) * 0.999), way = simd_normalize(wanted - hip)
        let along = (thigh * thigh - shin * shin + far * far) / (2 * far), beside = max(0, thigh * thigh - along * along).squareRoot()
        var out = knee - hip + ahead * 0.05
        out -= way * simd_dot(out, way)
        out = simd_length(out) > 1e-4 ? simd_normalize(out) : ahead
        swing(leg[0], from: knee - hip, to: way * along + out * beside, positions: &positions, rotations: &rotations)
        swing(leg[1], from: positions[leg[2]] - positions[leg[1]], to: hip + way * far - positions[leg[1]], positions: &positions, rotations: &rotations)
        turnOver(leg[2], by: sole * rotations[leg[2]].inverse, positions: &positions, rotations: &rotations)
    }

    /// Turns a bone and everything that hangs from it.
    private func swing(_ bone: Int, from a: SIMD3<Float>, to b: SIMD3<Float>, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf]) {
        guard simd_length(a) > 1e-5, simd_length(b) > 1e-5 else { return }
        turnOver(bone, by: Self.turn(from: simd_normalize(a), to: simd_normalize(b), limit: .pi, weight: 1), positions: &positions, rotations: &rotations)
    }

    private func turnOver(_ bone: Int, by q: simd_quatf, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf]) {
        let pivot = positions[bone]
        for i in bone ..< manifest.bones.count where i == bone || isDescendant(i, of: bone) {
            positions[i] = pivot + q.act(positions[i] - pivot)
            rotations[i] = q * rotations[i]
        }
    }

    private func aim(
        bones: [(index: Int, share: Float)], look: Look, positions: inout [SIMD3<Float>], rotations: inout [simd_quatf]
    ) {
        for (index, share) in bones {
            let forward = rotations[head].act(restRotations[head].inverse.act(SIMD3(0, 0, 1)))
            let eyeLevel = positions[head] + rotations[head].act(restRotations[head].inverse.act(SIMD3(0, 0.09, 0.05)))
            let wanted = simd_normalize(look.target - eyeLevel)
            let limit: Float = index == head ? 0.75 : 0.5
            let q = Self.turn(from: forward, to: wanted, limit: limit, weight: share * look.headWeight)
            turnOver(index, by: q, positions: &positions, rotations: &rotations)
        }
    }

    private func isDescendant(_ bone: Int, of ancestor: Int) -> Bool {
        var i = manifest.bones[bone].parent
        while i >= 0 {
            if i == ancestor { return true }
            i = manifest.bones[i].parent
        }
        return false
    }

    static func turn(from a: SIMD3<Float>, to b: SIMD3<Float>, limit: Float, weight: Float) -> simd_quatf {
        let axis = simd_cross(a, b), sine = simd_length(axis)
        guard sine > 1e-4 else { return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }
        let angle = atan2(sine, simd_dot(a, b))
        return simd_quatf(angle: min(angle, limit) * weight, axis: axis / sine)
    }

    /// Matrices that carry rest-pose vertices to the pose.
    public func skinning(_ pose: BodyPose) -> [simd_float4x4] {
        manifest.bones.indices.map { i in
            let rotation = pose.rotations[i] * restRotations[i].inverse
            return simd_float4x4(position: pose.positions[i] - rotation.act(restPositions[i]), rotation: rotation)
        }
    }

    /// Points a camera crew cares about.
    public func landmarks(_ pose: BodyPose) -> Landmarks {
        let turn = pose.rotations[head] * restRotations[head].inverse
        let base = pose.positions[head]
        let eyes = (pose.positions[leftEye] + pose.positions[rightEye]) / 2
        let top = manifest.height - restPositions[head].y
        func side(_ bones: [Int]) -> Landmarks.Face.Side {
            // These bones lie in the skin, but the one of the arm lies in the joint, and over it are muscle and cloth.
            let arm = pose.positions[bones[3]], neck = pose.positions[neck], cloth: Float = manifest.source.contains("Female") ? 0.056 : 0.072
            return .init(cheek: pose.positions[bones[0]], mouth: pose.positions[bones[1]], brow: pose.positions[bones[2]], shoulder: simd_mix(neck, arm, SIMD3(0.75, 1, 0.75)) + SIMD3(0, cloth, 0))
        }
        var out = Landmarks(
            headTop: base + turn.act(SIMD3(0, top, 0)), eyes: eyes, chin: base + turn.act(SIMD3(0, -0.02, 0.07)),
            mouth: base + turn.act(SIMD3(0, 0.025, 0.1)), nose: base + turn.act(SIMD3(0, 0.07, 0.115)),
            chest: pose.positions[chest], hips: pose.positions[pelvis],
            feet: (pose.positions[leftFoot] + pose.positions[rightFoot]) / 2 - SIMD3(0, 0.09, 0),
            facing: simd_normalize(turn.act(SIMD3(0, 0, 1))), leftHand: pose.positions[leftHand], rightHand: pose.positions[rightHand]
        )
        out.face = Landmarks.Face(brow: pose.positions[brow], left: side(leftFace), right: side(rightFace))
        return out
    }
}

/// Points on an actor, in set space.
public struct Landmarks: Hashable, Sendable {
    public var headTop: SIMD3<Float>
    public var eyes: SIMD3<Float>
    public var chin: SIMD3<Float>
    public var mouth: SIMD3<Float>
    public var nose: SIMD3<Float>
    public var chest: SIMD3<Float>
    public var hips: SIMD3<Float>
    public var feet: SIMD3<Float>
    /// Direction the face points.
    public var facing: SIMD3<Float>
    public var leftHand: SIMD3<Float>
    public var rightHand: SIMD3<Float>
    /// What one sees of somebody from near by. Only a real body has it.
    public var face: Face?

    /// Places on the skin, to a few millimetres.
    public struct Face: Hashable, Sendable {
        public struct Side: Hashable, Sendable { public var cheek: SIMD3<Float>, mouth: SIMD3<Float>, brow: SIMD3<Float>, shoulder: SIMD3<Float> }

        public var brow: SIMD3<Float>
        public var left: Side
        public var right: Side
    }

    /// Somebody who stands straight, with both hands down.
    public init(standing height: Float, at feet: SIMD3<Float>, facing: SIMD3<Float>) {
        func up(_ share: Float, _ out: Float = 0) -> SIMD3<Float> { feet + SIMD3(0, height * share, 0) + facing * out }
        let side = SIMD3(facing.z, 0, -facing.x) * height * 0.14
        self.init(
            headTop: up(1), eyes: up(0.935, 0.08), chin: up(0.87, 0.07), mouth: up(0.895, 0.09), nose: up(0.915, 0.11), chest: up(0.72), hips: up(0.53), feet: feet, facing: facing,
            leftHand: up(0.42) + side, rightHand: up(0.42) - side
        )
    }

    /// The same person on a chair, with both hands on their knees. The feet are where the body has its middle. Measured on the company.
    public init(sitting height: Float, at feet: SIMD3<Float>, facing: SIMD3<Float>) {
        func up(_ share: Float, _ out: Float = 0) -> SIMD3<Float> { feet + SIMD3(0, height * share, 0) + facing * out }
        let side = SIMD3(facing.z, 0, -facing.x) * height * 0.08
        self.init(
            headTop: up(0.846), eyes: up(0.767, 0.04), chin: up(0.706, 0.03), mouth: up(0.73, 0.05), nose: up(0.747, 0.07), chest: up(0.57), hips: up(0.35), feet: feet, facing: facing,
            leftHand: up(0.37, 0.36) + side, rightHand: up(0.37, 0.36) - side
        )
    }

    init(
        headTop: SIMD3<Float>, eyes: SIMD3<Float>, chin: SIMD3<Float>, mouth: SIMD3<Float>, nose: SIMD3<Float>, chest: SIMD3<Float>, hips: SIMD3<Float>, feet: SIMD3<Float>, facing: SIMD3<Float>,
        leftHand: SIMD3<Float>, rightHand: SIMD3<Float>
    ) {
        (self.headTop, self.eyes, self.chin, self.mouth, self.nose, self.chest, self.hips, self.feet, self.facing, self.leftHand, self.rightHand) = (headTop, eyes, chin, mouth, nose, chest, hips, feet, facing, leftHand, rightHand)
    }
}
