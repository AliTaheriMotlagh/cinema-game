import Foundation
import StageModel

/// Whole days on the floor. Each takes a scene, two actors who have not found it yet, and a clock.
extension Curriculum {
    static let days: [Lesson] = [dayTurn, daySubtext, dayTone, dayWithheld, daySun]

    private static func day(_ id: String, _ title: String, _ principle: String, steps: [String], _ floor: FloorLesson) -> Lesson {
        Lesson(id: id, role: "director", title: title, principle: principle, steps: steps, activity: .floor(floor))
    }

    private static let dayTurn = day(
        "di.day.turn", "First day: the turn",
        "A scene is a change. Somebody walks in with the upper hand and walks out without it. Find the line where it changes over, and then everything before it and after it knows what it is for.",
        steps: [
            "Tap a line and give the actor a verb. Two notes each at a time, then rehearse.",
            "When the scene is right, leave it alone and shoot it. Every angle has to carry the same reading.",
            "Watch each take. Something may go wrong in the corner of the frame.",
        ],
        FloorLesson(
            scene: "inventory1", prompt: "A brother and sister divide their mother’s things", minutes: 155,
            arrival: Reading(verbs: [0: .sad, 1: .sad, 2: .sad, 4: .sad, 6: .sad, 7: .sad]),
            opening: "They have both decided that it is a sad scene. It is, but not yet.",
            aims: [
                Aim("Nell leads until the tape. From the tape on, Danny does", .turn(from: "a", to: "b", at: 4), why: "She has the list, so she pushes. Then he asks for the one thing that is not on it."),
                Aim("The question about the tape hangs in the air", .hold(after: 4, atLeast: 2.2), why: "She knows the answer. Let us watch her know it."),
                Aim("Danny does not punish her at the end", .play([7], [.tender, .warm]), why: "He could. That he does not is the only gift in the scene."),
                Aim("Nobody plays the same thing twice running", .neverTwice, why: "The same verb twice is one line said slowly."),
            ],
            needs: [.master, .closeA, .closeB],
            troubles: [
                Trouble("clock", at: 34, who: "Sam, plays Danny", "“Why do I not want the clock? It is a nice clock.”", [
                    .init("“You did not come for a thing. Make her see you.”", "He knows what to do to her now, and stops worrying about the clock.", isWise: true, minutes: 3, trust: ["b": 0.2]),
                    .init("“Say it sadder. Like this: I do not WANT a clock.”", "He says it exactly as you did. It is now your performance, in his mouth.", isWise: false, minutes: 2, trust: ["b": -0.2]),
                    .init("“It is in the script. Let us move on.”", "He moves on. The question does not.", isWise: false, trust: ["b": -0.15]),
                ]),
                Trouble("flat", at: 96, who: "The producer", "“The landlord wants us out half an hour early. What can you lose?”", [
                    .init("“An angle I like and do not need.”", "You keep the wide and both faces. Nobody will ever miss the rest.", isWise: true, lost: 20),
                    .init("“Nothing. We will go faster.”", "Everybody goes faster, and nobody listens. It costs more than it saves.", isWise: false, minutes: 8, trust: ["a": -0.1, "b": -0.1], lost: 20),
                    .init("“The wide shot. The faces will do.”", "Now nobody will know that there is half a room of boxes between them.", isWise: false, lost: 10),
                ]),
            ],
            solution: .init(
                reading: Reading([0: .init(verb: .determined), 1: .init(verb: .sad), 2: .init(verb: .angry), 4: .init(verb: .determined, hold: Reading.silence), 6: .init(verb: .sad), 7: .init(verb: .tender)]),
                order: [.master, .closeA, .closeB], answers: ["clock": 0, "flat": 0]
            )
        )
    )

