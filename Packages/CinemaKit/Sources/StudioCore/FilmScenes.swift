import FilmScience
import simd
import StageModel
import Wording

// Scenes out of further films, told as in FilmStories: the lines are those of the film and nobody else's.

public extension Story {
    internal static let furtherFilms: [Story] = [
        Story(id: "suitor", title: "Haji Agha: The Suitor", logline: "Parviz asks for Parvin’s hand. Her father has heard that she wants to act in films.", genre: "Silent comedy",
              parts: ["a": "Haji Agha, who will not hear of it", "b": "Parviz, who will not give up"], scenes: [suitorRoom], look: "nitrate"),
        Story(id: "lesson", title: "Haji Agha: The Film School", logline: "A teacher explains what cinema is good for. A pupil has a question about nuts.", genre: "Silent comedy",
              parts: ["a": "The teacher", "b": "A pupil, who has thought about it"], scenes: [lessonRoom], look: "nitrate"),
        Story(id: "enlist", title: "The General: The Recruiting Office", logline: "1861. An engine driver wants to be a soldier, and nobody tells him why he may not.", genre: "Silent comedy",
              parts: ["a": "The recruiting officer", "b": "Johnnie Gray, engineer"], scenes: [enlistRoom], look: "sepia"),
        Story(id: "uniform", title: "The General: Annabelle", logline: "She believes that he was a coward. He was the first in the line.", genre: "Silent comedy",
              parts: ["a": "Annabelle Lee", "b": "Johnnie Gray, engineer"], scenes: [uniformYard], look: "sepia"),
        Story(id: "author", title: "Girl Shy: The Publisher", logline: "A tailor’s apprentice who stutters has written a book about how to win women. Today he hears what it is worth.", genre: "Silent comedy",
              parts: ["a": "Roger Thornby, publisher", "b": "Harold, who wrote the book"], scenes: [authorOffice], look: "nitrate"),
        Story(id: "park", title: "Girl Shy: Under the Tree", logline: "He is poor again, and she must not wait for him. So he tells her that it was only a game.", genre: "Silent drama",
              parts: ["a": "Mary, who believes him", "b": "Harold, who lies"], scenes: [parkTree], look: "nitrate"),
        Story(id: "murder", title: "D.O.A.: I Want to Report a Murder", logline: "A man walks into a police station and reports a murder. The captain asks who was murdered.", genre: "Noir",
              parts: ["a": "The captain", "b": "Frank Bigelow, who has not much time"], scenes: [murderDesk], look: "nitrate"),
        Story(id: "ring", title: "His Girl Friday: The Ring", logline: "She has come to tell her editor, who used to be her husband, that she is through. He does not listen.", genre: "Fast comedy",
              parts: ["a": "Walter Burns, editor", "b": "Hildy Johnson, reporter"], scenes: [ringOffice], look: "nitrate"),
        Story(id: "thousand", title: "Safety Last!: A New Idea", logline: "A shop assistant hears through a door what a new idea is worth. He has none, and goes in.", genre: "Silent comedy",
              parts: ["a": "The general manager", "b": "Harold, shop assistant"], scenes: [thousandOffice], look: "nitrate"),
        Story(id: "rooftop", title: "The Phantom of the Opera: On the Roof", logline: "High above Paris she tells him what lives under the opera house. They are not alone.", genre: "Horror",
              parts: ["a": "Christine Daaé, singer", "b": "Raoul, who loves her"], scenes: [rooftopNight], look: "cloak"),
        Story(id: "cemetery", title: "Night of the Living Dead: The Cemetery", logline: "A brother frightens his sister at their father’s grave, as he did when they were small. A man walks between the stones.", genre: "Horror",
              parts: ["a": "Barbra", "b": "Johnny, her brother"], scenes: [cemeteryHill], look: "nitrate"),
    ]

    private static let suitorRoom = ScriptScene(
        id: "suitor1", set: "living", heading: "INT. HAJI AGHA’S HOUSE — DAY", action: "HAJI AGHA and PARVIZ stand in the middle of the room. They sit down side by side on the sofa. PARVIZ explains the cinema to him, and in the end he gets up to go. In the film the house has a veranda.",
        hour: 15, mood: .day, marks: ["a": "chair", "b": "centre"], beats: [
            l("a", "I will never give you my daughter.", .angry),
            l("b", "Why?|Parviz to Haji Agha", .nervous),
            l("a", "There is no why … My daughter wants to be a player, to do sports … to dance … If I gave her to you, how could I look your father in the face?", .angry),
            w("a", "sofa.right", .suspicious),
            w("b", "sofa.left", .determined),
            l("b", "For every country in the world the cinema is the greatest of economic, moral and literary matters. What harm is there if we film in our own country too?", .determined),
            l("a", "Leave it … These words do not go into my head.", .suspicious),
            p("b", 1.8, .suspicious),
            l("b", "You are right, I need a wife and not an acrobat … I am going now, and I will tell everybody …", .determined),
            w("b", "cabinet", .determined),
            l("a", "I beg you … Have respect for this beard.", .afraid),
            p("b", 2.4, .amused),
        ]
    )

