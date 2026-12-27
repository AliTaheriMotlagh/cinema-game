import StageModel

/// Six more films, each in a place of its own.
extension Story {
    static let away: [Story] = [
        Story(id: "nine", title: "Table Nine", logline: "Every Thursday he orders two coffees and drinks one. The waitress is the first who asks.", genre: "Romance",
              parts: ["a": "Lena, waitress", "b": "Jonas, a guest"], scenes: [nineEvening, nineMorning], look: "meadow"),
        Story(id: "ten", title: "Ten Past Ten", logline: "A man confesses to a burglary that has not happened yet.", genre: "Crime",
              parts: ["a": "Inspector Sorel", "b": "Mister Page, wants to confess"], scenes: [tenBefore, tenAfter], look: "harbour"),
        Story(id: "visit", title: "Visiting Hours", logline: "A man comes to the hospital every night, because somebody there has his wife’s heart.", genre: "Drama",
              parts: ["a": "Emil, 70", "b": "Nadia, night nurse"], scenes: [visitNight], look: "harbour"),
        Story(id: "longest", title: "The Longest Night", logline: "On the longest night of the year a daughter comes home. Nobody mentions the ten years in between.", genre: "Family",
              parts: ["a": "The father", "b": "Shirin, the daughter"], scenes: [longestDusk, longestMorning], look: "ember"),
        Story(id: "parents", title: "Parents’ Evening", logline: "A boy has written about what his mother does. His teacher has read it twice.", genre: "Comedy",
              parts: ["a": "Mister Hale, teacher", "b": "Mrs. Moss, the mother"], scenes: [parentsRoom], look: "meadow"),
        Story(id: "eleven", title: "Eleven Storeys", logline: "Two people on the roof of a hotel, and a door that only opens from the inside.", genre: "Thriller",
              parts: ["a": "Max, a thief", "b": "Cleo, who had a necklace"], scenes: [elevenRoof], look: "ember"),
    ]

