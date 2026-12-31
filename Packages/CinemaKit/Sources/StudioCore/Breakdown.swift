import FilmScience
import StageModel
import Wording

/// What has to be there before a scene can be shot: who, in which clothes, between which things, in which colours. An
/// assistant director goes through the script with a set of coloured pencils for this.
public struct Breakdown: Hashable, Identifiable, Sendable {
    public struct Person: Hashable, Identifiable, Sendable {
        public var id: String
        public var name: String
        /// Whose face it has in the game.
        public var member: String
        public var clothes: String
        /// The colour their clothes were given on the set, if somebody touched them.
        public var dye: RGB?
    }

    public struct Paint: Hashable, Identifiable, Sendable {
        /// The part of the set: walls, floor, curtains.
        public var id: String
        public var colour: RGB
    }

    public struct Thing: Hashable, Identifiable, Sendable {
        public var id: String { name }
        public var name: String
        public var count: Int
    }

    public var id: Int
    public var heading: String
    public var people: [Person]
    public var objects: String
    public var paint: [Paint]
    /// The furniture of a place that somebody measured. The game's own sets bring theirs along.
    public var things: [Thing]

    /// One for every scene, in the order of the plan.
    public static func all(in film: FilmProject, plan: ProductionPlan) -> [Breakdown] {
        plan.scenes.map { scene in
            let work = film.scenes[scene.index], page = work.script, location = film.own?.location(page.set)
            var things: [Thing] = [], seen: [String: Int] = [:]
            for piece in location?.pieces ?? [] {
                guard let prop = Prop.named(piece.prop) else { continue }
                seen[prop.id, default: 0] += 1
                // Somebody has sent it to the props truck.
                let n = seen[prop.id] ?? 1, item = n == 1 ? prop.name.lowercased() : "\(prop.name.lowercased()) \(n)"
                guard !work.state.struck.contains(item) else { continue }
                if let i = things.firstIndex(where: { $0.name == prop.name }) { things[i].count += 1 } else { things.append(Thing(name: prop.name, count: 1)) }
            }
            return Breakdown(
                id: scene.index, heading: scene.heading,
                people: work.state.players.map { actor in
                    Person(id: actor.id, name: film.script.character(page.character(actor.id)), member: actor.cast, clothes: page.clothes?[page.character(actor.id)] ?? "", dye: actor.wardrobe == .one ? nil : actor.wardrobe)
                },
                objects: page.objects ?? "", paint: work.state.paint.filter { $0.value != .one }.sorted { $0.key < $1.key }.map { Paint(id: $0.key, colour: $0.value) }, things: things
            )
        }
    }
}
