import Foundation
import simd
import StageModel
import Wording

/// Something that somebody on a set may send for: what it is called, who needs it, and what it is good for.
struct Ware: Identifiable, Hashable, Sendable {
    /// How it is carried: in front of the chest, on both arms, low between the hands, or as a stand beside the body.
    enum Grip: Hashable, Sendable { case small, broad, low, tall }

    let id: String
    let item: String
    let model: String
    /// What everybody here calls it.
    let name: String
    /// Who asks for it.
    let who: String
    /// How they ask for it by its name, and how they ask when they only say what it has to do.
    let named: String
    let need: String
    /// What it was good for, said by whoever has it now.
    let why: String
    let grip: Grip
    /// How far its middle is over what it lies on, and where the hands are, to the left and right of it.
    let lift: Float
    let half: Float

    init(_ id: String, _ item: String, _ model: String, _ name: String, for who: String, named: String, need: String, why: String, _ grip: Grip = .small, lift: Float = 0, half: Float = 0.12) {
        (self.id, self.item, self.model, self.name, self.who) = (id, item, model, name, who)
        (self.named, self.need, self.why, self.grip, self.lift, self.half) = (named, need, why, grip, lift, half)
    }

    /// The name without what is explained behind it in brackets.
    var short: String { name.said.components(separatedBy: " (")[0] }

    /// The thing in the hands of somebody, seen from their feet.
    func held(_ exhibit: Exhibit) -> Held {
        let up = SIMD3<Float>(0, 1, 0)
        switch grip {
        case .small: return Held(exhibit, at: SIMD3(0, 1.02 + lift, 0.36), hands: [SIMD3(half, 0.05, 0), SIMD3(-half, 0.05, 0)], edge: up)
        case .broad: return Held(exhibit, at: SIMD3(0, 0.88 + lift, 0.42), hands: [SIMD3(half, 0.07, 0), SIMD3(-half, 0.07, 0)])
        case .low: return Held(exhibit, at: SIMD3(0, 0.4, 0.5), hands: [SIMD3(half, 0.52, 0), SIMD3(-half, 0.52, 0)], edge: up)
        case .tall: return Held(exhibit, at: SIMD3(0.4, 0.06, 0.36), turn: .pi / 2, hands: [SIMD3(0, 1.1, 0), SIMD3(0, 0.88, 0)], edge: up)
        }
    }

    /// How much of a walk is left with it.
    var burden: Float {
        switch grip {
        case .small: 1
        case .broad: 0.78
        case .low: 0.82
        case .tall: 0.74
        }
    }

    // MARK: What there is

