import UIKit

enum Haptics {
    private static let tick = UISelectionFeedbackGenerator()
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notice = UINotificationFeedbackGenerator()

    static func click() { tick.selectionChanged() }
    static func thump() { heavy.impactOccurred() }
    static func success() { notice.notificationOccurred(.success) }
    static func failure() { notice.notificationOccurred(.warning) }
}
