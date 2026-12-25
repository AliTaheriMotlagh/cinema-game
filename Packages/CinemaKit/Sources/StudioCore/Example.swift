import StageModel
import Wording

public extension Story {
    /// A small film that somebody might have brought along, in the language of the game: a flat with its real measures, a
    /// street, and two people. Whoever stares at an empty page can start from this one and change every word.
    static func example() -> Story {
        var story = blank(title: say("Half the rent"))
        story.logline = say("Two friends have until ten o'clock to find the rent, and one of them has already spent it.")
        story.change = say("They have lost a week, a watch and a coffee machine, and they are still friends.")
        story.parts = ["a": say("Nora, who always pays"), "b": say("Ben, who always means to")]
        story.faces = ["a": "ruth", "b": "sam"]
        story.set(.comedy)

        var flat = Location.room(named: say("The flat on the third floor"))
        (flat.width, flat.depth, flat.height) = (5.2, 4, 2.6)
        flat.openings = [.init(id: "window", isDoor: false, wall: .left, offset: 0.4, cover: .curtains), .init(id: "door", isDoor: true, wall: .right, offset: 1)]
        flat.pieces = [
            .init(id: "sofa", prop: "sofa", x: 0.1, z: -1.5), .init(id: "table", prop: "coffeeTable", x: 0.1, z: -0.45), .init(id: "shelf", prop: "bookshelf", x: 1.8, z: -1.7), .init(id: "plant", prop: "plant", x: -2.2, z: -1.6),
            .init(id: "side", prop: "sideTable", x: -1.25, z: -1.65), .init(id: "lamp", prop: "lamp", x: -1.25, z: -1.65), .init(id: "picture", prop: "picture", x: 0.1, z: -2),
        ]
        // The window looks west, for the last hour of the day.
        flat.facing = 350
        story.keep(flat)

        story.scenes[0].set = flat.id
        story.scenes[0].place = flat.name
        story.scenes[0].marks = ["a": "centre", "b": "sofa"]
        story.scenes[0].hour = 17
        story.scenes[0].mood = .warm
        story.scenes[0].clothes = ["a": say("A coat she has not taken off yet"), "b": say("A dressing gown, at five in the afternoon")]
        story.scenes[0].objects = say("Two cups, one envelope with nothing in it")
        story.scenes[0].aim = say("Nora finds out that there is no money, and that she is not as angry as she should be.")
        story.scenes[0].beats = [
            .init(part: "a", kind: .line(say("The landlord comes at ten. Tell me you have your half.")), emotion: .nervous),
            .init(part: "b", kind: .lookAway, emotion: .nervous),
            .init(part: "b", kind: .line(say("I had it on Monday.")), emotion: .tender),
            .init(part: "a", kind: .line(say("And today?")), emotion: .determined),
            .init(part: "b", kind: .walk("window"), emotion: .nervous),
            .init(part: "b", kind: .line(say("Today we have a very good coffee machine.")), emotion: .warm),
            .init(part: "a", kind: .pause(1.2), emotion: .angry),
            .init(part: "a", kind: .line(say("Then make two. He will want one.")), emotion: .amused),
        ]

        var street = story.nextScene()
        street.set = "alley"
        street.place = say("Behind the building")
        street.marks = ["a": "lamp", "b": "shutter"]
        street.hour = 22.5
        street.mood = .night
        street.weather = .wet
        street.clothes = ["a": say("The same coat, and no watch"), "b": say("His good jacket, wet at the shoulders")]
        street.objects = say("A set of keys")
        street.aim = say("Ben learns what the week has cost her.")
        street.eyes = "b"
        street.beats = [
            .init(part: "b", kind: .line(say("He gave us a week.")), emotion: .warm),
            .init(part: "a", kind: .line(say("He gave you a week. I gave him my watch.")), emotion: .tender),
            .init(part: "b", kind: .pause(1.4), emotion: .sad),
            .init(part: "b", kind: .line(say("I will sell the machine.")), emotion: .determined),
            .init(part: "a", kind: .line(say("No. It is the only thing up there that works.")), emotion: .amused),
        ]
        story.scenes.append(street)
        return story
    }

    /// Nothing in it yet but a name.
    var isEmpty: Bool { scenes.count == 1 && scenes[0].isBlank && logline.isEmpty && locations?.isEmpty != false }
}
