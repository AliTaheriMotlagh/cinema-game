import Foundation

public extension FilmProject {
    /// The three parts of making a film, by the names that people in the trade use.
    enum Phase: String, CaseIterable, Sendable {
        case prepare, shoot, finish

        public var title: String {
            switch self {
            case .prepare: "Preparation"
            case .shoot: "Shooting"
            case .finish: "Finishing"
            }
        }

        public var note: String {
            switch self {
            case .prepare: "before the camera rolls"
            case .shoot: "on the set"
            case .finish: "in the cutting room"
            }
        }

        public var jobs: [Job] {
            switch self {
            case .prepare: [.casting, .design, .direction]
            case .shoot: [.lighting, .camera]
            case .finish: [.editing, .sound, .music, .colour, .release]
            }
        }
    }
}
