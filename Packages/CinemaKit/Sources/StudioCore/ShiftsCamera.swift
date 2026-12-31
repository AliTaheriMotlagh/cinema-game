/// Days round the camera, the lamps and the microphone.
extension Shift {
    static let camera: [Shift] = [
        Shift(role: "dp", title: "Twenty minutes of light", scene: "cemetery1", beats: [
            call("The gaffer, pointing at the hill", "Twenty minutes, then the sun is gone. The wide shot, both faces, and the insert of the keys are still open. A lens change takes five.", "Ask of every shot whether it needs the sky. What does not need it can be lit at midnight.", [
                .init("The wide now. The faces come after dark, by a lamp.", "The sky is in the film for ever. Nobody will find the lamp that took its place on their cheeks.", 6, 2, 6, 11),
                .init("The faces first. They matter most.", "They are lovely. Behind them the sky goes out, shot by shot, and then there is no wide.", -4, -4, -2, -6, later: "The editor asked where they are. Nobody has a shot that says it."),
                .init("Everything, handheld, on one lens", "You get everything, and all of it looks like somebody running for a train.", 7, 0, 2, -5),
            ]),
            work("dp.nd", "A cloud went, and somebody changed the glass while you were talking. Get the face back.", seconds: 75, after: [.filter]),
            call("The director, beside your monitor", "“Darker. I want to see almost nothing.” Another stop down, and the lab will find only noise there. He loves what he sees now.", "Darkness is made on the set, with contrast and one good highlight. It is not made by starving the picture.", [
                .init("Keep the exposure, take light off the walls, leave a glint in the eye", "“That is it. That is darker.” It is not. There is only more to compare it with.", -3, 0, 6, 11),
                .init("Close down. It is his film.", "He is happy tonight.", 4, 0, 1, -13, later: "In the grading suite there was nothing in the shadows but grey sand. You remember who set the stop."),
                .init("“Trust me. Next setup.”", "He might have trusted you, if you had shown him.", 3, 0, -8, 1),
            ]),
            call("Your operator, very quietly", "“The gaffer’s people have been here since four. If you want the other wall lit as well, they will do it. They will do anything you ask. That is the problem.”", "The best cinematographers know what they can do without. Light for the shot you have, not for the one you fear.", [
                .init("“We do not see that wall. Leave it dark.”", "Twelve people breathe out. The dark wall is the best thing in the frame.", 7, 3, 11, 5),
                .init("Light it. Better safe.", "It takes fifty minutes, and it is never in a shot.", -10, -4, -9, 0),
                .init("Light it, and order pizza", "Nobody has ever been angry about a pizza. It still takes fifty minutes.", -10, -5, 1, 0),
            ]),
        ]),
        Shift(role: "operator", title: "The perfect take, almost", scene: "ring1", beats: [
            call("Your own eye, at the viewfinder", "The best take of the week. In second forty the boom was in the top of the frame, for as long as a blink. Everybody is hugging. Only you saw it.", "You are the only one who sees the picture while it is made. If you do not say it, nobody can decide anything.", [
                .init("“Boom, top of frame, at forty seconds. Before that it is clean.”", "A sigh. Then the director says: “I cut away at thirty-eight.” Nobody has to do it again.", -1, 0, 9, 9),
                .init("Say nothing. Perhaps nobody will see it.", "It is a wonderful evening.", 2, 0, 0, -12, later: "Somebody made a list of mistakes in your film. The boom is number one."),
                .init("“We need another one!”", "Everybody goes back to one. The actor had only one of those in her.", -6, -2, -6, -6),
            ]),
            work("op.closeup", "Somebody leaned on the camera while you were at the coffee. Find the frame again.", seconds: 60, after: [.bumped, .glass]),
            call("Through the lens", "She was meant to stay in the chair. She gets up. It is not in the script, and it is the first true thing she has done today. Your frame ends at her chin.", "Rehearse so well that you can afford to forget it. The accident is what they will remember.", [
                .init("Go with her, whatever the edge of the set shows", "For one second there is a lamp stand in the picture. For eleven seconds there is a person in it.", 0, 0, 6, 13),
                .init("Hold the frame that was agreed", "A very good picture of a chair.", 0, 0, -4, -10),
                .init("Stop the take", "“Why did you cut?” she asks. There is no answer to that.", -5, -2, -11, -7),
            ]),
            call("Your shoulder. Take ten.", "Nineteen kilos, for the tenth time. Your arm has begun to shake, and you can see it in the frame. The director is asking for one more.", "It is not brave to hide it. A trembling frame is information, and they need it.", [
                .init("“Two minutes, and an easy rig. Then you get your best one.”", "The grip hangs the camera from a cord. Take eleven floats.", -4, -1, 7, 9),
                .init("Go on. It is only one more.", "It is always only one more. After the fourteenth the picture shakes like a wedding video.", -6, 0, -3, -8, later: "The doctor says six weeks. Somebody else is finishing your film."),
                .init("Give the camera to the assistant", "It is a kind thought. He has never done the move.", 2, 0, 2, -7),
            ]),
        ]),
        Shift(role: "focus", title: "No marks, no rehearsal", scene: "author1", beats: [
            call("The director, already in the chair", "“We shoot the rehearsal. No marks. I want them free.” It is the 85, wide open. The sharp part is as deep as your thumb.", "Say what it costs in centimetres and seconds. Then let them choose.", [
                .init("“Give me two thirds of a stop, and I give you all of it.”", "The cinematographer looks at you, and closes the iris a hair. You get nearly all of it.", 0, 0, 6, 10),
                .init("Say nothing, and pray", "One line in three is sharp. Unfortunately not the good ones.", 0, -3, -2, -11, later: "In the edit, the scene is played almost entirely on the back of a head."),
                .init("“That is impossible.”", "It is only very difficult. They ask somebody else next time.", -3, 0, -9, 0),
            ]),
            work("fp.walk", "Harold will not stop where he stopped before. Keep his eyes sharp.", seconds: 60),
            call("Your stomach", "Take four was soft at the end. You felt it in your fingers. The director says: “Beautiful. Moving on.” Nobody looked at the big monitor.", "Your word is worth more than any monitor. It only stays worth that if you say it when it hurts.", [
                .init("“I missed the last look. One more for me?”", "Nobody is angry. The next one is sharp, and a little better.", -4, 0, 7, 11),
                .init("Tell the cinematographer in the car, tonight", "He is glad that you told him. The set is already being taken down.", 3, -7, -4, -6),
                .init("Nobody has noticed. Let it go.", "Somebody will. It will be forty metres wide.", 4, 0, -3, -13, later: "In the cinema you looked at the floor during that shot."),
            ]),
            call("The actor, a hand on your tape measure", "“When you hold that thing to my face before every take, I am out of it for a minute.”", "The best focus is the one that the actor never knew about.", [
                .init("Measure to the chair, before she comes in", "She sits down, and nobody comes near her. You know every knot of that chair.", -2, 0, 11, 7),
                .init("“Sorry, it has to be.”", "It does not have to be. She knows that now.", 0, 0, -9, 2),
                .init("Stop measuring, and trust your eye", "Your eye is good to within twenty centimetres. The lens is good to within three.", 2, 0, 4, -10),
            ]),
        ]),
        Shift(role: "clapper", title: "Four minutes left on the card", scene: "thousand1", beats: [
            call("The number on the camera", "Four minutes left on the card. They are about to roll on a scene that ran for three minutes fifty in rehearsal. Everybody is on their marks.", "A minute before a take is cheap. A minute in the middle of one cannot be bought at any price.", [
                .init("“New card. One minute.”", "Forty people wait for fifty seconds. The scene runs for four minutes twenty.", -2, 0, 6, 12),
                .init("It will just fit", "It does, up to the word that everybody came for.", 2, -4, -10, -13, later: "The last word of that take exists only in your memory. It was very good."),
                .init("Tell the assistant, and let her decide", "She looks at you. “You are standing next to it.” Then you both run.", -3, 0, 0, 7),
            ]),
            work("ac.clap", "Picture and sound will meet on this one frame.", seconds: 60),
            call("Her face, half a metre from your slate", "She is already crying. She has been getting there for ten minutes. You are holding two pieces of wood that you have to bang together.", "Everybody on the set gives something to the scene. Yours is not to be there.", [
                .init("Whisper the number, close the sticks softly, and slip away", "She never saw you. The microphone did, and that is enough.", 0, 0, 11, 10),
                .init("Clap, as always", "It is a perfect clap. She has to start again from the beginning.", -7, -2, -12, -8),
                .init("Signal for an end slate, and stay out of it", "They roll in silence. At the end you hold the slate upside down, and you clap it.", -1, 0, 9, 10),
            ]),
            call("Your own handwriting", "The last nine takes say scene 3. This is scene 5. You have just noticed.", "A wrong number costs nothing while it is your secret for a minute. It costs a day when it is a secret for a month.", [
                .init("Tell the script supervisor now, with the times", "She writes nine small arrows. “Happens to everyone. Once.”", -2, 0, 5, 7),
                .init("Write scene 5 from now on, and hope", "Somewhere in the cutting room somebody will meet nine takes of a scene that does not exist.", 2, -6, -7, -6, later: "The assistant editor needed two nights. He knows your name now."),
                .init("Correct the reports at home", "Your reports are right. The pictures still say 3.", -2, -2, -2, 0),
            ]),
        ]),
        Shift(role: "dit", title: "One file, one o’clock", scene: "lesson1", beats: [
            call("The screen, one in the morning", "One clip of two hundred and twelve fails the check. The camera team needs that card back at six. Production is on the phone: “Can we format?”", "Until everything has been checked three times you are not slow. You are the only one who still has the film.", [
                .init("“No. Take a rental card. This one stays with me.”", "It costs eighty euros and a taxi. At two you copy it again on another reader, and it is all there.", -3, -4, 4, 14, later: "The clip was the ending. Nobody will ever know how close it was."),
                .init("One of two hundred and twelve. Format it.", "Somebody will ask which one it was.", 6, 4, -5, -20, later: "It was the ending."),
                .init("Hide the card, and say that it is formatted", "The film is safe. In the morning they are short of a card, and you are short of an explanation.", -6, -2, -9, 9),
            ]),
            work("dit.backup", "Three copies, two kinds, one of them somewhere else.", seconds: 100),
            call("The waveform, on your monitor", "The window behind the actor has been burnt out for three takes. Everybody is standing round the director and the cinematographer, and everybody is pleased.", "Say it early, say it quietly, and say it to the person who can change it.", [
                .init("Go to the cinematographer, alone: “We are losing the window.”", "He looks, closes the iris by half a stop, and says nothing. Later he brings you a coffee.", -1, 0, 9, 11),
                .init("Say it loudly, so that it gets done", "It gets done. He will not look at your monitor again this week.", 0, 0, -11, 7),
                .init("Write it in tonight’s report", "It is an excellent report about three takes that nobody can use.", 2, -4, -2, -8),
            ]),
            call("The producer’s assistant, with a USB stick", "“Could you put yesterday’s scenes on this? He wants to show them to somebody at dinner.”", "You are not the owner of the pictures. You are their guard, and that is why everybody can sleep.", [
                .init("“I would like to, as soon as the producer writes me a line.”", "It is not unfriendly. The line never comes.", -1, 1, 3, 7),
                .init("Do it. He is the producer’s assistant.", "He is very grateful.", 2, 2, 1, -13, later: "On Friday there were two scenes on the internet, with a clinking of glasses."),
                .init("“Absolutely not.”", "Quite right, and now you have an enemy with an office.", 1, 0, -7, 6),
            ]),
        ]),
        Shift(role: "gaffer", title: "Sixty amperes", scene: "rooftop1", beats: [
            call("Darkness", "The whole building is out. Your four kilowatts, the coffee machine and the hair dryer met on one fuse. Everybody is waiting, and somebody is looking for a candle.", "Add it up before you plug it in. When it has happened anyway: find the reason first, and the switch afterwards.", [
                .init("Everything off, spread the load over two lines, then the fuse", "Eight minutes. After that nothing ever goes out again.", -4, 0, 7, 8),
                .init("Push the fuse back in", "Light! Everybody claps. It lasts for as long as the coffee takes to boil.", -7, -3, -4, -4, later: "The fuse box was warm all day. The electrician who came on Sunday did not say anything for a while."),
                .init("Order a generator", "It is a very good generator. It comes in three hours.", -11, -8, 1, 3),
            ]),
            work("gf.three", "The power is back, and the lamps are not as you left them. Put the three of them right.", seconds: 90, after: [.lampOut, .lampDimmed]),
            call("The first drops", "Rain. The cables run through the grass, and one of the joints is lying in a hollow. “We go on!” somebody shouts. “It is only drizzle!”", "Water and current do not negotiate. Nobody on the set may overrule you here, and you do not need to be polite.", [
                .init("“Power off. Nobody touches anything.” Then lift and cover every joint.", "Twenty minutes in the dark, and forty people who go home tonight.", -6, 0, 13, 4),
                .init("Send somebody to put a bag over it", "You sent somebody into wet grass, to a live cable. He came back. You will think about that for a while.", 1, 0, -14, 1),
                .init("Go on. It is only drizzle.", "At the next flash you do not know whether that was the sky.", 3, -6, -15, 2, later: "A lamp stand gave the runner a shock. He is all right. He has decided to study law."),
            ]),
            call("The cinematographer, with his head on one side", "“It looks good. I would only like one more lamp, over there. Do you know what I mean?” You have one lamp left, and the actors are ready.", "Your job is not to bring lamps. It is to know what the light is missing, and often that is a piece of black cloth.", [
                .init("Take one away instead, and let him look", "You close the shutter on the left one. “Yes!” he says. “That is the lamp I meant.”", 4, 1, 8, 10),
                .init("Put it up. He is the cinematographer.", "Twelve minutes, and the face is flat. He puts his head on the other side.", -7, -1, -2, -6),
                .init("“No time.”", "It is true. Only now he will look at that corner all evening.", 4, 0, -6, -2),
            ]),
        ]),
        Shift(role: "grip", title: "The squeak", scene: "cemetery1", beats: [
            call("The track, metre three", "It squeaks. Only once, and only there, exactly where she says that she is not afraid. The sound mixer has taken off his headphones and is looking at you.", "Silence is something that you build. You hear it only when somebody forgot to.", [
                .init("“Five minutes.” Wedges, talcum, and one of you kneeling on the joint", "You kneel through four takes. You have never been in a film so closely, and nobody will know.", -3, 0, 7, 11),
                .init("Push faster over that spot", "It squeaks faster.", -2, 0, -3, -8),
                .init("“They can take it out in the mix.”", "They can. They take the word out with it.", 4, -5, -7, -7, later: "She had to say the line again, months later, in a booth. She was not afraid at all."),
            ]),
            work("gr.dolly", "Lean into it when he does, not before.", seconds: 60),
            call("The production manager, with a car and no time", "“The camera goes on the bonnet. The safety people are stuck in traffic. You have done this a hundred times, no?”", "The hundredth time is the dangerous one. A camera that comes off a car does not ask who was in a hurry.", [
                .init("“Then we shoot the inside of the car, standing still. I rock it.”", "Two people rock the car, one waves branches past the lamp. It looks as if it were going eighty.", 3, 3, 9, 7),
                .init("Rig it with two extra straps, and drive slowly", "It holds. The strap that you check afterwards is half through.", 4, 0, -10, 4, later: "You kept that strap. It hangs in your van, where you can see it."),
                .init("Wait for them. Two hours.", "Quite right, and dear. It is getting dark.", -11, -4, 5, 2),
            ]),
            call("Your spirit level", "The crane arm is up, with four hundred kilos at the back. The ground under one foot has gone down by a centimetre since lunch.", "A crane does not fall slowly. One centimetre is the only warning that you get.", [
                .init("Arm down, everybody back, boards under every foot", "Fifteen minutes. The director looks at his watch, and then at the hole, and then he helps you carry.", -6, 0, 13, 4),
                .init("Put a wedge under it, and watch it", "You watch the wedge through three takes, and see nothing of the shot.", 1, 0, -10, 0),
                .init("One centimetre is nothing", "It was nothing. By evening it is three.", 4, 0, -15, 2, later: "They found the foot in the morning, half a metre deep. The arm had been lying in the grass since four."),
            ]),
        ]),
        Shift(role: "sound", title: "Something is humming", scene: "suitor1", beats: [
            call("Your headphones", "A hum, fifty hertz, very low. It is the fridge in the kitchen. The director wants to roll. Behind him somebody from the art department is eating a yoghurt out of it.", "Clean sound is made before the take. Afterwards there is only damage.", [
                .init("Pull the plug, and leave your car keys in the fridge", "Silence. And nobody has ever forgotten to switch it on again if his keys were in it.", -1, 0, 6, 11),
                .init("Record it. They can filter it later.", "They can. The voices then sound as if they came through a letterbox.", 3, -4, 0, -9),
                .init("Pull the plug, and make a note", "You were going to remember it.", 0, -5, -8, 10, later: "On Monday the owner opened the fridge. The art department has sent flowers."),
            ]),
            work("so.boom", "Bigelow waits before he says the two words that matter. Stay over him.", seconds: 60),
            call("The sky, again", "Take seven is the one. They have never been so good. In the middle of her confession a plane arrives, and it takes its time.", "Let them finish. Then get those words again at once, while they still mean them.", [
                .init("Let it run, then ask for the words alone, right now", "Everybody stays where they are. She says it again, only for you, and it fits like a glove.", -2, 0, 8, 12),
                .init("“Cut! Plane!”", "The plane goes away. So does the confession.", -5, -2, -11, -10),
                .init("Tell them at the end of the day", "They look at their call sheets. The actors are already in the bath.", 3, -7, -6, -7, later: "It was dubbed in spring, in another city, by the same woman with a cold."),
            ]),
            call("A small crackle at her collar", "The hidden microphone rubs on the blouse with every breath. To reach it you would have to put a hand inside her costume. She is just putting herself together for the scene.", "A microphone comes close to a person. Ask first, every time, and say what you are going to do.", [
                .init("Ask her whether now is good, and let the dresser do it with you", "It takes a minute. She keeps talking, and you hear that the crackle is gone.", -2, 0, 11, 7),
                .init("Just fix it, quickly", "It is fixed. She has stopped talking.", 1, 0, -14, 4),
                .init("Go in with the boom, and forget the clip", "The boom is ten centimetres too high. In the wide shot you hear the room, and it is a big room.", 0, 0, 3, -3),
            ]),
        ]),
    ]
}
