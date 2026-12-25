import Wording

/// What happens round a film while the player makes it. Every job they finish makes the telephone ring once.
public extension FilmProject {
    /// The first call that nobody has answered yet.
    var ringing: Job? { Job.allCases.first { done.contains($0) && answers?[$0.rawValue] == nil } }

    /// Writes down what the player decided. A film that has been shown cannot be changed by a telephone any more.
    @discardableResult
    mutating func answer(_ job: Job, with choice: Int) -> Effect {
        guard answers?[job.rawValue] == nil, job.call.choices.indices.contains(choice) else { return Effect() }
        answers = (answers ?? [:]).merging([job.rawValue: choice]) { $1 }
        return job.call.choices[choice].effect
    }

    /// Where the production stands after every decision so far.
    var ledger: DayBook { DayBook(total: decisions.reduce(Effect()) { $0 + $1.effect }) }

    /// The choices made so far, in the order of the jobs.
    var decisions: [Dilemma.Choice] { Job.allCases.compactMap { job in answers?[job.rawValue].flatMap { job.call.choices.indices.contains($0) ? job.call.choices[$0] : nil } } }
}

public extension FilmProject.Job {
    /// Who calls when this job is done, and what they want.
    var call: Dilemma {
        switch self {
        case .casting:
            Dilemma(who: "An agent on the phone", text: "“Congratulations on your cast. My client would like to be in it too. She is a very big name, and she is free on exactly these days.”", wisdom: "A name opens doors. It also comes through them with an entourage. Cast the person the part needs, and let the name be a gift, not a plan.", choices: [
                .init("“Thank you. The parts are cast.”", "A pause, and then respect. Your two actors heard about it within the hour, and they work like people who were chosen.", 3, 0, 9, 5),
                .init("Give her the lead", "The papers are full of it. The actor who had the part reads it there.", -4, 4, -12, -4, later: "The name was on the poster. The performance everybody talked about had been cut from it."),
                .init("Write a small part for her", "One line in a doorway. She is charming, and it takes half a day to light her.", -9, -6, 2, 1),
            ])
        case .design:
            Dilemma(who: "The prop master, out of breath", text: "“The owner wants the furniture back. Today. He has sold it. We still have half the scenes to shoot in it.”", wisdom: "Whatever stands in a picture belongs to the story until the last shot is done. Buy it, borrow it in writing, or photograph every inch of it first.", choices: [
                .init("Call the buyer, and rent it from him for a week", "The buyer has never been asked anything so interesting. He brings it back himself, and wants to watch.", -3, -4, 5, 8, later: "The buyer lent you his house for the next one."),
                .init("Let it go, and dress the set with something close", "Close is a big word. The lamp is on the other side now, and the script supervisor has stopped speaking.", 4, 3, -4, -10, later: "Somebody made a list of everything that jumps between the shots. It has eleven thousand views."),
                .init("Buy it, whatever he asks", "He asks for a lot. He has seen your face.", 2, -13, 2, 7),
            ])
        case .direction:
            Dilemma(who: "Your lead actor, at the door", text: "“I do not understand why I stay in the room. I can do it. But I do not understand it.”", wisdom: "An actor who does not understand is telling you where the scene is thin. Never answer with a theory. Answer with something to do.", choices: [
                .init("“What would you lose if you left?”", "It is quiet for a while. Then they say something that is better than the scene, and from then on they play that.", -3, 0, 9, 9),
                .init("Explain what the scene means", "It takes twenty minutes, and all of it is true. They nod. They will play the explanation.", -7, 0, 0, -5),
                .init("“Because it says so in the script.”", "That it does. They stay in the room, like somebody who is waiting for a bus.", 4, 0, -9, -7),
            ])
        case .lighting:
            Dilemma(who: "The gaffer, at the fuse box", text: "“Everything we have is on one circuit. If somebody makes tea, we sit in the dark. There is a generator, but it is loud and it costs.”", wisdom: "Count the watts before you count the shots. The cheapest light is the one that you do not switch on.", choices: [
                .init("Turn off everything that does not make the picture better", "Four lamps go off, one after the other. After the third one, somebody says “oh”. It looks better.", -3, 5, 5, 9),
                .init("Get the generator, and put it round the corner", "Now there is power for a stadium. In the quiet scenes there is a lorry that never drives past.", -4, -8, 1, 1, later: "Three lines had to be recorded again, because of a generator round the corner."),
                .init("Nobody makes tea", "It is a law that thirty people cannot keep. It goes dark in the best take.", 2, 0, -8, -6),
            ])
        case .camera:
            Dilemma(who: "The assistant, very pale", text: "“The card from this morning. I put it in the reader, and it is empty. I think I put it in the camera first.”", wisdom: "Nobody hides a mistake twice where the first one was not punished. Stop, touch nothing, and let the people who can rescue it work.", choices: [
                .init("“Thank you for saying it. Nobody touches the card.”", "It goes to a man who does nothing else in his life. By evening he has all of it back, except four seconds.", -4, -4, 10, 6, later: "The assistant checks every card three times now, and so does everybody she has taught."),
                .init("Shoot it again, quickly, before the light goes", "You get something like the morning. The actors remember that it was better.", -9, -3, -2, -3),
                .init("Send the assistant home", "Now somebody does the job who has never done it, and nobody will ever tell you anything again.", 0, 0, -14, -5),
            ])
        case .editing:
            Dilemma(who: "The producer, on the phone", text: "“I saw your cut. The last scene is slow. I would end on the kiss.” There is no kiss. The producer has watched it at home, with the telephone in one hand.", wisdom: "A note is right about where it hurts, and nearly always wrong about the medicine. Look one scene earlier.", choices: [
                .init("Watch it together, and look at the face, not at the screen", "The producer gets restless a minute before the last scene. You take out that minute, and now the end is not slow any more.", -5, 0, 6, 11),
                .init("Cut the last scene", "Now it ends quickly. It also ends without an ending.", 4, 2, 3, -13, later: "People stayed in their seats because they thought that something was still to come."),
                .init("“Watch it again without the telephone.”", "It is good advice. It was not good advice for you.", 2, -7, -8, 3),
            ])
        case .sound:
            Dilemma(who: "The sound designer, with headphones on", text: "“There is something under the best line of the film. Listen. It is a fridge. Somebody forgot to switch it off.”", wisdom: "Clean sound begins with somebody who switches off the fridge, and puts the car keys in it so that nobody drives home before it is on again.", choices: [
                .init("Bring the actor in, and record the line again", "It takes nine tries until the breath is right. After that, nobody will ever know.", -5, -4, 2, 8),
                .init("Filter it out until the hum has gone", "The hum has gone. So has something in the voice, and it sounds as if it came out of a telephone.", -2, 0, 1, -6),
                .init("Give the room a fridge", "You lay a soft hum under the whole scene, and let it stop on the last word. Now it is no mistake. It is an idea.", 2, 2, 4, 10, later: "A film student wrote twelve pages about the silence after the fridge."),
            ])
        case .music:
            Dilemma(who: "The director of a festival, on the phone", text: "“We want your film. But the song in the café scene: do you have the rights? You do not have the rights, do you?”", wisdom: "Music that is playing somewhere in the background costs exactly as much as music that is not. Ask before you fall in love with it.", choices: [
                .init("Have the composer write a song for the radio in the café", "It sounds like something your parents danced to. It belongs to you, down to the last note.", -5, -3, 7, 9, later: "Everybody asks where they can buy the song from the café."),
                .init("Pay for the song", "Eleven seconds of it cost more than the camera did.", 2, -15, 0, 5),
                .init("Send it as it is, and hope", "It is a good song. The person who owns it goes to festivals too.", 5, -4, -3, -8, later: "The second screening was cancelled an hour before it began."),
            ])
        case .colour:
            Dilemma(who: "The producer, with a tablet", text: "“On my kitchen screen it is too dark. Can we make everything a bit brighter? And the greens a bit greener?”", wisdom: "Everybody sees another picture. Agree on one screen in one dark room, and judge nothing anywhere else.", choices: [
                .init("Look at it together, on the good screen, in the dark", "After two minutes the kitchen is forgotten. One scene really is too dark, and you fix that one.", -3, 0, 6, 9),
                .init("Brighten the whole film", "Now it looks right in the kitchen. The night scenes look like an afternoon with the curtains drawn.", 2, 2, 1, -12, later: "In the cinema, somebody whispered: “Why are they carrying torches?”"),
                .init("Make a second version for small screens", "It is honest work, and it doubles all of it.", -9, -5, 0, 6),
            ])
        case .release:
            Dilemma(who: "The people who made the trailer", text: "“We tested it. If we show the ending, twice as many people click. Shall we show the ending?”", wisdom: "A trailer makes a promise, and the film has to keep it. Whoever knows the end already has seen the film.", choices: [
                .init("“Show the question. Never the answer.”", "Fewer people click. But they talk about it, because they want to know.", -2, 1, 5, 11),
                .init("Show the ending. They click.", "They do. Then they feel that they have seen it, and they are right.", 3, 7, -4, -13, later: "The trailer has more viewers than the film. A lot more."),
                .init("Show another ending, one that is not in the film", "It is brilliant for a week. Then people feel cheated, because they were.", -5, 3, -5, -7, later: "One review consisted of a single word: “Liars.”"),
            ])
        }
    }
}
