import Foundation
import StageModel

/// Lessons that need no camera: where a film comes from, how it is told, and what to do with pictures that already exist.
extension Curriculum {
    // MARK: Story

    static let ideas: [Lesson] = [
        idSort, idSecond, idKeep, idPitch,
    ]

    private static let idSort: Lesson = .init(
        id: "id.sort", role: "story", title: "What do you actually have?", principle: "A subject is a word. An idea is something you saw or heard that will not leave you alone. A premise starts with “what if”. A theme is what the film turns out to mean, and it is the last thing you need to know.",
        steps: ["These cards come from two notebooks.", "Put each one where it belongs.", "If you can see it or hear it, it is an idea."],
        activity: .board(BoardLesson(prompt: "Sort the notebook", unit: "", cards: [
            .init(id: "grief", title: "Grief", detail: "Everybody nods", size: 1, tint: 0), .init(id: "tape", title: "An answering machine blinks", detail: "Nobody presses play", size: 1, tint: 1), .init(id: "rent", title: "A man pays rent for a room", detail: "Its window faces a wall", size: 1, tint: 1),
            .init(id: "voice", title: "What if the last tape of her voice is gone?", detail: "", size: 1, tint: 2), .init(id: "reel", title: "What if one reel did not burn?", detail: "", size: 1, tint: 2), .init(id: "keep", title: "We keep things so that we need not keep people", detail: "", size: 1, tint: 3),
        ].shuffledForPlay(), slots: [.init(id: "subject", title: "Subject", capacity: 9), .init(id: "idea", title: "Idea", capacity: 9), .init(id: "premise", title: "Premise", capacity: 9), .init(id: "theme", title: "Theme", capacity: 9)], demands: [
            .init(text: "A subject fits in one word", rule: .inSlot("grief", ["subject"])), .init(text: "An idea can be seen or heard", rule: .inSlot("tape", ["idea"])), .init(text: "Odd is good: a strange fact is an idea", rule: .inSlot("rent", ["idea"])),
            .init(text: "A premise asks “what if”", rule: .inSlot("voice", ["premise"])), .init(text: "Both questions belong together", rule: .together(["voice", "reel"])), .init(text: "You can argue with a theme", rule: .inSlot("keep", ["theme"])), .init(text: "Every card filed", rule: .placeAll),
        ], solution: ["subject": ["grief"], "idea": ["tape", "rent"], "premise": ["voice", "reel"], "theme": ["keep"]]))
    )

