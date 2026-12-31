import Foundation
import StageModel

/// Whole days on the floor. Each takes a scene of a real film, two actors who have not found it yet, and a clock.
extension Curriculum {
    static let days: [Lesson] = [dayTurn, daySubtext, dayTone, dayWithheld, daySun]

    private static func day(_ id: String, _ title: String, _ principle: String, steps: [String], _ floor: FloorLesson) -> Lesson {
        Lesson(id: id, role: "director", title: title, principle: principle, steps: steps, activity: .floor(floor))
    }

    /// Haji Agha’s house. The scene turns on one sentence of the suitor.
    private static let dayTurn = day(
        "di.day.turn", "First day: the turn",
        "A scene is a change. Somebody walks in with the upper hand and walks out without it. Find the line where it changes over, and then everything before it and after it knows what it is for.",
        steps: [
            "Tap a line and give the actor a verb. Two notes each at a time, then rehearse.",
            "When the scene is right, leave it alone and shoot it. Every angle has to carry the same reading.",
            "Watch each take. Something may go wrong in the corner of the frame.",
        ],
        FloorLesson(
            scene: "suitor1", prompt: "A father says no, and a suitor knows what he is afraid of", minutes: 155,
            arrival: Reading(verbs: [0: .angry, 1: .angry, 2: .angry, 5: .angry, 6: .angry, 8: .angry, 10: .angry]),
            opening: "They both think that it is a quarrel. So they shout, and nobody can win.",
            aims: [
                Aim("Haji Agha leads until Parviz gets up. From then on, Parviz does", .turn(from: "a", to: "b", at: 8), why: "It is his house and his daughter. Then Parviz names the one thing that he fears: what people will say."),
                Aim("The threat hangs in the air before Haji Agha begs", .hold(after: 8, atLeast: 1.5), why: "He has to work out how many people “everybody” is. Let us watch him count."),
                Aim("Parviz stays polite when he threatens", .play([8], [.amused, .warm, .neutral]), why: "He says that the other one is right. That is far more dangerous than shouting."),
                Aim("Nobody plays the same thing twice running", .neverTwice, why: "The same verb twice is one line said slowly."),
            ],
            needs: [.master, .closeA, .closeB],
            troubles: [
                Trouble("right", at: 34, who: "Navid, plays Parviz", "“Why do I say that he is right? I do not agree with him at all.”", [
                    .init("“Because then he has nobody left to fight. Look at him when you say it.”", "He tries it, and sees how the other one grows smaller. He never asks again.", isWise: true, minutes: 3, trust: ["b": 0.2]),
                    .init("“Then say it louder. He must hear that you are angry.”", "Now he is one more man who shouts in this house.", isWise: false, minutes: 2, trust: ["b": -0.2]),
                    .init("“It is on the card. Let us move on.”", "He moves on. The question does not.", isWise: false, trust: ["b": -0.15]),
                ]),
                Trouble("flat", at: 96, who: "The producer", "“The landlord wants us out half an hour early. What can you lose?”", [
                    .init("“An angle I like and do not need.”", "You keep the wide and both faces. Nobody will ever miss the rest.", isWise: true, lost: 20),
                    .init("“Nothing. We will go faster.”", "Everybody goes faster, and nobody listens. It costs more than it saves.", isWise: false, minutes: 8, trust: ["a": -0.1, "b": -0.1], lost: 20),
                    .init("“The wide shot. The faces will do.”", "Now nobody will see that they sit on the same sofa, as far apart as it allows.", isWise: false, lost: 10),
                ]),
            ],
            solution: .init(
                reading: Reading([0: .init(verb: .angry), 1: .init(verb: .nervous), 2: .init(verb: .determined), 5: .init(verb: .warm), 6: .init(verb: .suspicious), 8: .init(verb: .amused, hold: Reading.silence), 10: .init(verb: .afraid)]),
                order: [.master, .closeA, .closeB], answers: ["right": 0, "flat": 0]
            )
        )
    )

