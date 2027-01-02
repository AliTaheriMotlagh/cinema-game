import FilmScience
import simd
import StageModel
import Wording

// Scenes out of further films, told as in FilmStories: the lines are those of the film and nobody else's.

public extension Story {
    internal static let furtherFilms: [Story] = [
        Story(id: "secret", title: "Haji Agha: Parvin and Parviz", logline: "She goes to the film school, and her father must not know it. Parviz has a plan, and her father is going to be in it.", genre: "Silent comedy",
              parts: ["a": "Parvin, Haji Agha’s daughter", "b": "Parviz, who has a plan"], scenes: [secretTable], look: "nitrate"),
        Story(id: "suitor", title: "Haji Agha: The Suitor", logline: "Parviz asks for Parvin’s hand. Her father has heard that she wants to act in films.", genre: "Silent comedy",
              parts: ["a": "Haji Agha, who will not hear of it", "b": "Parviz, who will not give up"], scenes: [suitorRoom], look: "nitrate"),
        Story(id: "lesson", title: "Haji Agha: The Film School", logline: "A teacher explains what cinema is good for. A pupil has a question about nuts.", genre: "Silent comedy",
              parts: ["a": "The teacher", "b": "A pupil, who has thought about it"], scenes: [lessonRoom], look: "nitrate"),
        Story(id: "screen", title: "Haji Agha: In the Cinema", logline: "The man who hates the cinema sits in one. Up there on the screen is somebody whom he knows.", genre: "Silent comedy",
              parts: ["a": "Haji Agha, who sees himself", "b": "The voice in the hall"], scenes: [screenHall], look: "nitrate"),
        Story(id: "cure", title: "Haji Agha: The Cure", logline: "The man who hated the cinema makes a speech. Then he learns what else has been kept from him.", genre: "Silent comedy",
              parts: ["a": "Haji Agha, who is cured", "b": "The Director, who has his film"], scenes: [cureRoom], look: "nitrate"),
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
        Story(id: "mask", title: "The Phantom of the Opera: The Mask", logline: "He plays for her and hides his face. She stands behind him, and her hands are already on their way.", genre: "Horror",
              parts: ["a": "Christine Daaé, singer", "b": "The Phantom, who plays for her"], scenes: [maskVault], look: "nitrate"),
        Story(id: "oath", title: "The Phantom of the Opera: The Oath", logline: "She has seen his face. He lets her go, and he tells her what it costs.", genre: "Horror",
              parts: ["a": "Christine Daaé, singer", "b": "The Phantom, who lets her go"], scenes: [oathVault], look: "nitrate"),
        Story(id: "rooftop", title: "The Phantom of the Opera: On the Roof", logline: "High above Paris she tells him what lives under the opera house. They are not alone.", genre: "Horror",
              parts: ["a": "Christine Daaé, singer", "b": "Raoul, who loves her"], scenes: [rooftopNight], look: "cloak"),
        Story(id: "arrival", title: "Dracula: The Arrival", logline: "He has come a long way to sell somebody a house. His client comes down the stairs with a candle, and outside the wolves howl.", genre: "Horror",
              parts: ["a": "Renfield, who sells houses", "b": "Count Dracula, who buys one"], scenes: [arrivalHall], look: "nitrate"),
        Story(id: "alive", title: "Frankenstein: It’s Alive", logline: "He has sewn a man together and held him up into the storm. Now the man lies there again, and everybody looks at his hand.", genre: "Horror",
              parts: ["a": "Henry Frankenstein, who made him", "b": "Victor Moritz, who is afraid for his friend"], scenes: [aliveTower], look: "nitrate"),
        Story(id: "flower", title: "City Lights: The Flower", logline: "She was blind, and somebody has paid for her eyes. Now she gives a rose to a tramp, and her hand knows his.", genre: "Silent drama",
              parts: ["a": "The girl with the flower shop", "b": "The tramp, who would rather go"], scenes: [flowerCorner], look: "nitrate"),
        Story(id: "star", title: "A Star Is Born: Mrs. Norman Maine", logline: "Her husband is dead, and tonight the whole city looks at her. Somebody holds a microphone before her, and she says who she is.", genre: "Drama",
              parts: ["a": "Esther, whom the world calls Vicki Lester", "b": "The announcer with the microphone"], scenes: [starPremiere], look: "threestrip"),
        Story(id: "cemetery", title: "Night of the Living Dead: The Cemetery", logline: "A brother frightens his sister at their father’s grave, as he did when they were small. A man walks between the stones.", genre: "Horror",
              parts: ["a": "Barbra", "b": "Johnny, her brother"], scenes: [cemeteryHill], look: "nitrate"),
    ]

    private static let secretTable = ScriptScene(
        id: "secret1", set: "parlour", heading: "INT. HAJI AGHA’S HOUSE — DAY", action: "PARVIN sits alone at a small table and listens. PARVIZ waits at the door until nobody can hear them. Then he sits down with her, and they put their heads together. In the film he waits outside at the wall, and goes away up a stair.",
        hour: 15, mood: .day, marks: ["a": "right", "b": "door"], beats: [
            p("a", 2.8, .nervous),
            p("b", 2.6, .suspicious),
            w("b", "left", .warm),
            l("a", "If my father finds out that we go to the film school, he will kill me first, and after that he will not give me to you.", .afraid),
            p("b", 2.4, .suspicious),
            l("b", "I promise you that I shall find a way to make a film actor not only of you and me, but of Haji Agha too.", .determined),
            p("a", 3.2, .suspicious),
            l("b", "Go to the film institute. The rest you will understand later.", .amused),
            p("a", 1.6, .warm),
            w("b", "door", .determined),
        ]
    )

    private static let screenHall = ScriptScene(
        id: "screen1", set: "cinema", heading: "INT. CINEMA — EVENING", action: "HAJI AGHA sits in the front box with PARVIZ and PARVIN. On the screen somebody is being filmed who does not know it. Somebody in the hall recognises him. The film does not show who it is. HAJI AGHA gets up, and everybody looks at him.",
        hour: 20, mood: .night, marks: ["a": "box", "b": "behind"], beats: [
            p("a", 3.4, .suspicious),
            p("b", 2.4, .amused),
            l("b", "Look, it is Haji Agha himself.|Somebody in the cinema", .amused),
            p("a", 1.8, .afraid),
            w("a", "rail", .afraid),
            p("a", 1.4, .suspicious),
            l("a", "So it turns out that all of this is a joke.", .suspicious),
            p("a", 3.0, .nervous),
        ]
    )

    private static let cureRoom = ScriptScene(
        id: "cure1", set: "bureau", heading: "INT. THE FILM COMPANY, DIRECTOR’S ROOM — DAY", action: "HAJI AGHA has seen the film, and he makes a speech. Everybody claps, and PARVIN calls: “Well done, father.” The DIRECTOR shows him PURI, who used to be his servant. Then HAJI AGHA sees PARVIN and PARVIZ at the cloth, and goes to them. In the film a whole class of pupils listens to him.",
        hour: 17.5, mood: .day, marks: ["a": "pair.right", "b": "pair.left"], beats: [
            p("a", 1.8, .determined),
            l("a", "It is true. The cinema is one of the most important means of educating people and refining their morals, for this is how I have been cured. From today on I devote all the powers of my mind to this art.", .determined),
            p("b", 3.2, .warm),
            p("a", 1.6, .warm),
            l("b", "Look, this is Puri. He has become a film actor, and from today he has a salary of five thousand rials a month.", .amused),
            p("a", 3.0, .suspicious),
            p("b", 2.0, .amused),
            w("a", "beside", .suspicious),
            l("a", "Well, you have played a trick on me. Well, there is no harm in it. May God give you twelve sons and daughters, and may all of them become film actors.", .warm),
            p("a", 3.2, .warm),
        ]
    )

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