    static let nineEvening = ScriptScene(
        id: "cafe1", set: "cafe", heading: "INT. CORNER CAFÉ — EVENING", action: "Rain on the window. JONAS sits at table nine with two cups. LENA watches him over the cakes. There is nobody else.",
        hour: 19.5, mood: .warm, marks: ["a": "counter", "b": "table"], beats: [
            l("a", "She is not coming, is she?", .tender),
            l("b", "No. She is very reliable.", .amused),
            w("a", "end", .warm), w("a", "beside", .warm),
            l("a", "Every Thursday you order two coffees, and you drink one.", .suspicious), p("b", 0.8, .sad),
            l("b", "The other one was hers. For eleven years.", .sad),
            l("a", "It is cold by now.", .tender),
            l("b", "She liked it cold.", .warm), p("a", 1.0, .tender),
            l("a", "Then may I have it?", .nervous),
        ]
    )
    static let nineMorning = ScriptScene(
        id: "cafe2", set: "cafe", heading: "INT. CORNER CAFÉ — MORNING", action: "The next day. Sun on the counter. JONAS is at table nine again, in the same jacket. LENA has not taken her coat off yet.",
        hour: 8.5, mood: .day, marks: ["a": "beside", "b": "table"], beats: [
            l("a", "It is Friday.", .suspicious),
            l("b", "I know.", .nervous),
            l("a", "You never come on a Friday.", .suspicious),
            l("b", "No. I am new at this.", .nervous), p("a", 0.7, .warm),
            l("a", "And what do you drink on a Friday?", .warm),
            l("b", "I have no idea.", .amused),
            l("a", "Then we start at the top of the board.", .warm),
        ], eyes: "b"
    )
    static let tenBefore = ScriptScene(
        id: "inter1", set: "interview", heading: "INT. POLICE STATION, INTERVIEW ROOM — NIGHT", action: "One lamp, one table, two chairs. SOREL has a file with nothing in it. PAGE has hung up his coat as if he meant to stay.",
        hour: 22.15, mood: .tense, marks: ["a": "left", "b": "right"], beats: [
            l("a", "You want to confess to a burglary.", .neutral),
            l("b", "At the museum. The blue vase.", .neutral),
            l("a", "I rang the museum. The vase is there.", .suspicious), p("b", 0.9, .amused),
            l("b", "What time is it, please?", .neutral),
            l("a", "Nine minutes past ten.", .neutral),
            l("b", "Then you are early, Inspector.", .amused), p("a", 1.2, .suspicious),
            l("a", "Who else knows that you are here?", .determined),
            l("b", "Everybody who is not at the museum.", .amused),
        ]
    )
    static let tenAfter = ScriptScene(
        id: "inter2", set: "interview", heading: "INT. POLICE STATION, INTERVIEW ROOM — LATER", action: "Half an hour has gone by. SOREL stands beside the table with a telephone in her hand. PAGE has not moved.",
        hour: 22.6, mood: .tense, marks: ["a": "beside", "b": "right"], beats: [
            l("a", "The vase is gone.", .angry),
            l("b", "I told you so.", .neutral),
            l("a", "You have been sitting here the whole time.", .suspicious),
            l("b", "With you. I could not wish for a better witness.", .amused), p("a", 1.1, .angry),
            l("a", "And your confession?", .determined),
            l("b", "I never signed it, Inspector.", .neutral),
        ]
    )
    static let visitNight = ScriptScene(
        id: "ward1", set: "ward", heading: "INT. HOSPITAL CORRIDOR — NIGHT", action: "The floor is still wet. EMIL stands at the door of room twelve and does not go in. NADIA has put down her mop.",
        hour: 21.7, mood: .night, marks: ["a": "twelve", "b": "middle"], beats: [
            l("b", "Visiting hours ended at eight.", .neutral),
            l("a", "I am not visiting anybody. I am only listening.", .tender),
            l("b", "Listening to what?", .suspicious), p("a", 0.9, .sad),
            l("a", "The young man in there got a new heart in May.", .tender),
            l("b", "I am not allowed to say whose it was.", .nervous),
            l("a", "You do not have to. I was married to it.", .sad), p("b", 1.3, .tender),
            l("b", "Five minutes. I have to mop this floor again anyway.", .warm),
        ]
    )
    static let longestDusk = ScriptScene(
        id: "yard1", set: "yard", heading: "EXT. COURTYARD OF AN OLD HOUSE — DUSK", action: "Candles float on the pool. THE FATHER sits on the wooden bed beside the samovar. SHIRIN comes through the gate with a small suitcase.",
        hour: 17.3, mood: .warm, marks: ["a": "bench", "b": "gate"], beats: [
            w("b", "path", .nervous),
            l("b", "The gate was open.", .nervous),
            l("a", "It does not close any more. The wood has grown.", .neutral),
            w("b", "beside", .suspicious),
            l("b", "You have laid two plates.", .suspicious),
            l("a", "I always lay two. One is for whoever comes.", .warm),
            l("b", "And who comes?", .nervous), p("a", 1.2, .sad),
            l("a", "Sit down. It is a long night.", .tender),
        ], eyes: "b"
    )
    static let longestMorning = ScriptScene(
        id: "yard2", set: "yard", heading: "EXT. COURTYARD OF AN OLD HOUSE — FIRST LIGHT", action: "The candles are out. THE FATHER kneels at the gate with a hammer. SHIRIN has a blanket round her shoulders and a glass of tea.",
        hour: 7.4, mood: .day, marks: ["a": "gate", "b": "path"], beats: [
            l("b", "What are you doing?", .amused),
            l("a", "I am closing the gate.", .neutral),
            l("b", "You said the wood had grown.", .suspicious), p("a", 0.9, .tender),
            l("a", "There was a wedge under it. I put it there.", .sad),
            l("b", "What for?", .tender),
            l("a", "Somebody might have come at night.", .tender), p("b", 1.2, .sad),
            l("b", "And now?", .tender),
            l("a", "Now everybody is in.", .warm),
        ], eyes: "b"
    )
    static let parentsRoom = ScriptScene(
        id: "school1", set: "school", heading: "INT. CLASSROOM — EVENING", action: "Small desks, small chairs. MRS. MOSS sits on one of them in a very good coat. MISTER HALE holds an exercise book with both hands.",
        hour: 18.6, mood: .warm, marks: ["a": "desk", "b": "pupil"], beats: [
            l("a", "Your son has written about what his mother does.", .nervous),
            l("b", "He is nine. He has a lot of imagination.", .warm),
            l("a", "He writes that you carry two telephones.", .nervous),
            l("b", "Many people do.", .neutral),
            l("a", "And that you would say exactly that.", .afraid), p("b", 1.0, .suspicious),
            l("b", "What mark did you give him?", .neutral),
            l("a", "The best one. Since then there has been a car in front of my house.", .nervous),
            l("b", "It stays until the end of term.", .amused),
        ]
    )
    static let elevenRoof = ScriptScene(
        id: "roof1", set: "roof", heading: "EXT. ROOF OF THE GRAND HOTEL — NIGHT", action: "Red light from the back of the sign. The door has just fallen shut. MAX tries the handle. CLEO does not even look round.",
        hour: 23, mood: .tense, marks: ["a": "vents", "b": "sky"], beats: [
            l("b", "That door only opens from the inside.", .neutral),
            l("a", "You could have told me before it fell shut.", .nervous),
            l("b", "My husband believes that I have brought you up here to push you.", .neutral),
            l("a", "Because of the necklace?", .afraid),
            l("b", "It is glass. Where is the real one?", .determined), p("a", 1.3, .nervous),
            l("a", "He has it. He paid me to steal the copy.", .nervous),
            l("b", "Good. Then we have time. He thinks that you are lying down there already.", .amused),
        ]
    )
}
