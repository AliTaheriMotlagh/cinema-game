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
}

/// Position and direction of every bone at one moment, in set space.
public struct BodyPose: Sendable {
    public var positions: [SIMD3<Float>]
    public var rotations: [simd_quatf]
    /// Weight of each face shape, 0...1.
    public var morphs: [Float]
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

    /// Hip position and local bone rotations at a time. Clips repeat, fading over the join when they are not loops.
    public func sample(_ name: String, at time: Double) -> (root: SIMD3<Float>, rotations: [simd_quatf]) {
        guard let clip = clips[name], clip.frames > 1 else {
            return (SIMD3(0, 0.9, 0), Array(repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: bones.count))
        }
        let length = Double(clip.frames - 1) / rate
        if clip.loops {
            return raw(clip, at: time.truncatingRemainder(dividingBy: length) + (time < 0 ? length : 0))
        }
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

    public func pose(
        blends: [Blend], library: ClipLibrary, position: SIMD3<Float>, facing: Float, look: Look?, morphs: [Float]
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
        let turn = simd_quatf(angle: facing, axis: SIMD3(0, 1, 0))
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

        if let look {
            aim(bones: [(spine, 0.12), (chest, 0.14), (neck, 0.35), (head, 1)], look: look, positions: &positions, rotations: &rotations)
            for eye in [leftEye, rightEye] {
                let forward = rotations[eye].act(restRotations[eye].inverse.act(SIMD3(0, 0, 1)))
                let wanted = simd_normalize(look.target - positions[eye])
                rotations[eye] = Self.turn(from: forward, to: wanted, limit: 0.5, weight: look.eyeWeight) * rotations[eye]
            }
        }
        return BodyPose(positions: positions, rotations: rotations, morphs: morphs)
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
            // Turn this bone and everything that hangs from it.
            let pivot = positions[index]
            for i in index ..< manifest.bones.count where i == index || isDescendant(i, of: index) {
                positions[i] = pivot + q.act(positions[i] - pivot)
                rotations[i] = q * rotations[i]
            }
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
        return Landmarks(
            headTop: base + turn.act(SIMD3(0, top, 0)), eyes: eyes, chin: base + turn.act(SIMD3(0, -0.02, 0.07)),
            mouth: base + turn.act(SIMD3(0, 0.025, 0.1)), nose: base + turn.act(SIMD3(0, 0.07, 0.115)),
            chest: pose.positions[chest], hips: pose.positions[pelvis],
            feet: (pose.positions[leftFoot] + pose.positions[rightFoot]) / 2 - SIMD3(0, 0.09, 0),
            facing: simd_normalize(turn.act(SIMD3(0, 0, 1))), leftHand: pose.positions[leftHand], rightHand: pose.positions[rightHand]
        )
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

    /// Somebody who stands straight, with both hands down.
    public init(standing height: Float, at feet: SIMD3<Float>, facing: SIMD3<Float>) {
        func up(_ share: Float, _ out: Float = 0) -> SIMD3<Float> { feet + SIMD3(0, height * share, 0) + facing * out }
        let side = SIMD3(facing.z, 0, -facing.x) * height * 0.14
        self.init(
            headTop: up(1), eyes: up(0.935, 0.08), chin: up(0.87, 0.07), mouth: up(0.895, 0.09), nose: up(0.915, 0.11), chest: up(0.72), hips: up(0.53), feet: feet, facing: facing,
            leftHand: up(0.42) + side, rightHand: up(0.42) - side
        )
    }

    init(
        headTop: SIMD3<Float>, eyes: SIMD3<Float>, chin: SIMD3<Float>, mouth: SIMD3<Float>, nose: SIMD3<Float>, chest: SIMD3<Float>, hips: SIMD3<Float>, feet: SIMD3<Float>, facing: SIMD3<Float>,
        leftHand: SIMD3<Float>, rightHand: SIMD3<Float>
    ) {
        (self.headTop, self.eyes, self.chin, self.mouth, self.nose, self.chest, self.hips, self.feet, self.facing, self.leftHand, self.rightHand) = (headTop, eyes, chin, mouth, nose, chest, hips, feet, facing, leftHand, rightHand)
    }
}