    private static let lessonRoom = ScriptScene(
        id: "lesson1", set: "school", heading: "INT. THE SCHOOL FOR FILM ACTORS — DAY", action: "The TEACHER stands before the class and speaks. A PUPIL has listened, and eats nuts.",
        hour: 11, mood: .day, marks: ["a": "board", "b": "pupil"], beats: [
            p("a", 2, .determined),
            l("a", "It is true that there are many obstacles in the life of an artist, but the result lasts for ever.", .determined),
            p("b", 2.4, .suspicious),
            l("b", "Teacher, what is the difference between nuts and the cinema?", .amused),
            p("a", 2.6, .suspicious),
            l("a", "The result is the same. The cinema cures the mind. The appendix, which is the result of nuts, is cured by an operation. So both are cured, only the second is dangerous.", .determined),
            p("b", 2.4, .amused),
        ]
    )

    private static let enlistRoom = ScriptScene(
        id: "enlist1", set: "bureau", heading: "INT. RECRUITING OFFICE, MARIETTA — DAY", action: "An OFFICER writes at his table. JOHNNIE has run all the way, so as to be the first. While he waits, somebody whispers to the officer that he is more valuable to the South as an engineer. Nobody tells Johnnie. He comes back under another name.",
        hour: 10, mood: .day, marks: ["a": "desk", "b": "door"], beats: [
            w("b", "front", .determined),
            l("a", "Your name?", .neutral),
            l("b", "Johnnie Gray.", .warm),
            l("a", "Occupation?", .neutral),
            l("b", "Engineer on the Western and Atlantic Railroad.", .warm),
            p("a", 2.6, .suspicious),
            l("a", "We can’t use you.", .determined),
            p("b", 2.6, .sad),
            w("b", "door", .sad),
            p("b", 1.6, .determined),
            w("b", "front", .suspicious),
            l("b", "William Brown.", .determined),
            l("a", "Occupation?", .suspicious),
            l("b", "Bartender.", .determined),
            p("a", 2.4, .angry),
            w("b", "door", .angry),
            l("b", "If you lose this war don’t blame me.", .angry),
        ]
    )

    private static let uniformYard = ScriptScene(
        id: "uniform1", set: "yard", heading: "EXT. BESIDE THE ENGINE — DAY", action: "JOHNNIE sits alone. ANNABELLE comes and stays standing. In the film he sits on the rod between the wheels of his engine, and when she has gone the engine drives off with him.",
        hour: 13, mood: .day, marks: ["a": "gate", "b": "bench"], beats: [
            p("b", 1.8, .sad),
            w("a", "path", .determined),
            w("b", "near", .warm),
            l("a", "Why didn’t you enlist?", .angry),
            l("b", "They wouldn’t take me.", .sad),
            p("a", 2.4, .suspicious),
            l("a", "Please don’t lie—I don’t want you to speak to me again until you are in uniform.", .angry),
            p("b", 2, .sad),
            w("a", "gate", .angry),
            w("b", "bench", .sad),
            p("b", 5, .sad),
        ]
    )

    private static let authorOffice = ScriptScene(
        id: "author1", set: "office", heading: "INT. THORNBY’S OFFICE — DAY", action: "THORNBY sits behind his desk and has the manuscript before him. HAROLD comes in with a flower in his buttonhole. He has seen himself in marble already, beside Shakespeare.",
        hour: 14, mood: .day, marks: ["a": "chair", "b": "door"], beats: [
            w("b", "visitor", .warm),
            p("b", 1.8, .warm),
            l("b", "I’ve come to see when you’re going to publish my book.", .warm),
            p("a", 3.6, .amused),
            l("a", "Do you call that thing a book? Why, it’s ridiculous—impossible—it’s a joke!", .amused),
            p("b", 5, .sad),
            l("a", "That’s all, young man—you’ll get the usual rejection slip through the mail.", .neutral),
            p("b", 4, .sad),
            l("b", "I—I didn’t think it was much good anyway.", .sad),
            w("b", "door", .sad),
            p("a", 1.6, .neutral),
        ]
    )

    private static let parkTree = ScriptScene(
        id: "park1", set: "yard", heading: "EXT. UNDER A TREE — DAY", action: "HAROLD leans on the tree. MARY finds him and is glad. He knows now that he will never be rich, and that it would be unfair to let her care any longer. In the film it is a park by a lake.",
        hour: 16, mood: .day, marks: ["a": "steps", "b": "tree"], beats: [
            p("b", 1.8, .sad),
            w("a", "shade", .warm),
            l("a", "Oh, I’m so anxious to know how they liked your new chapter.", .warm),
            p("b", 1.8, .nervous),
            l("a", "I knew they would—that wonderful day out in the country.", .tender),
            p("b", 3, .sad),
            l("b", "We—we acted kind of silly that day, didn’t we?", .nervous),
            p("a", 2, .suspicious),
            l("b", "Why—why, you didn’t believe all I said, did you?", .nervous),
            l("a", "I’m afraid I did.", .sad),
            p("b", 4, .sad),
            l("b", "I tell that to all my girls. I was just experimenting—getting ideas—and you believed it!", .amused),
            p("a", 4, .sad),
        ]
    )