    /// The tree in “Girl Shy”. He lies for her sake, and only we may know it.
    private static let daySubtext = day(
        "di.day.subtext", "Nobody admits it",
        "What people say is the lid. Direct what is under it. When a line explains what the face has already told us, one of them has to go, and it is never the face.",
        steps: [
            "Harold lies to her for her own good, so he must not look like it.",
            "Take one card out. A look stays in its place.",
            "Ruth is best the first time. Ask yourself whose close-up comes first.",
        ],
        FloorLesson(
            scene: "park1", prompt: "A man who tells a girl that it was only a game", minutes: 155,
            arrival: Reading(verbs: [2: .sad, 4: .sad, 6: .sad, 8: .sad, 9: .sad, 11: .sad]),
            opening: "They have both read the last page. He weeps, she weeps, and it is over before it begins.",
            aims: [
                Aim("Harold gives nothing away to her", .play([8, 11], [.neutral, .amused, .determined]), why: "If she can see that it hurts him, she will not go. And she has to go."),
                Aim("He pushes a little harder with every lie", .climb("b", by: 0.45), why: "The first one is hard to say. The last one has to sound as if he had said it a hundred times."),
                Aim("One card is gone, and a face says it", .silent(1), why: "Find the card that her face does not need."),
                Aim("She gets time to understand which day he means", .hold(after: 6, atLeast: 3), why: "At first she thinks that he is only shy. Let us watch how she finds out."),
            ],
            needs: [.master, .closeA, .closeB],
            troubles: [
                Trouble("hide", at: 30, who: "Theo, plays Harold", "“I love her. May I not show a little of it?”", [
                    .init("“To the tree, when she looks down. Never to her.”", "He turns away for one second. Now we know something that she does not.", isWise: true, minutes: 3, trust: ["b": 0.2]),
                    .init("“Show us a little of it, then.”", "Now she sees it too, and nobody understands why she leaves.", isWise: false, trust: ["b": 0.05]),
                    .init("“You are a liar. Grin.”", "He grins. We do not like him any more, and she is well rid of him.", isWise: false, minutes: 2, trust: ["b": -0.15]),
                ]),
                Trouble("card", at: 84, who: "The producer, on the telephone", "“I hear you are cutting a card out of a classic.”", [
                    .init("“Only one. She plays it so well that we do not need it.”", "Silence. Then: “Which one?” Then: “Good.”", isWise: true, minutes: 3),
                    .init("“I am the director.”", "That is true. It is also the last favour that the producer does you.", isWise: false, minutes: 1),
                    .init("“Then we shoot every card, twice.”", "The crew hears you. It is a long afternoon.", isWise: false, minutes: 14),
                ]),
            ],
            solution: .init(
                reading: Reading([2: .init(verb: .warm), 4: .init(verb: .tender), 6: .init(verb: .nervous, hold: Reading.silence), 8: .init(verb: .neutral), 9: .init(isCut: true), 11: .init(verb: .amused)]),
                order: [.closeA, .master, .closeB], answers: ["hide": 0, "card": 0]
            )
        )
    )