    static let maskVault = ScriptScene(
        id: "mask1", set: "vault", heading: "INT. VAULT FAR BELOW THE PARIS OPERA — NIGHT", action: "THE PHANTOM sits at his organ and plays what he has written. He wears a mask. CHRISTINE comes out of the door behind him and listens. Then she wants to know who he is, and takes the mask off. She falls on the carpet, and he comes after her. In the film he bends her head up with both hands, so that she must look.",
        hour: 22, mood: .night, marks: ["a": "door", "b": "organ"], beats: [
            p("b", 2.6, .tender),
            w("a", "listening", .suspicious),
            l("b", "Since first I saw your face, this music has been singing to me of you and of—love triumphant!", .tender),
            p("a", 2.4, .nervous),
            l("b", "Yet listen—there sound an ominous undercurrent of warning!", .determined),
            p("a", 2.4, .suspicious),
            w("a", "behind", .nervous),
            p("a", 3.4, .determined),
            p("b", 2.2, .angry),
            p("a", 1.2, .afraid),
            w("a", "rug", .afraid),
            w("b", "before", .angry),
            p("b", 2.4, .angry),
            p("a", 2.2, .afraid),
            w("b", "steps", .angry),
            l("b", "Feast your eyes—glut your soul, on my accursed ugliness!", .angry),
            p("b", 3.4, .sad),
            w("b", "curtain", .sad),
            l("b", "Oh, mad Christine, who would not heed my warning!", .sad),
            l("a", "If you love me, as you say, let me go. I promise to be your slave forever!", .afraid),
            p("b", 2.6, .sad),
        ]
    )

