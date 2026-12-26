import StageModel
import Wording

/// Somebody who works on the set. All of them do a job that a player can do as well.
public struct CrewMember: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    /// What they are called on the call sheet.
    public let job: String
    /// The role whose credit their work earns.
    public let role: String
    public let isFemale: Bool
    /// What the body does by itself while nobody wants anything, by the name of the motion without the letter in front.
    public let habits: [String]
    /// How they go about.
    public let manner: String?

    public var isMale: Bool { !isFemale }

    public static let all: [CrewMember] = [
        CrewMember(id: "nora", name: "Nora", job: "1st Assistant Director", role: "ad", isFemale: true, habits: ["documents_check", "idle_look_around_01", "cell_phone_textmessage"], manner: "self-assured"),
        CrewMember(id: "frank", name: "Frank", job: "Director", role: "director", isFemale: false, habits: ["idle_look_around_01", "idle_touch_face_01", "gestic_thoughtful_01", "documents_check"], manner: "stroll_01"),
        CrewMember(id: "viktor", name: "Viktor", job: "Gaffer", role: "gaffer", isFemale: false, habits: ["idle_look_around_01", "idle_stretch_arms_01", "idle_scratch_head_01"], manner: "cool_01"),
        CrewMember(id: "leo", name: "Leo", job: "Boom Operator", role: "sound", isFemale: false, habits: ["headphones_idle", "idle_shake_leg_01", "idle_roll_head_01"], manner: nil),
        CrewMember(id: "anna", name: "Anna", job: "Script Supervisor", role: "script", isFemale: true, habits: ["documents_note", "documents_check", "idle_touch_face_01"], manner: nil),
        CrewMember(id: "helen", name: "Helen", job: "Hair & Make-up", role: "makeup", isFemale: true, habits: ["idle_touch_face_01", "idle_waiting_01", "idle_look_around_01"], manner: "stroll_01"),
        CrewMember(id: "bruno", name: "Bruno", job: "Camera Operator", role: "operator", isFemale: false, habits: ["idle_stretch_arms_01", "idle_look_around_01", "drink_idle"], manner: nil),
        CrewMember(id: "mina", name: "Mina", job: "Clapper Loader", role: "clapper", isFemale: true, habits: ["idle_waiting_01", "documents_note", "idle_look_around_01"], manner: nil),
    ]

    public static func named(_ id: String) -> CrewMember? { all.first { $0.id == id } }
}