    /// The recruiting office in “The General”. Buster Keaton plays it without a smile.
    private static let dayTone = day(
        "di.day.tone", "Nobody told them it is funny",
        "Tone is a promise that every department keeps. A comedy breaks its promise the moment somebody in it knows that it is one. They mean every word. We laugh.",
        steps: [
            "Take the smiles away. Both of them are serious people.",
            "Pull the lines apart: when one pushes, the other gives.",
            "Cut every pause but one, and keep the one before “We can’t use you.”",
        ],
        FloorLesson(
            scene: "enlist1", prompt: "A man who wants to be a soldier, and an officer who may not say why not", minutes: 170,
            arrival: Reading(verbs: [1: .amused, 2: .amused, 6: .amused, 11: .amused, 12: .amused, 13: .amused]),
            opening: "They both know it is funny. That is what is wrong with it.",
            aims: [
                Aim("The officer is not in a comedy. He has a war to win", .play([1, 6, 12], [.determined, .angry, .suspicious, .neutral]), why: "There is a queue before his door. The moment he smiles, there is no queue and no joke."),
                Aim("Johnnie means it, even as William Brown", .play([2, 11, 13], [.warm, .determined, .nervous, .neutral, .tender]), why: "He is not playing a trick. He wants to be taken, whatever his name is."),
                Aim("The lines pull in opposite directions", .clash(0.6, pairs: 4), why: "Two people who push the same way are a choir."),
                Aim("One pause in the whole scene, and it comes before the no", .onePause(before: 6), why: "In it we learn the reason, and he does not. A pause is a drum. Hit it once."),
            ],
            needs: [.master, .closeB, .overA],
            troubles: [
                Trouble("face", at: 36, who: "Navid, plays Johnnie", "“Shall I do a face? People love a face.”", [
                    .init("“No face. Buster Keaton has one for everything, and it hardly moves.”", "He does nothing at all. It is the funniest thing he has done all day.", isWise: true, minutes: 2, trust: ["b": 0.2]),
                    .init("“Do the face. We can cut it later.”", "It is in every take now. You will not cut it later.", isWise: false),
                    .init("“What face?”", "He shows you. The crew laughs for eleven minutes.", isWise: false, minutes: 11, trust: ["b": 0.05]),
                ]),
                Trouble("laugh", at: 92, who: "The first assistant", "“The crew laughs in every take, and now he waits for it.”", [
                    .init("“Then we go again, and they laugh into their sleeves.”", "Seven minutes, and he is alone in that office again.", isWise: true, minutes: 7),
                    .init("“Let him wait. It shows that it is funny.”", "It shows that he knows it. Nobody laughs any more.", isWise: false),
                    .init("“Send the crew out.”", "Now nobody is holding the lamp.", isWise: false, minutes: 10),
                ]),
            ],
            solution: .init(
                reading: Reading([
                    1: .init(verb: .determined), 2: .init(verb: .warm), 6: .init(verb: .determined), 7: .init(isCut: true), 9: .init(isCut: true), 11: .init(verb: .nervous), 12: .init(verb: .suspicious), 13: .init(verb: .neutral),
                    14: .init(isCut: true),
                ]),
                order: [.master, .closeB, .overA], answers: ["face": 0, "laugh": 0]
            )
        )
    )

    /// The police station in “D.O.A.”. We know what the captain knows, and not a moment sooner.
    private static let dayWithheld = day(
        "di.day.withheld", "What we do not show",
        "The camera is a pair of eyes that somebody chose. What it refuses to look at grows in the dark. Decide whose eyes these are, and what they do not get.",
        steps: [
            "These are the captain’s eyes. We come close to him.",
            "To him it is a night like any other. He has no idea who stands before him.",
            "Do not shoot Bigelow’s close-up, whoever asks for it.",
        ],
        FloorLesson(
            scene: "murder1", prompt: "A captain asks who was murdered", minutes: 150,
            arrival: Reading(verbs: [1: .afraid, 2: .suspicious, 4: .suspicious, 5: .afraid, 6: .suspicious, 8: .afraid]),
            opening: "One of them plays a dying man, and the other knows it already. Then nobody needs to ask.",
            aims: [
                Aim("The captain has a night like any other", .play([2, 4, 6], [.neutral, .warm, .determined]), why: "He asks what he asks everybody. If he smells something now, so do we."),
                Aim("“Who was murdered?” is given time", .hold(after: 6, atLeast: 2.4), why: "Everybody in the cinema thinks of somebody else. Give them the time for it."),
                Aim("Bigelow does not ask for pity", .play([1, 8], [.neutral, .determined, .warm]), why: "He says it as if it were his address. That is what makes it terrible."),
                Aim("Nobody plays the same thing twice running", .neverTwice, why: "Tired on one note is only tired."),
            ],
            needs: [.master, .closeA, .overB], avoids: [.closeB],
            troubles: [
                Trouble("trailer", at: 40, who: "The producer", "“For the trailer I need a big close-up of the dying man.”", [
                    .init("“You can have him over the captain’s shoulder. The shoulder is what sells it.”", "He tries to argue, and finds that he is already trying to look past it.", isWise: true, minutes: 3),
                    .init("“All right, one close-up. We will not use it.”", "Twenty minutes, for a picture that will be on every poster.", isWise: false, minutes: 20),
                    .init("“Over my dead body.”", "Everybody laughs except the producer.", isWise: false, minutes: 4),
                ]),
                Trouble("tired", at: 96, who: "Julian, plays Bigelow", "“I have been dying since breakfast. I have nothing left.”", [
                    .init("“Good. Stop dying. You have come to report something, and time is short.”", "He reports it. It gets cold in the room.", isWise: true, minutes: 3, trust: ["b": 0.2]),
                    .init("“Think of something that frightens you.”", "He thinks of something, and leaves the room for ten minutes.", isWise: false, minutes: 10, trust: ["b": -0.2]),
                    .init("“Only one more. Just open your eyes wider.”", "The eyes are wider. Nobody is behind them.", isWise: false, trust: ["b": -0.15]),
                ]),
            ],
            solution: .init(
                reading: Reading([1: .init(verb: .neutral), 2: .init(verb: .neutral), 4: .init(verb: .determined), 5: .init(verb: .sad), 6: .init(verb: .neutral, hold: Reading.silence), 8: .init(verb: .neutral)]),
                order: [.master, .overB, .closeA], answers: ["trailer": 0, "tired": 0]
            )
        )
    )