    static let oathVault = ScriptScene(
        id: "oath1", set: "vault", heading: "INT. VAULT FAR BELOW THE PARIS OPERA — NIGHT", action: "The mask is off. THE PHANTOM stands before his curtain, and CHRISTINE is still on the carpet. He lets her go, and he tells her what it costs. Then he leans against a pillar and turns his back to her. She gets up and goes to him.",
        hour: 22, mood: .night, marks: ["a": "rug", "b": "curtain"], beats: [
            p("b", 3.2, .sad),
            l("b", "I shall prove to you the depth of my love. You may return to your world for the present. You may sing in the opera once more.", .tender),
            p("b", 2.2, .determined),
            l("b", "But, remember, you are mine—mine—and you shall not see your lover again! If you do, it is death to you both!", .angry),
            w("b", "pillar", .sad),
            p("b", 4.2, .sad),
            p("a", 1.6, .nervous),
            w("a", "candles", .afraid),
            l("a", "Oh, I swear it, I swear it! I shall never see him again!", .afraid),
            p("a", 3.4, .sad),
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

    static let arrivalHall = ScriptScene(
        id: "arrival1", set: "castle", heading: "INT. HALL OF CASTLE DRACULA — NIGHT", action: "RENFIELD comes into a hall that nobody has swept for centuries. Moonlight falls through a tall window, and a web as large as a sail hangs across the stairs. Somebody in evening dress comes down with a candle. Later he goes up again, right through the web, and the web is still whole behind him.",
        hour: 23, mood: .night, marks: ["a": "door", "b": "landing"], beats: [
            w("b", "stairs", .determined),
            w("a", "moonlight", .nervous),
            p("a", 1.2, .afraid),
            l("b", "I am Dracula.", .determined),
            p("a", 1.4, .nervous),
            l("a", "Oh. It’s really good to see you. I don’t know what happened to the driver and my luggage, and … well, and with all this, I thought I was in the wrong place.", .nervous),
            p("b", 1.8, .suspicious),
            l("b", "I bid you welcome.", .warm),
            p("b", 2.6, .tender),
            w("b", "landing", .determined),
            l("b", "Listen to them. Children of the night. What music they make.", .tender),
            p("a", 2.4, .afraid),
            w("b", "web", .determined),
            p("a", 1.6, .suspicious),
            w("b", "flight", .determined),
            w("a", "landing", .nervous),
            p("a", 2.6, .nervous),
            l("b", "The spider spinning his web for the unwary fly. The blood is the life, Mr. Renfield.", .suspicious),
            p("a", 1.4, .afraid),
            l("a", "Why, er … yes.", .nervous),
            p("b", 2.4, .amused),
        ]
    )

    /// The storm is over, and nobody says a word. Then a hand moves, all by itself.
    static let aliveTower = ScriptScene(
        id: "alive1", set: "tower", heading: "INT. OLD WATCHTOWER, LABORATORY — NIGHT", action: "The table has come down out of the storm. Somebody lies on it, held by three bands of metal, with a cloth over the face and one hand over the edge. HENRY kneels beside the hand and does not take his eyes off it. FRITZ stands behind the table, and VICTOR sits by the wall, as he was told.",
        hour: 23, mood: .night, marks: ["a": "hand", "b": "bench"], beats: [
            p("a", 5, .nervous),
            p("a", 11, .nervous),
            p("a", 7.5, .afraid),
            w("a", "table", .nervous),
            l("a", "Look! It’s moving.", .nervous),
            l("a", "It’s sha … it’s … it’s alive.", .afraid),
            p("a", 1.4, .tender),
            l("a", "It’s alive …", .tender),
            l("a", "It’s alive, it’s moving, it’s alive!", .warm),
            w("b", "chest", .afraid),
            l("a", "It’s alive, it’s alive, it’s alive! It’s ALIVE!", .amused),
            l("b", "Henry — in the name of God!", .afraid),
            p("a", 2.4, .amused),
        ]
    )

    /// She comes down a green awning in white, and stops at a name in the pavement. Then she gives the name to everybody.
    static let starPremiere = ScriptScene(
        id: "star1", set: "premiere", heading: "EXT. THEATRE IN HOLLYWOOD, FORECOURT — NIGHT", action: "A premiere. Behind the ropes people shout and wave. ESTHER comes down the green awning in white, on the arm of OLIVER, who runs the studio, and she smiles for everybody. Then she sees what is written in the pavement before her: her husband’s name, his footprints, and “Good luck”. He is dead. At the end of the way LETTIE, her grandmother, and the ANNOUNCER wait behind a microphone.",
        hour: 21, mood: .night, marks: ["a": "car", "b": "announcer"], beats: [
            w("a", "slab", .amused),
            p("a", 1.9, .neutral),
            p("a", 2.8, .sad),
            p("a", 2.6, .sad),
            l("b", "Miss Lester.", .warm),
            p("a", 2.2, .determined),
            w("a", "stand", .warm),
            l("b", "This microphone is on an international hook-up. Throughout the world, your fans are hoping that you’ll say a few words to them.", .warm),
            p("a", 1.4, .warm),
            w("a", "mike", .tender),
            p("a", 1.8, .tender),
            l("a", "Hello, everybody.", .tender),
            l("a", "This is Mrs. Norman Maine.", .tender),
            p("a", 5.5, .warm),
        ]
    )

    /// She has looked at him as at somebody in a window, and then she gets hold of his hand.
    static let flowerCorner = ScriptScene(
        id: "flower1", set: "florist", heading: "EXT. FLOWER SHOP AT A CORNER — DAY", action: "The girl can see now, and she has a shop of her own. She waits for a rich man, because only a rich man can have paid for her eyes. A TRAMP in rags has stopped before her window and cannot stop looking at her, and that makes her laugh. He wants to get away. She steps into the door with a rose for him, and a coin.",
        hour: 15.5, mood: .day, marks: ["a": "door", "b": "window"], beats: [
            p("a", 2.4, .amused),
            w("b", "rose", .nervous),
            p("b", 1.3, .tender),
            w("a", "step", .amused),
            p("a", 3, .amused),
            p("a", 6, .neutral),
            p("a", 4.5, .nervous),
            p("b", 3.4, .nervous),
            p("a", 3, .sad),
            l("a", "You?", .tender),
            p("b", 7.5, .warm),
            l("b", "You can see now?", .nervous),
            p("b", 1.8, .warm),
            p("a", 2.8, .tender),
            l("a", "Yes, I can see now.", .tender),
            p("a", 10, .tender),
            p("b", 5, .warm),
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
        "secret": haji, "suitor": haji, "lesson": haji, "screen": haji, "cure": haji, "enlist": general, "uniform": general, "author": girlShy, "park": girlShy,
        "murder": FilmSource(
            "doa", writers: "Written by Russell Rouse and Clarence Greene.", language: .english,
            freedom: "An American film of 1950. Its copyright was not renewed in time, and so it ended after twenty-eight years.",
            witness: "Heard in the film, line by line, and listened to a second time where a word was in doubt."
        ),
        "ring": FilmSource(
            "friday", writers: "Written by Charles Lederer after “The Front Page”, a play by Ben Hecht and Charles MacArthur.", language: .english,
            freedom: "An American film of 1940. Its copyright was not renewed. The play is of 1928, and its copyright ended with the year 2023.",
            witness: "Heard in the film, line by line, and listened to a second time where a word was in doubt."
        ),
        "thousand": FilmSource(
            "safetylast", writers: "Written by Hal Roach, Sam Taylor and Tim Whelan. H. M. Walker wrote the cards.", language: .english,
            freedom: "An American film of 1923. In the United States everything that came out before 1932 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
        ),
        "mask": phantom, "oath": phantom, "rooftop": phantom,
        "arrival": FilmSource(
            "dracula", writers: "Written by Garrett Fort after the novel by Bram Stoker, who died in 1912, and after the play by Hamilton Deane and John L. Balderston.", language: .english,
            freedom: "An American film of 1931. In the United States everything that came out before 1932 is free. The novel is of 1897. The play never leaves England, so nothing of this scene comes from it.",
            witness: "Seen in the film, second by second, and read on Wikiquote."
        ),
        "alive": FilmSource(
            "frankenstein", writers: "Written by Garrett Fort and Francis Edward Faragoh after the novel by Mary Shelley of 1818 and the play by Peggy Webling, which John L. Balderston had worked over.", language: .english,
            freedom: "An American film of 1931. In the United States everything that came out before 1932 is free. The novel is of 1818. The play had not been printed then, and its authors had sold it for this film: whatever the film shows of it came out with the film and is as free as the film.",
            witness: "Seen in the film, second by second, and read on Wikiquote."
        ),
        "star": FilmSource(
            "starisborn", writers: "Written by Dorothy Parker, Alan Campbell and Robert Carson after a story by William A. Wellman and Robert Carson.", language: .english,
            freedom: "An American film of 1937, and no book and no play is behind it. In the United States its protection had to be renewed after 28 years, and nobody did that. In 1978 a court said that it has belonged to everybody since 1965. Many other countries protect it longer.",
            witness: "Seen in the film, second by second, and read in its subtitles on Wikimedia Commons."
        ),
        "flower": FilmSource(
            "citylights", writers: "Written by Charlie Chaplin. He wrote the music too.", language: .english,
            freedom: "An American film of 1931, and no book and no play is behind it. In the United States everything that came out before 1932 is free. Many other countries protect it longer.",
            witness: "Read from the cards of the film, second by second.", isSilent: true
        ),
        "cemetery": FilmSource(
            "livingdead", writers: "Written by John Russo and George A. Romero.", language: .english,
            freedom: "An American film of 1968. The cinemas got it without a copyright notice, and by the law of that time it was free from the first evening.", witness: "Heard in the film and compared with the text on Wikisource."
        ),
    ]

    private static let general = FilmSource(
        "general", writers: "Written by Buster Keaton and Clyde Bruckman, with Al Boasberg and Charles Smith.", language: .english,
        freedom: "An American film of 1926. In the United States everything that came out before 1932 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
    )
    private static let phantom = FilmSource(
        "phantom", writers: "Made from the novel by Gaston Leroux, who died in 1927.", language: .english,
        freedom: "An American film of 1925, in the version of 1929. In the United States everything that came out before 1932 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
    )
    private static let girlShy = FilmSource(
        "girlshy", writers: "Written by Sam Taylor, Ted Wilde and Tim Whelan. Thomas J. Gray wrote the cards.", language: .english,
        freedom: "An American film of 1924. In the United States everything that came out before 1932 is free.", witness: "Read from the cards of the film and compared with the text on Wikisource.", isSilent: true
    )
}

extension Critics {
    static let furtherNeeds: [String: [String: Need]] = [
        "secret": ["a": (23, 0.7, 0.25, 0.5), "b": (28, 0.75, 0.3, 0.45)], "screen": ["a": (52, 0.4, 0.6, 0.7), "b": (30, 0.6, 0.35, 0.4)], "cure": ["a": (52, 0.5, 0.55, 0.6), "b": (40, 0.55, 0.35, 0.45)],
        "suitor": ["a": (52, 0.4, 0.65, 0.7), "b": (28, 0.75, 0.3, 0.45)], "lesson": ["a": (40, 0.6, 0.35, 0.5), "b": (24, 0.7, 0.3, 0.45)],
        "enlist": ["a": (42, 0.4, 0.5, 0.6), "b": (28, 0.7, 0.25, 0.6)], "uniform": ["a": (28, 0.65, 0.35, 0.5), "b": (28, 0.7, 0.25, 0.6)],
        "author": ["a": (56, 0.45, 0.6, 0.6), "b": (26, 0.8, 0.2, 0.4)], "park": ["a": (26, 0.8, 0.2, 0.5), "b": (26, 0.8, 0.2, 0.4)],
        "murder": ["a": (45, 0.45, 0.6, 0.7), "b": (36, 0.45, 0.6, 0.7)], "ring": ["a": (36, 0.6, 0.6, 0.4), "b": (32, 0.55, 0.5, 0.5)],
        "thousand": ["a": (54, 0.45, 0.65, 0.6), "b": (26, 0.8, 0.2, 0.4)], "mask": ["a": (27, 0.75, 0.2, 0.5), "b": (46, 0.3, 0.95, 0.85)], "oath": ["a": (27, 0.75, 0.2, 0.5), "b": (46, 0.35, 0.9, 0.85)],
        "rooftop": ["a": (27, 0.75, 0.2, 0.5), "b": (32, 0.65, 0.35, 0.6)], "arrival": ["a": (29, 0.75, 0.25, 0.45), "b": (45, 0.3, 0.95, 0.9)],
        "alive": ["a": (34, 0.45, 0.6, 0.35), "b": (34, 0.75, 0.3, 0.5)], "star": ["a": (28, 0.85, 0.1, 0.35), "b": (38, 0.75, 0.2, 0.5)], "flower": ["a": (25, 0.85, 0.1, 0.65), "b": (36, 0.85, 0.1, 0.5)], "cemetery": ["a": (25, 0.75, 0.2, 0.5), "b": (26, 0.6, 0.4, 0.3)],
    ]
}

extension ScriptScene {
    /// What stands in our rooms and was not yet there when a scene plays, by the names in the set.
    static let anachronisms: [String: Set<String>] = [
        "suitor1": ["television", "boombox", "moving boxes", "sofa cushions"], "enlist1": ["typewriter"], "uniform1": ["string of bulbs"], "author1": ["projector"], "thousand1": ["projector"],
        "ring1": ["projector"], "murder1": ["camera"], "rooftop1": ["hotel sign", "air conditioner", "camera", "aerial"],
    ]
}

extension Staging {
    static let furtherFilms: [String: Staging] = [
        "secret1": Staging(moves: [], wants: [
            "a": "You are Parvin. You want to act in films, and you want Parviz. Your father must hear of neither.",
            "b": "You are Parviz. You have promised her more than you can do, and you have the beginning of a plan. Let nobody hear it.",
        ], acts: [
            0: Act(lean: 0.34, left: SIMD3(0.1, 0.775, 0.42), right: SIMD3(-0.12, 0.775, 0.43), looks: SIMD3(1.9, 1.5, 1.6)), 1: Act("idle_look_around_01"),
            // They put their heads together, and their hands meet on the table.
            3: Act(lean: 0.42, left: SIMD3(0.07, 0.785, 0.54), right: SIMD3(-0.08, 0.785, 0.55)), 4: Act(lean: 0.3, left: SIMD3(0.07, 0.785, 0.5), right: SIMD3(-0.08, 0.785, 0.5)),
            5: Act(lean: 0.42, left: SIMD3(0.07, 0.785, 0.54), right: SIMD3(-0.08, 0.785, 0.55)), 6: Act(lean: 0.38, left: SIMD3(0.07, 0.785, 0.54), right: SIMD3(-0.08, 0.785, 0.55)),
        ], rests: [
            "right": Act(lean: 0.28, left: SIMD3(0.1, 0.775, 0.42), right: SIMD3(-0.12, 0.775, 0.43)),
            "left": Act(lean: 0.28, left: SIMD3(0.1, 0.775, 0.42), right: SIMD3(-0.12, 0.775, 0.43)),
        ]),
        "screen1": Staging(moves: [], wants: [
            "a": "You are Haji Agha. You have come to see what this cinema is that everybody talks about. Then the man on the screen turns round, and it is you.",
            "b": "You sit in the row behind him. You know the man on the screen, and he is right in front of you. Say it a little too loudly.",
        ], acts: [
            0: Act(looks: SIMD3(4.2, 2.4, -0.6)), 1: Act(lean: 0.18, looks: SIMD3(4.2, 2.4, -0.6)), 3: Act(lean: 0.2, looks: SIMD3(4.2, 2.4, -0.6)), 5: Act("idle_look_around_01"), 7: Act("idle_nervous_01"),
        ], rests: [
            "box": Act(looks: SIMD3(4.2, 2.4, -0.6)), "behind": Act(lean: 0.12, looks: SIMD3(4.2, 2.4, -0.6)),
        ], extras: [
            Extra("parviz", "Parviz, who knows what is coming", played: "navid", at: "beside", [0: Act(looks: SIMD3(4.2, 2.4, -0.6)), 2: Act(looks: SIMD3(-0.4, 1.3, 0.5)), 4: Act(looks: SIMD3(0, 1.7, 0.5))]),
            Extra("parvin", "Parvin, who is afraid of it", played: "laleh", at: "flowers", [0: Act(looks: SIMD3(4.2, 2.4, -0.6)), 2: Act(lean: 0.2, looks: SIMD3(-0.4, 1.3, 0.5)), 4: Act(lean: 0.1, looks: SIMD3(0, 1.7, 0.5))]),
            Extra("guest", "Somebody in the last row", played: "otis", at: "last", [0: Act(looks: SIMD3(4.2, 2.4, -0.6)), 4: Act(lean: 0.1, looks: SIMD3(0, 1.7, 0.5))]),
        ]),
        "cure1": Staging(moves: [], wants: [
            "a": "You are Haji Agha. You have seen yourself on the screen, and you were wrong about the cinema. You want to say so, and to say it like a man of honour.",
            "b": "You are the Director. Your film is finished, and its enemy is its best advertisement. Tell him the rest before somebody else does.",
        ], acts: [
            // He speaks to all of them, also to those who sit where the camera is.
            0: Act(looks: SIMD3(-1.5, 1.6, 2.3)), 1: Act("gestic_talk_excited_01", from: 2, looks: SIMD3(-1.5, 1.6, 2.3)), 2: Act("claphands_01", from: 0.3), 4: Act("gestic_presentation_left_01", from: 0.5), 6: Act("gestic_presentation_right_01", from: 0.5, looks: SIMD3(-0.4, 1.5, -1.7)), 8: Act("gestic_talk_excited_01", from: 5),
            // He joins their hands.
            9: Act(lean: 0.18, left: SIMD3(0.12, 1.02, 0.42), right: SIMD3(-0.1, 1.02, 0.44)),
        ], extras: [
            Extra("puri", "Puri, who used to be his servant", played: "theo", at: "third", lamp: 30, [0: Act("idle_breathe_03"), 2: Act("claphands_01", from: 0.2), 4: Act("gestic_shrug_01")]),
            Extra("parvin", "Parvin, who calls: Well done", played: "laleh", at: "cloth.left", [0: Act("idle_breathe_03", looks: SIMD3(0.2, 1.5, 0.4)), 2: Act("claphands_01", from: 0.3, looks: SIMD3(0.2, 1.5, 0.4)), 5: Act(looks: SIMD3(-0.24, 1.55, -1.72)), 7: Act(looks: SIMD3(0.3, 1.6, -1.8))]),
            Extra("parviz", "Parviz, whose plan has worked", played: "navid", at: "cloth.right", [0: Act("idle_breathe_03", looks: SIMD3(0.2, 1.5, 0.4)), 2: Act("claphands_01", from: 0.8, looks: SIMD3(0.2, 1.5, 0.4)), 5: Act(looks: SIMD3(-0.62, 1.45, -1.72)), 7: Act(looks: SIMD3(0.3, 1.6, -1.8))]),
        ]),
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
        "mask1": Staging(moves: [], wants: [
            "a": "You are Christine. He plays for you from behind a mask, and he has warned you never to look behind it. You cannot think of anything else any more.",
            "b": "You are the Phantom. You play her the music that you have written for her. Today she is going to love you, as long as she does not ask who you are.",
        ], acts: [
            // Her eyes have been on the mask for a while, and then her hands are there too.
            5: Act(looks: SIMD3(0.58, 1.52, -1.3)), 7: Act(lean: 0.12, left: SIMD3(0.1, 1.27, 0.41), right: SIMD3(-0.1, 1.27, 0.41), looks: SIMD3(0.55, 1.52, -1.3)),
            8: Act(lean: 0.06, left: SIMD3(0.24, 1.06, 0.4), right: SIMD3(-0.24, 1.02, 0.42), looks: SIMD3(1.5, 1.62, -1.2), wears: "bare"),
            9: Act("idle_nervous_01", left: SIMD3(0.06, 1.44, 0.16), right: SIMD3(-0.07, 1.4, 0.17)),
            // He shows her what she has done.
            12: Act("gestic_talk_angry_01", right: SIMD3(-0.08, 1.36, 0.64)),
            13: Act(left: SIMD3(0.1, 0.94, 0.26), right: SIMD3(-0.06, 1.0, 0.24)),
            15: Act(lean: 0.52, left: SIMD3(0.14, 0.98, 0.58), right: SIMD3(-0.14, 0.98, 0.58)),
            16: Act(lean: 0.16, left: SIMD3(0.075, 1.58, 0.24), right: SIMD3(-0.075, 1.56, 0.24), looks: SIMD3(-0.7, 0.3, 1.4)),
            19: Act(left: SIMD3(0.12, 0.96, 0.42), right: SIMD3(-0.1, 1.0, 0.44)), 20: Act("idle_breathe_03", looks: SIMD3(-0.9, 3.6, 0.9)),
        ], averted: ["a"], rests: [
            "organ": Act(lean: 0.14, left: SIMD3(0.27, 0.8, 0.44), right: SIMD3(-0.2, 0.88, 0.55), wander: SIMD3(0.1, 0.045, 0.03)),
            "rug": Act("crouch_idle"),
        ]),
        "oath1": Staging(moves: [], wants: [
            "a": "You are Christine. You want to get out of here, and you would promise anything for it. And then you see his back.",
            "b": "You are the Phantom. You want her to stay, and so you let her go. Nobody has ever come back to you of their own will.",
        ], acts: [
            0: Act("idle_breathe_03", looks: SIMD3(-0.9, 3.6, 0.9)), 1: Act("gestic_talk_sad_01", from: 1), 3: Act("gestic_talk_angry_01", from: 2),
            9: Act(lean: 0.1, left: SIMD3(0.035, 1.24, 0.3), right: SIMD3(-0.035, 1.22, 0.3)),
        ], backs: ["pillar"], rests: [
            "rug": Act("crouch_idle"),
            // His fist on the stone, and his forehead on his fist.
            "pillar": Act("idle_breathe_03", lean: 0.2, right: SIMD3(-0.04, 1.66, 0.36), looks: SIMD3(2.3, 1.2, 0.3)),
            "candles": Act(lean: 0.06, left: SIMD3(0.035, 1.2, 0.3), right: SIMD3(-0.035, 1.18, 0.3)),
        ], wears: ["b": "bare"]),
        "rooftop1": Staging(moves: [], wants: [
            "a": "You are Christine. He is everywhere, even up here. You want to be gone from this house, and you still want to sing.",
            "b": "You are Raoul. You are not sure whether you believe her. You want to take her away in any case.",
        ], acts: [0: Act("idle_look_around_01"), 1: Act("idle_nervous_01"), 9: Act(left: SIMD3(0.12, 1.25, 0.42), right: SIMD3(-0.12, 1.22, 0.42))], extras: [
            Extra("phantom", "The Phantom, who hears it all", played: "erik", at: "tank", lamp: -38, [0: Act("idle_breathe_03", looks: SIMD3(3.5, 1.5, -1.7))]),
        ]),
        "arrival1": Staging(moves: [], wants: [
            "a": "You are Renfield. You have been on the road for days, your coach has gone, and here is a human being at last. You want everything to be all right, so you talk.",
            "b": "You are Dracula. You have waited for this man for a long time, and you have all night. You want him to come up those stairs of his own will.",
        ], acts: [
            3: Act("idle_breathe_03"), 6: Act("idle_breathe_03"),
            // The cape goes up with the arm.
            7: Act("idle_breathe_03", left: SIMD3(0.66, 1.3, 0.22)), 8: Act("idle_breathe_03", looks: SIMD3(4.4, 3.4, -1.0)),
            10: Act("idle_breathe_03", left: SIMD3(0.6, 1.36, 0.26), looks: SIMD3(4.4, 3.9, -1.2)), 11: Act("idle_look_around_01", looks: SIMD3(4.4, 2.6, -1.3)),
            // His hand finds the web before his eyes do.
            16: Act(left: SIMD3(0.06, 1.42, 0.5), looks: SIMD3(0.1, 2.95, -4.28)), 17: Act("idle_breathe_03"), 20: Act("idle_breathe_03"),
        ], rests: [
            "stairs": Act("idle_breathe_03"), "web": Act("idle_breathe_03"),
            // He holds the light up and waits.
            "flight": Act("idle_breathe_03", right: SIMD3(-0.28, 1.4, 0.4)),
        ], gaits: [0: .slow, 9: .slow, 12: .slow, 14: .slow], together: [0, 14], noises: [
            .init("howl", .after(7, 0.5), gain: -4), .init("howl", .after(10, 0.3), gain: -7),
        ]),
        "alive1": Staging(moves: [], wants: [
            "a": "You are Henry Frankenstein. They have called you mad, all of them. You want this one finger to move, and nothing else in the world.",
            "b": "You are Victor. He is your friend, and he frightens you. You want to take him home, and you cannot look away either.",
        ], acts: [
            // He comes up with both fists, and he cannot keep still.
            4: Act("idle_nervous_01", lean: 0.42, left: SIMD3(0.16, 1.02, 0.36), right: SIMD3(-0.16, 1.04, 0.38)),
            5: Act("idle_nervous_01", lean: 0.34, left: SIMD3(0.14, 1.1, 0.34), right: SIMD3(-0.14, 1.12, 0.36)),
            7: Act("idle_nervous_01", lean: 0.24, left: SIMD3(0.13, 1.16, 0.33), right: SIMD3(-0.13, 1.18, 0.34)),
            8: Act("gestic_talk_excited_01", from: 1),
            10: Act(lean: -0.06, left: SIMD3(0.3, 1.42, 0.34), right: SIMD3(-0.3, 1.46, 0.34), looks: SIMD3(0.55, 4.6, -0.4)),
            // He gets hold of his friend from behind.
            11: Act(lean: 0.08, left: SIMD3(0.18, 1.3, 0.52), right: SIMD3(-0.2, 1.34, 0.52)),
            12: Act(lean: -0.04, left: SIMD3(0.28, 1.34, 0.34), right: SIMD3(-0.28, 1.38, 0.34)),
        ], averted: ["a"], backs: ["hand", "table", "chest"], rests: [
            "hand": Act("crouch_idle", looks: SIMD3(0.62, 1.16, 0.22)),
        ], extras: [
            Extra("fritz", "Fritz, who helps him", played: "kian", at: "behind", [0: Act("idle_breathe_03", lean: 0.22, looks: SIMD3(0.45, 0.95, 0.1)), 8: Act("idle_nervous_01", lean: 0.16)]),
            // Left, up and ahead are those of somebody who lies on their back here: away from the camera, towards the head, and up to the roof.
            Extra("body", "Somebody under a cloth", played: "adam", at: "body", [
                0: Act(right: SIMD3(-0.58, 1.01, -0.10)), 1: Act(right: SIMD3(-0.585, 1.01, -0.085)), 2: Act(right: SIMD3(-0.575, 1.02, -0.06)),
                4: Act(right: SIMD3(-0.50, 1.05, 0.10)), 7: Act(right: SIMD3(-0.44, 1.07, 0.17)), 10: Act(right: SIMD3(-0.38, 1.09, 0.235)),
            ]),
        ], gaits: [3: .slow, 9: .fast], together: [9], noises: [
            .init("thunder", .before(4, 20), gain: -9), .init("thunder", .after(8, 0.6), gain: -6),
        ]),
        "star1": Staging(moves: [], wants: [
            "a": "You are Esther. Everybody here loves Vicki Lester, and you love somebody whom they have forgotten. You want them to hear his name.",
            "b": "You are the announcer. The whole world is listening to your microphone. You want her to say something, anything, and you want to be kind to her.",
        ], acts: [
            // Her hand lies on his arm, and she looks at the people behind the rope.
            0: Act(left: SIMD3(0.31, 1.15, 0.07), right: SIMD3(-0.07, 1.04, 0.25), looks: SIMD3(-1.9, 1.55, -1.0)),
            1: Act("idle_breathe_03", left: SIMD3(0.31, 1.15, 0.07), right: SIMD3(-0.07, 1.04, 0.25), looks: SIMD3(-0.28, 0.02, -3.05)),
            2: Act("idle_breathe_03", lean: 0.05, left: SIMD3(0.22, 1.10, 0.24), right: SIMD3(-0.07, 1.04, 0.25), looks: SIMD3(-0.28, 0.02, -3.05)),
            3: Act("idle_breathe_03", left: SIMD3(0.22, 1.10, 0.24), right: SIMD3(-0.07, 1.04, 0.25), looks: SIMD3(0.10, 1.66, -4.08)),
            5: Act("idle_breathe_03", left: SIMD3(0.31, 1.15, 0.07), right: SIMD3(-0.07, 1.04, 0.25), looks: SIMD3(0.6, 1.9, 2.0)),
            6: Act(left: SIMD3(0.31, 1.15, 0.07), right: SIMD3(-0.07, 1.04, 0.25), looks: SIMD3(1.4, 1.55, 0.9)),
            7: Act("idle_breathe_03", left: SIMD3(0.31, 1.15, 0.07), right: SIMD3(-0.07, 1.04, 0.25)),
            9: Act(looks: SIMD3(0.6, 1.25, 1.33)),
            10: Act("idle_breathe_03", looks: SIMD3(2.3, 1.75, 2.9)),
            11: Act("idle_breathe_03", looks: SIMD3(3.6, 1.72, 1.9)),
            // She looks out past all of them, to somewhere of her own.
            13: Act("idle_breathe_03", looks: SIMD3(5.0, 2.1, 2.2)),
        ], averted: ["a", "b"], backs: ["slab"], extras: [
            Extra("oliver", "Oliver Niles, who runs the studio", played: "edgar", at: "carB", goes: [0: "slabB", 6: "standB"], [
                0: Act("idle_breathe_03", right: SIMD3(-0.10, 1.10, 0.36)),
                // He puts an arm round her.
                2: Act("idle_breathe_03", right: SIMD3(-0.50, 1.30, -0.04), looks: SIMD3(-0.30, 1.5, -3.95)),
                3: Act("idle_breathe_03", left: SIMD3(-0.18, 1.10, 0.28), right: SIMD3(-0.50, 1.30, -0.04), looks: SIMD3(-0.30, 1.5, -3.95)),
                5: Act("idle_breathe_03", right: SIMD3(-0.10, 1.10, 0.36)),
                8: Act("idle_breathe_03", looks: SIMD3(0.12, 1.5, 1.24)),
            ]),
            Extra("lettie", "Lettie, her grandmother", played: "hattie", at: "lettie", [0: Act("idle_breathe_03", looks: SIMD3(-0.42, 1.5, 1.08)), 9: Act("idle_breathe_03", looks: SIMD3(0.12, 1.5, 1.24))]),
        ], gaits: [0: .slow, 9: .slow], noises: [
            .init("cheer", .before(4, 11), gain: -9), .init("cheer", .after(12, 0.35), gain: -1), .init("cheer", .after(12, 2.7), gain: -3),
        ]),
        "flower1": Staging(moves: [], wants: [
            "a": "You are the girl. He is funny, and you are in a good mood. You want to give him something. And then you hold a hand that you know.",
            "b": "You are the tramp. She sees you as you are, and that must not be. You want to go, and you cannot take your eyes off her.",
        ], acts: [
            0: Act("idle_breathe_03", again: 20, right: SIMD3(-0.05, 1.28, 0.55)),
            // He takes it, and she has it no more.
            2: Act("idle_breathe_03", left: SIMD3(0.06, 1.12, 0.24), right: SIMD3(0.14, 1.27, 0.52), wears: "caspar_rose", gives: "stella"),
            // Her hand goes up his sleeve and lies on his coat, as it did when she could not see.
            6: Act("idle_breathe_03", left: SIMD3(0.03, 1.36, 0.52), right: SIMD3(-0.04, 1.09, 0.36)),
            8: Act("idle_breathe_03", left: SIMD3(0.085, 1.5, 0.08), right: SIMD3(-0.04, 1.08, 0.36)),
            // She holds his hand as one holds something that must not get lost again.
            15: Act("idle_breathe_03", left: SIMD3(0.03, 1.18, 0.3), right: SIMD3(-0.04, 1.21, 0.28)),
        ], rests: [
            "step": Act("idle_breathe_03", left: SIMD3(0.04, 1.05, 0.36), right: SIMD3(-0.04, 1.09, 0.36)),
            // The rose at his mouth, and the other hand in hers.
            "rose": Act("idle_breathe_03", left: SIMD3(0.05, 1.06, 0.33), right: SIMD3(-0.05, 1.53, 0.17)),
        ], wears: ["a": "stella_rose"], gaits: [1: .slow, 3: .slow]),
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
        "secret1": Original(from: 966, to: 1034, views: [
            View("Parvin, who waits", .closeA, from: SIMD3(-1.0, 1.34, 1.1), to: SIMD3(0.28, 1.13, -0.3), lens: 42),
            View("Parviz, who waits", .closeB, from: SIMD3(0.5, 1.5, 0.75), to: SIMD3(2.05, 1.38, 1.78), lens: 42),
            View("Both at the table", .master, from: SIMD3(-0.3, 1.32, 3.05), to: SIMD3(-0.26, 1.03, -0.3), lens: 56),
            View("He goes, and she stays", .master, from: SIMD3(-1.25, 1.4, -1.35), to: SIMD3(1.5, 1.15, 1.25), lens: 30),
        ], cuts: [Cut(.opening, 0, film: 977),
                  Cut(.before(3, 5.4), 1, film: 979.5, why: "She waits in here, and he waits over there. The film goes from one to the other, and so the two belong together before they are together."),
                  Cut(.before(3, 2.4), 2, film: 989.6, why: "Now they have a secret, and a secret needs two people. So the film stays with this one picture, whoever is speaking."),
                  Cut(.after(7, 1.8), 3, film: 1031.6, why: "He has a plan, and he goes to carry it out. The film goes with the one who does something.")], cards: [3: 5.2, 5: 6, 7: 4.4], brightness: -0.2),
        "screen1": Original(from: 3745, to: 3774, views: [
            View("What they see", .insert, from: SIMD3(-1.3, 1.78, 0.05), to: SIMD3(4.3, 2.28, -0.6), lens: 38),
            View("The whole hall", .master, from: SIMD3(3.5, 1.75, -0.1), to: SIMD3(-1.9, 1.42, -0.2), lens: 30),
            View("The front box", .closeA, from: SIMD3(1.75, 1.5, 0.35), to: SIMD3(-0.35, 1.34, 0.0), lens: 35),
        ], cuts: [Cut(.opening, 0, film: 3747),
                  Cut(.before(2, 2.2), 1, film: 3751, why: "We have seen what they see. Now the film turns round and shows who is looking, and all at once we sit in this hall ourselves."),
                  Cut(.after(2, 0.2), 2, film: 3762, why: "Somebody has said his name. There is only one face in the whole hall that we want to see now."),
                  Cut(.after(6, 0.4), 1, film: 3771, why: "He is the only one who stands. One can feel that only when all the others are in the picture too, and sit.")], cards: [2: 2.7, 6: 5.2], brightness: 0.2),
        "cure1": Original(from: 3960, to: 4096, views: [
            View("Haji Agha", .closeA, from: SIMD3(0.14, 1.56, 1.95), to: SIMD3(0.32, 1.55, 0.3), lens: 44),
            View("Those who listen", .insert, from: SIMD3(-0.05, 1.5, 0.55), to: SIMD3(-0.42, 1.36, -1.72), lens: 45),
            View("Both, before the cloth", .master, from: SIMD3(-0.08, 1.5, 2.6), to: SIMD3(-0.11, 1.42, 0.1), lens: 37),
            View("All three", .master, from: SIMD3(-0.15, 1.48, 2.65), to: SIMD3(-0.42, 1.3, 0.1), lens: 32),
            View("At the cloth", .master, from: SIMD3(-0.1, 1.5, 0.1), to: SIMD3(-0.18, 1.38, -1.75), lens: 28),
        ], cuts: [Cut(.opening, 0, film: 3961),
                  Cut(.after(1, 0.2), 1, film: 3990, why: "He has made a speech. How large it was, one sees on the faces of those who have heard it, and so the film looks at them."),
                  Cut(.before(4, 1.4), 2, film: 4010, why: "Now two people have business with each other. One picture is enough for that, and the film stays in it for a long time."),
                  Cut(.during(4), 3, film: 4043, why: "A third one is called in, and the picture has to make room for him. Yesterday he was the servant, and now he stands in the same line."),
                  Cut(.after(4, 3.6), 4, film: 4076.6, why: "We see what they have kept from him, and only then does he say what he thinks of it. The joke comes before the answer.")], cards: [1: 11.5, 4: 6, 8: 11], brightness: 0.5, isLitForViews: true),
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
        "mask1": Original(from: 2183, to: 2355, views: [
            View("The whole vault", .master, from: SIMD3(-0.25, 1.6, 4.7), to: SIMD3(-0.38, 1.28, -1.3), lens: 34),
            View("Christine", .closeA, from: SIMD3(0.42, 1.78, 0.35), to: SIMD3(-0.46, 1.7, -1.3), lens: 48),
            View("Both at the organ", .overA, from: SIMD3(0.16, 1.62, 1.5), to: SIMD3(0.17, 1.47, -1.3), lens: 33),
            View("Her hands", .insert, from: SIMD3(0.5, 1.74, 0.5), to: SIMD3(0.3, 1.66, -1.3), lens: 44),
            View("His face, and hers behind it", .closeB, from: SIMD3(1.26, 1.74, -1.12), to: SIMD3(0.26, 1.67, -1.33), lens: 24),
            View("Christine on the carpet", .closeA, from: SIMD3(0.3, 1.5, -0.35), to: SIMD3(-0.74, 0.86, 1.0), lens: 42),
            View("The Phantom, as she sees him", .closeB, from: SIMD3(-0.5, 0.98, 0.95), to: SIMD3(0.0, 1.78, -0.62), lens: 40),
            View("He over her", .overB, from: SIMD3(1.5, 1.3, 2.2), to: SIMD3(-0.5, 1.27, 0.6), lens: 31),
            View("The Phantom before his curtain", .closeB, from: SIMD3(-0.62, 1.55, 1.05), to: SIMD3(-0.98, 1.66, -1.0), lens: 42),
            View("Christine asks him", .closeA, from: SIMD3(1.5, 0.95, 1.2), to: SIMD3(-0.45, 0.8, 0.9), lens: 38),
        ], cuts: [
            Cut(.opening, 0, film: 2183),
            Cut(.before(2, 0.3), 2, film: 2222),
            Cut(.during(2), 1, film: 2215, why: "He speaks of love, and the film looks at the one who hears it. She does not look happy."),
            Cut(.before(4, 1), 2, film: 2221), Cut(.during(4), 1, film: 2238),
            Cut(.after(4, 2.7), 3, film: 2256, why: "Nobody speaks any more. Her hands have the scene now, so the film goes to the hands, and he notices nothing."),
            Cut(.after(4, 6.97), 4, film: 2262, why: "At the very moment when the mask comes off, the film turns round. He looks at us, she stands behind him, and so we see the face before she does."),
            Cut(.after(4, 10.4), 0, film: 2270, why: "The shock is over, and now one has to see who runs away from whom. That takes the whole room."),
            Cut(.before(15, 6.0), 5, film: 2294), Cut(.before(15, 4.3), 6, film: 2289, why: "She lies down there, and so the camera lies down there too. He has never been so large."),
            Cut(.before(15, 1.45), 7, film: 2325), Cut(.before(18, 0.9), 8, film: 2332),
            Cut(.after(18, 0.1), 9, film: 2345, why: "He has said how he sees it. Now the film goes to the one on the floor, and we see that she asks him for something before the card tells us what."),
            Cut(.during(19), 8, film: 2354),
        ], cards: [2: 7, 4: 6, 15: 5, 18: 5.5, 19: 7], brightness: 0.0),
        "oath1": Original(from: 2355, to: 2430, views: [
            View("The Phantom before his curtain", .closeB, from: SIMD3(-0.62, 1.55, 1.05), to: SIMD3(-0.98, 1.66, -1.0), lens: 42),
            View("At the pillar", .overB, from: SIMD3(1.1, 1.5, 3.1), to: SIMD3(2.0, 1.42, 0.7), lens: 46),
            View("Both, and the steps between them", .master, from: SIMD3(0.45, 1.45, 5.0), to: SIMD3(0.86, 1.1, 0.6), lens: 32),
        ], cuts: [
            Cut(.opening, 0, film: 2355),
            Cut(.after(3, 1.7), 1, film: 2392, why: "He turns away, because he cannot bear it that she looks at him. The film waits for him at the pillar: first one sees the empty place, and then he comes into it."),
            Cut(.before(8, 4.2), 2, film: 2416, why: "For half a minute there was only he. Now she gets up and goes to him, of her own will, and that one believes only when both of them are in one picture."),
        ], cards: [1: 13, 3: 11, 8: 6], brightness: 0.3),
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
        "arrival1": Original(from: 582, to: 700, views: [
            View("The hall", .master, from: SIMD3(0.45, 1.75, 4.9), to: SIMD3(0.2, 1.75, -1.6), lens: 25),
            View("Dracula with his candle", .closeB, from: SIMD3(0.55, 1.95, 0.5), to: SIMD3(0.02, 2.36, -1.95), lens: 42),
            View("Renfield, from above", .closeA, from: SIMD3(0.42, 2.75, -1.35), to: SIMD3(0.95, 1.45, 0.72), lens: 34),
            View("Dracula and his cape", .closeB, from: SIMD3(0.75, 1.65, 1.2), to: SIMD3(0.2, 2.05, -1.95), lens: 35),
            View("Both on the stairs", .overA, from: SIMD3(1.75, 1.85, 2.7), to: SIMD3(0.55, 1.85, -1.8), lens: 31),
            View("Dracula before the web", .closeB, from: SIMD3(0.75, 2.3, -1.5), to: SIMD3(0.22, 2.84, -3.72), lens: 31),
            View("The web", .insert, from: SIMD3(0.6, 2.35, -0.75), to: SIMD3(-0.1, 2.65, -4.3), lens: 34),
            View("Dracula on the second stairs", .closeB, from: SIMD3(-0.25, 2.85, -3.78), to: SIMD3(-2.45, 3.32, -4.58), lens: 36),
            View("Renfield behind the web", .closeA, from: SIMD3(-1.15, 2.95, -4.85), to: SIMD3(0.1, 2.88, -3.72), lens: 34),
            View("The spider", .insert, from: SIMD3(0.45, 3.2, -3.75), to: SIMD3(0.25, 3.345, -4.25), lens: 50),
        ], cuts: [
            Cut(.opening, 0, film: 582),
            Cut(.before(3, 1.15), 2, film: 599),
            Cut(.before(3, 0.3), 1, film: 601, why: "We look down on the one and up to the other. Nobody has said a word yet, and it is clear who is at home here."),
            Cut(.after(3, 0.3), 2, film: 603.5, why: "Renfield talks and talks, and the film never cuts away from him. We are supposed to like him, because soon we shall be sorry for him."),
            Cut(.before(7, 1.2), 3, film: 617, why: "Four words, and a whole arm goes with them. The cape belongs to the sentence, so the picture has to be wide enough for it."),
            Cut(.after(7, 0.7), 1, film: 622, why: "Wolves howl, and the film does not show us any. It shows somebody who listens to them as others listen to an orchestra."),
            Cut(.before(10, 3.1), 4, film: 634), Cut(.before(10, 0.4), 5, film: 641),
            Cut(.after(10, 0.3), 2, film: 650.5, why: "The same sound, and the other face. He hears wolves and nothing else."),
            Cut(.after(10, 2.6), 6, film: 655, why: "He goes through the web, and it does not tear. No trick is shown and no music plays. Whoever was not looking thinks that they have made a mistake, and so does Renfield."),
            Cut(.after(10, 4.5), 2, film: 660), Cut(.after(10, 7.0), 7, film: 670), Cut(.after(10, 10.2), 8, film: 674),
            Cut(.before(17, 1.5), 9, film: 687, why: "First we see the spider, and then he speaks of it. So we know at once who of the two is the fly."),
            Cut(.before(17, 0.3), 7, film: 690), Cut(.after(17, 0.3), 8, film: 697), Cut(.after(19, 0.6), 7, film: 700),
        ], brightness: 0),
        "alive1": Original(from: 1574, to: 1635, views: [
            View("The hand", .insert, from: SIMD3(0.70, 1.02, 0.86), to: SIMD3(0.43, 0.945, 0.10), lens: 54),
            View("Henry behind the hand", .closeA, from: SIMD3(1.22, 0.94, 0.66), to: SIMD3(0.18, 0.95, 0.28), lens: 38),
            View("The table, and all of them", .master, from: SIMD3(0.24, 1.52, 3.12), to: SIMD3(0.14, 1.2, -0.5), lens: 25.5),
        ], cuts: [
            Cut(.opening, 0, film: 1574, why: "For twenty seconds there is nothing but a hand, and it does nothing. Nobody is allowed to look anywhere else. When it moves at last, you have waited for it as long as he has."),
            Cut(.before(4, 9.4), 1, film: 1598, why: "The hand is still in the picture, and now his face is behind it. One of them moves, and the other does not dare to."),
            Cut(.before(4, 0.5), 2, film: 1608, why: "From here on the film does not cut any more. The arm goes up, he gets louder and louder, and his friends have to hold him. Every cut would let you take a breath."),
        ], brightness: 0),
        "star1": Original(from: 6595, to: 6634, views: [
            View("Down the awning", .master, from: SIMD3(0.10, 1.62, 0.9), to: SIMD3(0, 1.25, -7), lens: 30),
            View("Esther and Oliver, and the camera goes before them", .insert, from: SIMD3(-0.04, 1.62, -4.35), to: SIMD3(-0.14, 1.56, -6.8), lens: 52, travels: Travel(.before(4, 10.9), 3.5, to: SIMD3(-0.04, 1.62, -1.55), aim: SIMD3(-0.14, 1.56, -4.0), isSoft: false)),
            View("The name in the pavement", .insert, from: SIMD3(-0.27, 1.5, -3.72), to: SIMD3(-0.28, 0, -3.02), lens: 32),
            View("Close, both of them", .closeA, from: SIMD3(-0.05, 1.60, -2.35), to: SIMD3(-0.18, 1.54, -4.0), lens: 53),
            View("The microphone, over their shoulders", .overB, from: SIMD3(3.35, 1.68, 2.05), to: SIMD3(0.3, 1.47, 1.14), lens: 35),
            View("Esther at the microphone, and nearer", .closeA, from: SIMD3(2.72, 1.48, 1.24), to: SIMD3(0.12, 1.545, 1.24), lens: 75, travels: Travel(.before(11, 0.6), 8.5, to: SIMD3(1.75, 1.48, 1.24), aim: SIMD3(0.12, 1.615, 1.24))),
        ], cuts: [
            Cut(.opening, 0, film: 6595, why: "One look at all of it: the light, the crowd, the black car, and a small white dress coming out of it. After that the film does not have to show the party any more. You hear it."),
            Cut(.before(4, 10.9), 1, film: 6596, why: "The camera goes back exactly as fast as they come. So they stay as big as they are, and only the smile gets smaller."),
            Cut(.before(4, 7.1), 2, film: 6600, why: "She looks down, and the next picture is what she sees. That is the oldest trick of cutting, and it still works every time: you read it with her eyes."),
            Cut(.before(4, 5.3), 3, film: 6602, why: "Now it is only about a face. The party goes on behind her, out of focus, and nobody there knows what she has just read."),
            Cut(.after(4, 2.9), 4, film: 6612, why: "The film leaves out the way to the microphone. Here you can see it. We stand behind those who wait for her, so we wait too."),
            Cut(.before(11, 2.6), 5, film: 6623, why: "She steps up to it alone, out of the dark. From here on the camera comes nearer and does not stop before the end. The script wrote it down, and the film even shows you the page."),
        ], brightness: 0, isLitForViews: true),
        "flower1": Original(from: 5056, to: 5140, views: [
            View("Both before the shop", .master, from: SIMD3(0.35, 1.35, 3.1), to: SIMD3(0.35, 1.1, -1.6), lens: 35),
            View("The girl, over his shoulder", .overA, from: SIMD3(-1.02, 1.68, -0.62), to: SIMD3(0.5, 1.44, -1.44), lens: 38),
            View("The hands", .insert, from: SIMD3(1.14, 1.46, -0.62), to: SIMD3(0.27, 1.11, -1.42), lens: 50),
            View("The tramp with the rose", .closeB, from: SIMD3(1.24, 1.56, -0.72), to: SIMD3(0.06, 1.58, -1.42), lens: 44),
            View("The girl, nearer", .closeA, from: SIMD3(-0.6, 1.63, -0.72), to: SIMD3(0.64, 1.5, -1.44), lens: 50),
            View("The tramp, from the front", .overB, from: SIMD3(1.4, 1.58, -1.02), to: SIMD3(0.0, 1.57, -1.42), lens: 50),
        ], cuts: [
            Cut(.opening, 0, film: 5056),
            Cut(.before(9, 19.9), 1, film: 5074.7, why: "She laughs at him, and she takes his hand to give him the coin. Now the film stays on her face for thirteen seconds and waits until the laugh has gone out of it. Nothing else happens."),
            Cut(.before(9, 10.9), 2, film: 5088, why: "She has never seen this man, but for a whole film she has held this hand. So the film goes to the hands: they know it first."),
            Cut(.before(9, 6.4), 3, film: 5093.5, why: "In the film this is no cut. Her hand goes up his arm, and the camera goes up with it until it has found his face."),
            Cut(.before(9, 3), 1, film: 5097), Cut(.during(9), 3, film: 5103, why: "One word on a card, and his face is the answer. He nods, because he cannot say it either."),
            Cut(.after(11, 2.1), 4, film: 5117, why: "The same place, and nearer. They have both understood it, so there is nothing left to see but their eyes."),
            Cut(.after(14, 10.3), 5, film: 5134.5, why: "The last picture is his. We see a man who hopes, and then it is dark. What she says to it, Chaplin does not tell us, and for that reason one thinks about it for so long."),
        ], cards: [9: 2.5, 11: 3, 14: 3], brightness: 0.35),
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