    static let flags: [Ware] = [
        Ware("flag", "flags", "flag", "Solid flag", for: "viktor", named: "I need a solid flag. Black, and nothing shines through it.", need: "My lamp also lights the wall, and the wall has to be dark. I need something black that stops the light.",
             why: "The black cloth stops the light, and the wall is dark again. Half of my work is taking light away.", .tall),
        Ware("net", "flags", "net", "Net", for: "viktor", named: "Bring me a net, please.", need: "His forehead is a little too bright. Only a little, so nothing black and nothing white. What takes away half a stop?",
             why: "A net takes away half a stop, and nobody ever sees that it was there.", .tall),
        Ware("silk", "flags", "silk", "Small silk", for: "viktor", named: "I need the small silk, please.", need: "The shadow of the nose is too hard. I need something white in front of my lamp that makes the light soft.",
             why: "White cloth makes the lamp larger, and a large lamp makes a soft shadow.", .tall),
        Ware("cookie", "flags", "cookie", "Cookie|a board with holes", for: "viktor", named: "The cookie, please. That is the board with the holes, and nothing to eat.", need: "That wall is dull. I want the shadow of leaves on it, and we have no tree. What do I put in front of my lamp?",
             why: "The light falls through the holes, and now there is a tree outside the window. Nobody has to water it.", .tall),
    ]
    static let heavy: [Ware] = [
        Ware("sandbag", "sandbag", "bag", "Sandbag", for: "viktor", named: "A sandbag, please, before this stand falls on somebody.", need: "My stand is shaking. I need something heavy for its leg, or it falls on somebody.",
             why: "It lies on the leg, and now the lamp stands. No stand without a sandbag, ever.", .broad, half: 0.2),
        Ware("reflector", "reflector", "round", "Reflector", for: "viktor", named: "I need the reflector, please.", need: "The eyes are too dark, and I have no lamp left. I need something that throws our own light back at the face.",
             why: "It is a lamp without a cable: it gives the light back that was already on its way out.", .tall),
        Ware("fogger", "fog", "fogger", "Smoke machine", for: "viktor", named: "The smoke machine, please, and do not touch the hot end.", need: "I want to see the beams of my lamps in the air. What do I need for that?",
             why: "With a little smoke in the air one can see the light itself. Without it there is only a bright wall.", .broad, half: 0.17),
        Ware("fresnel", "fresnel", "650", "Fresnel lamp", for: "viktor", named: "The small Fresnel lamp, please.", need: "I need a small, hard lamp, and I want to make its beam narrow or wide as I like.",
             why: "I turn the knob, the bulb goes nearer to the glass or further away, and the beam gets wide or narrow.", .low, half: 0.17),
    ]
    static let low: [Ware] = [
        Ware("applebox", "applebox", "set", "Apple boxes", for: "bruno", named: "The apple boxes, please.", need: "One of the two is too short for my picture. I need something that they can stand on.",
             why: "Now they are ten centimetres taller, and nobody in the cinema will ever know.", .broad, half: 0.25),
        Ware("baby", "tripod", "baby", "Baby legs", for: "bruno", named: "Bring me the baby legs, please. That is the low tripod.", need: "I want to film from down there, at the height of the knees. What do I put my camera on?",
             why: "Seen from below, everybody looks as if they owned the house.", .low, half: 0.12),
    ]
    static let sound: [Ware] = [
        Ware("lavalier", "lavalier", "wireless", "Lapel microphone", for: "leo", named: "The lapel microphone, please. The very small one, for the collar.", need: "This picture is so wide that my boom would be in it. I need a microphone that disappears under a shirt.",
             why: "It goes under the shirt, and nobody sees it. Now I only have to fight with the shirt.", half: 0.1),
        Ware("recorder", "recorder", "pocket", "Pocket recorder", for: "leo", named: "The pocket recorder, please.", need: "I want to record how this place sounds when nobody speaks. I need something small that I can leave there.",
             why: "Every room has a silence of its own. The editor needs thirty seconds of it to hide the cuts.", half: 0.1),
    ]
    static let slate: [Ware] = [
        Ware("slate", "slate", "clapper", "Slate", for: "mina", named: "My slate! I have left it over there.", need: "They want to roll, and I have nothing to clap with!",
             why: "Without the clap nobody finds the sound that belongs to the picture. Thank you!", half: 0.135),
        Ware("chart", "chart", "colour", "Colour chart", for: "mina", named: "The colour chart, please.", need: "We have a new lamp, and the colourist has to know what red looks like under it. I need something with all the colours on it.",
             why: "Three seconds in front of the lens, and the colourist knows what every colour looked like today.", half: 0.15),
    ]
    static let others: [Ware] = [
        Ware("macro", "lens", "macro", "Macro lens", for: "bruno", named: "The macro lens, please.", need: "I want to see the ring on a finger as big as a house. This lens does not get sharp so near. I need one that does.",
             why: "This one gets sharp when it almost touches things.", lift: 0.05, half: 0.055),
        Ware("zoom", "lens", "zoom", "Zoom lens", for: "bruno", named: "The zoom lens, please, and hold it with both hands.", need: "I want to go from the whole room to one eye, and I cannot take a single step. Which lens can do that?",
             why: "One lens instead of five. That is why it is so heavy.", lift: 0.11, half: 0.08),
        Ware("meter", "meter", "incident", "Light meter", for: "viktor", named: "My light meter, please.", need: "My eyes get used to every light. I need something that tells me in numbers how bright it is.",
             why: "The eye gets used to everything. This does not, so I believe this.", lift: 0.1, half: 0.05),
        Ware("clamp", "clamps", "super", "Super clamp", for: "viktor", named: "A super clamp, please.", need: "I want to fix a lamp to that pipe, and there is no room for a stand. What holds it there?",
             why: "It holds on to anything: a pipe, a door, a table. Just keep your fingers out of it.", lift: 0.08, half: 0.07),
        Ware("kit", "makeup", "kit", "Make-up case", for: "helen", named: "My make-up case, please.", need: "A forehead here shines like a mirror, and I have come without my powder!",
             why: "A little powder, and the camera sees a face again and not a mirror.", .broad, half: 0.2),
        Ware("walkie", "walkie", "radio", "Walkie-talkie", for: "nora", named: "One more walkie-talkie, please, for our driver.", need: "Our driver is outside and does not hear me. He needs something that he can hear me with.",
             why: "Now I can shout at the driver without raising my voice.", half: 0.08),
    ]
    static let all = flags + heavy + low + sound + slate + others
}

/// One time that somebody sends for something.
struct Errand: Hashable, Sendable {
    var ware: Ware
    /// They say what it is called. Otherwise they only say what it has to do.
    var isNamed: Bool
    /// What they want after all, when somebody is already on the way with the first thing.
    var whim: Ware?
    /// The camera rolls while somebody is on the way.
    var meetsTake = false
    var slips = 0
    /// How much of their patience was left when it came, from 0 to 1.
    var share = 0.0

    var words: String { isNamed ? ware.named : ware.need }

    /// What lies ready, on the tables and beside them, and who sends for what. The first two ask by name, unless somebody has done
    /// this before.
    static func draw(_ dice: inout Dice, knows: Bool) -> (small: [Ware], large: [Ware], errands: [Errand]) {
        let flags = Ware.flags.shuffled(using: &dice), heavy = Ware.heavy.shuffled(using: &dice)[0], low = Ware.low.shuffled(using: &dice)[0]
        let sound = Ware.sound.shuffled(using: &dice)[0], slate = Ware.slate.shuffled(using: &dice)[0], others = Ware.others.shuffled(using: &dice)
        let small = [sound, slate, others[0], others[1]].shuffled(using: &dice), large = [flags[0], flags[1], low, heavy].shuffled(using: &dice)
        let hasWhim = dice.share() < 0.7
        let last = dice.share() < 0.5 ? sound : others[0]
        return (small, large, [
            Errand(ware: heavy, isNamed: !knows), Errand(ware: slate, isNamed: !knows, meetsTake: true), Errand(ware: flags[0], isNamed: false, whim: hasWhim ? flags[1] : nil),
            Errand(ware: low, isNamed: false, meetsTake: true), Errand(ware: last, isNamed: false),
        ])
    }
}

/// What somebody drinks, and how they thank for it.
enum Drink: String, CaseIterable, Sendable {
    case black, milk, tea

    var name: String {
        switch self {
        case .black: "Black coffee"
        case .milk: "Coffee with milk"
        case .tea: "Tea"
        }
    }

    /// What they say when they are asked.
    var wish: String {
        switch self {
        case .black: "Black, please, without anything."
        case .milk: "With milk, please."
        case .tea: "A tea, please."
        }
    }

    var thanks: String {
        switch self {
        case .black: "Black, as I like it. You have listened."
        case .milk: "With milk! You are the first one here who remembers that."
        case .tea: "Tea! Somebody here thinks of me."
        }
    }
}
