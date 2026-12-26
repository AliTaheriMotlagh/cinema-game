import Foundation

/// A thing off the shelves of the rental house: what it is for, which models there are, and what its parts do.
///
/// How it looks is in `StageEngine.EquipmentModel`, under the same names. A test keeps the two together.
public struct Equipment: Identifiable, Hashable, Sendable {
    public struct Model: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        /// Typical figures, of no particular maker.
        public let spec: String
        /// Real ones, by the names that stand on them. The same in every language.
        public let known: String
        /// Somebody on the set needs something, and among its sisters only this model answers.
        public let call: String

        init(_ id: String, _ name: String, _ spec: String, known: String = "", call: String) {
            (self.id, self.name, self.spec, self.known, self.call) = (id, name, spec, known, call)
        }
    }

    public struct Part: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let note: String
        /// Parts that have to be there before this one can go on.
        let needs: [String]
        /// The only model of which this is true. Such a part takes the place of the general one.
        let model: String?

        init(_ id: String, _ name: String, _ note: String, on needs: [String] = [], of model: String? = nil) {
            (self.id, self.name, self.note, self.needs, self.model) = (id, name, note, needs, model)
        }
    }

    public struct Action: Identifiable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let note: String

        init(_ id: String, _ name: String, _ note: String) { (self.id, self.name, self.note) = (id, name, note) }
    }

    public let id: String
    public let name: String
    public let department: Department
    /// Whose hands it is in, the first of them most of all.
    public let jobs: [String]
    public let does: String
    /// What goes wrong with it, said by somebody who has seen it go wrong.
    public let care: String
    /// How to manage without one.
    public let instead: String
    public let models: [Model]
    let allParts: [Part]
    public let actions: [Action]

    init(
        _ id: String, _ name: String, _ department: Department, jobs: [String], does: String, care: String, instead: String,
        models: [Model], parts: [Part], actions: [Action] = []
    ) {
        (self.id, self.name, self.department, self.jobs) = (id, name, department, jobs)
        (self.does, self.care, self.instead) = (does, care, instead)
        (self.models, allParts, self.actions) = (models, parts, actions)
    }

    /// The parts of one model, in the order in which they are put together. `present` are those that the model really has.
    public func parts(of model: String, present: Set<String>) -> [Part] {
        allParts.filter { $0.model == nil && present.contains($0.id) }.map { part in
            guard let own = allParts.first(where: { $0.id == part.id && $0.model == model }) else { return part }
            return Part(own.id, own.name, own.note, on: part.needs, of: model)
        }
    }

    public func model(_ id: String) -> Model { models.first { $0.id == id } ?? models[0] }

    /// Everything in the house, shelf by shelf.
    public static let all: [Equipment] = cameraShelf + lightShelf + gripShelf + soundShelf
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func named(_ id: String) -> Equipment? { byID[id] }
    /// What somebody with this job has in their hands. Their own things first.
    public static func used(by role: String) -> [Equipment] {
        all.filter { $0.jobs.contains(role) }.enumerated().sorted { ($0.element.jobs.firstIndex(of: role) ?? 9, $0.offset) < ($1.element.jobs.firstIndex(of: role) ?? 9, $1.offset) }.map(\.element)
    }
    /// The departments that keep something here, in the order of the credits.
    public static var departments: [Department] { Department.allCases.filter { department in all.contains { $0.department == department } } }
}
