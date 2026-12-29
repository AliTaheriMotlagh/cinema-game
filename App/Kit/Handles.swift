import SwiftUI

/// What a finger does on a picture that lies in a page. Where there is something to take hold of, it takes hold of it. A tap
/// points at a place. Every other touch belongs to the page, which scrolls.
struct Handles {
    /// Whether there is something to take hold of at a place.
    var holds: (CGPoint) -> Bool
    var tap: (CGPoint) -> Void = { _ in }
    var begin: (CGPoint) -> Void = { _ in }
    var move: (CGPoint) -> Void
    var end: () -> Void = {}
}

extension View {
    func handles(_ handles: Handles) -> some View { modifier(HandleReader(handles: handles)) }

    /// A ring that is turned by pulling it sideways. Up and down belongs to the page.
    func pulledSideways(_ pull: @escaping (CGFloat) -> Void, end: @escaping () -> Void) -> some View { modifier(SidewaysReader(pull: pull, end: end)) }
}

#if os(tvOS)
/// A remote has no finger.
private struct HandleReader: ViewModifier {
    var handles: Handles
    func body(content: Content) -> some View { content }
}

private struct SidewaysReader: ViewModifier {
    var pull: (CGFloat) -> Void
    var end: () -> Void
    func body(content: Content) -> some View { content }
}
#elseif os(macOS)
/// A page on a Mac scrolls with the wheel, so whatever is dragged with the button held down is meant for the picture.
private struct HandleReader: ViewModifier {
    var handles: Handles
    @State private var isHeld: Bool?

    func body(content: Content) -> some View {
        content.contentShape(.rect).gesture(DragGesture(minimumDistance: 0).onChanged { g in
            let isNew = isHeld == nil
            if isNew { isHeld = handles.holds(g.startLocation) }
            guard isHeld == true else { return }
            if isNew { handles.begin(g.startLocation) }
            handles.move(g.location)
        }.onEnded { g in
            if isHeld == true { handles.end() } else if abs(g.translation.width) + abs(g.translation.height) < 6 { handles.tap(g.location) }
            isHeld = nil
        })
    }
}

private struct SidewaysReader: ViewModifier {
    var pull: (CGFloat) -> Void
    var end: () -> Void

    func body(content: Content) -> some View {
        content.contentShape(.rect).gesture(DragGesture(minimumDistance: 1).onChanged { pull($0.translation.width) }.onEnded { pull($0.translation.width); end() })
    }
}
#else
private struct HandleReader: ViewModifier {
    var handles: Handles
    func body(content: Content) -> some View { content.overlay { HandleSurface(handles: handles) } }
}

private struct SidewaysReader: ViewModifier {
    var pull: (CGFloat) -> Void
    var end: () -> Void
    func body(content: Content) -> some View { content.overlay { SidewaysSurface(pull: pull, end: end) } }
}

/// SwiftUI gives a touch to a gesture or to the page before anybody knows what the finger is going to do, and in a page a
/// gesture that takes every touch leaves nothing to scroll with. UIKit asks first.
private struct HandleSurface: UIViewRepresentable {
    var handles: Handles

    func makeUIView(context _: Context) -> Surface { Surface() }
    func updateUIView(_ view: Surface, context: Context) {
        view.handles = handles
        view.isUserInteractionEnabled = context.environment.isEnabled
    }

    final class Surface: UIView, UIGestureRecognizerDelegate {
        var handles: Handles?
        private let hold = UILongPressGestureRecognizer()

        init() {
            super.init(frame: .zero)
            isAccessibilityElement = false
            hold.minimumPressDuration = 0
            hold.delegate = self
            hold.addTarget(self, action: #selector(held))
            addGestureRecognizer(hold)
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        func gestureRecognizer(_: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { handles?.holds(touch.location(in: self)) ?? false }

        @objc private func held(_ touch: UILongPressGestureRecognizer) {
            switch touch.state {
            case .began: handles?.begin(touch.location(in: self))
            case .changed: handles?.move(touch.location(in: self))
            case .ended, .cancelled, .failed: handles?.end()
            default: break
            }
        }

        @objc private func tapped(_ touch: UITapGestureRecognizer) { handles?.tap(touch.location(in: self)) }
    }
}

private struct SidewaysSurface: UIViewRepresentable {
    var pull: (CGFloat) -> Void
    var end: () -> Void

    func makeUIView(context _: Context) -> Surface { Surface() }
    func updateUIView(_ view: Surface, context: Context) {
        (view.pull, view.end) = (pull, end)
        view.isUserInteractionEnabled = context.environment.isEnabled
    }

    final class Surface: UIView, UIGestureRecognizerDelegate {
        var pull: ((CGFloat) -> Void)?
        var end: (() -> Void)?
        private let pan = UIPanGestureRecognizer()

        init() {
            super.init(frame: .zero)
            isAccessibilityElement = false
            pan.delegate = self
            pan.addTarget(self, action: #selector(panned))
            addGestureRecognizer(pan)
        }

        @available(*, unavailable) required init?(coder _: NSCoder) { nil }

        override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard recognizer === pan else { return super.gestureRecognizerShouldBegin(recognizer) }
            let way = pan.velocity(in: self)
            return abs(way.x) >= abs(way.y)
        }

        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began, .changed: pull?(pan.translation(in: self).x)
            // A quick flick can end before its last step was reported, so the end counts as a step too.
            case .ended: pull?(pan.translation(in: self).x); end?()
            case .cancelled, .failed: end?()
            default: break
            }
        }
    }
}
#endif
