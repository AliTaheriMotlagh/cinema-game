/// Days of the people who decide what everything looks like.
extension Shift {
    static let looks: [Shift] = [
        Shift(role: "designer", title: "That is not the blue we chose", scene: "suitor1", beats: [
            call("The camera test, 6 in the morning", "On the wall it is the blue that you chose. On the monitor it is grey, and her face in front of it looks ill. The set has been drying since midnight. They shoot at nine.", "Nothing has a colour until it has been photographed. Test small, in the light that it will live in.", [
                .init("Roll a warmer glaze over the part behind her, only as far as the camera sees", "Two people, forty minutes. Outside the frame the wall is still grey, and nobody will ever know.", -3, 1, 7, 12),
                .init("Paint the whole room again", "It is beautiful by noon. Forty people have watched it dry.", -13, -8, -5, 7),
                .init("“They can fix that in the grade.”", "They can turn the wall. Her face turns with it.", 5, 0, -5, -10, later: "The colourist asked who had hated her."),
            ]),
            work("pd.palette", "Somebody has been at the paint. Get the faces forward again.", seconds: 75, after: [.undone]),
            call("The production manager, with a red pencil", "“Half the money for the last set.” It is the street: six shop fronts, a tram stop, a wet road.", "Build what the lens sees and what the actor touches. The rest is light, sound and nerve.", [
                .init("One shop front, really good, and its reflection in the wet road", "The director walks through it with a finder and stops. “I do not need the others.”", 3, 7, 5, 10),
                .init("All six, but cheaper", "Six shops that look as if somebody had drawn them on the way here.", -4, 0, -4, -9),
                .init("Fight for the money", "You get a quarter of it back. You also get a reputation.", -7, -2, -4, 2),
            ]),
            call("The gaffer, and the cinematographer behind him", "“The window wall has to go. Only for the reverse. An hour.” You built that wall. It carries the ceiling.", "A set is a machine for making shots. Before you draw it, ask where the camera will want to stand when it is late.", [
                .init("Take out the bookcase. You built it on wheels, for this.", "The bookcase rolls out, the camera rolls in. The gaffer takes off his cap.", 6, 0, 10, 9),
                .init("Saw it open. It is only a set.", "It is quick. The ceiling comes down by a hand’s breadth, and everybody learns what a wall is for.", -3, -6, -11, 4, later: "The set was needed again for one shot in the last week. It was a very expensive shot."),
                .init("“Not possible.”", "They shoot it from the door. It is a good shot of the door.", 2, 0, -5, -6),
            ]),
        ]),
        Shift(role: "props", title: "It broke in your hand", scene: "subject1", beats: [
            call("Two halves of a watch", "The watch. His watch, from the first scene to the last. It is in two pieces, and they roll in six minutes. The second one is in the van, and the van is in traffic.", "Anything that is in the story exists three times. Anything that is only in the room exists once.", [
                .init("Glue it, and ask for the shot where he only holds it closed", "The director finds the closed hand better. You glue with a steady hand and a very fast heart.", -2, 0, 5, 10),
                .init("Take yours", "It is a watch. It is also blue.", 3, 0, 2, -10, later: "On a page for watch lovers they have already counted eleven shots."),
                .init("“We have to wait for the van.”", "You wait for fifty minutes, with everybody.", -11, -2, -7, 3),
            ]),
            work("sd.evidence", "Somebody tidied up overnight. Look at the shelf as if you were him.", seconds: 75, after: [.undone]),
            call("A big name, in the coffee break", "“Give me the gun for a moment, will you? I want to get used to it.” It is a replica. It is also your signature on the list.", "A weapon goes from your hand to theirs and back again. There is no in-between, for nobody.", [
                .init("“Gladly, on the set. We can go now, the two of us, and nobody else.”", "You show him that it is empty. He looks for himself, and thanks you. You do this every time.", -2, 0, 11, 5),
                .init("Give it to him. It is not a real one.", "He waves with it in the catering tent. Somebody screams.", 1, -5, -15, 0, later: "A photograph of it was in the paper. You cannot see in it that it is not real."),
                .init("“I cannot do that.”", "Right. He feels like a schoolboy, and somebody else will explain it to him later.", 0, 0, -2, 1),
            ]),
            call("Take twelve. The soup.", "He has eaten eleven plates of it. He is good, and he is green. There are two plates left. The director is whispering: “One more, and with a bit more appetite.”", "Real food has to survive ten takes: the actor as much as the plate. Think of his stomach before you think of the picture.", [
                .init("Swap it for lukewarm tea with noodles, and put a bucket behind the sofa", "He sees the bucket, and laughs for the first time in an hour. Take twelve has appetite.", -1, 0, 12, 9),
                .init("Give him the twelfth plate", "He eats it. Take thirteen will not be possible for some time.", 0, -3, -11, -2),
                .init("Give him an empty plate", "He spoons up nothing, and you can see it.", 2, 0, 3, -9),
            ]),
        ]),
        Shift(role: "costume", title: "There is only one of it", scene: "ring1", beats: [
            call("A cup of coffee, and a white shirt", "The coffee is on the shirt. There is only one of it. The producer said in spring that one would do. They roll in ten minutes, and you see him from the front.", "Whatever is worn in a fight, in rain or near coffee, you buy three times. Then nobody ever spills anything.", [
                .init("Jacket closed, tie wider, and a note for the script supervisor", "Eight minutes. In the story he has now closed his jacket. It suits him rather well.", -1, 0, 6, 9),
                .init("Wash it out and dry it with the hair dryer", "It is clean, and it is transparent.", -7, 0, -2, -5),
                .init("“Shoot him from the back.”", "They do. It is his most important line.", 2, 0, -4, -10, later: "“Why do we never see his face there?” asked the first review."),
            ]),
            work("co.separate", "The jacket went back to the wrong rail. He is disappearing into the wall again.", seconds: 75, after: [.undone]),
            call("Ines, in front of the mirror", "“I hate it.” It is right for the part: too tight at the shoulders, a colour that she would never wear. She has to live in it for thirty days.", "She has to be able to move and breathe in it. Whether she likes it is another question, and an interesting one.", [
                .init("“What would Hildy say about it?”", "A long look into the mirror. “She would hate it as well. She would wear it all the same.” She pulls at the sleeve. The gesture stays.", -2, 0, 9, 12),
                .init("Let her choose something of her own", "She looks wonderful. Hildy has disappeared.", 1, -3, 5, -12),
                .init("“The director has approved it.”", "He has. For thirty days she wears it as a punishment.", 3, 0, -11, -3),
            ]),
            call("The zip", "It has burst. He has put on six kilos since the fitting, and he is standing in front of you, ashamed, in his socks. Three people are waiting at the door.", "You know more about people’s bodies than anybody on the set. It stays in the wardrobe.", [
                .init("Send everybody out. “These zips are rubbish. Arms up.”", "A gusset at the back, eleven stitches. Nobody has seen anything, and he will never forget it.", -3, 0, 15, 6),
                .init("“Did you not do your exercises?”", "He laughs. He does not eat for two days, and on the third one he faints.", 0, -4, -17, -5),
                .init("Order the bigger size", "It comes tomorrow. Today he plays the scene behind a chair.", -2, -5, 1, -6),
            ]),
        ]),
        Shift(role: "makeup", title: "The first face of the day", scene: "rooftop1", beats: [
            call("Her cheek, 5:40", "Red spots, and they are coming up as you watch. It was the new foundation. She has a close-up at nine. “Can you cover it?”", "You are working on a person, and then on a face. In that order.", [
                .init("Everything off, cold compress, medic, and a call to the 1st AD", "They turn the day round: her back first, her face after lunch. At two it is almost gone.", -4, 0, 13, 7),
                .init("Cover it. You are good at that.", "At nine it looks perfect. At ten it does not.", 2, -6, -14, -4, later: "She could not work for a week. She still sends you the name of every cream that she tolerates."),
                .init("Try another foundation on top", "Now you know that it was not the foundation.", -5, 0, -10, -3),
            ]),
            work("mu.shine", "It is hot under the lamps. Make him calm, not dead.", seconds: 60, after: [.undone]),
            call("The clock", "The old-age mask takes ninety minutes. You have forty. The 1st AD: “Can you do it faster?”", "Ask what is in the picture. Then do that part properly, and leave out the rest completely.", [
                .init("“What do they see? Only the left side?”", "Only the left side, and his hands. You do both as if you had all day.", 2, 0, 6, 11),
                .init("Everything, in forty minutes", "He looks like a man with glue on his face.", 3, 0, -3, -12),
                .init("“Ninety minutes are ninety minutes.”", "It becomes a wonderful old man. Forty people are now also quite old.", -11, -3, -7, 8),
            ]),
            call("The mirror, very quietly", "He has not said anything for ten minutes. Then: “I do not think I can do this today.” You are the first person who has touched his face this morning. Outside they are calling for him.", "The chair is where people put things down. What is said here belongs to them.", [
                .init("“Do you want to tell somebody, or shall I only get us ten minutes?”", "“Ten minutes.” You close the door and say that the glue is drying. Then he goes out by himself.", -3, 0, 15, 8),
                .init("Tell the director what he said", "Everybody is very kind to him. They all know now.", 1, 0, -14, -4, later: "He has asked for somebody else to do his make-up."),
                .init("“You will be great!”", "He smiles. The mirror sees it, and so do you.", 3, 0, -8, -5),
            ]),
        ]),
        Shift(role: "vfx", title: "We will fix it in post", scene: "enlist1", beats: [
            call("A green wall, full of creases", "Creases, a shadow across the middle, and a green floor that shines up at his chin. “Keep rolling,” says somebody. “They will fix it in post.” You are post.", "Ten minutes here are three weeks there. Nobody but you can do that sum, so do it out loud.", [
                .init("“Ten minutes: two clamps, one step forward, black cloth on the floor. Saves me three weeks.”", "The gaffer already has the clamps in his hand. Nobody had ever told him in minutes.", -3, 8, 7, 10),
                .init("Say nothing, and note the shot numbers", "Forty-one numbers. You will get to know every one of them.", 4, -11, -4, -6, later: "In week two one of your people quit. It was shot thirty-eight, the one with the hair."),
                .init("“You cannot shoot like that!”", "They can, and they do. You are now the one who shouted.", -3, -4, -10, 0),
            ]),
            work("vx.key", "They changed the lamps on the wall. Get the actor out in one piece.", seconds: 90, after: [.undone]),
            call("An e-mail with 40 attachments", "“Tiny things! Forty more shots. Same delivery date, yes?” Your people have already been sleeping here.", "Yes is not a service. Tell them what it costs, and let them choose what they want more.", [
                .init("“Forty more, or the storm looks real. Tell me by five.”", "At half past four they write: the storm. And eleven of the forty.", 1, 3, 8, 10),
                .init("“Of course!”", "Everybody is very tired. There is a cup in shot nineteen, and nobody has seen it.", -8, -4, -14, -7, later: "The cup in shot nineteen has a page of its own."),
                .init("“No.”", "It is right. Only now nobody knows what they could have left out.", 2, 0, 3, -4),
            ]),
            call("The producer, pointing at a face", "“Can you make her ten years younger? Just a little, here and here. She does not have to know.”", "It is her face. Whether it can be done is not the first question.", [
                .init("“If she wants it. Ask her, and I will do it with her.”", "She comes, looks at it, and says: “Leave the lines. I worked for those.”", -1, 0, 9, 9),
                .init("Do it. It is only a few pixels.", "It is very good work. Something has gone from her eyes, and nobody can say what.", 0, 0, -9, -8, later: "She saw it at the premiere. She left through the side door."),
                .init("“I do not do that.”", "You keep a clean conscience. He finds somebody else by Friday.", 1, 0, 0, -3),
            ]),
        ]),
    ]
}
