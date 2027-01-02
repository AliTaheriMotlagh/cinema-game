import Foundation
import StageModel
import Wording

/// The branches of a film crew, in the order a production meets them.
public enum Department: String, Codable, CaseIterable, Sendable, Identifiable {
    case story, production, direction, cast, camera, light, sound, design, effects, post

    public var id: String { rawValue }
    public var name: String {
        switch self {
        case .story: "Story"
        case .production: "Production"
        case .direction: "Direction"
        case .cast: "Cast|a department"
        case .camera: "Camera"
        case .light: "Lighting & Grip"
        case .sound: "Sound & Music"
        case .design: "Art, Costume & Make-up"
        case .effects: "Stunts & Effects"
        case .post: "Post-production"
        }
    }
}

/// A job on the film. The career screen is the end credits, and a finished role puts the player's name there.
public struct Role: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let credit: String
    public let department: Department
    public let pitch: String

    init(_ id: String, _ title: String, _ department: Department, credit: String? = nil, _ pitch: String) {
        self.id = id
        self.title = title
        self.credit = credit ?? title
        self.department = department
        self.pitch = pitch
    }

    public static let all: [Role] = [
        Role("story", "Story", .story, credit: "Story by", "Keeps an idea alive until it is ready to be written."),
        Role("writer", "Screenwriter", .story, credit: "Written by", "Decides what happens, and what is never said out loud."),
        Role("producer", "Producer", .production, credit: "Produced by", "Turns not enough money into a film."),
        Role("locations", "Location Manager", .production, "Finds the place, then finds out what is wrong with it."),
        Role("ad", "1st Assistant Director", .production, "Gets eleven hours of work into a ten-hour day."),
        Role("director", "Director", .direction, credit: "Directed by", "Chooses where we look and when we look away."),
        Role("script", "Script Supervisor", .direction, "Remembers which hand held the glass."),
        Role("casting", "Casting Director", .cast, credit: "Casting by", "Sees the part in a person who cannot see it yet."),
        Role("actor", "Actor", .cast, credit: "Starring", "Says the line as if for the first time, for the ninth time."),
        Role("dp", "Cinematographer", .camera, credit: "Director of Photography", "Paints with exposure, lens and shadow."),
        Role("operator", "Camera Operator", .camera, "Keeps the frame alive while everything in it moves."),
        Role("focus", "Focus Puller", .camera, credit: "1st Assistant Camera", "Holds a face sharp by hand, a few centimetres at a time."),
        Role("clapper", "Clapper Loader", .camera, credit: "2nd Assistant Camera", "One clap, one number, and every take can be found again."),
        Role("dit", "Digital Imaging Technician", .camera, "The only person allowed to say the footage is safe."),
        Role("gaffer", "Gaffer", .light, "Makes a stage look like four in the afternoon."),
        Role("grip", "Key Grip", .light, "Shapes light by taking it away, and moves the camera as if it weighed nothing."),
        Role("sound", "Production Sound Mixer", .sound, "Gets the microphone close and keeps it out of shot."),
        Role("sounddesign", "Sound Designer", .sound, credit: "Sound Design & Mix", "Builds the half of the film you do not notice."),
        Role("foley", "Foley Artist", .sound, "Performs footsteps for people who already walked."),
        Role("composer", "Composer", .sound, credit: "Music by", "Tells the audience what nobody on screen will admit."),
        Role("designer", "Production Designer", .design, "Paints the wall the colour of the character's mood."),
        Role("props", "Set Decorator & Props", .design, credit: "Set Decoration", "Every object is evidence."),
        Role("costume", "Costume Designer", .design, "Introduces the character before they speak."),
        Role("makeup", "Hair & Make-up", .design, credit: "Hair & Make-up Artist", "Takes the shine off and puts the bad night in."),
        Role("stunts", "Stunt Coordinator", .effects, "Makes danger repeatable and everybody walk home."),
        Role("sfx", "Special Effects Supervisor", .effects, "Rain, smoke and fire, on cue."),
        Role("vfx", "VFX Compositor", .effects, credit: "Visual Effects", "Succeeds when no one knows the job was done."),
        Role("editor", "Editor", .post, credit: "Edited by", "Writes the film for the last time."),
        Role("archive", "Archive Researcher", .post, credit: "Archive Research", "Makes a film out of pictures that already exist."),
        Role("colorist", "Colorist", .post, "Gives a hundred shots one mood."),
        Role("marketing", "Marketing & Distribution", .post, "Finds the people this film is for."),
    ]

    public static func named(_ id: String) -> Role { all.first { $0.id == id } ?? all[0] }
}

