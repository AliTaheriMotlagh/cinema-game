import SwiftUI

/// Whose work the game stands on. Some of the licences ask for their text to travel with the app.
struct NoticesScreen: View {
    private static let lines: [String] = {
        guard let url = Bundle.main.url(forResource: "THIRD_PARTY", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return ["The list of licences is missing."] }
        // Paragraphs, so a television can scroll through them one at a time.
        return text.replacing("```", with: "").components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }()

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: px(14)) {
                    ForEach(Self.lines, id: \.self) { line in
                        let isTitle = line.hasPrefix("#")
                        Text(isTitle ? line.trimmingCharacters(in: ["#", " "]) : line.replacing("\n", with: " "))
                            .font(isTitle ? .title(line.hasPrefix("##") ? 20 : 30) : .script(13)).foregroundStyle(isTitle ? .white : Theme.dim)
                            .accessibilityAddTraits(isTitle ? .isHeader : []).readable()
                    }
                }
                .frame(maxWidth: px(680), alignment: .leading).padding(.vertical, px(24)).padding(.horizontal, px(74)).frame(maxWidth: .infinity)
            }
            BackButton().padding(px(16))
        }
        .background(Theme.black)
        .accessibilityIdentifier("notices")
    }
}

private extension View {
    /// The remote scrolls by moving from one thing to the next, so plain text has to be able to take the highlight.
    func readable() -> some View {
        #if os(tvOS)
        focusable()
        #else
        textSelection(.enabled)
        #endif
    }
}
