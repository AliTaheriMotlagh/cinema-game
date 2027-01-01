import StageEngine
import SwiftUI
import Wording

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
    /// Everything on screen is sized for a phone in the hand, then multiplied by this. A tablet is held further away, and a
    /// television is read from a sofa.
    #if os(tvOS)
    static let scale: CGFloat = 1.8
    #elseif os(visionOS)
    static let scale: CGFloat = 1.35
    #elseif os(iOS)
    static let scale: CGFloat = {
        #if targetEnvironment(simulator)
        let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? ""
        #else
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: info.machine) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) ?? "" }
        #endif
        return model.hasPrefix("iPad") ? 1.18 : 1
    }()
    #else
    static let scale: CGFloat = 1
    #endif

    /// Kept free along the edges, where a window floating in a room has round corners.
    #if os(visionOS)
    static let margin: CGFloat = 18
    #else
    static let margin: CGFloat = 0
    #endif

    /// A finger, a mouse or a pinch can point at a place. The Apple TV remote only moves between things.
    #if os(tvOS)
    static let canPoint = false
    #else
    static let canPoint = true
    #endif

    /// A mouse drags whatever it points at, and scrolls with its wheel. A finger has to do both with one move.
    #if os(macOS)
    static let hasMouse = true
    #else
    static let hasMouse = false
    #endif

    /// Rings get a button on either side: for a remote, and for eyes, which hold still on a button and not on a moving ring.
    #if os(tvOS) || os(visionOS)
    static let hasSteps = true
    #else
    static let hasSteps = false
    #endif

    /// The camera can follow the device in the player's hands.
    @MainActor static var canHold: Bool {
        #if os(iOS) && targetEnvironment(simulator)
        // A simulator cannot be held, but it has to show what somebody with a phone gets to see.
        LaunchPlan.current.logs
        #elseif os(iOS)
        Stage.hasMotion
        #else
        false
        #endif
    }

    /// Lays the device on its side, or stands it up, for tours: nobody can take hold of a simulator.
    @MainActor static func turn(lies: Bool) {
        #if os(iOS)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { scene.requestGeometryUpdate(.iOS(interfaceOrientations: lies ? .landscapeRight : .portrait)) }
        #endif
    }

    /// How warm the machine is, and what helps it to stay cool.
    @MainActor static func climate(screenRate: Int) -> Climate {
        let heat: Climate.Heat = switch LaunchPlan.current.heat ?? ProcessInfo.processInfo.thermalState {
        case .nominal: .cool
        case .fair: .warm
        case .serious: .hot
        case .critical: .burning
        @unknown default: .hot
        }
        #if os(macOS) || os(visionOS)
        let isCooled = true
        #else
        let isCooled = false
        #endif
        #if os(tvOS)
        let isSaving = false
        #else
        let isSaving = ProcessInfo.processInfo.isLowPowerModeEnabled
        #endif
        return Climate(heat: heat, isSaving: isSaving, isCooled: isCooled, screenRate: screenRate)
    }

    #if os(macOS)
    static let hasKeyboardFirst = true
    #else
    static let hasKeyboardFirst = false
    #endif
}

/// Points on a phone, scaled for the machine.
nonisolated func px(_ points: CGFloat) -> CGFloat { points * Device.scale }

extension EnvironmentValues {
    @Entry var room: CGSize = .init(width: 844, height: 390)
    @Entry var isCovered: Bool = false
    /// The clock of a working day has run out: hand in what there is.
    @Entry var timeIsUp: Bool = false
    /// How far the corners of the glass reach past the safe area on either side. The cut-out for the camera sits halfway
    /// up, so what stands in a corner is clear of it.
    @Entry var wings: CGFloat = 0
    /// Small buttons that stand in a column beside a picture lie in a row where there is no room for a column.
    @Entry var liesDown: Bool = false
}

