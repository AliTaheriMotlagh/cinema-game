import StageModel

/// Ten more films. Each one takes a famous scene as its teacher: the same trick of telling, with other people and other words.
/// What each of them learnt, and from whom, is in `Classics.swift`.
extension Story {
    static let after: [Story] = [
        Story(id: "sides", title: "Half Each", logline: "Two comedians divide thirty-one years of jokes, and we sit where the clerk sits.", genre: "Comedy",
              parts: ["a": "Parviz, gets the laughs", "b": "Mansour, sets them up"], scenes: [sidesOffice], look: "postcard"),
        Story(id: "key", title: "Somebody Else’s Key", logline: "A stranger’s key, a village that is not in a hurry, and a bakery that opens at four.", genre: "Drama",
              parts: ["a": "Nima, out of breath", "b": "The old man in the courtyard"], scenes: [keyYard], look: "ember"),
        Story(id: "lamp", title: "The Lamp Is On", logline: "A whole town plays lighthouse for one man. His daughter has come to visit.", genre: "Drama",
              parts: ["a": "Yunes, a neighbour", "b": "Parvaneh, the daughter"], scenes: [lampRoof], look: "harbour"),
        Story(id: "other", title: "Three Weeks of Somebody Else", logline: "A house painter was a great actor for three weeks. Then the great actor rang.", genre: "Drama",
              parts: ["a": "Omid, paints houses", "b": "Dina, runs the theatre"], scenes: [otherStage], look: "meadow"),
        Story(id: "calls", title: "The Switchboard", logline: "Forty years at a hospital’s telephone, and nobody has told him that it no longer rings here.", genre: "Drama",
              parts: ["a": "Mister Sabet, on the telephone", "b": "Mina, from the office"], scenes: [callsNight], look: "harbour"),
        Story(id: "sugar", title: "Pass the Sugar", logline: "Brother and sister talk about tea. It is not about tea, and the door is open.", genre: "Comedy",
              parts: ["a": "Leili, the sister", "b": "Kian, borrowed the car"], scenes: [sugarRoom], look: "meadow"),
        Story(id: "drip", title: "Whose Ceiling", logline: "It drips. Two neighbours settle who owns the water, and nobody looks for the hole.", genre: "Comedy",
              parts: ["a": "Mrs. Farahani, first floor", "b": "Mister Shams, second floor"], scenes: [dripRoom], look: "postcard"),
        Story(id: "linen", title: "The Linen Room", logline: "A famous surgeon needs a bed. The woman who can find one runs the laundry.", genre: "Crime",
              parts: ["a": "Aghdas, runs the laundry", "b": "Doctor Rastin, a surgeon"], scenes: [linenOffice], look: "ember"),
        Story(id: "first", title: "Say It to Me First", logline: "Tomorrow she has to tell her father. Tonight a friend plays the father.", genre: "Romance",
              parts: ["a": "Sara, leaves tomorrow", "b": "Milad, plays the father"], scenes: [firstCafe], look: "ember"),
        Story(id: "window", title: "Third Floor, Left", logline: "The flat across the street burnt out in spring. Tonight there is a light in it.", genre: "Thriller",
              parts: ["a": "Pouya, cannot sleep", "b": "Hana, wants to"], scenes: [windowNight], look: "harbour"),
    ]

