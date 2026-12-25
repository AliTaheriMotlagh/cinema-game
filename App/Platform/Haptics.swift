import SwiftUI

/// A tap in the hand where the hardware can give one. Elsewhere the sound and the picture carry it.
enum Haptics {
    #if os(iOS)
    private static let tick = UISelectionFeedbackGenerator()
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notice = UINotificationFeedbackGenerator()

    static func click() { tick.selectionChanged() }
    /// A nudge whose strength says how far off you are.
    static func nudge(_ strength: Double) { soft.impactOccurred(intensity: min(max(strength, 0), 1)) }
    static func thump() { heavy.impactOccurred() }
    static func success() { notice.notificationOccurred(.success) }
    static func failure() { notice.notificationOccurred(.warning) }
    #elseif os(macOS)
    static func click() { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
    static func nudge(_: Double) { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
    static func thump() { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
    static func success() { thump() }
    static func failure() { thump() }
    #else
    static func click() {}
    static func nudge(_: Double) {}
    static func thump() {}
    static func success() {}
    static func failure() {}
    #endif

    static func verdict(_ isGood: Bool) { if isGood { success() } else { failure() } }
}