    private static let daySubtext = day(
        "di.day.subtext", "Nobody admits it",
        "What people say is the lid. Direct what is under it. When a line explains what the face has already told us, one of them has to go, and it is never the face.",
        steps: [
            "Harlan has something to hide, so he must not look like it.",
            "Take one line out. A look stays in its place.",
            "Walter is best the first time. Ask yourself whose close-up comes first.",
        ],
        FloorLesson(
            scene: "reel1", prompt: "An investigator and a man with a film in his coat", minutes: 155,
            arrival: Reading(verbs: [0: .angry, 1: .nervous, 3: .angry, 4: .nervous, 6: .angry, 7: .sad]),
            opening: "They have both read the last page. She shouts, he sweats, and it is over before it begins.",
            aims: [
                Aim("Harlan gives nothing away before the coat", .play([1, 4], [.neutral, .warm, .amused, .tender]), why: "If we can see the secret, she can too."),
                Aim("Vera pushes a little harder with every line", .climb("b", by: 0.45), why: "Start at the top and there is nowhere to go."),
                Aim("One line is gone, and a look says it", .silent(1), why: "Find the line that his face does not need."),
                Aim("Her last question gets a silence before its answer", .hold(after: 6, atLeast: 1.5), why: "He has kept this for years. It cannot come out at once."),
            ],
            needs: [.master, .overB, .closeA],
            troubles: [
                Trouble("hide", at: 30, who: "Walter, plays Harlan", "“What am I hiding? I should like to show a little of it.”", [
                    .init("“You are enjoying her. It has been a long time since anybody came.”", "He looks at her, pleased. It is much more frightening.", isWise: true, minutes: 3, trust: ["a": 0.2]),
                    .init("“Show us a little of it, then.”", "Now everyone sees it, and she only has to wait.", isWise: false, trust: ["a": 0.05]),
                    .init("“You are guilty. Look at your coat now and then.”", "He looks at the coat. So does the whole cinema.", isWise: false, minutes: 2, trust: ["a": -0.15]),
                ]),
                Trouble("writer", at: 84, who: "The writer, on the telephone", "“I hear you are cutting my lines.”", [
                    .init("“Only one. He plays it so well that we do not need it.”", "Silence. Then: “Which one?” Then: “Good.”", isWise: true, minutes: 3),
                    .init("“I am the director.”", "That is true. It is also the last favour that the writer does you.", isWise: false, minutes: 1),
                    .init("“Then we shoot every word, twice.”", "The crew hears you. It is a long afternoon.", isWise: false, minutes: 14),
                ]),
            ],
            solution: .init(
                reading: Reading([0: .init(verb: .neutral), 1: .init(verb: .warm), 3: .init(verb: .suspicious), 4: .init(isCut: true), 6: .init(verb: .determined, hold: Reading.silence), 7: .init(verb: .sad)]),
                order: [.closeA, .master, .overB], answers: ["hide": 0, "writer": 0]
            )
        )
    )

