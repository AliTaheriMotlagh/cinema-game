/// Days after the shoot, when the film is made for the second time.
extension Shift {
    static let cutting: [Shift] = [
        Shift(role: "editor", title: "The scene he loves", scene: "inventory1", beats: [
            call("The director, beside you in the dark", "“That one stays.” It is the lake at dawn: two days, three crew members with a cold, the most beautiful shot of his life. The film stops for forty seconds, and does not start again.", "Do not argue about the shot. Let him watch what the film does without it.", [
                .init("“Let us watch it twice. Once with, once without. No talking.”", "The second time he sits forward at the place where the lake was. He says nothing. Then: “Damn.”", -3, 0, 7, 13),
                .init("Leave it in. It is his film.", "It is his film, and forty seconds of it are his holiday.", 3, 0, 1, -11, later: "At every screening, at the lake, somebody goes out to telephone."),
                .init("Take it out while he is at lunch", "He notices before he has sat down.", 2, 0, -15, 6),
            ]),
            work("ed.hold", "The pauses are the best thing in this scene. Do not tread on them.", seconds: 75),
            call("The coffee cup", "Her best take, by far. The cup is full, and in the shot before it was empty. In the other take the cup is right, and she is only good.", "Cut on the feeling first, then on the story, then on the rhythm. The cup comes a long way after that.", [
                .init("The best take. Full cup.", "In the test screening eighty people cry. One of them writes “cup?” on his card.", 2, 0, 3, 12),
                .init("The other one. The cup is right.", "Everything matches. Everybody watches the cup being right.", 1, 0, -2, -9),
                .init("The best take, and have the coffee painted out", "It is a very good idea, and costs as much as a day of shooting.", -5, -9, 0, 9),
            ]),
            call("The producer, on the phone, alone", "“Make me a version. Without the old man, ninety minutes, faster. And he does not have to know about it yet.”", "You can serve the film for two people, but you cannot keep a secret for one of them.", [
                .init("“I will gladly try it, as soon as you have told him.”", "A pause. An hour later the director is on the phone, not even angry. You try it together, and four of the ideas are good.", -3, 2, 9, 8),
                .init("Do it quietly", "There are now two films in your machine, and one of them is called “test_2_old”.", 1, 3, -16, -2, later: "He found the folder. You had worked on five films together."),
                .init("Tell the director at once", "He knows it now, and he knows it from you. The next time the producer asks somebody else.", -2, -6, 1, 1),
            ]),
        ]),
        Shift(role: "sounddesign", title: "The last day of the mix", scene: "reel2", beats: [
            call("The director, a hand on your shoulder", "“Louder. Everything a bit louder.” The meter is already leaning on the end stop. The explosion no longer has any effect on anybody.", "Loud is only loud after quiet. If you want them to jump, take something away first.", [
                .init("Take out two seconds before it. Even the wind.", "He jumps in his seat. “Now it is loud enough!” You have not touched the explosion.", -1, 0, 7, 13),
                .init("Louder", "It is louder.", 2, 0, 0, -9, later: "The cinema turned the whole film down after the first show. Now you cannot hear the whispering."),
                .init("“More is not possible.”", "You show him the meter. He does not care about the meter.", 1, 0, -6, -1),
            ]),
            work("sd.unseen", "Somebody has been playing with the faders. Let us hear who is behind the door.", seconds: 100),
            call("One line. Reel five, 11 minutes 20.", "“I kept it for you.” Between a passing tram and a rustling coat you can only guess it. Without that line nobody understands the ending. The mix closes at eight.", "If they do not understand a line, they stop watching and start asking each other.", [
                .init("Search all the takes for the same words with a clean ending", "Take two has “kept it”, take five “for you”. You put them together under the tram. It is her, all of it.", -5, 0, 5, 12),
                .init("Ask her to record it again, tonight", "She comes in her pyjamas. It is clear, and it is not quite in the same room.", -6, -4, 0, 5),
                .init("“They will understand it from the picture.”", "They understand that she says something.", 5, 0, -2, -13, later: "The question that you were asked most often: “What does she say at the end?”"),
            ]),
            call("The composer, and beside him the sound of rain", "His most beautiful passage. Your best rain. Both of them at full length, over the same ninety seconds. Both of them are looking at the director.", "Two good things at the same time are one bad thing. Decide who is telling this moment.", [
                .init("“Rain first. Then the music takes over when she closes the door.”", "They look at each other. The door becomes the best moment in the reel.", -2, 0, 9, 11),
                .init("Both, each a little quieter", "Now you hear neither of them.", 2, 0, 1, -8),
                .init("Your rain. You were here first.", "You win. He takes his violin off the next reel as well.", 1, 0, -10, 1),
            ]),
        ]),
        Shift(role: "foley", title: "Two hours, and a hum", scene: "reel2", beats: [
            call("The playback", "Two hours of steps, coat and keys. All of it with a hum underneath. It was the lamp over the sand pit. The mix wants the reel tonight.", "Listen to the empty room for a minute before you begin. It is the cheapest minute of the day.", [
                .init("Lamp off, and do the steps again. The coat can stay, the rain covers it.", "You know every step by now. The second time takes forty minutes, and it is better.", -3, 0, 5, 11),
                .init("Filter it, and deliver", "The hum has gone, and the leather with it. He walks on cardboard.", 5, 0, -4, -10, later: "The mixer sent it back with one word: “Socks?”"),
                .init("Everything again, from the beginning", "Two hours. It is good. It is also ten at night.", -11, -3, -4, 9),
            ]),
            work("fo.steps", "He has got faster. Put on his shoes again.", seconds: 60),
            call("The picture, with a fist in it", "The punch. The director has brought a sound with him, from an action film. It sounds like a door in a car park. Your two men are sixty, and they are fighting in a kitchen.", "Do not ask how it sounds. Ask how it feels, and to whom.", [
                .init("Cloth, a breath, and then a chair that falls too late", "It is hardly a blow at all. Everybody in the room pulls a face.", -1, 0, 6, 13),
                .init("Use his. He is the director.", "The old man flies through the kitchen like a superhero.", 3, 0, 2, -10),
                .init("Break a stick of celery over it", "The classic. It is a very good bone. It is a little too good for a kitchen.", 1, 0, 1, 1),
            ]),
            call("An e-mail at five", "“Small picture change in reel three.” They have taken out eleven frames, somewhere in the middle. Now every step after that lands beside his foot.", "Nobody notices steps that fit. Everybody notices one that does not.", [
                .init("Find the cut, move everything after it, and play the bridge again", "One step was too many. You play that one, with half a breath, and it runs again.", -2, 0, 4, 11),
                .init("Stretch the rest a little", "He is walking on time. In deep water.", 2, 0, -1, -9),
                .init("“You should have told me that earlier.”", "They should. It is still eleven frames.", -3, 0, -7, -5),
            ]),
        ]),
        Shift(role: "composer", title: "In love with the wrong music", scene: "chair1", beats: [
            call("The director, eyes closed", "“That is it. Just like that.” It is not yours. It is a famous piece that the editor put under the scene three months ago. He has heard it two hundred times.", "He does not love the notes. He loves what they do to him at one particular place. Find the place.", [
                .init("“Where exactly does it get you?”", "“There. When it stops.” So it is not the violins. You write him a different piece that stops in the same place.", -2, 0, 7, 13),
                .init("Write something very similar", "It is similar. The lawyers think so too.", 2, -11, -3, -6, later: "The title of the famous piece is now in your credits. It was cheaper than the trial."),
                .init("“You have to forget that music.”", "He nods. He hums it while he listens to yours.", 0, 0, -7, -3),
            ]),
            work("cm.against", "Do not say again what the picture has said already.", seconds: 100),
            call("The night before the recording", "The scene is fourteen seconds shorter. Forty musicians are booked for ten o’clock. The climax now comes when he is still looking for his keys.", "Write so that a bar can go missing. The film always changes once more.", [
                .init("Take out four bars before the climax, and slow down the way there", "You mark forty parts by hand until three. In the morning nobody hears a seam.", -4, 0, 5, 12),
                .init("Play it faster", "Forty people hurry through the saddest scene of the film.", 3, 0, -4, -10),
                .init("Move the recording", "The hall is free again in five weeks. It costs what a violin costs.", -10, -13, -3, 6),
            ]),
            call("Your best piece, and a face", "It is the best thing that you have written this year. Then the machine stops by accident, and for thirty seconds you hear only her breath. Everybody has gone quiet.", "The hardest note to write is the one that you leave out. Nobody will thank you, and everybody will feel it.", [
                .init("“No music here. I will come in after the door.”", "The director turns round. “Are you sure?” You are not. It is right.", 2, 0, 7, 13, later: "Somebody wrote about the wonderful music in that scene. You have cut it out and kept it."),
                .init("Let it play. It is your best piece.", "It is very beautiful. Now everybody knows how they are meant to feel.", 0, 0, 0, -10),
                .init("Very quietly, only one note", "One note, for thirty seconds. It is a compromise, and it sounds like one.", 0, 0, 1, -2),
            ]),
        ]),
        Shift(role: "archive", title: "The picture nobody owns", scene: "salt1", beats: [
            call("A photograph, at last", "This is the one that the film was missing. On the back: “Agency, 1961”. The agency closed in 1970. Nobody answers. They lock the picture on Friday.", "“I could not find anybody” is only worth something if you can show how hard you looked.", [
                .init("Write down every step of the search, and set some money aside", "Eleven letters, four telephone calls, one file. The insurance accepts it. The picture is in.", -4, -2, 4, 11, later: "Her grandson came forward after the broadcast. You had the file, the money and an apology ready. He sent more pictures."),
                .init("Put it in. Nobody will come forward.", "Nobody does, for eleven weeks.", 4, -11, -4, 7, later: "On the day before the festival a court stopped the film for one photograph."),
                .init("Leave it out", "It is safe. There is a hole in the film, and it is the shape of that picture.", 2, 0, 0, -8),
            ]),
            call("The caption in the archive", "The narrator says: “The morning after the fire.” The archive says: June 1958. The fire was in 1961. The director: “It looks exactly like it. Nobody will know.”", "It is enough if one person knows, and that person is always in the audience.", [
                .init("“It was taken three years earlier.” Change the sentence, keep the picture.", "“This is what it looked like, before.” Now it hurts more.", -1, 0, 6, 13),
                .init("Leave it. It looks exactly like it.", "It is the strongest moment in the film.", 3, 0, -3, -14, later: "A retired fireman wrote. He had recognised his own house, which burned down in 1961. In the picture it is still standing."),
                .init("Take it out", "It is right, and it is a pity.", 0, 0, -1, -5),
            ]),
            work("ar.caption", "One picture, three voices. Only one of them starts a film.", seconds: 100),
            call("A letter, by hand", "“The young man on the left is my brother. He was not proud of that day. Must he be in it?” He is in the middle of the most important picture, and he has been dead for a long time.", "The dead cannot say no. So ask what the picture needs, and whether it needs him.", [
                .init("Visit her, show her the scene, and ask", "She watches it twice. “He looks as if he wanted to leave,” she says. “Leave him in. But say that.”", -6, -1, 8, 12),
                .init("Blur his face", "Now everybody looks at him.", 1, 0, 1, -8),
                .init("“Legally there is no problem.”", "Legally there is none.", 3, 0, -10, 2, later: "She came to the screening, and sat by the door."),
            ]),
        ]),
        Shift(role: "colorist", title: "Tuesday and Friday", scene: "salt1", beats: [
            call("Two halves of one conversation", "She was shot on Tuesday, under cloud. He was shot on Friday, in the sun. In the scene they are looking at each other, and there are eleven cuts.", "Match the faces first, then the ground they stand on. The sky can be whatever it likes.", [
                .init("Bring both to the middle: skin first, then shadows, and then a soft sun for her", "You flick back and forth a hundred times. At some point it is a single afternoon.", -4, 0, 5, 13),
                .init("Make everything as grey as Tuesday", "It matches. He looks as if he had caught her cold.", 1, 0, 0, -5),
                .init("“That is what the location was like.”", "It is. In the cinema everybody wonders why she is standing in another country.", 4, 0, -4, -12),
            ]),
            work("cl.balance", "First take the accident out of the picture. Then you may have an opinion.", seconds: 75, after: [.undone]),
            call("The producer, holding up a telephone", "“It is far too dark. Look!” He is standing at the window, in the sun, with his screen at a third of its brightness.", "You need one place where you know that the picture is right. Then look at it everywhere else.", [
                .init("Take him into the dark, and then watch it together on four screens", "In the dark he is quiet. For the telephones you make a second version, half a stop brighter.", -3, -1, 7, 11),
                .init("Brighten the film", "On his telephone it is now perfect. In the cinema the night has gone.", 3, 0, 0, -13, later: "“Why is it always day in this film?” asked the critic."),
                .init("“Your telephone is wrong.”", "It is. So was the sentence.", 1, 0, -9, 2),
            ]),
            call("The director, wild with joy", "“Greener! Even greener! She should look as if she were drowning!” Her face has just left the family of human beings.", "Push it until it breaks, then go back by a third. And look away for a minute before you decide.", [
                .init("Everything green, except for her skin. Then a break of ten minutes.", "He comes back, looks, and is startled. “Now she is drowning.”", -3, 0, 6, 13),
                .init("Greener", "On the big screen on Monday it is very quiet in the room.", 2, 0, 3, -11),
                .init("Turn it down secretly", "He looks at you from the side. “Did you do something?”", 1, 0, -11, 4),
            ]),
        ]),
    ]
}
