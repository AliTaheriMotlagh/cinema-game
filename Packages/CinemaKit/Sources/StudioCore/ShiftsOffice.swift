/// Days of the people who make a film possible before anybody shouts action.
extension Shift {
    static let office: [Shift] = [
        Shift(role: "story", title: "They love it, but", scene: "murder1", beats: [
            call("The producer, delighted", "“We love your poisoned man. One small thing: could they find a cure, and could he marry his secretary?”", "Find out what a note is afraid of. Then you can fix the fear and keep the story.", [
                .init("“What worries you about his dying?”", "“That nobody will care about a man who is as good as dead.” Now you know what you have to solve, and it is not his death.", -2, 0, 5, 9),
                .init("“Of course. A cure.”", "Everybody is happy until Thursday, when nobody can remember what the film was about.", 3, 4, -2, -14, later: "The new draft is about two attractive people and a hospital. There are eleven of those this year."),
                .init("“Then find another writer.”", "The room goes quiet. The idea is still yours, and so is the rent.", -4, -8, -8, 4),
            ]),
            call("Your phone, 7 in the morning", "Another film is announced: a poisoned man, a few days left. They start shooting in May.", "Nobody owns a situation. What you own is how you look at it.", [
                .init("Read what they announced, and write down what only yours has", "They have a hunt. You have a man who wakes up when it is too late. Those are two films.", -3, 0, 3, 8, later: "The other film came out first. Yours was the one people wrote to each other about."),
                .init("Give it up. They were faster.", "Two years go into a drawer because of nine lines in a newspaper.", 2, -6, -6, -8),
                .init("Change everything, quickly", "By evening he is a lighthouse keeper with a cough. It has become nobody’s story.", -8, -2, -2, -8),
            ]),
            work("id.keep", "Somebody wants to change everything. Know what it dies without.", seconds: 100),
            call("A woman you have never met", "“The man who has only a few days left. That is my father, is it not? You sat beside him at the wedding.” It is. You did.", "A true story has people in it who will still be there after the premiere. Ask them early, while no is still a possible answer.", [
                .init("“Yes. May I tell you what I made of it, before anybody films it?”", "She listens for an hour. Two things have to go, and she gives you a better one.", -5, 0, 5, 9, later: "At the premiere she sat in the front row, and she had brought him."),
                .init("“It is only inspired by him.”", "That is what everybody says. She hangs up politely.", 2, -8, -4, -2, later: "A letter from her lawyer arrived in the week of the premiere."),
                .init("Change the name and the city, and hope", "Everyone who was at that wedding will know him by the second scene.", 1, -5, -5, -3),
            ]),
        ]),
        Shift(role: "writer", title: "New pages by morning", scene: "enlist1", beats: [
            call("The 1st AD, at nine in the evening", "“We lost the bridge. Tomorrow’s train crash has to happen somewhere else. We have an office, two actors, and no train.”", "What you cannot show, somebody has to come back from. It is often the better scene.", [
                .init("He comes into the office, black with soot, and asks for a glass of water", "One hand that shakes, one glass, two faces. It costs nothing, and it is worse than any crash.", 5, 9, 4, 8, later: "The critics mentioned the crash that is never shown. Nobody mentioned the budget."),
                .init("He describes the crash for a page and a half", "It is all there, and nobody can see it. The actor asks what he is doing while he talks.", 3, 6, -3, -7),
                .init("“Then we do not shoot tomorrow.”", "Forty people get a free day, and somebody has to pay for it.", -12, -10, -5, 0),
            ]),
            work("wr.subtext", "The actors have the new pages. Take out everything that says what it means.", seconds: 120),
            call("The lead actor, with your script and a pencil", "“She needs a speech here. She would explain why she left. I have written something.”", "An actor who asks for words is asking for something to play. Give them the something.", [
                .init("“What does she want from him while she explains?”", "A long think. “That he stops asking.” Then she crosses out her own speech.", -2, 0, 8, 8),
                .init("Take the speech. It keeps the peace.", "It is peaceful. It is also four minutes long, and the film stops for it.", -6, -3, 4, -11, later: "The editor took the speech out in the second week. She has not called since."),
                .init("“The words stay as they are.”", "They stay. So does the look that she gives you.", 2, 0, -10, 1),
            ]),
            call("The table read. Page 84.", "The twist. Eleven people read it aloud, and nobody looks up. One turns the page too early.", "The room never lies. Its explanations do. Go back to where they stopped leaning forward.", [
                .init("Ask where they first guessed it", "“Page 31. The bit with the letter.” So the trouble is on page 31, not here.", -3, 0, 4, 11),
                .init("Make the twist bigger", "Now nobody guesses it, because nobody could. They do not believe it either.", -5, -2, -2, -9),
                .init("They were tired. It will work on screen.", "It will be the same page, only forty metres wide.", 3, 0, -3, -9, later: "In the first screening, a whole row looked at its watch in minute 84."),
            ]),
        ]),
        Shift(role: "producer", title: "Eight days before the first day", scene: "ring1", beats: [
            call("Your biggest investor", "“I am out. Nothing personal.” That is a fifth of the film, and the trucks are booked.", "A smaller film that knows it is small beats a big one with holes. Tell your partners before they hear it.", [
                .init("Call the director tonight, and cut together", "It hurts until two in the morning. Then there is a film that costs four fifths, and it is the same film.", -4, 8, 6, 6, later: "The street scene you gave up is the one nobody missed."),
                .init("Say nothing, and look for money while you shoot", "You learn to smile in corridors. In week two the camera hire asks for its deposit.", 4, -13, -9, -3, later: "The crew found out from the caterer that nobody had paid the caterer."),
                .init("A drinks company pays, and gets three close-ups", "The money is there on Monday. So is a person who wants the bottle turned a little to the left.", 2, 10, -3, -11),
            ]),
            work("pr.budget", "The new numbers. Every department has already spent this money in its head.", seconds: 150),
            call("The 1st AD, hour eleven", "“Two shots left. An hour, maybe two. Most of them have forty minutes to drive home.”", "Tired people at the wheel are the most dangerous thing on any film. No shot is worth that road.", [
                .init("Wrap now. The two shots go to Thursday.", "Nobody cheers, they are too tired. But they look at you, and tomorrow they are there on time.", -8, -4, 13, 1),
                .init("Go on, and pay them overtime", "You get both shots. The second one has a yawn in it.", 4, -9, -8, 3, later: "One of the vans went into a ditch at one in the morning. Nobody was hurt. This time."),
                .init("Go on with the ones who live nearby", "Six people do the work of thirty. It takes three hours.", -5, -3, -6, -2),
            ]),
            call("The director, on the way to the car", "“Give me two more days for the ending. You have the money. I know you have it.” You do. It is the reserve.", "A reserve is for what nobody could know. The question is whether this is a wish or a hole.", [
                .init("“Show me what is missing without them.”", "She draws it on a napkin. One day is a hole, and the other one is a wish. She gets one day.", -4, -3, 6, 9),
                .init("Give both. It is a good ending.", "It is. It rains on the second day, and there is nothing left to wait with.", -8, -11, 6, 5),
                .init("“There is no money.”", "You both know that it is not true. From now on she counts what you tell her.", 5, 6, -12, -5),
            ]),
        ]),
        Shift(role: "locations", title: "The neighbour with the lawnmower", scene: "suitor1", beats: [
            call("Through the window, during a take", "A lawnmower. It started exactly when you shouted quiet. It is his garden, and he is looking at you.", "Nobody owes you silence. People give it to somebody who knocked on their door before the trucks came.", [
                .init("Go over, say your name, and ask when it would suit him", "He wants to mow until eleven. He also wants to see a camera. At ten he is sitting beside the sound mixer, quiet as a church.", -4, 2, 7, 6, later: "He watched the trucks for you all night. Somebody had been at the cable van."),
                .init("Give him two hundred to stop", "He stops. By noon three more neighbours have discovered their gardens.", 4, -10, 0, 1),
                .init("“We have a permit.”", "You do. It says nothing about lawnmowers. He has another half tank.", -9, 0, -6, -3),
            ]),
            call("The clock, 21:52", "The permit for the street ends at ten. The director: “One more. Ten minutes. Nobody will come.”", "You will want this street, this city and these officials again. So will the film after yours.", [
                .init("Call the night desk, and ask for thirty minutes", "They know your voice. “Until half past, and the generator stops now.” You shoot it with the street lamps.", -2, 1, 5, 7),
                .init("Roll. Nobody will come.", "Somebody comes, at three minutes past, with a notebook.", 2, -10, -3, 3, later: "The city has stopped answering your e-mails."),
                .init("Pull the plug at ten sharp", "You are right, and the scene has no ending.", 2, 0, -4, -7),
            ]),
            work("lo.golden", "The street is yours for one evening. Tell them the minute.", seconds: 60, after: [.undone]),
            call("On your knees, with a torch", "A light stand has scratched the oak floor. Forty centimetres, and deep. The owner comes back on Sunday. Nobody else has seen it.", "The place has to be better when you leave than when you came. That is the only reason why people open their doors to films.", [
                .init("Ring the owner now, and send a picture", "Silence. Then: “Thank you for telling me. My uncle does floors.” It costs less than you feared.", -1, -4, 7, 4, later: "She lent you the flat again when a reel came back scratched."),
                .init("Move the rug a little", "The rug has never been so well placed.", 3, 3, -8, 0, later: "She found it on Monday. The deposit is gone, and so is every flat in that building."),
                .init("Find out who did it first", "It was somebody. Everybody has a theory, and nobody has a floor.", -6, 0, -8, 0),
            ]),
        ]),
        Shift(role: "ad", title: "Ninety minutes behind", scene: "cemetery1", beats: [
            call("Your watch, 11:40", "Ninety minutes behind, and lunch is at one. Four shots are left in this scene, and the next scene has a child in it who must be home by three.", "The day has things that can move and things that cannot. Do the ones that cannot first.", [
                .init("Take the child now. This scene waits, lit as it is.", "The lamps stay, the door closes, and the child is brilliant because nobody has kept her waiting.", 9, 3, 5, 6),
                .init("Finish here, but faster", "You take four worse shots. At ten to three a girl puts on her coat and goes home.", -8, -8, -5, -6, later: "The child came back on another day, with two teeth fewer."),
                .init("Cut lunch to fifteen minutes", "You win half an hour. It is the most expensive half hour of the week.", 4, -3, -14, -1),
            ]),
            work("ad.day", "Everything has moved. Make the two days work again.", seconds: 180),
            call("The key grip, looking at the sky", "Thunder. You counted nine seconds. The crane is up, twelve metres of steel, and the director has just found the shot.", "Under thirty seconds, everybody goes in. You do not discuss it, and you never apologise for it.", [
                .init("“Crane down. Everybody inside. Now.”", "He swears for a minute. In minute two it hits the field behind the trucks, and he is quiet for the rest of the day.", -6, -2, 15, 2),
                .init("One take, quickly", "It works. Everybody knows that it only worked, and that you were ready to find out.", 4, 0, -16, 5, later: "The grips want to talk to you tomorrow, before call time. All of them."),
                .init("Ask the director what he wants to do", "He wants the shot. He always wants the shot. It was never his question.", -3, 0, -10, 0),
            ]),
            call("The second assistant, whispering", "“The lead is not coming out of the trailer. He says ten minutes. He said that half an hour ago.”", "Almost nobody is difficult for no reason. Find the reason, alone, and with the door closed.", [
                .init("Knock, sit down, and ask how he is", "Bad news from home, this morning. He does not want to stop. He wants ten minutes in which nobody needs him.", -4, 0, 9, 7),
                .init("Send the producer", "Now it is a matter of contracts. He comes out, and he does exactly what the contract says.", 3, -2, -7, -7),
                .init("Shoot the reverse without him", "Clever, and it saves the hour. She plays the whole scene to a tennis ball.", 6, 2, -2, -5),
            ]),
        ]),
        Shift(role: "casting", title: "The nephew", scene: "lesson1", beats: [
            call("The producer, not quite looking at you", "“My sister’s boy would be a wonderful Johnny. Just let him read. No pressure at all.”", "Let everybody read, by the same rules, in front of the same camera. Then the tape says no, and you do not have to.", [
                .init("“Gladly. Tuesday at ten, the same pages as everybody.”", "He is nice, and he cannot do it. On Wednesday the producer watches the tape and says it before you can.", -3, 0, 5, 7),
                .init("“The part is gone.”", "It is not, and he knows. You will need that signature next week.", 3, -4, -7, 2),
                .init("Give the boy a smaller part", "He has two lines, and he has invited his friends to the set.", 2, 4, -3, -7, later: "His two lines are in the trailer. People have made a song of them."),
            ]),
            call("The door, number fourteen", "She is right for it. You saw it when she walked in. Then the red light goes on, and she forgets everything: words, hands, her name.", "You are not testing nerves. You are looking for the person who will be there on day nineteen.", [
                .init("Turn off the light, and talk about the bus here", "She tells you about the bus. In the middle of it you say the first line, and she answers as Barbra.", -5, 0, 8, 12, later: "She thanked you from the stage, two years later. The bus was in the speech."),
                .init("“Thank you, we will let you know.”", "The next one remembers all the words.", 5, 0, -5, -9),
                .init("“Again, from the top, and relax.”", "Nobody in history has relaxed because of that.", -3, 0, -5, -5),
            ]),
            work("ca.read", "Three people for every part. One of them already is that person.", seconds: 120),
            call("An agent. A big one.", "“She will do your film. Double the fee, and her name above the title. You have until six.” Her face sells tickets. Your second choice is better.", "A name brings an audience to the door. Only the part keeps them in the seats. Know which of the two this film is short of.", [
                .init("Call the director and the producer, both, before six", "Three people, one honest hour. You take the better one, and spend the difference on two more days of shooting.", -2, 7, 5, 10),
                .init("Sign. One does not get such a chance twice.", "The money for the last week of shooting now wears sunglasses.", 2, -12, -3, 1),
                .init("Let the six o’clock pass", "At ten past she is somebody else’s. At half past, everybody asks why nobody told them.", 1, 3, -9, 2),
            ]),
        ]),
        Shift(role: "marketing", title: "One picture for everybody", scene: "uniform1", beats: [
            call("The distributor, on a screen", "“The shot where the bridge burns. That is the trailer.” It is the best shot you have. It is also the end of the film.", "A trailer sells the question. Whoever buys the answer stays at home.", [
                .init("Cut to black as he strikes the match", "Nobody breathes. In the comments, four thousand people ask what he did.", -3, 2, 3, 13),
                .init("Give it to them. It is only one second.", "Within an hour somebody has made a picture of that second, with a circle round it.", 4, 6, -5, -12, later: "“Good film, but I had seen the ending,” wrote nine out of ten."),
                .init("“I will not cut a trailer from it at all.”", "Principled. The cinema shows somebody else’s trailer in that minute.", 0, -8, -5, 2),
            ]),
            work("mk.trailer", "Sixty seconds. Leave out the one thing everybody will ask you about.", seconds: 120),
            call("A journalist, an hour before the paper closes", "“I have an early review here. It is not kind: slow, dark, too long. Would you like to say something?”", "One bad review is weather. An offended film-maker is a story.", [
                .init("“He is right that it is slow. That is what it is about.”", "The paper prints it under the review. It is the best sentence on the page.", 1, 3, 4, 9),
                .init("“He did not understand the film.”", "Now that is the headline.", 0, -5, -3, -10),
                .init("“No comment.”", "It is true, and useful to nobody.", 3, 0, 0, -2),
            ]),
            call("The poster, on the wall, in two versions", "One shows a man, a lamp and a lot of darkness. The other one shows an explosion. There is no explosion in your film.", "You can fill a cinema once with a lie. By Monday they have told everybody.", [
                .init("The man and the lamp", "Fewer people stop in front of it. The ones who do have already bought a ticket.", -2, 0, 6, 9, later: "Second week: more tickets than in the first. That almost never happens."),
                .init("The explosion", "Friday is full. On Saturday people come out and ask for the explosion.", 3, 9, -6, -14),
                .init("Both, for different cities", "In one city they are pleased, and in the other one they are not. They all have telephones.", -4, -4, -2, -4),
            ]),
        ]),
    ]
}