    private static let dayTone = day(
        "di.day.tone", "Nobody told them it is funny",
        "Tone is a promise that every department keeps. A comedy breaks its promise the moment somebody in it knows that it is one. They mean every word. We laugh.",
        steps: [
            "Take the smiles away. Both of them are serious people.",
            "Pull the lines apart: when one pushes, the other gives.",
            "Cut every pause but one, and put that one before the last line.",
        ],
        FloorLesson(
            scene: "notes1", prompt: "An actor has notes about the corpse he plays", minutes: 150,
            arrival: Reading(verbs: [0: .amused, 1: .amused, 3: .amused, 4: .amused, 5: .amused, 7: .amused]),
            opening: "They both know it is funny. That is what is wrong with it.",
            aims: [
                Aim("Baum is not in a comedy. He is in a hurry", .play([0, 3, 5], [.determined, .angry, .suspicious, .neutral, .nervous]), why: "He has a schedule. The moment he smiles, there is no schedule and no joke."),
                Aim("Pip means it, until the very last line", .play([1, 4], [.warm, .determined, .tender, .nervous, .neutral]), why: "He really does want to know what the dead man wants."),
                Aim("The lines pull in opposite directions", .clash(0.6, pairs: 4), why: "Two people who push the same way are a choir."),
                Aim("One pause in the whole scene, and it comes before the last line", .onePause(before: 7), why: "A pause is a drum. Hit it once."),
            ],
            needs: [.master, .closeA, .overB],
            troubles: [
                Trouble("face", at: 36, who: "Otis, plays Baum", "“Shall I do the face? People love the face.”", [
                    .init("“No face. You have forty minutes and a corpse who talks.”", "He looks at his watch. It is the funniest thing he has done all day.", isWise: true, minutes: 2, trust: ["b": 0.2]),
                    .init("“Do the face. We can cut it later.”", "It is in every take now. You will not cut it later.", isWise: false),
                    .init("“What face?”", "He shows you. The crew laughs for eleven minutes.", isWise: false, minutes: 11, trust: ["b": 0.05]),
                ]),
                Trouble("laugh", at: 92, who: "The sound mixer", "“The crew laughed over the last line. I have no clean sound of it.”", [
                    .init("“Then we go again, and they laugh into their sleeves.”", "Seven minutes, and you own the line.", isWise: true, minutes: 7),
                    .init("“Leave it. It shows that it is funny.”", "It shows that somebody was standing behind the camera.", isWise: false),
                    .init("“Send the crew out.”", "Now nobody is holding the lamp.", isWise: false, minutes: 10),
                ]),
            ],
            solution: .init(
                reading: Reading([0: .init(verb: .determined), 1: .init(verb: .warm), 2: .init(isCut: true), 3: .init(verb: .suspicious), 4: .init(verb: .tender), 5: .init(verb: .angry), 7: .init(verb: .amused)]),
                order: [.master, .closeA, .overB], answers: ["face": 0, "laugh": 0]
            )
        )
    )

    private static let dayWithheld = day(
        "di.day.withheld", "What we do not show",
        "The camera is a pair of eyes that somebody chose. What it refuses to look at grows in the dark. Decide whose eyes these are, and what they do not get.",
        steps: [
            "These are Ada’s eyes. We come close to her.",
            "The old man is at home. He has no idea that he is frightening.",
            "Do not shoot his close-up, whoever asks for it.",
        ],
        FloorLesson(
            scene: "chair1", prompt: "The new tenant meets the old one", minutes: 150,
            arrival: Reading(verbs: [0: .afraid, 1: .suspicious, 2: .afraid, 4: .angry, 6: .afraid, 7: .suspicious]),
            opening: "He is playing a ghost, and she is running from one. We have all seen that film.",
            aims: [
                Aim("Linden only wants his chair back", .play([1, 4, 7], [.neutral, .warm, .tender, .amused, .sad]), why: "A ghost who tries to frighten us is an actor in a sheet."),
                Aim("March is given time to arrive", .hold(after: 4, atLeast: 2.4), why: "She hears it, and then she counts the months."),
                Aim("Ada stops being afraid of him", .play([6], [.sad, .tender, .warm, .neutral]), why: "After March there is nothing left to be afraid of. That is worse."),
                Aim("Nobody plays the same thing twice running", .neverTwice, why: "Fear on one note is a noise."),
            ],
            needs: [.master, .closeA, .overB], avoids: [.closeB],
            troubles: [
                Trouble("trailer", at: 40, who: "The producer", "“For the trailer I need a big close-up of the ghost.”", [
                    .init("“You can have him over her shoulder. The shoulder is what sells it.”", "He tries to argue, and finds that he is already looking for the face in the dark.", isWise: true, minutes: 3),
                    .init("“All right, one close-up. We will not use it.”", "Twenty minutes, for a picture that will be on every poster.", isWise: false, minutes: 20),
                    .init("“Over my dead body.”", "Everybody laughs except the producer.", isWise: false, minutes: 4),
                ]),
                Trouble("fear", at: 96, who: "Mara, plays Ada", "“I have been afraid since breakfast. I have nothing left.”", [
                    .init("“Good. Stop being afraid. Work out how long ago March was.”", "She counts. You can see her count.", isWise: true, minutes: 3, trust: ["a": 0.2]),
                    .init("“Think of something that frightens you.”", "She thinks of something, and leaves the room for ten minutes.", isWise: false, minutes: 10, trust: ["a": -0.2]),
                    .init("“Only one more. Just open your eyes wider.”", "The eyes are wider. Nobody is behind them.", isWise: false, trust: ["a": -0.15]),
                ]),
            ],
            solution: .init(
                reading: Reading([0: .init(verb: .afraid), 1: .init(verb: .neutral), 2: .init(verb: .determined), 4: .init(verb: .tender, hold: Reading.silence), 6: .init(verb: .sad), 7: .init(verb: .warm)]),
                order: [.master, .closeA, .overB], answers: ["trailer": 0, "fear": 0]
            )
        )
    )