/// Members of the acting company.
public struct CastMember: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let isFemale: Bool
    public let note: String
    /// Casting facts: playing age, and strengths from 0 to 1.
    public let playingAge: ClosedRange<Int>
    public let warmth, menace, comedy, stillness: Double
    public let dayRate: Int

    public static let all: [CastMember] = [
        CastMember(id: "theo", name: "Theo Lang", isFemale: false, note: "Easy charm. Listens well, rushes his endings.", playingAge: 26...36, warmth: 0.8, menace: 0.25, comedy: 0.7, stillness: 0.4, dayRate: 900),
        CastMember(id: "mara", name: "Mara Voss", isFemale: true, note: "Very still. The camera waits for her.", playingAge: 28...40, warmth: 0.45, menace: 0.6, comedy: 0.3, stillness: 0.95, dayRate: 1400),
        CastMember(id: "ines", name: "Ines Calder", isFemale: true, note: "Precise and quick. Carries authority into a room.", playingAge: 27...38, warmth: 0.35, menace: 0.75, comedy: 0.5, stillness: 0.7, dayRate: 1250),
        CastMember(id: "ruth", name: "Ruth Amsel", isFemale: true, note: "Open face, dry humour, cries without trying.", playingAge: 24...34, warmth: 0.85, menace: 0.15, comedy: 0.75, stillness: 0.5, dayRate: 950),
        CastMember(id: "walter", name: "Walter Brandt", isFemale: false, note: "Forty years on stage. Says less than you wrote, and it is better.", playingAge: 52...68, warmth: 0.5, menace: 0.7, comedy: 0.3, stillness: 0.9, dayRate: 1900),
        CastMember(id: "julian", name: "Julian Cross", isFemale: false, note: "Controlled, elegant, dangerous when polite.", playingAge: 30...44, warmth: 0.4, menace: 0.85, comedy: 0.4, stillness: 0.8, dayRate: 1500),
        CastMember(id: "otis", name: "Otis Falk", isFemale: false, note: "A big presence with a gentle voice.", playingAge: 35...50, warmth: 0.75, menace: 0.5, comedy: 0.8, stillness: 0.55, dayRate: 1100),
        CastMember(id: "kian", name: "Kian Ravan", isFemale: false, note: "Plays people who think too much. His whole face takes part.", playingAge: 30...48, warmth: 0.6, menace: 0.35, comedy: 0.8, stillness: 0.4, dayRate: 1000),
        CastMember(id: "navid", name: "Navid Mehr", isFemale: false, note: "Always has an idea, and looks as if it were yours.", playingAge: 23...35, warmth: 0.75, menace: 0.3, comedy: 0.7, stillness: 0.4, dayRate: 850),
        CastMember(id: "yusef", name: "Yusef Daryan", isFemale: false, note: "Dignity from the cap to the shoes. The funnier it gets, the less he smiles.", playingAge: 40...62, warmth: 0.45, menace: 0.65, comedy: 0.75, stillness: 0.7, dayRate: 1300),
        CastMember(id: "laleh", name: "Laleh Arman", isFemale: true, note: "Quick, modern, and nobody’s daughter until she says so.", playingAge: 22...36, warmth: 0.7, menace: 0.35, comedy: 0.6, stillness: 0.55, dayRate: 1000),
        CastMember(id: "sam", name: "Sam Ferro", isFemale: false, note: "Restless, funny, never the same take twice.", playingAge: 22...32, warmth: 0.7, menace: 0.3, comedy: 0.9, stillness: 0.2, dayRate: 800),
        CastMember(id: "anton", name: "Anton Wolff", isFemale: false, note: "Plays whoever must not show his face. What is under the mask, he tells nobody before the take.", playingAge: 36...58, warmth: 0.3, menace: 0.95, comedy: 0.15, stillness: 0.85, dayRate: 1450),
        CastMember(id: "magnus", name: "Magnus Arden", isFemale: false, note: "Says good evening, and the room gets colder. He never hurries, and he blinks when he is paid for it.", playingAge: 34...56, warmth: 0.25, menace: 0.95, comedy: 0.3, stillness: 0.95, dayRate: 1600),
        CastMember(id: "felix", name: "Felix Lowe", isFemale: false, note: "So polite that you fear for him. Nobody can be afraid and friendly at the same time as he can.", playingAge: 24...38, warmth: 0.8, menace: 0.3, comedy: 0.7, stillness: 0.4, dayRate: 950),
        CastMember(id: "conrad", name: "Conrad Hale", isFemale: false, note: "Begins so quietly that everybody leans forward, and then he shouts. Nobody believes as hard as he does.", playingAge: 26...42, warmth: 0.45, menace: 0.6, comedy: 0.35, stillness: 0.35, dayRate: 1350),
        CastMember(id: "iris", name: "Iris Vale", isFemale: true, note: "Small, and the whole room sees her. Her eyes fill before she knows it, and then she smiles all the same.", playingAge: 20...34, warmth: 0.9, menace: 0.1, comedy: 0.4, stillness: 0.75, dayRate: 1300),
        CastMember(id: "hugo", name: "Hugo Penn", isFemale: false, note: "A voice that everybody trusts, and a dinner jacket that fits. He can wait for somebody without making it look like waiting.", playingAge: 32...50, warmth: 0.75, menace: 0.2, comedy: 0.5, stillness: 0.6, dayRate: 900),
        CastMember(id: "stella", name: "Stella Lind", isFemale: true, note: "Looks at people as if she saw them for the first time. She can stop smiling so slowly that nobody knows when.", playingAge: 20...32, warmth: 0.9, menace: 0.1, comedy: 0.5, stillness: 0.7, dayRate: 1100),
        CastMember(id: "caspar", name: "Caspar Wren", isFemale: false, note: "Worn shoes, good manners. He makes you laugh, and a minute later you want to give him your coat.", playingAge: 28...45, warmth: 0.9, menace: 0.1, comedy: 0.95, stillness: 0.5, dayRate: 1200),
    ]

    /// What the floor calls them, in the language of the game.
    public var firstName: String { String(name.said.prefix { $0 != " " }) }

    /// Somebody who shows another face is still the same person.
    public static func named(_ id: String) -> CastMember { all.first { $0.id == id || Act.faces[$0.id]?.contains(id) == true } ?? all[0] }
}
