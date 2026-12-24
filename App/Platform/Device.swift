import SwiftUI

#if canImport(UIKit)
import UIKit
typealias PlatformFont = UIFont
typealias PlatformColor = UIColor
#else
import AppKit
typealias PlatformFont = NSFont
typealias PlatformColor = NSColor
#endif

/// What the machine in front of the player can do. Screens ask here instead of testing the platform themselves.
nonisolated enum Device {
    /// Everything on screen is sized for a phone at arm's length, then multiplied by this. A television is read from a sofa.
    #if os(tvOS)
    static let scale: CGFloat = 1.8
    #elseif os(visionOS)
    static let scale: CGFloat = 1.15
    #else
    static let scale: CGFloat = 1
    #endif

    /// A finger, a mouse or a pinch can point at a place. The Apple TV remote only moves between things.
    #if os(tvOS)
    static let canPoint = false
    #else
    static let canPoint = true
    #endif

    /// The camera can follow the device in the player's hands.
    @MainActor static var canHold: Bool {
        #if os(iOS)
        Stage.hasMotion
        #else
        false
        #endif
    }

    #if os(macOS)
    static let hasKeyboardFirst = true
    #else
    static let hasKeyboardFirst = false
    #endif
}

/// Points on a phone, scaled for the machine.
nonisolated func px(_ points: CGFloat) -> CGFloat { points * Device.scale }

/// The space a screen has. Measured once, at the root, so a screen that wants more than it has cannot fool itself.
private nonisolated struct RoomKey: EnvironmentKey { static let defaultValue = CGSize(width: 844, height: 390) }
/// Something is lying over the set, so its controls stay out of sight.
private nonisolated struct CoverKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var room: CGSize { get { self[RoomKey.self] } set { self[RoomKey.self] = newValue } }
    var isCovered: Bool { get { self[CoverKey.self] } set { self[CoverKey.self] = newValue } }
}

extension CGSize {
    /// A phone on its side.
    var isShallow: Bool { height < px(560) }
    /// A phone or a slim window standing up.
    var isNarrow: Bool { width < px(660) }
    var isTall: Bool { height > width }
}

extension View {
    /// A field for somebody's name: capital letters where a keyboard on glass can offer them, and no corrections.
    func namesOnly() -> some View {
        #if os(macOS)
        autocorrectionDisabled()
        #else
        textInputAutocapitalization(.words).autocorrectionDisabled()
        #endif
    }

    /// The picture has the whole screen to itself, where a platform puts things of its own there.
    func cinema() -> some View {
        #if os(iOS)
        statusBarHidden().persistentSystemOverlays(.hidden)
        #elseif os(visionOS)
        persistentSystemOverlays(.hidden)
        #else
        self
        #endif
    }

    /// The Menu button of a remote, or Escape on a keyboard.
    func onLeave(perform action: (() -> Void)?) -> some View {
        #if os(tvOS) || os(macOS)
        onExitCommand(perform: action)
        #else
        self
        #endif
    }
}