    private static let murderDesk = ScriptScene(
        id: "murder1", set: "interview", heading: "INT. HOMICIDE DIVISION — NIGHT", action: "The CAPTAIN sits at his table. BIGELOW stands before him, with his tie undone. The captain has a sheet of paper with a name on it, and it takes him a while until he looks at it.",
        hour: 23, mood: .night, marks: ["a": "left", "b": "door"], beats: [
            w("b", "front", .sad),
            l("b", "I want to report a murder.", .sad),
            l("a", "Sit down.", .neutral),
            w("b", "right", .sad),
            l("a", "Where was this murder committed?", .neutral),
            l("b", "San Francisco, last night.", .neutral),
            l("a", "Who was murdered?", .neutral),
            p("b", 1.8, .sad),
            l("b", "I was.", .sad),
            p("a", 4.4, .suspicious),
            l("b", "Well, do you want to hear me out or don’t you, Captain? I don’t have very much time.", .angry),
            p("a", 2.2, .suspicious),
            l("a", "Your name Bigelow? Frank Bigelow?", .suspicious),
            l("b", "That’s right.", .sad),
            p("a", 1.8, .determined),
            l("a", "Go ahead, Mr. Bigelow.", .determined),
            p("b", 2, .sad),
        ]
    )

    private static let ringOffice = ScriptScene(
        id: "ring1", set: "office", heading: "INT. WALTER’S OFFICE AT THE MORNING POST — DAY", action: "HILDY stands behind the desk beside WALTER, and pulls off her glove. Both talk fast, and neither waits until the other is through.",
        hour: 11, mood: .day, marks: ["a": "close", "b": "desk"], beats: [
            l("b", "Walter, I want to show you something. It’s here. It’s a ring. Take a good look at it.", .determined),
            l("b", "Do you know what it is? It’s an engagement ring.", .determined),
            l("a", "Engagement ring?", .suspicious),
            p("a", 1.4, .sad),
            l("b", "I tried to tell you right away, but you would start reminiscing.", .warm),
            l("b", "I’m getting married, Walter, and I’m also getting as far away from the newspaper business as I can get.", .determined),
            l("a", "What?|Walter to Hildy", .nervous),
            l("b", "I’m through.", .determined),
            l("a", "You get married all you want, but you can’t quit the newspaper business.", .determined),
            l("b", "Oh, why not?", .amused),
            l("a", "I know you, Hildy. I know what quitting would mean to you.", .tender),
            l("b", "What would it mean?", .amused),
            l("a", "It would kill you.", .determined),
            l("b", "You can’t sell me that, Walter Burns.", .amused),
            l("a", "Who says I can’t? You’re a newspaper man.", .determined),
            l("b", "That’s why I’m quitting. I want to go someplace where I can be a woman.", .warm),
            l("a", "You mean be a traitor.", .angry),
            l("b", "A traitor? A traitor to what?", .angry),
            l("a", "A traitor to journalism. You’re a journalist, Hildy.", .determined),
            l("b", "A journalist? Now, what does that mean? Peeking through keyholes, chasing after fire engines, waking people up in the middle of the night to ask them if Hitler’s going to start another war, stealing pictures off old ladies.", .angry),
            l("b", "I know all about reporters, Walter.", .angry),
            p("a", 1.4, .amused),
        ]
    )
}

private extension Story {
    static let thousandOffice = ScriptScene(
        id: "thousand1", set: "office", heading: "INT. THE GENERAL MANAGER’S OFFICE — DAY", action: "The GENERAL MANAGER is angry. HAROLD stands at the door and hears every word. He sees a man climb up a house, in his mind, and goes in. In the film a second gentleman sits there and speaks for him.",
        hour: 14, mood: .day, marks: ["a": "chair", "b": "door"], beats: [
            p("b", 2, .nervous),
            l("a", "I’d give a thousand dollars—to anyone—for a new idea—One that would attract an enormous crowd to our store.", .angry),
            p("a", 1.4, .angry),
            l("a", "Something is wrong with our exploitation! We simply are not getting the publicity that our position in the commercial world calls for.", .angry),
            p("b", 5, .determined),
            w("b", "window", .determined),
            l("b", "Will you give me a thousand dollars, sir—if—if—I can draw hundreds of people to our store?", .nervous),
            p("a", 3.4, .suspicious),
            p("b", 2.4, .warm),
        ]
    )

    static let rooftopNight = ScriptScene(
        id: "rooftop1", set: "roof", heading: "EXT. ROOF OF THE PARIS OPERA — NIGHT", action: "CHRISTINE has fled from the masked ball, and RAOUL is with her. Somewhere above them a dark figure sits and hears everything.",
        hour: 23, mood: .night, marks: ["a": "whisper", "b": "pair"], beats: [
            p("a", 2.4, .afraid),
            l("a", "Are we alone, Raoul? Can anyone overhear what we say?", .afraid),
            p("b", 2.6, .tender),
            l("a", "I have seen him, Raoul! I have seen the Phantom!", .afraid),
            p("b", 3.4, .suspicious),
            l("a", "He is a monster—a loathsome beast! You must save me from him, Raoul!", .afraid),
            p("b", 1.6, .determined),
            l("a", "Mlle. Carlotta, under the spell of his curse will never sing again. Tomorrow I take her place in Faust. After the performance you must take me away!", .nervous),
            l("b", "I shall be at the stage door. We will flee to England.", .determined),
            p("a", 5, .tender),
        ]
    )

