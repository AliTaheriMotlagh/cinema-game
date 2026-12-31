/// Days in front of the camera, and right beside it.
extension Shift {
    static let floor: [Shift] = [
        Shift(role: "director", title: "Forty people are waiting", scene: "suitor1", beats: [
            call("Yusef, who plays Haji Agha", "“I cannot do it like this. He would never go down on his knees.” Behind him stand forty people, two lamps and a house that costs four hundred an hour.", "An actor who refuses is often the first one to have understood the scene. Find out what he knows.", [
                .init("“What would he do?”", "“He would hold on to the boy’s sleeve, and look away.” You try it. It is the scene.", -3, 0, 9, 13),
                .init("“Try it the way it is written, and then your way.”", "Fair. The first one is dead, and costs you twenty minutes. The second one is the film.", -7, -3, 4, 8),
                .init("“Please. We have no time.”", "He kneels. You can see that he would never do it.", 4, 1, -9, -10, later: "People asked at the premiere why he kneels. You did not know what to say."),
            ]),
            call("Two takes, side by side", "Take three: perfect picture, and she is good. Take six: her eyes go soft for a second, and you had to look away because it hurt. You can only print one.", "The audience forgives everything except boredom. Nobody has ever left a cinema whistling the focus.", [
                .init("Take six", "The focus puller goes pale. You tell him that it is the best thing in the film, and that he was there.", 2, 0, 6, 12),
                .init("Take three", "Nobody will ever criticise it. Nobody will mention it at all.", 2, 0, 0, -6),
                .init("One more, with both", "It has neither.", -7, -3, -5, -4),
            ]),
            work("di.block", "They have moved between the takes. Put the distance back that tells the truth.", seconds: 75, after: [.drifted]),
            call("The producer, in the rain, with an umbrella", "“The last shot. The empty street. Nobody understands it. End on her face, then we all go home an hour earlier.”", "Fight for three things in a film, and give everything else away with a smile. You have to know which three.", [
                .init("“This is one of my three. Take the crane instead.”", "She laughs. She did not know that there was a list. You get the street, and she gets the crane money.", 0, 8, 5, 11),
                .init("Do both, to be safe", "You shoot her face, and then the street, tired and too quickly.", -8, -3, -6, 1),
                .init("End on her face", "An hour earlier. In the car you think of the street.", 7, 4, 4, -12, later: "You drove down that street last week. You still look at it."),
            ]),
        ]),
        Shift(role: "script", title: "The glass was in the other hand", scene: "author1", beats: [
            call("Your notes, page 31", "In the wide shot he drank with his left hand. You have just watched four close-ups, printed, with the glass in his right. They are already changing the lens.", "You are only useful while it can still be repaired. Say it at once, with a solution in the same sentence.", [
                .init("“Left hand in the wide. He could change it over on ‘No’.”", "He does. Now it looks as if he had hidden something. “Leave that in,” says the director.", -3, 0, 6, 11),
                .init("Write it down for the editor", "The editor has your note, and no picture that helps.", 3, -2, -2, -7),
                .init("“Stop! Everything is wrong!”", "Everything stops. It takes ten minutes until they know which thing you mean.", -7, 0, -8, 5),
            ]),
            work("sc.continuity", "Two takes, four hours apart. One of them is lying.", seconds: 100),
            call("Mara, between two takes", "“I say ‘I kept it’, not ‘I had kept it’, yes?” She has said it five times, and five times it was different. The writer is on holiday. The director is asleep on his feet.", "Protect the sense, not the syllables. And know which line another scene is going to need.", [
                .init("“Say it as it comes. Only the word ‘March’ has to be there.”", "She stops thinking about grammar. March is there, and so is she.", 1, 0, 9, 9),
                .init("Read her the line exactly", "She says it exactly. You can hear the quotation marks.", 0, 0, -5, -6),
                .init("“It does not matter.”", "March is missing. You notice it in the car.", 1, -4, 2, -9, later: "In scene nine she says “As I told you, in March”. She never did. They cut scene nine."),
            ]),
            call("The director, very pleased", "“I take the first half of take two and the end of take five.” In take two she wears a scarf.", "Most mistakes do not matter, and some of them do. You are paid to know the difference, not to count.", [
                .init("“Scarf in two, none in five. There is a cut on him in between.”", "He thinks. “How long is he in the picture?” Four seconds. Long enough to take off a scarf.", 1, 0, 6, 12),
                .init("“That does not match.”", "It is correct. He looks at you as one looks at a parking ticket.", -3, 0, -6, 0),
                .init("Say nothing. He is so pleased.", "He is, until the first day in the cutting room.", 2, -3, 0, -10, later: "They paid a painter to take the scarf out, frame by frame. A hundred and twelve frames."),
            ]),
        ]),
        Shift(role: "actor", title: "Take nine", scene: "park1", beats: [
            call("Inside your head, take nine", "It was there in take two. Now there is nothing left. The camera is thirty centimetres from your face, and it is waiting for a tear.", "Do not chase the feeling. Do the thing the person is doing, and leave the door open.", [
                .init("Forget the tear. Try to fold the paper without your hands shaking.", "You cannot fold it. Somewhere in there your eyes fill, and you hardly notice.", 0, 0, 6, 13),
                .init("Think of your dog", "It works for the dog. In the picture somebody is thinking about something else.", 0, 0, 0, -5),
                .init("Ask for the menthol stick", "Your eyes are red and wet, and quite empty.", 1, 0, -2, -8, later: "“She cries so beautifully,” somebody wrote. You read it twice, and put the paper away."),
            ]),
            work("ac.listen", "Your partner is good today. Come in on the breath.", seconds: 60),
            call("The other chair", "It is your close-up. Your partner has already gone to her trailer. Somebody from production is going to read her lines, with a sandwich in one hand.", "What you give when the camera is not on you is what people tell each other about you.", [
                .init("Knock on her door: “Would you come back for five minutes?”", "“Of course. I thought that you would rather be alone.” She is better behind the camera than in front of it.", -4, 0, 8, 11),
                .init("Play it to the sandwich", "It can be done. It only takes everything you have, and a little is missing.", 2, 0, -2, -5),
                .init("“I am not doing it without her.”", "You get her, and the whole set knows about it before she does.", -6, 0, -11, 5),
            ]),
            call("The director, with a new idea", "“Could you just jump down the last three steps? It would look great. No, there is no mat, it is only three steps.” You signed nothing about steps.", "You may say no. On a good set a no is a piece of information, not a scandal.", [
                .init("“Not me. But she can run, and then we see her at the bottom.”", "Cut, feet, bottom step. It looks faster than any jump.", 2, 1, 6, 9),
                .init("Do it. It is only three steps.", "It looks great.", 3, 0, -3, 5, later: "It was the ankle. The film waited for you for nineteen days, and it was not insured for steps."),
                .init("Call your agent", "The agent is very loud. For the rest of the day everybody asks you before they hand you a cup.", -8, 0, -8, 0),
            ]),
        ]),
        Shift(role: "stunts", title: "“I am fine”", scene: "thousand1", beats: [
            call("Your best performer, getting up", "“I am fine.” The jump was good. She is putting a little less weight on the left foot, and she smiles too much.", "Nobody in this job says that it hurts. That is why somebody has to look.", [
                .init("“Sit down. Shoe off. Medic.”", "She swears, and then she is quiet. A small crack. If she had jumped again it would have been a big one.", -5, -3, 14, 3, later: "She was jumping again after five weeks. She calls you before every film."),
                .init("“Once more, then?”", "Once more. She does not get up quite so quickly.", 2, -5, -17, 4),
                .init("“Really fine? Really?”", "“Really.” Now it is her fault, and your doing.", 0, 0, -9, 0),
            ]),
            work("st.fall", "New roof, new wind. Do the sum again before anybody goes up.", seconds: 100),
            call("The director, looking up", "“It is lovely. Only a bit low, no? What if he falls from the next floor?”", "Height is what it costs. What the audience sees is the angle.", [
                .init("Put the camera on the ground with a wide lens", "The same four metres are now nine. He grabs your arm: “That is it!”", -2, 2, 7, 12),
                .init("“Next floor. New mats, new sum, tomorrow.”", "It is honest, and it is expensive. The fall lasts for four tenths longer.", -9, -7, 3, 4),
                .init("“All right. Same mats.”", "He lands well. You notice that you have not breathed since he let go.", 3, 0, -16, 5, later: "The next man who tried it with those mats was not yours. You read about it."),
            ]),
            call("The flag on the roof", "The wind has turned. Two minutes ago the flag hung down. Now it points at the edge. The camera is rolling, the performer is ready, and everybody is looking at you.", "One person can stop a stunt without giving a reason. It is the most valuable no on the whole film.", [
                .init("Arms crossed above your head. “No.”", "Everything stops. Six minutes later a gust takes the empty box off the roof. Nobody says a word.", -5, 0, 14, 3),
                .init("“Quickly, before it gets worse!”", "It works. He lands on the last half metre of the mat.", 3, 0, -16, 6),
                .init("Ask him how he feels about it", "He says fine. He would say fine if the roof were burning.", -1, 0, -8, 0),
            ]),
        ]),
        Shift(role: "sfx", title: "Real fire", scene: "cemetery1", beats: [
            call("Otis, warming his hands", "“Closer. I want to feel it. It will be in my face, you will see.” The line on the ground is one metre fifty from the flame. You drew that line this morning, when there was no wind.", "The line is not where it is dangerous. It is where it is still boring. Keep it that way.", [
                .init("Move the camera instead, so that he and the fire overlap", "In the picture he is standing in it. On the ground he is where you want him.", -3, 0, 8, 12),
                .init("Move the line by half a metre. He is a professional.", "His face really does change. His sleeve too, a little.", 2, -3, -13, 6, later: "The costume department has framed the sleeve. It is hanging in your workshop."),
                .init("“The line is the line.”", "It is. He stays behind it, and he looks like a man behind a line.", 0, 0, -2, -3),
            ]),
            work("fx.rain", "The rain has to be seen, not only felt. Somebody has been at the lamp.", seconds: 75, after: [.lampMoved, .undone]),
            call("The actress, blue", "The water in the rain bars is nine degrees. She has done three takes, and she says that she can do another one. Her teeth say something else.", "Cold is a danger like any other, only slower. Count the minutes, not the takes.", [
                .init("“Fifteen minutes, warm car. Then warm water for hers.”", "You put the heater on one tank out of three, only over her. Take four is the one.", -6, -2, 14, 8),
                .init("One more, then she is finished", "She is finished. The doctor writes it down like that.", 3, -8, -13, 3, later: "Three days of shooting without her. The insurance sent a form with forty questions."),
                .init("Turn the rain down", "Now it drizzles, and she is still cold.", 0, 0, -3, -8),
            ]),
            call("The smoke detector on the ceiling", "The hall wants your smoke, and the hall has detectors. The caretaker has gone home. One of your people has already taken a ladder and a plastic bag.", "Never switch off what looks after other people without somebody taking its place.", [
                .init("Ring the caretaker, and put a person with an extinguisher in the hall", "He switches it off from home, and he writes down when it goes on again. You buy your colleague a coffee. She is the detector now.", -4, 0, 9, 7),
                .init("The bag. For an hour.", "The smoke hangs beautifully in the light.", 3, 0, -9, 6, later: "The bag was still there in the morning. The school class came at nine."),
                .init("Do without the smoke", "The beam of light, for which everything was built, cannot be seen.", 2, 0, -1, -9),
            ]),
        ]),
    ]
}
