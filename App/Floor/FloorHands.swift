import GameController
import simd
import StudioCore
import SwiftUI
import Wording

/// Every hand that can play on the set: thumbs on glass, a keyboard, a controller, the remote of a television.
/// It is read once for every picture.
final class FloorHands {
    enum Press: Hashable {
        /// The one button that does whatever makes sense here goes down, and comes up again.
        case use, release
        case choose(Int)
        case gestures, finder, leave
        /// The feet find the way to the arrow alone.
        case follow
        /// Eyes off the other one for as long as it is held.
        case away(Bool)
        /// Something on the desk of whoever changes a scene.
        case desk(InsideBoard.Move)
    }

    /// What they all want in one picture.
    struct Wish {
        /// Radians to the left and up.
        var turn = SIMD2<Float>.zero
        /// How far the wheel turns: 1 is all of its way.
        var wheel = 0.0
        var presses: [Press] = []
    }

    /// The thumb on the left half of the glass, or the pointer that pushes the stick: −1 to 1 each way.
    var stick = SIMD2<Float>.zero
    /// Buttons with a choice on them are on the screen, so a controller answers with its own.
    var hasChoices = false
    /// There is a lens or a dimmer to turn, so the shoulders of a controller belong to it.
    var hasWheel = false
    /// There is a desk with a scene on it, and most of the buttons belong to that.
    var hasDesk = false
    /// What a finger or a mouse has turned since the last picture, in radians to the left and up.
    private var dragged = SIMD2<Float>.zero
    private var spun = 0.0
    private var down: Set<String> = []
    private var isJogging = false

    private(set) var walk = SIMD2<Float>.zero
    private(set) var isRunning = false

    /// Turns the eye by a drag. The picture follows the hand.
    func drag(_ by: SIMD2<Float>) { dragged += by }

    /// Turns the wheel by a share of its way, as the wheel of a mouse does.
    func spin(_ by: Double) { spun += by }

    /// With what the player plays. Whatever was used last counts, so that the screen names the right button.
    enum Kind { case keys, glass, pad, remote, eyes }
    #if os(macOS)
    private(set) var kind = Kind.keys
    #elseif os(tvOS)
    private(set) var kind = Kind.remote
    #elseif os(visionOS)
    private(set) var kind = Kind.eyes
    #else
    private(set) var kind = Kind.glass
    #endif
    var isOnPad: Bool { kind == .pad }
    /// There is a key or a button with a name for everything.
    var hasNames: Bool { kind == .keys || kind == .pad }

    /// What is printed on the key for the thing with this number, where there are keys.
    func cap(at i: Int) -> String? { kind == .keys && i < 9 ? numeral(i + 1) : nil }

    /// A finger on the glass.
    func touch() { if kind != .eyes, !Device.hasKeyboardFirst { kind = .glass } }

