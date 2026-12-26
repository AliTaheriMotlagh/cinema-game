/// The first minute of somebody who has never been on a set. Whoever has walked, looked round and talked to somebody once
/// knows enough to go on alone.
public struct FirstSteps: Hashable, Sendable {
    public enum Step: String, CaseIterable, Sendable { case walk, look, talk }

    private var walked: Float = 0
    private var turned: Float = 0
    private var hasTalked = false

    public init() {}

    /// What there is to learn next. Nil when nothing is left. Whoever talks to somebody has found out the rest as well.
    public var step: Step? { hasTalked ? nil : walked < 1 ? .walk : turned < 0.6 ? .look : .talk }

    public mutating func walk(metres: Float) { walked += max(0, metres) }
    public mutating func turn(radians: Float) { turned += abs(radians) }
    public mutating func talk() { hasTalked = true }
}