    static let cemeteryHill = ScriptScene(
        id: "cemetery1", set: "desert", heading: "EXT. CEMETERY — EVENING", action: "BARBRA has prayed. JOHNNY stands under the tree, bored, and wants to go home. Far behind them a man walks slowly.",
        hour: 17.2, mood: .day, marks: ["a": "stone", "b": "tree"], beats: [
            l("b", "Hey, come on, Barb, church was this morning, huh?", .nervous),
            l("b", "Hey, I mean, praying’s for church, huh? Come on.", .determined),
            l("a", "I haven’t seen you in church lately.", .suspicious),
            l("b", "Well, there’s not much sense in my going to church. Do you remember one time when we were small, we were out here? It was from right over there—I jumped out at you from behind the tree, and Grandpa got all excited, and he shook his fist at me, and he said, “Boy, you’ll be damned to hell.”", .warm),
            l("b", "Remember that? Right over there. Well, you used to really be scared here.", .amused),
            l("a", "Johnny!|Barbra is angry", .angry),
            l("b", "You’re still afraid.", .amused),
            l("a", "Stop it now, I mean it!", .angry),
            l("b", "They’re coming to get you, Barbra.", .amused),
            l("a", "Stop it! You’re ignorant!", .angry),
            l("b", "They’re coming for you, Barbra.", .suspicious),
            l("a", "Stop it! You’re acting like a child!", .angry),
            l("b", "Look, they’re coming for you. Look! There comes one of them now.", .amused),
            l("a", "He’ll hear you!", .nervous),
            l("b", "Here he comes now. I’m getting out of here.", .nervous),
            w("b", "open", .amused),
            l("a", "Johnny!|Barbra is afraid", .afraid),
        ]
    )
}

extension FilmSource {
    static let furtherFilms: [String: FilmSource] = [
        "suitor": haji, "lesson": haji, "enlist": general, "uniform": general, "author": girlShy, "park": girlShy,
        "murder": FilmSource(
            "doa", writers: "Written by Russell Rouse and Clarence Greene.", language: .english,
            freedom: "An American film of 1950. Its copyright was not renewed after twenty-eight years, and it ended there and then.",
            witness: "Heard in the film, line by line, and listened to a second time where a word was in doubt."
        ),
        "ring": FilmSource(
            "friday", writers: "Written by Charles Lederer after “The Front Page”, a play by Ben Hecht and Charles MacArthur.", language: .english,
            freedom: "An American film of 1940. Its copyright was not renewed. The play is of 1928, and its copyright ended with the year 2023.",
            witness: "Heard in the film, line by line, and listened to a second time where a word was in doubt."
        ),
        "thousand": FilmSource(
            "safetylast", writers: "Written by Hal Roach, Sam Taylor and Tim Whelan. H. M. Walker wrote the cards.", language: .english,
            freedom: "An American film of 1923. In the United States everything that came out before 1931 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
        ),
        "rooftop": FilmSource(
            "phantom", writers: "Made from the novel by Gaston Leroux, who died in 1927.", language: .english,
            freedom: "An American film of 1925, in the version of 1929. In the United States everything that came out before 1931 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
        ),
        "cemetery": FilmSource(
            "livingdead", writers: "Written by John Russo and George A. Romero.", language: .english,
            freedom: "An American film of 1968. The cinemas got it without a copyright notice, and by the law of that time it was free from the first evening.", witness: "Heard in the film and compared with the text on Wikisource."
        ),
    ]

    private static let general = FilmSource(
        "general", writers: "Written by Buster Keaton and Clyde Bruckman, with Al Boasberg and Charles Smith.", language: .english,
        freedom: "An American film of 1926. In the United States everything that came out before 1931 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
    )
    private static let girlShy = FilmSource(
        "girlshy", writers: "Written by Sam Taylor, Ted Wilde and Tim Whelan. Thomas J. Gray wrote the cards.", language: .english,
        freedom: "An American film of 1924. In the United States everything that came out before 1931 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
    )
}

extension Critics {
    static let furtherNeeds: [String: [String: Need]] = [
        "suitor": ["a": (52, 0.4, 0.65, 0.7), "b": (28, 0.75, 0.3, 0.45)], "lesson": ["a": (40, 0.6, 0.35, 0.5), "b": (24, 0.7, 0.3, 0.45)],
        "enlist": ["a": (42, 0.4, 0.5, 0.6), "b": (28, 0.7, 0.25, 0.6)], "uniform": ["a": (28, 0.65, 0.35, 0.5), "b": (28, 0.7, 0.25, 0.6)],
        "author": ["a": (56, 0.45, 0.6, 0.6), "b": (26, 0.8, 0.2, 0.4)], "park": ["a": (26, 0.8, 0.2, 0.5), "b": (26, 0.8, 0.2, 0.4)],
        "murder": ["a": (45, 0.45, 0.6, 0.7), "b": (36, 0.45, 0.6, 0.7)], "ring": ["a": (36, 0.6, 0.6, 0.4), "b": (32, 0.55, 0.5, 0.5)],
        "thousand": ["a": (54, 0.45, 0.65, 0.6), "b": (26, 0.8, 0.2, 0.4)], "rooftop": ["a": (27, 0.75, 0.2, 0.5), "b": (32, 0.65, 0.35, 0.6)], "cemetery": ["a": (25, 0.75, 0.2, 0.5), "b": (26, 0.6, 0.4, 0.3)],
    ]
}

