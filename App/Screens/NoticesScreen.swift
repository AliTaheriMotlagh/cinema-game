import SwiftUI
import Wording

/// Whose work the game stands on. Some of the licences ask for their text to travel with the app.
struct NoticesScreen: View {
    private static let lines: [String] = {
        guard let url = Bundle.main.url(forResource: "THIRD_PARTY", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [say("The list of licences is missing.")] }
        // Paragraphs, so a television can scroll through them one at a time.
        return text.replacing("```", with: "").components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }()

    private static let about = [
        "This is a game about making films. Every job of a film crew can be learnt here by doing it, and every lesson leads to a film that did it well.",
        "It asks for no account, shows no advertising, collects nothing and never goes online. What you film, write and record stays on this device.",
        "Some of the scenes come from real films, word for word. These films are so old, or were published in such a way, that nobody has to be asked for them. The page of each film says why.",
        "All the other famous films that it speaks about belong to the people who made them. The game holds none of their pictures, lines or music. And nobody who made any of these films had anything to do with this game.",
        "Below are the people whose models, sounds and tools it stands on, with their licences, in the language in which they were written.",
    ]

    var body: some View {
        ZStack(alignment: .topLeading) {
            ScrollView {
                VStack(alignment: .leading, spacing: px(12)) {
                    Text(say("About the game")).font(.title(34)).accessibilityAddTraits(.isHeader)
                    ForEach(Self.about, id: \.self) { Text($0.said).font(.label(16)).lineSpacing(px(3)).foregroundStyle(.white.opacity(0.86)).fixedSize(horizontal: false, vertical: true).readByRemote() }
                }
                .frame(maxWidth: px(680), alignment: .leading).padding(.top, px(24)).padding(.horizontal, px(74)).frame(maxWidth: .infinity)
                LazyVStack(alignment: .leading, spacing: px(14)) {
                    ForEach(Self.lines, id: \.self) { line in
                        let isTitle = line.hasPrefix("#")
                        Text(isTitle ? line.trimmingCharacters(in: ["#", " "]) : line.replacing("\n", with: " "))
                            .font(isTitle ? .title(line.hasPrefix("##") ? 20 : 30) : .script(13)).foregroundStyle(isTitle ? .white : Theme.dim)
                            .accessibilityAddTraits(isTitle ? .isHeader : []).readable()
                    }
                }
                // Licences are quoted in the language they were written in.
                .keepsItsSides().frame(maxWidth: px(680), alignment: .leading).padding(.vertical, px(24)).padding(.horizontal, px(74)).frame(maxWidth: .infinity)
            }
            BackButton().inCorner()
        }
        .background(Theme.black)
        .accessibilityIdentifier("notices")
    }
}

private extension View {
    func readable() -> some View {
        #if os(tvOS)
        readByRemote()
        #else
        textSelection(.enabled)
        #endif
    }
}