    /// Everything the hands want in this picture.
    func read(_ dt: Float) -> Wish {
        var walk = stick, turn = dragged, wheel = spun, presses: [Press] = [], now: Set<String> = [], isFast = simd_length(stick) > 0.96
        (dragged, spun) = (.zero, 0)
        func press(_ name: String, _ isDown: Bool, _ press: Press?, up: Press? = nil) {
            guard isDown else {
                if down.contains(name), let up { presses.append(up) }
                return
            }
            now.insert(name)
            if !down.contains(name), let press { presses.append(press) }
        }
        if let keys = GCKeyboard.coalesced?.keyboardInput {
            func isHeld(_ code: GCKeyCode) -> Bool { keys.button(forKeyCode: code)?.isPressed == true }
            func held(_ code: GCKeyCode) -> Float { isHeld(code) ? 1 : 0 }
            let step = SIMD2(held(.keyD) - held(.keyA), held(.keyW) - held(.keyS)), look = SIMD2(held(.leftArrow) - held(.rightArrow), held(.upArrow) - held(.downArrow))
            walk += step
            turn += look * SIMD2(2.3, 1.3) * dt
            if step != .zero || look != .zero { kind = .keys }
            isFast = isFast || isHeld(.leftShift) || isHeld(.rightShift)
            press("e", isHeld(.keyE) || isHeld(.returnOrEnter) || isHeld(.spacebar), .use, up: .release)
            let numbers: [[GCKeyCode]] = [[.one, .keypad1], [.two, .keypad2], [.three, .keypad3], [.four, .keypad4], [.five, .keypad5], [.six, .keypad6], [.seven, .keypad7], [.eight, .keypad8], [.nine, .keypad9]]
            for (i, codes) in numbers.enumerated() { press("\(i)", codes.contains(where: isHeld), .choose(i)) }
            if hasDesk {
                press("c", isHeld(.keyC), .desk(.compare))
                press("p", isHeld(.keyP), .desk(.pause))
            }
            press("g", isHeld(.keyG), .gestures)
            press("v", isHeld(.keyV), .finder)
            press("f", isHeld(.keyF), .follow)
            press("q", isHeld(.keyQ), .away(true), up: .away(false))
            let up = isHeld(.keyX) || isHeld(.equalSign), down = isHeld(.keyZ) || isHeld(.hyphen)
            if up != down { wheel += (up ? 1 : -1) * Self.crank * Double(dt) }
        }
        if let pad = GCController.current?.extendedGamepad {
            let left = Self.eased(pad.leftThumbstick), right = Self.eased(pad.rightThumbstick)
            walk += left
            // Slow in the middle, so that a face can be held in the picture, and quick at the edge.
            turn += SIMD2(-right.x * abs(right.x), right.y * abs(right.y)) * SIMD2(3.4, 2.1) * dt
            if left != .zero || right != .zero || pad.buttonA.isPressed { kind = .pad }
            if pad.leftThumbstickButton?.isPressed == true { isJogging = true }
            if left == .zero { isJogging = false }
            isFast = isFast || isJogging || pad.rightTrigger.value > 0.4
            press("A", pad.buttonA.isPressed, .use, up: .release)
            for (i, button) in [pad.buttonX, pad.buttonY, pad.buttonB].enumerated() where hasChoices { press("c\(i)", button.isPressed, .choose(i)) }
            let cross = [pad.dpad.left, pad.dpad.up, pad.dpad.right, pad.dpad.down]
            for (i, button) in cross.enumerated() { press("d\(i)", button.isPressed, hasDesk ? .desk([.back, .up, .next, .down][i]) : .choose(i)) }
            if hasChoices { press("c4", pad.leftTrigger.isPressed, .choose(4)) }
            if hasDesk {
                press("Y", pad.buttonY.isPressed, .desk(.show))
                press("X", pad.buttonX.isPressed, .desk(.compare))
                press("B", pad.buttonB.isPressed, .leave)
                press("L2", pad.leftTrigger.isPressed, .desk(.pause))
            } else if !hasChoices {
                press("Y", pad.buttonY.isPressed, .gestures)
                press("X", pad.buttonX.isPressed, .finder)
                press("B", pad.buttonB.isPressed, .leave)
            }
            if hasWheel {
                if pad.leftShoulder.isPressed != pad.rightShoulder.isPressed { wheel += (pad.rightShoulder.isPressed ? 1 : -1) * Self.crank * Double(dt) }
            } else { press("L", pad.leftShoulder.isPressed, .away(true), up: .away(false)) }
            press("R", pad.rightThumbstickButton?.isPressed == true, .follow)
            press("menu", pad.buttonMenu.isPressed, .leave)
        } else if !hasChoices, let pad = GCController.current?.microGamepad {
            // A thumb on the remote of a television: up and down walks, left and right turns.
            let swipe = Self.eased(pad.dpad)
            walk += SIMD2(0, swipe.y)
            turn += SIMD2(-swipe.x * abs(swipe.x), 0) * 2.4 * dt
        }
        down = now
        self.walk = simd_length(walk) > 1 ? simd_normalize(walk) : walk
        isRunning = isFast && simd_length(walk) > 0.5
        return Wish(turn: turn, wheel: wheel, presses: presses)
    }

    /// How much of its way a wheel turns in a second while a key is held.
    private static let crank = 0.45

    /// Nothing is held any more, as when the screen changes under the hand.
    func drop() {
        (stick, dragged, spun, walk, isRunning, isJogging) = (.zero, .zero, 0, .zero, false, false)
    }

    /// A stick without the wobble in its middle, and with all of its way after that.
    private static func eased(_ pad: GCControllerDirectionPad) -> SIMD2<Float> {
        let v = SIMD2(pad.xAxis.value, pad.yAxis.value), length = simd_length(v)
        guard length > 0.14 else { return .zero }
        return v / length * min(1, (length - 0.14) / 0.82)
    }
}