extension ScriptScene {
    /// What stands in our rooms and was not yet there when a scene plays, by the names in the set.
    static let anachronisms: [String: Set<String>] = [
        "suitor1": ["television", "boombox", "moving boxes"], "enlist1": ["typewriter"], "uniform1": ["string of bulbs"], "author1": ["projector"], "thousand1": ["projector"],
        "ring1": ["projector"], "murder1": ["camera"], "rooftop1": ["hotel sign", "air conditioner", "camera", "aerial"],
    ]
}

extension Staging {
    static let furtherFilms: [String: Staging] = [
        "suitor1": Staging(moves: [], wants: [
            "a": "You are Haji Agha. Your house, your daughter, your beard. You want this young man out, and nobody in the street should hear why.",
            "b": "You are Parviz. You want Parvin, and you want her father to see that a film is nothing to be ashamed of.",
        ], acts: [
            2: Act("gestic_talk_angry_01", from: 1), 5: Act("gestic_talk_self-assured_01", from: 1), 8: Act("gestic_talk_cool", from: 3), 10: Act("gestic_talk_nervous_01", from: 1),
        ]),
        "lesson1": Staging(moves: [], wants: [
            "a": "You are the teacher. You want them to believe in this art as you do. Then somebody asks about nuts.",
            "b": "You are the pupil. You want to know what this is good for, and you are quite serious.",
        ], acts: [1: Act("gestic_presentation_left_01", from: 0.5), 4: Act("gestic_thoughtful_01"), 5: Act("gestic_talk_self-assured_01", from: 1)]),
        "enlist1": Staging(moves: [], wants: [
            "a": "You are the officer. You have a long line of men and little time. Do not say why this one may not go.",
            "b": "You are Johnnie. She has promised you a kiss if you enlist. You want that uniform, under whatever name.",
        ], acts: [
            1: Act(lean: 0.45), 3: Act(lean: 0.45), 5: Act(lean: 0.2, looks: SIMD3(1.0, 1.5, -1.0)), 12: Act(lean: 0.45), 7: Act("idle_look_around_01"),
        ], rests: ["desk": Act(lean: 0.4, left: SIMD3(0.2, 0.785, 0.34), right: SIMD3(-0.04, 0.785, 0.36), looks: SIMD3(-0.2, 0.75, -0.75))]),
        "uniform1": Staging(moves: [], wants: [
            "a": "You are Annabelle. You wanted to be proud of him. You want one good reason, and he gives you none.",
            "b": "You are Johnnie. You told her the truth, and it sounded like a lie. You want her to stay.",
        ], acts: [0: Act(lean: 0.4, looks: SIMD3(0.8, 0, -2.2)), 10: Act(lean: 0.4, looks: SIMD3(0.8, 0, -2.2))]),
        "author1": Staging(moves: [], wants: [
            "a": "You are Thornby. The whole office has laughed at this book. You want him out before you laugh as well.",
            "b": "You are Harold. You want to be an author, because then you may ask Mary. Do not let him see what he has done to you.",
        ], acts: [3: Act("sit_chair_gestic_shrug_01"), 4: Act("gestic_talk_excited_01", from: 4), 8: Act("gestic_shrug_01")]),
        "park1": Staging(moves: [], wants: [
            "a": "You are Mary. You are happy for him before he has said a word. You want to hear it all.",
            "b": "You are Harold. You love her, and she must not know it. You want her to go, and to be angry with you.",
        ], acts: [11: Act("gestic_laugh_low")]),
        "murder1": Staging(moves: [], wants: [
            "a": "You are the captain. Nothing surprises you any more. Then this man says two words.",
            "b": "You are Bigelow. You have been poisoned, and you have hours. You want somebody to know why.",
        ], acts: [9: Act(lean: 0.3, looks: SIMD3(-0.4, 0.75, -0.45)), 11: Act(lean: 0.35, looks: SIMD3(-0.4, 0.75, -0.45))], rests: ["right": Act(lean: 0.15)]),
        "ring1": Staging(moves: [], wants: [
            "a": "You are Walter. You have just lost her, and you have one minute to make her stay. Say newspaper, and mean yourself.",
            "b": "You are Hildy. You want to have told him, and to be out of this office before you like it again.",
        ], acts: [0: Act(left: SIMD3(0.05, 1.2, 0.4), right: SIMD3(-0.08, 1.22, 0.38)), 1: Act(left: SIMD3(0.05, 1.22, 0.42), right: SIMD3(-0.1, 1.2, 0.36)), 19: Act("gestic_talk_angry_01", from: 1), 21: Act("gestic_shrug_01")]),
        "thousand1": Staging(moves: [], wants: [
            "a": "You are the general manager. The shop is empty and nobody has an idea. You want somebody to say something new.",
            "b": "You are Harold. You have fifteen dollars a week and a girl who thinks that you run this shop. You want that thousand.",
        ], acts: [1: Act("gestic_talk_angry_01", from: 1), 3: Act("gestic_talk_excited_01", from: 1), 0: Act("listen_door"), 6: Act("gestic_talk_nervous_01", from: 1)]),
        "rooftop1": Staging(moves: [], wants: [
            "a": "You are Christine. He is everywhere, even up here. You want to be gone from this house, and you still want to sing.",
            "b": "You are Raoul. You are not sure whether you believe her. You want to take her away in any case.",
        ], acts: [0: Act("idle_look_around_01"), 1: Act("idle_nervous_01"), 9: Act(left: SIMD3(0.12, 1.25, 0.42), right: SIMD3(-0.12, 1.22, 0.42))], extras: [
            Extra("phantom", "The Phantom, who hears it all", played: "erik", at: "tank", lamp: -38, [0: Act("idle_breathe_03", looks: SIMD3(3.5, 1.5, -1.7))]),
        ]),
        "cemetery1": Staging(moves: [], wants: [
            "a": "You are Barbra. You have always been afraid here. You want him to stop, and you want to go home.",
            "b": "You are Johnny. You have driven for three hours and you are bored. You want to see her jump, as she used to.",
        ], acts: [0: Act("idle_look_around_01"), 8: Act("gestic_talk_cool", from: 2), 12: Act("gestic_presentation_left_01", from: 0.5)], extras: [
            Extra("walker", "A man between the stones", played: "walter", at: "far", [0: Act("idle_breathe_03")]),
        ]),
    ]
}

