/// The first minute of somebody who has never been on a set. Whoever has walked, looked round and talked to somebody once
/// knows enough to go on alone.
public struct FirstSteps: Hashable, Sendable {
    public enum Step: String, CaseIterable, Sendable { case walk, look, talk }

    private var walked: Float = 0
    private var turned: Float = 0
    private var hasTalked = false
    /// For how long somebody has been shown each of them.
    private var shown: [Step: Double] = [:]
    /// Whoever has not done it by then knows it already, or does not want to.
    private static let patience = 12.0

    /// - Parameter walks: They have walked and looked round before, and only never talked to anybody here.
    public init(walks: Bool = false) { if walks { (walked, turned) = (1, 1) } }

    /// What there is to learn next. Nil when nothing is left. Whoever talks to somebody has found out the rest as well.
    public var step: Step? { hasTalked ? nil : isOpen(.walk) ? .walk : isOpen(.look) ? .look : .talk }

    private func isOpen(_ step: Step) -> Bool { shown[step, default: 0] < Self.patience && !hasDone(step) }
    private func hasDone(_ step: Step) -> Bool {
        switch step {
        case .walk: walked >= 1
        case .look: turned >= 0.6
        case .talk: hasTalked
        }
    }

    /// They have walked and looked round with their own hands.
    public var walks: Bool { hasDone(.walk) && hasDone(.look) }

    public mutating func walk(metres: Float) { walked += max(0, metres) }
    public mutating func turn(radians: Float) { turned += abs(radians) }
    public mutating func talk() { hasTalked = true }
    /// A step is on the glass for so many seconds more. Nobody has to walk in order to be left in peace.
    public mutating func show(_ step: Step, for seconds: Double) { if step != .talk { shown[step, default: 0] += max(0, seconds) } }
}
