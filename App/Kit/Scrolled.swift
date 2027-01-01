import SwiftUI

/// Shows something as it is while there is room for it, and lets it scroll where there is none. A page like that needs no
/// buttons that lie over it, because they can stand below.
struct Scrolled<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            PanelScroll { content }.clipShape(.rect(cornerRadius: px(8)))
        }
    }
}

/// A row that can be pushed sideways, and says so: where something lies beyond an edge, the row fades out there and an arrow
/// points the way.
struct RowScroll<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var frame = CGRect.zero
    @State private var width: CGFloat = 0

    private var isMoreLeft: Bool { width > 0 && frame.minX < -px(10) }
    private var isMoreRight: Bool { width > 0 && frame.maxX > width + px(10) }

    /// A Mac with a mouse lays a bar beside a page as soon as the page is long enough, and every row on it gets narrower. In Persian the
    /// beginning of a row is on the right, and there it was cut off. So a row of another width begins anew.
    private var beginning: CGFloat {
        #if os(macOS)
        width
        #else
        0
        #endif
    }

    var body: some View {
        ScrollView(.horizontal) { content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named("row")) } action: { frame = $0 } }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize, axes: .horizontal).scrollClipDisabled(!Device.canPoint).coordinateSpace(.named("row")).id(beginning)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(isMoreLeft ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: px(34))
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(isMoreRight ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: px(34))
                }
                // What a remote has picked grows and wears a ring, so the row keeps air around it, but never enough to lie over its neighbour.
                .keepsItsSides().padding(.vertical, Device.canPoint ? 0 : -px(60)).padding(.horizontal, Device.canPoint ? 0 : -px(8))
            }
            .overlay {
                HStack {
                    if isMoreLeft { arrow("chevron.compact.left") }
                    Spacer(minLength: 0)
                    if isMoreRight { arrow("chevron.compact.right") }
                }
                .keepsItsSides().allowsHitTesting(false).accessibilityHidden(true)
            }
    }

    private func arrow(_ symbol: String) -> some View { Image(systemName: symbol).font(.symbol(20, .semibold)).foregroundStyle(.white.opacity(0.9)).shadow(color: .black, radius: 3) }
}

/// Something that scrolls, and says so: while more of it is under the lower edge, it fades out there and an arrow points
/// the way. Without it nobody looks.
struct PanelScroll<Content: View>: View {
    @ViewBuilder var content: Content
    @State private var end: CGFloat = 0
    @State private var height: CGFloat = 0

    private var isMore: Bool { height > 0 && end - height > px(7) }

    var body: some View {
        ScrollView { content.onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("panel")).maxY } action: { end = $0 } }
            .scrollIndicators(.never).scrollBounceBehavior(.basedOnSize).coordinateSpace(.named("panel"))
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(isMore ? 0 : 1)], startPoint: .top, endPoint: .bottom).frame(height: px(40))
                }
            }
            .overlay(alignment: .bottom) {
                Image(systemName: "chevron.compact.down").font(.symbol(22, .semibold)).foregroundStyle(.white.opacity(0.95)).padding(.horizontal, px(10)).padding(.vertical, px(3)).background(.black.opacity(0.55), in: .capsule)
                    .padding(.bottom, px(3)).opacity(isMore ? 1 : 0).allowsHitTesting(false).accessibilityHidden(true)
            }
            .animation(.easeOut(duration: 0.2), value: isMore)
    }
}