extension Original {
    static let furtherFilms: [String: Original] = [
        "suitor1": Original(from: 1050, to: 1141, views: [
            View("Both, standing", .master, from: SIMD3(-0.4, 1.5, 3.4), to: SIMD3(-0.45, 1.25, 0.6), lens: 40),
            View("Side by side on the sofa", .master, from: SIMD3(-0.35, 1.2, 0.35), to: SIMD3(0.36, 0.98, -2.3), lens: 38),
            View("Haji Agha", .closeA, from: SIMD3(-0.15, 1.25, -0.6), to: SIMD3(0.72, 1.12, -2.3), lens: 50),
        ], cuts: [Cut(.opening, 0, film: 1051),
                  Cut(.before(5, 0.2), 1, film: 1078, why: "They sit down, and the camera comes down with them. The quarrel is between two people on one sofa, so both of them stay in the picture."),
                  Cut(.during(10), 2, film: 1131, why: "Until now they shared the picture. Now he is afraid, and he is alone in it.")], cards: [0: 2.8, 1: 1.6, 2: 8.5, 5: 8, 6: 3.2, 8: 6, 10: 3.5], brightness: 0.6),
        "lesson1": Original(from: 3785, to: 3935, views: [
            View("The teacher", .closeA, from: SIMD3(1.0, 1.45, 0.1), to: SIMD3(3.3, 1.35, -0.2), lens: 42),
            View("The pupil", .closeB, from: SIMD3(1.95, 1.2, -0.1), to: SIMD3(0.2, 1.0, -0.35), lens: 42),
            View("The class", .master, from: SIMD3(-2.4, 1.7, 1.9), to: SIMD3(1.4, 1.0, -0.4), lens: 28),
        ], cuts: [Cut(.opening, 2, film: 3785),
                  Cut(.before(1, 0.6), 0, film: 3788, why: "First the class, so that we know where we are. Then the one who speaks."),
                  Cut(.after(1, 0.3), 1, film: 3878, why: "Somebody has listened. We see his face before we read his question, and we want to know what is coming."),
                  Cut(.after(3, 0.2), 0, film: 3900, why: "The question has been asked. Now it is more fun to watch the one who has to answer it."), Cut(.after(5, 0.2), 1, film: 3930)], cards: [1: 6, 3: 4, 5: 9], brightness: 0.3),
        "enlist1": Original(from: 354, to: 546, views: [
            View("The counter", .master, from: SIMD3(-1.0, 1.55, 1.5), to: SIMD3(0.0, 1.22, -0.6), lens: 30),
            View("The officer", .closeA, from: SIMD3(0.05, 1.4, 0.15), to: SIMD3(-0.24, 1.08, -1.22), lens: 40),
            View("Johnnie", .closeB, from: SIMD3(-0.4, 1.4, -0.9), to: SIMD3(0.1, 1.48, 0.45), lens: 35),
            View("Johnnie at the door", .closeB, from: SIMD3(-0.5, 1.5, -0.4), to: SIMD3(0.86, 1.4, 1.35), lens: 40),
        ], cuts: [
            Cut(.opening, 0, film: 360),
            Cut(.before(1, 0.5), 2, film: 366, why: "The officer asks, and the film looks at the one who wants something. His hope is the whole scene."), Cut(.during(3), 0, film: 378), Cut(.after(4, 0.2), 0, film: 384), Cut(.during(6), 0, film: 414),
            Cut(.after(6, 0.6), 2, film: 420, why: "He has heard no. The film does not look at the one who said it. It looks at the one whom it hits."), Cut(.before(11, 3), 0, film: 474), Cut(.before(11, 0.2), 2, film: 486),
            Cut(.during(12), 0, film: 492),
            Cut(.before(16, 1), 3, film: 543, why: "At the door he stops being polite, and the camera has gone there with him."),
        ], cards: [1: 1.8, 2: 1.8, 3: 1.8, 4: 3, 6: 2, 11: 2, 12: 1.8, 13: 1.8, 16: 3], brightness: 0),
        "uniform1": Original(from: 639, to: 690, views: [
            View("Beside the engine", .master, from: SIMD3(0.6, 1.5, 2.2), to: SIMD3(1.5, 0.95, -1.8), lens: 35),
            View("Both, close", .overB, from: SIMD3(0.75, 1.55, 0.55), to: SIMD3(1.2, 1.35, -1.5), lens: 42),
            View("Alone", .closeB, from: SIMD3(0.2, 1.35, -0.4), to: SIMD3(2.06, 0.85, -2.3), lens: 40),
        ], cuts: [Cut(.opening, 0, film: 639.4),
                  Cut(.during(3), 1, film: 646, why: "They speak, so the film comes closer. It does so behind the card, where nobody notices the cut."),
                  Cut(.after(6, 1.5), 0, film: 668, why: "She goes, and the film steps back. The empty place beside him is the thing to see."),
                  Cut(.after(6, 7), 2, film: 679, why: "Everything has been said, and the film stays with him. That is how we know whose story it is.")], cards: [3: 2.2, 4: 2.2, 6: 10], brightness: 2.1),
        "author1": Original(from: 2950, to: 3070, views: [
            View("The office", .master, from: SIMD3(2.8, 1.65, 2.3), to: SIMD3(0.6, 1.1, -0.75), lens: 25),
            View("Harold", .closeB, from: SIMD3(1.15, 1.42, -1.15), to: SIMD3(0.35, 1.45, 0.35), lens: 42),
            View("The publisher", .closeA, from: SIMD3(0.6, 1.35, -0.1), to: SIMD3(1.32, 1.08, -1.95), lens: 45),
        ], cuts: [
            Cut(.opening, 0, film: 2951),
            Cut(.before(2, 1.6), 1, film: 2958, why: "He speaks, and he is so sure of himself. We need this face now, because we shall see it change."), Cut(.before(2, 0.2), 0, film: 2976),
            Cut(.after(2, 1.1), 1, film: 2997, why: "The other one laughs, and the film looks at the man who is laughed at. A blow is seen on the face that it hits."),
            Cut(.before(4, 0.9), 2, film: 3005, why: "Now the one who decides. His face gives the answer before the card comes, and so the film shows him first and the words after him."),
            Cut(.after(4, 0.1), 1, film: 3016, why: "The sentence was short. What it does takes longer, and so the film gives his silence more time than the words."), Cut(.before(6, 0.8), 2, film: 3036), Cut(.after(6, 0.8), 1, film: 3047), Cut(.after(8, 1.9), 0, film: 3067),
        ], cards: [2: 4.5, 4: 7, 6: 5.5, 8: 3.5], brightness: -0.1),
        "park1": Original(from: 3130, to: 3300, views: [
            View("Under the tree", .master, from: SIMD3(-0.6, 1.5, -3.7), to: SIMD3(-1.85, 1.1, -1.0), lens: 35),
            View("Both, close", .overA, from: SIMD3(-1.05, 1.55, -2.55), to: SIMD3(-1.88, 1.38, -1.0), lens: 38),
            View("Mary", .closeA, from: SIMD3(-2.45, 1.52, -2.0), to: SIMD3(-1.42, 1.5, -0.72), lens: 42),
            View("Harold", .closeB, from: SIMD3(-1.0, 1.55, -2.0), to: SIMD3(-2.35, 1.6, -1.2), lens: 42),
        ], cuts: [
            Cut(.opening, 0, film: 3165), Cut(.during(2), 1, film: 3190),
            Cut(.after(4, 0.1), 2, film: 3200, why: "She is happy. The film shows it large, because in a moment he is going to take it away from her."), Cut(.after(4, 1.6), 3, film: 3215), Cut(.during(6), 1, film: 3225), Cut(.after(6, 1), 2, film: 3230),
            Cut(.before(8, 0.4), 3, film: 3235, why: "He is about to lie. We have to see what it costs him, or we would believe him as she does."), Cut(.during(8), 1, film: 3245),
            Cut(.before(9, 0.3), 2, film: 3252, why: "The answer weighs more than the question, and so the film is with her before she speaks."),
            Cut(.after(9, 0.2), 3, film: 3260),
            Cut(.after(11, 0.1), 2, film: 3285, why: "The cruel sentence is over, and the film looks at the one who has to live with it."), Cut(.after(11, 2.4), 1, film: 3295),
        ], cards: [2: 4, 4: 4, 6: 4.5, 8: 4, 9: 2.2, 11: 7], brightness: 0.1),
        "murder1": Original(from: 114, to: 185, views: [
            View("Across the table", .master, from: SIMD3(1.35, 1.75, 2.3), to: SIMD3(-0.25, 1.15, -0.5), lens: 30),
            View("Bigelow", .closeB, from: SIMD3(-0.55, 1.25, -0.2), to: SIMD3(0.98, 1.22, -0.45), lens: 45),
            View("The captain", .closeA, from: SIMD3(0.5, 1.25, -0.15), to: SIMD3(-0.98, 1.14, -0.45), lens: 45),
            View("Over the captain’s shoulder", .overA, from: SIMD3(-1.75, 1.45, 0.1), to: SIMD3(0.98, 1.1, -0.45), lens: 32),
        ], cuts: [
            Cut(.opening, 0, film: 117),
            Cut(.before(7, 0), 1, film: 134, why: "Until now the film stood far away. It has saved its first close picture for the answer to this question."),
            Cut(.after(8, 0.7), 2, film: 141, why: "What can one say to that? The film asks the captain."),
            Cut(.before(10, 0.3), 3, film: 147, why: "He loses his patience. With the captain’s shoulder in the picture one feels the table between them."), Cut(.after(10, 0.2), 2, film: 151), Cut(.before(13, 0.1), 1, film: 155), Cut(.after(13, 0.4), 2, film: 160),
            Cut(.after(15, 0.3), 1, film: 172, why: "Somebody wants to hear it at last. From here on the film belongs to him."),
        ], brightness: 0.2),
        "ring1": Original(from: 575, to: 634, views: [
            View("Both behind the desk", .master, from: SIMD3(0.35, 1.62, 0.75), to: SIMD3(0.15, 1.32, -1.85), lens: 42),
            View("Both, close", .overA, from: SIMD3(0.02, 1.52, -0.2), to: SIMD3(0.17, 1.46, -1.85), lens: 45),
        ], cuts: [Cut(.opening, 0, film: 575),
                  Cut(.before(2, 1.5), 1, film: 584, why: "A ring is small. The film comes closer to see it, and to see what it does to him."),
                  Cut(.before(6, 0.4), 0, film: 596, why: "The film steps back and stays there. They have room for their hands now, and the quarrel runs on without another cut.")], brightness: 1.1),
        "thousand1": Original(from: 2568, to: 2678, views: [
            View("Harold at the door", .closeB, from: SIMD3(-0.7, 1.5, 0.75), to: SIMD3(-2.45, 1.42, 1.75), lens: 45),
            View("The general manager", .closeA, from: SIMD3(0.55, 1.4, 0.05), to: SIMD3(1.32, 1.12, -1.95), lens: 42),
            View("The office", .master, from: SIMD3(2.8, 1.65, 2.3), to: SIMD3(0.6, 1.1, -0.75), lens: 25),
        ], cuts: [Cut(.opening, 0, film: 2570),
                  Cut(.before(1, 0.7), 1, film: 2592, why: "Harold hears a voice. The film shows us whose it is, and we are ahead of him."), Cut(.during(3), 2, film: 2617),
                  Cut(.after(3, 0.2), 0, film: 2621, why: "The man in the office only shouts. The man at the door gets an idea, and that is the event."),
                  Cut(.before(6, 2), 2, film: 2636, why: "He goes in, and now one has to see the whole way: a small man, a large room, and the desk at its end.")], cards: [1: 7, 3: 9.5, 6: 9], brightness: 2),
        "rooftop1": Original(from: 3075, to: 3296, views: [
            View("Both on the roof", .master, from: SIMD3(1.05, 1.5, -1.45), to: SIMD3(3.2, 1.3, -1.74), lens: 32),
            View("Both, close", .overB, from: SIMD3(1.65, 1.55, -1.5), to: SIMD3(3.2, 1.5, -1.72), lens: 42),
            View("Somebody listens", .insert, from: SIMD3(-1.7, 0.9, -0.9), to: SIMD3(-3.4, 1.6, -2.1), lens: 42),
        ], cuts: [
            Cut(.opening, 0, film: 3084),
            Cut(.during(1), 1, film: 3096, why: "She whispers, and so we have to come closer."), Cut(.during(3), 0, film: 3124),
            Cut(.after(3, 1), 2, film: 3128, why: "She says that she has seen him, and the film shows him to us. Now we know more than the two of them, and that is suspense."),
            Cut(.after(3, 3), 1, film: 3132, why: "The same picture as before. It frightens us now, because we know who is listening."), Cut(.during(5), 0, film: 3148),
            Cut(.after(8, 0.3), 2, film: 3184, why: "They have made their plan, and he has heard it. The film needs no word for that."), Cut(.after(8, 2), 1, film: 3190), Cut(.after(8, 4), 0, film: 3280),
        ], cards: [1: 7, 3: 4, 5: 7.5, 7: 16, 8: 8], brightness: 1.8),
        "cemetery1": Original(from: 327, to: 396, views: [
            View("Johnny under the tree", .closeB, from: SIMD3(2.35, 1.4, 1.0), to: SIMD3(4.0, 1.42, 0.6), lens: 40),
            View("Barbra", .closeA, from: SIMD3(4.0, 1.55, 1.3), to: SIMD3(2.9, 1.45, 0.45), lens: 42),
            View("Both", .master, from: SIMD3(3.3, 1.5, 2.9), to: SIMD3(3.4, 1.35, 0.5), lens: 40),
            View("Between the stones", .insert, from: SIMD3(3.0, 1.6, 2.2), to: SIMD3(1.6, 1.0, -7.5), lens: 40),
        ], cuts: [
            Cut(.opening, 0, film: 328), Cut(.before(2, 0.2), 1, film: 350), Cut(.after(2, 0.1), 0, film: 356),
            Cut(.before(5, 0.2), 2, film: 360, why: "The teasing begins, and for that one needs both of them: the one who does it and the one who has to bear it."),
            Cut(.before(8, 0.2), 0, film: 368, why: "The film gives this sentence to him alone. It is a joke, and soon nobody will laugh at it."), Cut(.before(11, 0.2), 1, film: 372),
            Cut(.before(12, 0.1), 3, film: 379, why: "He points, and the film looks where he points. A small man, far away. That is enough."), Cut(.before(13, 0.1), 2, film: 380),
            Cut(.before(16, 0.2), 1, film: 396, why: "The last picture is hers. She is the one who stays, and we stay with her."),
        ], brightness: 0),
    ]
}