    private static let daySun = day(
        "di.day.sun", "The sun does not wait",
        "A plan is what you have so that you can change it. The light goes, the wind comes, and somebody has to know what the scene cannot live without.",
        steps: [
            "The sky is only there early. Whatever needs it comes first.",
            "Faces can be lit after dark. A horizon cannot.",
            "You have less time than you want. Choose.",
        ],
        FloorLesson(
            scene: "salt2", prompt: "Two strangers, one fire, half an hour of sky", minutes: 150,
            arrival: Reading(verbs: [0: .afraid, 1: .angry, 3: .afraid, 4: .angry]),
            opening: "He is the villain, and she knows it. Then why does she not leave?",
            aims: [
                Aim("Cole leads until the silence. After it, June does", .turn(from: "b", to: "a", at: 3), why: "She stops running and tells him to sit down. That is the film."),
                Aim("His question is left to burn with the fire", .hold(after: 1, atLeast: 2.4), why: "She has just understood that there was somebody else."),
                Aim("Cole gives way at the end", .play([4], [.tender, .warm, .sad, .neutral]), why: "He is as tired as she is. It is the first true thing that he says."),
                Aim("Nobody plays the same thing twice running", .neverTwice, why: "If they do not change, the night did nothing."),
            ],
            needs: [.master, .closeA, .closeB],
            troubles: [
                Trouble("wind", at: 30, who: "The gaffer", "“Wind is up. The fire will not stay lit for long.”", [
                    .init("“Then we shoot the wide now, and light the faces from a lamp in the sand.”", "Nobody will ever know. The fire is in the wide, and the lamp is the fire.", isWise: true, minutes: 2),
                    .init("“We wait until it drops.”", "It drops. So does the sun.", isWise: false, minutes: 22),
                    .init("“More petrol.”", "The fire is enormous. So is the bill, and so is the shaking of your producer.", isWise: false, minutes: 8),
                ]),
                Trouble("villain", at: 78, who: "Otis, plays Cole", "“Is he lying? I have to know if he is lying.”", [
                    .init("“He tells the truth, and it sounds like a lie. Get her to stay.”", "He has something to do now, and it is not being a villain.", isWise: true, minutes: 2, trust: ["b": 0.2]),
                    .init("“You decide. Surprise me.”", "He is surprised as well. So is she, in the wrong places.", isWise: false, minutes: 3, trust: ["b": -0.05]),
                    .init("“He is lying. Narrow your eyes.”", "He narrows his eyes. There goes the mystery.", isWise: false, trust: ["b": -0.1]),
                ]),
            ],
            sun: .init(from: 17.35, to: 18.45, lastSky: 62),
            solution: .init(
                reading: Reading([0: .init(verb: .nervous), 1: .init(verb: .suspicious, hold: Reading.silence), 3: .init(verb: .determined), 4: .init(verb: .tender)]),
                order: [.master, .closeA, .closeB], answers: ["wind": 0, "villain": 0]
            )
        )
    )
}
