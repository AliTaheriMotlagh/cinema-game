import Foundation
import StudioCore
import Testing
import Wording

struct TonguesTests {
    /// English words in a line that is said in Persian. What is engraved on gear stays as it is.
    private func english(in text: String) -> [String] {
        text.matches(of: /[A-Za-z]{2,}/).map { String($0.output) }.filter { !["mm", "fps", "EI", "ND", "LUFS", "LED", "HMI", "DIT", "MOS"].contains($0) }
    }

    @Test func `Whatever a goal reads, it reads it in the language of the game`() {
        Wording.$rehearsed.withValue(.persian) {
            for lesson in Curriculum.all {
                guard case let .stage(stage) = lesson.activity else { continue }
                for goal in stage.goals {
                    for value in [0, 0.03, 1, 5, -4, 40, goal.range.lowerBound, goal.range.upperBound] where value.isFinite && (value > 0 || goal.metric != .tStop) {
                        let text = goal.metric.text(value)
                        #expect(english(in: text).isEmpty, "\(lesson.id): \(text)")
                    }
                }
            }
        }
    }

    @Test func `Lamps have a name in both languages, and keep the letter of the actor they stand for`() {
        Wording.$rehearsed.withValue(.persian) { #expect("Back A".said.contains("نور پشت") && "Back A".said.contains("A")) }
        #expect("Back A".said == "Back A")
    }
}
