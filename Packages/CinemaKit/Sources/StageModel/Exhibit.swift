import simd

/// A piece of equipment on show: whole, taken apart, or half way through being put together.
public struct Exhibit: Hashable, Sendable, Identifiable {
    public var id: String
    public var item: String
    public var model: String
    /// Where its foot stands, how far it is turned round (radians), and how large it is shown.
    public var position: SIMD3<Float>
    public var turn: Float
    public var scale: Float
    /// 0 put together, 1 taken apart.
    public var spread: Float
    /// Parts that are further in or out than all the others.
    public var apart: [String: Float] = [:]
    /// Parts that are not there.
    public var missing: Set<String> = []
    /// The part that is pointed out: it glows, and the rest steps back into the dark.
    public var picked: String?
    /// What a hand has done with it, by the name of the action, 0 to 1. Everything else is at rest.
    public var moves: [String: Float] = [:]
    /// Its screens show a picture.
    public var isOn = true
    /// The light it gives: colour, and how many times brighter than white paper. Nothing when it is switched off.
    public var glow: SIMD4<Float>?

    public init(id: String = "exhibit", item: String, model: String = "", position: SIMD3<Float> = .zero, turn: Float = 0, scale: Float = 1, spread: Float = 0) {
        self.id = id
        self.item = item
        self.model = model
        self.position = position
        self.turn = turn
        self.scale = scale
        self.spread = spread
    }

    /// From its own measures to the place where it stands.
    public var transform: simd_float4x4 {
        let s = simd_float4x4(diagonal: SIMD4(scale, scale, scale, 1))
        return simd_float4x4(position: position, rotation: simd_quatf(angle: turn, axis: SIMD3(0, 1, 0))) * s
    }

    /// How far a part is out of its place, 0 to 1.
    public func distance(of part: String) -> Float { apart[part] ?? spread }
}