extension CGSize {
    /// A phone on its side.
    var isShallow: Bool { height < px(560) }
    /// A phone on its side, held in two hands: no room above or below, and thumbs in the lower corners.
    var isHandheld: Bool { isShallow && Device.canPoint }
    /// No room for panels on both sides of a picture worth looking at.
    var isSnug: Bool { isShallow || width < px(1100) }
    /// A phone or a slim window standing up.
    var isNarrow: Bool { width < px(660) }
    var isTall: Bool { height > width }
}

extension CGRect {
    /// How far the edges of this view are from what lies in it. Nil as long as one of the two has no size.
    func edges(around inner: CGRect) -> EdgeInsets? {
        guard width > 1, inner.width > 1 else { return nil }
        return EdgeInsets(top: inner.minY - minY, leading: inner.minX - minX, bottom: maxY - inner.maxY, trailing: maxX - inner.maxX)
    }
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

    /// A field on a Mac draws a box of its own, and everywhere a field begins where the language of the system begins. In a box
    /// of ours it does neither.
    func fieldInABox() -> some View {
        #if os(tvOS)
        self
        #else
        // Told to lead, it follows the system. So it is told which side.
        #if os(macOS)
        let field = textFieldStyle(.plain)
        #else
        let field = self
        #endif
        return field.multilineTextAlignment(Wording.language.isRightToLeft ? .trailing : .leading).keepsItsSides()
        #endif
    }

    /// A television paints the field in the highlight white, so the words in it have to turn dark.
    func inkWhenLit(_ isLit: Bool) -> some View {
        #if os(tvOS)
        foregroundStyle(isLit ? .black : .white)
        #else
        self
        #endif
    }

    /// A television's field with room for many lines fills whatever it is given, a whole page of it. So it gets what its words need.
    func asTallAsItsWords() -> some View {
        #if os(tvOS)
        fixedSize(horizontal: false, vertical: true)
        #else
        self
        #endif
    }

    /// The remote scrolls by moving from one thing to the next, so what is only there to be read has to take the highlight too.
    func readByRemote() -> some View {
        #if os(tvOS)
        focusable()
        #else
        self
        #endif
    }

    /// A part of the screen that a remote can move into, wherever in it the buttons lie. Otherwise the highlight finds only
    /// what stands exactly above, below or beside the thing it is on.
    func remoteRegion(fills: Bool = true) -> some View {
        #if os(tvOS)
        frame(maxWidth: fills ? .infinity : nil).focusSection()
        #else
        self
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

    /// Keeps the screen on through takes and films, which can run for minutes without a touch.
    func staysAwake(_ isBusy: Bool) -> some View { modifier(Awake(isBusy: isBusy)) }

    /// A timed take cannot go on while the player is elsewhere. It stops, and starts over when they are back.
    func takesABreak(whilePlaying isPlaying: @escaping () -> Bool, pause: @escaping () -> Void, again: @escaping () -> Void) -> some View {
        modifier(TakeBreak(isPlaying: isPlaying, pause: pause, again: again))
    }
}

private struct Awake: ViewModifier {
    var isBusy: Bool
    #if os(macOS)
    @State private var hold: (any NSObjectProtocol)?
    #endif

    func body(content: Content) -> some View {
        content.onChange(of: isBusy, initial: true) {
            #if os(macOS)
            if let hold { ProcessInfo.processInfo.endActivity(hold) }
            hold = isBusy ? ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "A film is running") : nil
            #else
            UIApplication.shared.isIdleTimerDisabled = isBusy
            #endif
        }
    }
}

private struct TakeBreak: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @State private var isAway = false
    var isPlaying: () -> Bool
    var pause: () -> Void
    var again: () -> Void

    /// A Mac window that is only behind another one can still be seen.
    private var isGone: Bool {
        #if os(macOS)
        phase == .background
        #else
        phase != .active
        #endif
    }

    func body(content: Content) -> some View {
        content.onChange(of: phase) {
            if isGone, isPlaying() {
                isAway = true
                pause()
            } else if phase == .active, isAway {
                isAway = false
                again()
            }
        }
    }
}