    /// The cemetery in “Night of the Living Dead”. The sky is only there for an hour.
    private static let daySun = day(
        "di.day.sun", "The sun does not wait",
        "A plan is what you have so that you can change it. The light goes, the wind comes, and somebody has to know what the scene cannot live without.",
        steps: [
            "The sky is only there early. Whatever needs it comes first.",
            "Faces can be lit after dark. A horizon cannot.",
            "You have less time than you want. Choose.",
        ],
        FloorLesson(
            scene: "cemetery1", prompt: "A brother, a sister, and an hour of sky", minutes: 150,
            arrival: Reading(verbs: [5: .afraid, 7: .afraid, 8: .determined, 9: .afraid, 10: .determined, 12: .determined, 16: .angry]),
            opening: "He plays the monster, and she is afraid from the first word. Nothing has happened yet.",
            aims: [
                Aim("Johnny plays, and means no harm", .play([8, 10, 12], [.amused, .warm]), why: "He does what he did when they were small. The moment he wants to frighten us, it is over."),
                Aim("After “There comes one of them now” we look too", .hold(after: 12, atLeast: 1.5), why: "Somebody walks there, far away. For a moment nobody knows what to think of him."),
                Aim("Barbra is angry before she is afraid", .play([5, 7, 9], [.angry, .determined, .suspicious]), why: "He is only her brother. The fear comes when somebody else is there."),
                Aim("Her last “Johnny!” is another word than the first", .play([16], [.afraid, .nervous]), why: "It is written the same way both times. First she scolds him, and in the end she calls him."),
            ],
            needs: [.master, .closeA, .closeB],
            troubles: [
                Trouble("clouds", at: 30, who: "The gaffer", "“Clouds are coming up. Soon there will be no sky left behind those stones.”", [
                    .init("“Then we shoot the wide now, and light the faces from a lamp later.”", "Nobody will ever know. The sky is in the wide, and the lamp is the sky.", isWise: true, minutes: 2),
                    .init("“We wait until they have passed.”", "They pass. So does the sun.", isWise: false, minutes: 22),
                    .init("“We put a sky in later.”", "It can be done. For the price of it you could come back tomorrow.", isWise: false, minutes: 8),
                ]),
                Trouble("game", at: 78, who: "Sam, plays Johnny", "“Do I want to frighten her, or not? I have to know.”", [
                    .init("“You are bored, and she was always so easy to frighten. Play.”", "He is ten years old again. Nobody thinks of a monster until one walks into the picture.", isWise: true, minutes: 2, trust: ["b": 0.2]),
                    .init("“You decide. Surprise me.”", "He is surprised as well. So is she, in the wrong places.", isWise: false, minutes: 3, trust: ["b": -0.05]),
                    .init("“Yes. Use a deep voice.”", "He uses a deep voice. Now everybody waits for the monster, and it comes as promised.", isWise: false, trust: ["b": -0.1]),
                ]),
            ],
            sun: .init(from: 17.35, to: 18.45, lastSky: 62),
            solution: .init(
                reading: Reading([5: .init(verb: .angry), 7: .init(verb: .determined), 8: .init(verb: .amused), 9: .init(verb: .angry), 10: .init(verb: .warm), 12: .init(verb: .amused, hold: Reading.silence), 16: .init(verb: .afraid)]),
                order: [.master, .closeA, .closeB], answers: ["clouds": 0, "game": 0]
            )
        )
    )
}