    static let sidesOffice = ScriptScene(
        id: "sides1", set: "office", heading: "INT. REGISTRY OFFICE — DAY", action: "We never see the clerk: we sit in his chair. PARVIZ and MANSOUR stand before the desk in their stage suits. Half of the form is filled in.",
        hour: 11, mood: .day, marks: ["a": "visitor", "b": "centre"], beats: [
            l("b", "Thirty-one years. He gets the laugh, I get the pause before it.", .sad),
            l("a", "Please write that down. He admits that there is a laugh.", .amused),
            l("b", "Then write that the pause is mine. Without it nobody laughs.", .determined), p("a", 1.2, .amused),
            l("a", "Did you see? That was his.", .warm),
            l("b", "And who gets the one with the umbrella?", .suspicious),
            l("a", "We wrote it in your mother’s kitchen. Somebody has to hold the umbrella.", .sad), p("b", 1.0, .sad),
            l("b", "Can the form wait until after the show tonight?", .tender),
        ], eyes: "nobody"
    )
    static let keyYard = ScriptScene(
        id: "key1", set: "yard", heading: "EXT. COURTYARD IN A VILLAGE — DUSK", action: "The light is going. An OLD MAN sits on the wooden bed with his tea. NIMA comes through the gate with a key in one hand, and has been running.",
        hour: 18.4, mood: .warm, marks: ["a": "gate", "b": "bench"], beats: [
            l("a", "Excuse me. Does Karim the baker live here?", .nervous), w("a", "path", .nervous),
            l("b", "Sit down. You are out of breath.", .warm),
            l("a", "I have his key. I took it by mistake, and he opens at four in the morning.", .nervous),
            l("b", "Everybody wants bread, and nobody wants tea.", .amused), p("a", 0.8, .nervous),
            l("a", "If the shop stays closed tomorrow, he will lose it.", .determined),
            l("b", "And for that you ran up the hill? For another man’s bread?", .suspicious),
            l("a", "It was in my pocket. That makes it my business.", .determined), p("b", 1.0, .tender),
            l("b", "He is my son. The blue door. Knock loudly, he sleeps like his mother.", .warm),
        ]
    )
    static let lampRoof = ScriptScene(
        id: "lamp1", set: "roof", heading: "EXT. ROOF ABOVE THE HARBOUR — NIGHT", action: "YUNES stands on the roof and swings a lamp, slowly, once round and once round. PARVANEH has come up the stairs in her travelling coat.",
        hour: 21, mood: .night, marks: ["a": "sky", "b": "door"], beats: [
            l("b", "Who are you waving that lamp at?", .suspicious), w("b", "vents", .suspicious),
            l("a", "At your father. At nine he looks out of his window for the lighthouse.", .neutral),
            l("b", "They switched off the lighthouse in spring.", .suspicious), p("a", 1.0, .sad),
            l("a", "We know. The whole town knows. Do not say it so loudly.", .nervous),
            l("b", "And who decided not to tell him?", .angry),
            l("a", "Nobody. One night it was my turn.", .sad), p("b", 1.0, .sad),
            l("b", "And when he walks down to the harbour?", .sad),
            l("a", "Then the road is closed. We take turns with that, too.", .tender),
            l("b", "Give me the lamp. You are holding it too still.", .tender),
        ], eyes: "b"
    )
    static let otherStage = ScriptScene(
        id: "other1", set: "stage", heading: "INT. EMPTY THEATRE — AFTERNOON", action: "One work light. OMID has put his script back on the pile, on top of the others. DINA has let him wait, and now she stands in front of him.",
        hour: 16, mood: .tense, marks: ["a": "c", "b": "b"], beats: [
            l("b", "The real one rang this morning. He asked how he was.", .neutral),
            l("a", "And how am I?", .nervous),
            l("b", "For three weeks you rehearsed with my people. Did you want money?", .suspicious),
            l("a", "I paid for the coffee. Every day.", .sad),
            l("b", "Then what was it for?", .angry), p("a", 1.1, .sad),
            l("a", "When I come as a painter, people show me the wall. When I came as him, they showed me their faces.", .sad),
            l("b", "They cried in the last scene. Because of you, or because of him?", .determined),
            l("a", "He was not there.", .tender), p("b", 1.2, .tender),
            l("b", "Tomorrow is the first night. Come as the painter.", .warm),
        ]
    )
    static let callsNight = ScriptScene(
        id: "calls1", set: "ward", heading: "INT. HOSPITAL CORRIDOR — THREE IN THE MORNING", action: "MISTER SABET has brought his telephone out into the corridor and sits beside it. MINA has a letter in her hand that he should have had on Monday.",
        hour: 3.1, mood: .night, marks: ["a": "wait", "b": "middle"], beats: [
            l("b", "Has nobody told you?", .nervous),
            l("a", "Somebody sent me a plant.", .neutral),
            l("b", "Since Monday a machine has been answering the calls.", .sad), p("a", 1.4, .neutral),
            l("a", "At ten past three a man rings. He always asks whether it is still raining.", .neutral),
            l("b", "That is not what a hospital is for.", .neutral),
            l("a", "No. He never gives his name, either.", .tender), p("b", 1.1, .sad),
            l("b", "And what do you tell him?", .tender),
            l("a", "I go to the window, and I look.", .warm),
        ]
    )
    static let sugarRoom = ScriptScene(
        id: "sugar1", set: "living", heading: "INT. FAMILY LIVING ROOM — EVENING", action: "Their father is resting in the next room, and the door is open a hand’s breadth. LEILI has the teapot. KIAN has the car keys, and wishes that he had not.",
        hour: 19, mood: .warm, marks: ["a": "sofa", "b": "centre"], beats: [
            l("a", "Is there any sugar left for the tea?", .suspicious),
            l("b", "There was. There is none left.", .nervous),
            l("a", "None? There were forty lumps!", .afraid),
            l("b", "The man at the garage likes it very sweet.", .nervous),
            l("a", "And the tea? Does it run again?", .suspicious),
            l("b", "It runs. But the left side is another colour now.", .nervous), p("a", 1.0, .afraid),
            l("a", "Father! Would you like some tea?", .warm), w("b", "chair", .nervous),
            l("b", "He says without sugar. He has known since Thursday.", .amused),
        ]
    )
    static let dripRoom = ScriptScene(
        id: "drip1", set: "living", heading: "INT. APARTMENT, FIRST FLOOR — DAY", action: "Water drips from the ceiling into a cooking pot. MRS. FARAHANI and MISTER SHAMS stand one on each side of it, with perfect manners. Nobody looks up.",
        hour: 11, mood: .day, marks: ["a": "sofa", "b": "centre"], beats: [
            l("b", "That is not my water.", .neutral),
            l("a", "It comes out of your floor, Mister Shams.", .neutral),
            l("b", "My floor is your ceiling. I looked it up. The ceiling belongs to you.", .determined),
            l("a", "Then your water is standing on my property, and it pays no rent.", .determined), p("b", 1.1, .suspicious),
            l("b", "What does one pay in a place like this?", .nervous),
            l("a", "More than your cousin pays in the cellar.", .amused), p("b", 0.8, .nervous),
            l("b", "We could ask on the third floor whose pipe it is.", .neutral),
            l("a", "I did. He has sold the pipe.", .neutral),
        ], eyes: "nobody"
    )
    static let linenOffice = ScriptScene(
        id: "linen1", set: "office", heading: "INT. HOSPITAL, THE LINEN ROOM — NIGHT", action: "Light only from above. DOCTOR RASTIN stands with his hat in his hand and talks. It takes a while until we see to whom: AGHDAS, behind the desk, folding a sheet.",
        hour: 22.5, mood: .tense, marks: ["a": "desk", "b": "visitor"], beats: [
            l("b", "I operated on two ministers this week. And I cannot get a bed for my own mother.", .angry), p("a", 1.0, .neutral),
            l("b", "They say that you can.", .nervous),
            l("a", "You have walked past my door for six years, Doctor.", .neutral),
            l("b", "I did not know what was behind it.", .nervous),
            l("a", "Sheets. And whoever has the sheets has the beds.", .determined), p("b", 1.0, .nervous),
            l("b", "What do you want for it?", .suspicious),
            l("a", "From tomorrow you will say good morning. To everybody on the stairs. By name.", .warm),
        ], eyes: "b"
    )
    static let firstCafe = ScriptScene(
        id: "first1", set: "cafe", heading: "INT. CAFÉ AFTER CLOSING TIME — NIGHT", action: "The chairs are already on the other tables. SARA sits opposite MILAD, who has put on his father’s glasses. Between them is one glass of tea.",
        hour: 22, mood: .warm, marks: ["a": "across", "b": "table"], beats: [
            l("a", "Father, I have taken the job. It is four thousand kilometres away.", .determined),
            l("b", "Too fast. He would not have put his glass down yet.", .amused), p("b", 1.2, .neutral),
            l("b", "Now he has put it down.", .neutral),
            l("a", "I have taken the job.", .nervous),
            l("b", "And who will drive me to the doctor?", .sad), p("a", 1.2, .sad),
            l("a", "You did not say that he would ask that.", .sad),
            l("b", "He will not ask it. He will tell you to take a warm coat.", .tender), p("a", 0.9, .tender),
            l("a", "Again. From the glass.", .determined),
        ]
    )
    static let windowNight = ScriptScene(
        id: "window1", set: "living", heading: "INT. APARTMENT, THIRD FLOOR — LATE AT NIGHT", action: "No lamp is on, so that nobody can look in. POUYA stands at the window. HANA has woken up and looks for him in the dark.",
        hour: 23.4, mood: .night, marks: ["a": "window", "b": "sofa"], beats: [
            l("a", "There. The light is on again, on the third floor.", .suspicious),
            l("b", "People live there, Pouya. They have lamps.", .amused),
            l("a", "Nobody has lived there since the fire.", .afraid), w("b", "chair", .suspicious),
            l("b", "There is a man at the window.", .suspicious),
            l("a", "Which way is he looking?", .nervous), p("b", 1.0, .afraid),
            l("b", "At us. He is writing something down.", .afraid),
            l("a", "What is he writing?", .afraid),
            l("b", "What I am saying.", .afraid), p("a", 1.2, .afraid),
            l("b", "Now he has stopped.", .afraid),
        ]
    )
}
