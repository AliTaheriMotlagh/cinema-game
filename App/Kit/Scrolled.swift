import SwiftUI

/// Shows something as it is while there is room for it, and lets it scroll where there is none. A page like that needs no
/// buttons that lie over it, because they can stand below.
struct Scrolled<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }.scrollIndicators(.never).clipShape(.rect(cornerRadius: px(8)))
        }
    }
}