    private static let idSecond: Lesson = .init(
        id: "id.second", role: "story", title: "The first thought is everybody’s", principle: "What comes to mind at once came from other films, or from something you were taught to believe about people. Doing the opposite is no better: it is the same thought, turned inside out. Look at these two people again, and ask what only they would do.",
        steps: ["Read the situation.", "Choose the version that belongs to these people and to nobody else."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Two people say goodbye, probably for good. What do you shoot?", pictures: [], options: [
                .init(title: "Rain, and a train that leaves", detail: "", isRight: false, why: "It has said goodbye for so many films that it no longer says anything."), .init(title: "Bright sun, because nobody expects it", detail: "", isRight: false, why: "The first thought turned inside out. The cliché is still giving the orders."),
                .init(title: "He carries her suitcase down. Then he carries it up again.", detail: "", isRight: true, why: "Nobody else would do exactly that. It comes from these two, not from other films.")
            ]),
            .init(question: "A ring is missing. In your first draft, who took it?", pictures: [], options: [
                .init(title: "The cleaner", detail: "", isRight: false, why: "That was decided before you sat down. Ask who taught it to you."), .init(title: "The mother, who says there never was a ring", detail: "", isRight: true, why: "Now there are two mysteries, and one of them is a person."), .init(title: "Nobody. It was a dream.", detail: "", isRight: false, why: "That is a way out of the scene, not into it.")
            ]),
            .init(question: "You love the old villain’s entrance: a door, a shadow, thunder. Can you keep it?", pictures: [], options: [
                .init(title: "Never. Nothing may be used twice.", detail: "", isRight: false, why: "Fear of borrowing is as stiff as borrowing."), .init(title: "Yes, only louder", detail: "", isRight: false, why: "Louder is still the same."), .init(title: "Yes. He looks up and asks who is moving furniture.", detail: "", isRight: true, why: "You use what we expect, and he steps out of it. Now we know him.")
            ]),
        ]))
    )

    private static let idKeep: Lesson = .init(
        id: "id.keep", role: "story", title: "What would kill it?", principle: "Give an idea time before you give it a shape. Take things away, one by one, in your head. What you can change without pain was only the first coat it wore. What hurts is the film.",
        steps: ["Two strangers on a salt road: that is all you have.", "Sort what the film dies without from what could be anything.", "Try it: put them on a ferry at night. What is still true?"],
        activity: .board(BoardLesson(prompt: "Find the heart of Salt Road", unit: "", cards: [
            .init(id: "stuck", title: "Two strangers who cannot leave", detail: "", size: 1, tint: 1), .init(id: "hidden", title: "Something is covered, and both have seen it", detail: "", size: 1, tint: 1), .init(id: "ask", title: "Neither of them asks", detail: "", size: 1, tint: 1),
            .init(id: "desert", title: "It is a desert", detail: "", size: 1, tint: 3), .init(id: "car", title: "The covered thing is a car", detail: "", size: 1, tint: 3), .init(id: "name", title: "She is called June", detail: "", size: 1, tint: 3),
        ].shuffledForPlay(), slots: [.init(id: "heart", title: "Without it, no film", capacity: 9), .init(id: "coat", title: "Could be anything", capacity: 9)], demands: [
            .init(text: "Free people would just walk away", rule: .inSlot("stuck", ["heart"])), .init(text: "There must be something not to ask about", rule: .inSlot("hidden", ["heart"])), .init(text: "The silence is what we watch", rule: .inSlot("ask", ["heart"])),
            .init(text: "A ferry would do as well", rule: .inSlot("desert", ["coat"])), .init(text: "It could be a piano", rule: .inSlot("car", ["coat"])), .init(text: "Every card placed", rule: .placeAll),
        ], solution: ["heart": ["stuck", "hidden", "ask"], "coat": ["desert", "car", "name"]]))
    )

    private static let idPitch: Lesson = .init(
        id: "id.pitch", role: "story", title: "Thirty seconds in a lift", principle: "If you can say it before the doors open, you know what it is. Somebody, what they hide or want, who pushes, and what it may cost. Then stop talking. The best answer to a pitch is a question.",
        steps: ["Build the pitch for The Last Reel.", "Start with a person.", "Keep the ending, and the big words, for yourself."],
        activity: .board(BoardLesson(prompt: "Pitch The Last Reel", unit: "s", cards: [
            .init(id: "who", title: "Harlan showed films for forty years", detail: "A person", size: 5, tint: 1), .init(id: "secret", title: "He has the one reel that did not burn", detail: "What he hides", size: 6, tint: 2), .init(id: "push", title: "An investigator has counted the reels", detail: "Who pushes", size: 6, tint: 3), .init(id: "cost", title: "If he shows it, the past comes with it", detail: "What it costs", size: 7, tint: 4),
            .init(id: "theme", title: "“It is about memory, guilt and cinema”", detail: "Big words", size: 8, tint: 0), .init(id: "end", title: "How it ends", detail: "And why", size: 9, tint: 0),
        ].shuffledForPlay(), slots: [.init(id: "lift", title: "In the lift", capacity: 30), .init(id: "later", title: "Keep for later", capacity: 60)], demands: [
            .init(text: "Person, secret, pressure, cost: in that order", rule: .order(["who", "secret", "push", "cost"])), .init(text: "Say what it may cost before the doors open", rule: .inSlot("cost", ["lift"])), .init(text: "Never tell the ending", rule: .inSlot("end", ["later"])),
            .init(text: "If you must explain it, it was not there", rule: .inSlot("theme", ["later"])), .init(text: "Thirty seconds, no more", rule: .capacity), .init(text: "Every card used", rule: .placeAll),
        ], solution: ["lift": ["who", "secret", "push", "cost"], "later": ["theme", "end"]]))
    )

    // MARK: Writing

    static let writing: [Lesson] = [
        wrChoice, wrSecret, wrLast, wrShape, wrRule,
    ]

    private static let wrChoice: Lesson = .init(
        id: "wr.choice", role: "writer", title: "What they do when it costs", principle: "People are not what they say, nor what they believe about themselves. They are what they do when it costs something. Put a choice in front of them, stand back, and do not explain it afterwards.",
        steps: ["Read what we have been told about somebody.", "Choose the scene that lets us find out."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Cole says he is harmless. Which scene lets us find out?", pictures: [], options: [
                .init(title: "He tells June about his childhood", detail: "", isRight: false, why: "An explanation. We learn what he wants her to think."), .init(title: "He finds her keys in the sand while her back is turned", detail: "", isRight: true, why: "He has to decide, and we watch him do it. Whatever he does, we will know him."),
                .init(title: "A friend says that Cole would not hurt a fly", detail: "", isRight: false, why: "Somebody else’s opinion, and an old one.")
            ]),
            .init(question: "Nell says she is fair, and she believes it. Show us more.", pictures: [], options: [
                .init(title: "She writes “tape” on the list, and crosses it out", detail: "", isRight: true, why: "What she says, what she believes and what she does are now three things. The gap between them is a character."), .init(title: "“I have always tried to be fair”", detail: "", isRight: false, why: "The same news twice."), .init(title: "As a girl, she shares an apple", detail: "", isRight: false, why: "A reason for what she is, instead of a look at it.")
            ]),
            .init(question: "Harlan did something bad. How do we stay with him?", pictures: [], options: [
                .init(title: "Give him a dog", detail: "", isRight: false, why: "Now we are being asked to like him, and we notice."), .init(title: "Keep it from us until the end", detail: "", isRight: false, why: "Then we were never with him. We were only behind him."), .init(title: "Show what he was trying to save that night", detail: "", isRight: true, why: "We can understand a man without taking his side. That holds longer than liking him.")
            ]),
        ]))
    )

    private static let wrSecret: Lesson = .init(
        id: "wr.secret", role: "writer", title: "Who knows it first?", principle: "Show us the reel in his coat early, and every polite word becomes frightening: that is suspense. Show it late, and we jump once: that is surprise. The facts are the same. You only decide who knows them, and when.",
        steps: ["The film lasts ten minutes.", "Let us wonder for a moment, then show us the reel long before Vera finds out.", "Let her know for a while, and let him go on lying."],
        activity: .mix(MixLesson(prompt: "Who knows about the reel, and when?", controls: [
            .init(id: "we", title: "We see the reel", range: 0...10, start: 9, unit: "min"), .init(id: "vera", title: "Vera finds out", range: 0...10, start: 3, unit: "min"), .init(id: "harlan", title: "Harlan admits it", range: 0...10, start: 4, unit: "min"),
        ], preview: .none, model: { v in
            [
                .init(label: "A question to begin with", value: v[0], target: 0.8...2.2, unit: "min"), .init(label: "Suspense: we know, she does not", value: max(0, v[1] - v[0]), target: 3...5.5, unit: "min"),
                .init(label: "She knows, and he still lies", value: max(0, v[2] - v[1]), target: 1...2.6, unit: "min"), .init(label: "Time to feel it", value: 10 - v[2], target: 0.8...2, unit: "min"),
            ]
        }, solution: [1.5, 6, 8.2]))
    )

    private static let wrLast: Lesson = .init(
        id: "wr.last", role: "writer", title: "The line you love", principle: "A scene talks until something has changed, and then it stops. If a line explains the one before it, cut it. If you keep a line because it is beautiful, cut it sooner. Silence is also written.",
        steps: ["Read the end of the scene.", "Choose what the audience needs, not what the writer enjoys."], activity: .spot(SpotLesson(rounds: [
            .init(question: "Danny has just said: “It was full.” How does the scene end?", pictures: [], options: [
                .init(title: "“Full of her voice, Nell. Full of her.”", detail: "", isRight: false, why: "He explains what we had just felt, and takes it away from us."), .init(title: "Nobody speaks. He closes the box.", detail: "", isRight: true, why: "The pause does the work, and an actor will thank you for it."), .init(title: "“I am sorry. I never meant to…”", detail: "", isRight: false, why: "It lets her off, and us with her.")
            ]),
            .init(question: "June and Cole meet again after a year. Which exchange?", pictures: [], options: [
                .init(title: "“Hi.” “Hi.” “You okay?” “Yeah. You?”", detail: "", isRight: false, why: "That is how people talk, which is why nobody films it."), .init(title: "“The years lie on us like lead, June.”", detail: "", isRight: false, why: "That is the writer talking. She would laugh at him."), .init(title: "“You cut your hair.” “In March.”", detail: "", isRight: true, why: "Two small facts, and between them a year in which he was not there.")
            ]),
            .init(question: "You waited two days for a sunset scene. It is lovely, and it changes nothing.", pictures: [], options: [
                .init(title: "Keep it. It is the best thing in the film.", detail: "", isRight: false, why: "It is the best thing in some other film."), .init(title: "Keep it, but shorter", detail: "", isRight: false, why: "Then it changes nothing, faster."), .init(title: "Cut it", detail: "", isRight: true, why: "A scene has to leave the story somewhere else. Save one second of it for the poster.")
            ]),
        ]))
    )

    private static let wrShape: Lesson = .init(
        id: "wr.shape", role: "writer", title: "Tell it out of order", principle: "What happened has an order. Telling it has another, and that one is yours. Start late, go back, end where you began. Only one thing is fixed: every step has to make us want the next one.",
        steps: ["The oldest event does not have to come first.", "Make a circle: the last picture answers the first."],
        activity: .board(BoardLesson(prompt: "Tell Salt Road as a circle", unit: "", cards: [
            .init(id: "road", title: "The road, empty", detail: "First light", size: 1, tint: 0), .init(id: "walk", title: "A man walks out of the heat", detail: "June sees him first", size: 1, tint: 1), .init(id: "question", title: "“Then who covered it?”", detail: "She does not answer", size: 1, tint: 2),
            .init(id: "fire", title: "The fire", detail: "“It is a long story”", size: 1, tint: 3), .init(id: "cover", title: "Somebody covers the car", detail: "Two nights earlier", size: 1, tint: 4), .init(id: "back", title: "The same road. She is walking.", detail: "He is driving", size: 1, tint: 5),
        ].shuffledForPlay(), slots: [.init(id: "one", title: "Opening", capacity: 2), .init(id: "two", title: "Middle", capacity: 2), .init(id: "three", title: "End", capacity: 2)], demands: [
            .init(text: "Open on the empty road", rule: .inSlot("road", ["one"])), .init(text: "He arrives before anything is asked", rule: .before("walk", "question")), .init(text: "The question brings us to the fire", rule: .before("question", "fire")),
            .init(text: "What happened first is told late", rule: .before("fire", "cover")), .init(text: "The last picture answers the first", rule: .inSlot("back", ["three"])), .init(text: "Two steps in each part", rule: .capacity), .init(text: "Every card used", rule: .placeAll),
        ], solution: ["one": ["road", "walk"], "two": ["question", "fire"], "three": ["cover", "back"]]))
    )

    private static let wrRule: Lesson = .init(
        id: "wr.rule", role: "writer", title: "A rule makes room", principle: "When everything is allowed, the page stays empty. Give yourself a rule, and it starts having ideas for you. A real rule is one that you can break. “Make it beautiful” is no rule: nobody could ever say whether you kept it.",
        steps: ["Sort the rules from the wishes.", "Ask of each one: how would I know that I broke it?", "Under Make a film you can take a rule of your own, and the press will check it."],
        activity: .board(BoardLesson(prompt: "Rules for a small film", unit: "", cards: [
            .init(id: "lens", title: "One lens for the whole film", detail: "", size: 1, tint: 1), .init(id: "music", title: "No music", detail: "", size: 1, tint: 1), .init(id: "cuts", title: "Three cuts a scene, no more", detail: "", size: 1, tint: 1),
            .init(id: "beauty", title: "Only beautiful pictures", detail: "", size: 1, tint: 3), .init(id: "honest", title: "It has to feel honest", detail: "", size: 1, tint: 3), .init(id: "new", title: "Like nothing anyone has seen", detail: "", size: 1, tint: 3),
        ].shuffledForPlay(), slots: [.init(id: "rule", title: "You could break it", capacity: 9), .init(id: "wish", title: "Only a wish", capacity: 9)], demands: [
            .init(text: "Look at the lens, and you know", rule: .inSlot("lens", ["rule"])), .init(text: "Listen, and you know", rule: .inSlot("music", ["rule"])), .init(text: "Count, and you know", rule: .inSlot("cuts", ["rule"])),
            .init(text: "Nobody can tell when this is broken", rule: .inSlot("beauty", ["wish"])), .init(text: "Nor this. Both are hopes", rule: .together(["beauty", "honest"])), .init(text: "A rule about other people’s films is a fear", rule: .inSlot("new", ["wish"])), .init(text: "Every card placed", rule: .placeAll),
        ], solution: ["rule": ["lens", "music", "cuts"], "wish": ["beauty", "honest", "new"]]))
    )

    // MARK: Pictures that already exist

    static let archive: [Lesson] = [
        arCaption, arPhotos, arUse,
    ]

    private static let arCaption: Lesson = .init(
        id: "ar.caption", role: "archive", title: "Same picture, other sentence", principle: "A found photograph proves that somebody stood there. Everything else is said by the voice beside it. Change the sentence, and we see another picture. That is a great power, and it can lie.",
        steps: ["Look at the photograph.", "Choose what the voice does with it."], activity: .spot(SpotLesson(rounds: [
            .init(question: "You found this in a drawer. Which voice starts a film?", pictures: [found], options: [
                .init(title: "“A woman stands in a desert.”", detail: "", isRight: false, why: "We can see that. Words that repeat a picture switch it off."), .init(title: "“Nobody in my family admits to knowing her.”", detail: "", isRight: true, why: "Now we search her face. The picture has not changed, and everything in it has."),
                .init(title: "“What a sad and beautiful picture.”", detail: "", isRight: false, why: "That is your reaction. Leave us ours.")
            ]),
            .init(question: "You know nothing about her. Which line has no place in a documentary?", pictures: [found], options: [
                .init(title: "“I do not know who she is.”", detail: "", isRight: false, why: "True, and it makes us curious. This one may stay."), .init(title: "“This was taken on the day she disappeared.”", detail: "", isRight: true, why: "A fine line in a fiction. Told as fact it is a lie, and the photograph makes it easy to believe."),
                .init(title: "“I have given her a name. I call her Ada.”", detail: "", isRight: false, why: "You tell us that you are inventing, so we can come along. This one may stay.")
            ]),
            .init(question: "It turns out the picture was made to sell the car. What now?", pictures: [found], options: [
                .init(title: "Crop the car and say nothing", detail: "", isRight: false, why: "You hid where it comes from, and that was the interesting part."), .init(title: "Throw it away. It is only an advertisement.", detail: "", isRight: false, why: "A picture outlives the reason it was made."), .init(title: "Put it next to the car as it is today", detail: "", isRight: true, why: "It was made for one sentence, and you place it in another. That is directing.")
            ]),
        ]))
    )

    private static let arPhotos: Lesson = .init(
        id: "ar.photos", role: "archive", title: "A film without a camera", principle: "Choosing, ordering and holding are already filmmaking. Six photographs and a voice can be a film. Hold a picture longer than is comfortable, and we begin to look for what is missing in it.",
        steps: ["You have six photographs and thirty seconds.", "Let us know the face before we lose it.", "Give the picture that nobody can explain the most time."],
        activity: .board(BoardLesson(prompt: "Make a film from six photographs", unit: "s", cards: [
            .init(id: "open", title: "The front door, open", detail: "Summer", size: 5, tint: 0), .init(id: "faces", title: "Four passport pictures", detail: "The same face, four times", size: 4, tint: 1), .init(id: "hand", title: "A blurred hand", detail: "Waving, or covering the lens?", size: 6, tint: 2),
            .init(id: "chair", title: "Dinner, one chair empty", detail: "Everybody smiles", size: 6, tint: 3), .init(id: "shoes", title: "Her shoes beside the bed", detail: "", size: 4, tint: 4), .init(id: "shut", title: "The front door, shut", detail: "The same summer", size: 5, tint: 0),
        ].shuffledForPlay(), slots: [.init(id: "before", title: "Before", capacity: 12), .init(id: "day", title: "The day", capacity: 12), .init(id: "after", title: "After", capacity: 12)], demands: [
            .init(text: "Begin with the open door", rule: .inSlot("open", ["before"])), .init(text: "We know her face before the hand", rule: .before("faces", "hand")), .init(text: "The hand is the day itself", rule: .inSlot("hand", ["day"])),
            .init(text: "First the empty chair, then what she left", rule: .before("chair", "shoes")), .init(text: "End on the same door", rule: .order(["shoes", "shut"])), .init(text: "Twelve seconds a part, no more", rule: .capacity), .init(text: "All six photographs", rule: .placeAll),
        ], solution: ["before": ["open", "faces"], "day": ["hand", "chair"], "after": ["shoes", "shut"]]))
    )

    private static let arUse: Lesson = .init(
        id: "ar.use", role: "archive", title: "Evidence, or raw material?", principle: "A documentary does not record reality; it builds one out of pieces of it. That is allowed as long as we can tell which pieces are proof and which are yours. And some pictures belong to the people in them.",
        steps: ["Ask of each clip: does it show what happened?", "If you made it or moved it, say so on screen.", "If the person in it never agreed, leave it where it is."],
        activity: .board(BoardLesson(prompt: "What may go into the film, and as what?", unit: "", cards: [
            .init(id: "news", title: "Newsreel of the fire", detail: "Dated, source known", size: 1, tint: 1), .init(id: "number", title: "Police photograph", detail: "The case number is still on it", size: 1, tint: 1), .init(id: "letters", title: "An actor reads his letters", detail: "", size: 1, tint: 2),
            .init(id: "again", title: "The night, played again in the same room", detail: "", size: 1, tint: 2), .init(id: "city", title: "A fire in another city", detail: "Nobody would notice", size: 1, tint: 4), .init(id: "phone", title: "A video from his daughter’s phone", detail: "She said no", size: 1, tint: 4),
        ].shuffledForPlay(), slots: [.init(id: "proof", title: "Shows what happened", capacity: 9), .init(id: "told", title: "Ours, and we say so", capacity: 9), .init(id: "out", title: "Leave it out", capacity: 9)], demands: [
            .init(text: "A date and a source make proof", rule: .inSlot("news", ["proof"])), .init(text: "Do not crop the number: it is the proof", rule: .inSlot("number", ["proof"])), .init(text: "A borrowed voice needs a caption", rule: .inSlot("letters", ["told"])),
            .init(text: "A scene played again needs one too", rule: .inSlot("again", ["told"])), .init(text: "The wrong fire is a lie, even if nobody notices", rule: .inSlot("city", ["out"])), .init(text: "No means no", rule: .inSlot("phone", ["out"])), .init(text: "Every clip placed", rule: .placeAll),
        ], solution: ["proof": ["news", "number"], "told": ["letters", "again"], "out": ["city", "phone"]]))
    )

    private static let found = SpotLesson.Still(
        setup("desert", [("a", "ruth", 1.5, -1.6, 12)], hour: 16.9, haze: 0.12, camera: camera(5.6, wb: 5200, ei: 400, nd: 5, lens: 40, aspect: .academy), look: "nitrate"),
        frame: all(frame(9, 10, lens: 40, eyes: SIMD2(0.4, 0.4)), set { $0.grade.lookStrength = 1 })
    )
}
