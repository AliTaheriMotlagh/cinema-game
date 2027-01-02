import Wording

/// Something that was really decided while a famous film was made. The player stands in the place of whoever had to decide, takes a way, and then
/// reads what they did and what came of it. Nobody knows what would have come of the other ways, so what is said of those is a guess, and says so.
public struct Crossroad: Identifiable, Hashable, Sendable {
    public struct Way: Hashable, Sendable {
        /// What is known about this way.
        public enum Kind: Hashable, Sendable {
            /// They took it.
            case taken
            /// They tried this one as well, before the other.
            case tried
            /// Nobody took it.
            case guess
        }

        public let title: String
        public let then: String
        public let kind: Kind
    }

    public let id: String
    public let film: Classic
    /// In whose place somebody stands, and when.
    public let you: String
    public let text: String
    /// Every way that there was. The first one is the one that they took.
    public let ways: [Way]
    /// What somebody who makes films takes home from it.
    public let lesson: String
    /// Where it was read.
    public let source: String

    init(_ id: String, _ you: String, _ text: String, _ ways: [Way], lesson: String, source: String) {
        guard let film = Classic.named(String(id.prefix { $0 != "." })) else { preconditionFailure(id) }
        (self.id, self.film, self.you, self.text, self.ways, self.lesson, self.source) = (id, film, you, text, ways, lesson, source)
    }

    /// The way that they took.
    public var theirs: Way { ways[0] }
    /// The order in which the ways are offered. It stays the same for the same question, and theirs is not always the first.
    public var order: [Int] {
        let first = id.unicodeScalars.reduce(0) { ($0 &* 7 &+ Int($1.value)) & 0xFFFF } % ways.count
        return ways.indices.map { ($0 + first) % ways.count }
    }

    public static func of(_ film: String) -> [Crossroad] { all.filter { $0.film.id == film } }
    /// The films that have such decisions, in the order of their years.
    public static let films: [Classic] = all.reduce(into: [Classic]()) { if !$0.contains($1.film) { $0.append($1.film) } }.sorted { $0.year < $1.year }
}

public extension Progress {
    private static func record(_ crossroad: Crossroad) -> String { "crossroad.\(crossroad.id)" }

    func hasDecided(_ crossroad: Crossroad) -> Bool { records[Self.record(crossroad)] != nil }
    mutating func decide(_ crossroad: Crossroad, way: Int) { record(Self.record(crossroad), score: way == 0 ? 100 : 50) }
    /// How many of them somebody has decided, of all that there are or of those of one film.
    func decided(in film: Classic? = nil) -> Int { Crossroad.all.count { (film == nil || $0.film == film) && hasDecided($0) } }
    /// The film to go on with: the first one with a decision that is still open. When all of them are made it begins again.
    var nextCrossroads: Classic { Crossroad.films.first { decided(in: $0) < Crossroad.of($0.id).count } ?? Crossroad.films[0] }
}

private func took(_ title: String, _ then: String) -> Crossroad.Way { .init(title: title, then: then, kind: .taken) }
private func tried(_ title: String, _ then: String) -> Crossroad.Way { .init(title: title, then: then, kind: .tried) }
private func perhaps(_ title: String, _ then: String) -> Crossroad.Way { .init(title: title, then: then, kind: .guess) }

public extension Crossroad {
    static let all: [Crossroad] = silents + talkies

    private static let silents: [Crossroad] = [
        // MARK: Safety Last!

        Crossroad(
            "safetylast.climb", "You are Harold Lloyd, 1923.",
            "In your new film you climb up the front of a high building, floor after floor. Everybody in the cinema has to believe it, and you would like to go home in the evening. How do you do it?",
            [
                took("Build a piece of the wall on the roofs of real buildings", "That is how they did it. The wall stood on the roofs of three buildings, one after the other. The camera looked down past it, and there was the real street. About four and a half metres below him was a platform that the picture did not show. In the wide shots a real climber went up, Bill Strother."),
                perhaps("Climb up the real wall", "It would have looked just as real, once. One wrong step, and there is no film and no Harold Lloyd. He had already lost a thumb and a finger in an accident, and climbed with a glove that hid it."),
                perhaps("Do it low down in the studio", "Safe, and one would have seen it. What turns your stomach is the real street, small and far below, with cars that nobody has told what to do."),
            ],
            lesson: "People believe what they see in one and the same picture: the man and the street. So the danger belongs into the picture, and the safety just outside of it.",
            source: "https://silentfilm.org/safety-last"
        ),
        Crossroad(
            "safetylast.leg", "You are Harold Lloyd, 1923.",
            "A man who climbs up houses for a living has given you the idea for your film. Now he is to play your friend in it. Just before you begin, he breaks his leg.",
            [
                took("He plays, and the part limps as well", "In the film his friend is called Limpy Bill, and it is said that the leg is the reason. He also climbed for Lloyd in some of the shots."),
                perhaps("Wait until he can walk again", "Weeks in which a whole crew is paid and does nothing. Many a film has died of waiting, and hardly one of a limp."),
                perhaps("Take somebody else", "Somebody else might have been the better actor. But the friend in the film is a man who walks up walls, and you know only one of those."),
            ],
            lesson: "What goes wrong before a film has one good side: nobody could have made it up. Ask first whether the film can use it.",
            source: "https://catalog.afi.com/Film/11841-SAFETY-LAST!"
        ),

        // MARK: Girl Shy

        Crossroad(
            "girlshy.kind", "You are Harold Lloyd, 1924.",
            "You have left your producer, and for the first time it is your own money. Everybody knows you as the man who hangs from a clock. What do you make?",
            [
                took("A story about somebody, and the wild race only at the end", "He called it a character story, and not a film of gags. For a long time he is only a shy young man who stutters. Then he has to stop a wedding, with everything that has wheels. It cost about 400,000 dollars and took in nearly four times as much."),
                perhaps("Another building, and a higher one", "People would have come. But whoever hangs from a clock once is a surprise, and whoever does it again has a job."),
                perhaps("One chase, from the first minute to the last", "The first ten minutes are wonderful. After that everybody runs, and nobody knows any more what for."),
            ],
            lesson: "We only run along with somebody whom we have come to know. The hour before the race is what makes it fast.",
            source: "https://en.wikipedia.org/wiki/Girl_Shy"
        ),

        // MARK: The Phantom of the Opera

        Crossroad(
            "phantom.face", "You sell the films of a large studio, 1925.",
            "Lon Chaney has made himself a face that looks like a skull. He did it alone, with cotton, fish skin and glue. Nobody outside has seen it. Now the posters have to be printed.",
            [
                took("Nobody gets to see the face before the film", "The studio kept it a secret until the first evening. It is said that people screamed and fainted when Christine pulls off the mask."),
                perhaps("The face, as large as the poster", "Everybody would have come because of it, and everybody would have seen it already. The one moment for which this film lives would be over before it begins."),
                perhaps("Only describe it, as terribly as you can", "That is cheap, and it works. But everybody paints a picture of their own then, and some of them would have been disappointed by the real one."),
            ],
            lesson: "A surprise works once. Whoever sells a film has to know above all what they do not show.",
            source: "https://en.wikipedia.org/wiki/The_Phantom_of_the_Opera_(1925_film)"
        ),
        Crossroad(
            "phantom.ending", "You run a large studio, January 1925.",
            "The first audience has seen the film, and it was a disaster. On their cards they write: too much horror, put in some jokes. In the end Christine kisses the Phantom on his forehead, and he dies at his organ. What do you do?",
            [
                took("Another ending: he stays a devil, and the crowd hunts him", "That is the ending that everybody knows today. The crowd chases him through Paris and throws him into the river. The first ending is lost, except for a few pictures of it."),
                tried("Put in some jokes, as they ask", "They did that first. Somebody else shot new scenes, with comedians and more love. The next audience booed the film off the screen, and most of it was thrown out again."),
                perhaps("Leave it as it is", "It would have been a sadder film, and nearer to the book. Perhaps nobody would talk about it today, and perhaps everybody would."),
            ],
            lesson: "An audience always knows where something hurts. It seldom knows how to cure it. Listen to the first, and find the second yourself.",
            source: "https://theasc.com/articles/phantom-of-the-opera"
        ),

        // MARK: The General

        Crossroad(
            "general.side", "You are Buster Keaton, 1926.",
            "You have a true story: soldiers of the North steal a locomotive behind the lines of the South, and its driver runs after them. The book was written by one of the thieves. Whose film is it going to be?",
            [
                took("The one of the driver who runs after them", "Keaton did not believe that people would accept the losers of that war as the villains. So he turned the story round, and his hero is the man who wants his locomotive back."),
                perhaps("The one of the thieves, as in the book", "It would have been an adventure about brave men and a dangerous one who follows them. The man with the straight face, who runs along the track all alone, would have been the one to be afraid of."),
                perhaps("Both of them, in turn", "Then we always know more than either of them, and that is good for the tension. But a comedy likes to have one person to whom everything happens."),
            ],
            lesson: "Whose eyes we look through is the first decision of all, and it makes the good ones and the bad ones. So look at it twice: this hero drives for the side that kept slaves, and the film does not say a word about it.",
            source: "https://en.wikipedia.org/wiki/The_General_(1926_film)"
        ),
        Crossroad(
            "general.engine", "You are Buster Keaton, 1926.",
            "The real locomotive of the story still exists, and you may have it for your film. Then its owners hear that you are making a comedy about it, and take back their word.",
            [
                took("Look for the same tracks somewhere else", "They found them at the other end of the country, in the woods of Oregon. The trains that fetched the timber there ran on narrow old tracks, with locomotives from those days. About sixty people moved into one small town for a summer."),
                perhaps("Say that it is a serious film after all", "It would have gone well until the first day on which somebody laughed on the set. Then sixty people stand beside a track without a train."),
                perhaps("Build the locomotive in the studio", "One of wood and plaster does not carry a man on its roof through a forest. Nearly everything that people remember of this film would not be there."),
            ],
            lesson: "What you need is seldom the real place, but what it looks like and what one can do there. Whoever has written that down finds it somewhere else as well.",
            source: "https://www.oregonencyclopedia.org/articles/the_general_film/"
        ),
        Crossroad(
            "general.bridge", "You are Buster Keaton, 1926.",
            "A bridge burns, a train drives onto it, and both of them fall into the river. A small model costs little and can fall ten times. A real train costs a fortune and falls once.",
            [
                took("A real train, once", "Keaton bought a locomotive in order to destroy it. Six cameras stood there, because there could be no second take. The shot cost about 42,000 dollars, more than any other of the silent films, and three to four thousand people came to watch. The wreck lay in the river for nearly twenty years."),
                perhaps("A small train and a basin of water", "It would have been cheap and without danger. But water cannot be made small. Its drops always tell how large a thing is."),
                perhaps("Only the faces of those who see it", "Many a good film tells a disaster like that. But this one has promised us a train for an hour, and it has to keep its word."),
            ],
            lesson: "When a shot can only be done once, the work lies before it: trial runs, several cameras, and everybody knows where to stand. There was nobody on that train. The driver was a puppet.",
            source: "https://www.tcm.com/articles/404763/fun-facts-about-the-general"
        ),
    ]

    private static let talkies: [Crossroad] = [
        // MARK: Dracula

        Crossroad(
            "dracula.night", "You are a producer at Universal, 1930.",
            "A silent film went round the whole world: one cut other cards in, and it spoke another language. Now Dracula speaks English, and you want to sell him in Cuba, in Mexico and in Spain as well. There is little money for it. What do you do?",
            [took("Shoot it a second time, at night, on the same sets", "By day Tod Browning worked there, and by night George Melford with actors who spoke Spanish. Melford looked at what the others had shot during the day and composed his pictures accordingly. His film is nearly half an hour longer. It was forgotten, found again, and some historians like it better than the first."),
             perhaps("Put somebody else’s voice on Dracula’s lips", "Perhaps it would have been the cheapest way, and a strange one: half of this count is his voice. A little later the studios went over to it all the same, because films with a second cast did not earn enough."),
             perhaps("Take the voices out and put cards between the pictures", "Perhaps nobody would have been surprised. There was such a Dracula, silent and with cards, for the cinemas that had no loudspeakers yet. But then the wolves are gone, and so are the three words.")],
            lesson: "Two crews had the same script, the same rooms and the same marks on the floor, and they made two films. What makes a film is not what stands on the set. It is where you stand, and for how long.",
            source: "https://en.wikipedia.org/wiki/Dracula_(1931_Spanish-language_film)"
        ),

        // MARK: Frankenstein

        Crossroad(
            "frankenstein.again", "You work for Universal, 1937.",
            "You want to show Frankenstein of 1931 once more. But since 1934 no film comes out without the seal of an office, and the office wants to have things out of it: every sentence with the word God, a part of the scene with the torch, and the moment in which the girl falls into the lake. What do you do?",
            [took("Do it, and cut it out of the only negative", "The film came out again, and what had been cut away was gone for about fifty years. Then it came back piece by piece: the lake was found in an archive in Britain in the eighties, and all of what Henry screams after “It’s alive” is heard again only since 1999."),
             perhaps("Cut a copy, and leave the negative as it is", "Perhaps it would have cost a few hundred dollars more, and a shelf. Nobody would have had to search for fifty years. Today everybody does it like this, and a file is copied more quickly than a film."),
             perhaps("Leave it as it is, and do not show it", "Perhaps the film would have stayed whole, and forgotten. Instead a new audience saw it, and two years later Universal made the next one.")],
            lesson: "Whoever pays may ask for another version, and often you have to make it. But it is a version. What you have shot stays where it is, whole, and somewhere else a second time.",
            source: "https://catalog.afi.com/Film/3925-FRANKENSTEIN"
        ),
        Crossroad(
            "starisborn.again", "You are George Cukor, Hollywood, 1936.",
            "David O. Selznick asks you to direct a film about a young woman who becomes a star while her husband drinks himself out of the same business. You know this story. Four years ago you made What Price Hollywood? for him, and it was very nearly the same one. What do you do?",
            [took("Say no, and say why", "William A. Wellman made it, and it was nominated for seven Oscars. The people at RKO, who owned the older film, thought about going to court, and then they let it be. And Cukor? In 1954 he made A Star Is Born after all, with Judy Garland."),
             perhaps("Say yes, and change so much that nobody notices", "Perhaps it would have worked. But whoever has to hide something in every scene does not look at the people in it any more. And somebody always notices."),
             perhaps("Say yes, and hope that nobody goes to court", "A court costs more than a film, and until it has decided nobody can show anything. Selznick was lucky that RKO let it be. Nobody can plan for luck.")],
            lesson: "Ideas may be told again and again, and this one has been filmed four times under the same title. But ask before you begin: who made it before me, what belongs to them, and what is mine?",
            source: "https://en.wikipedia.org/wiki/A_Star_Is_Born_(1937_film)"
        ),
        Crossroad(
            "citylights.voice", "You are Charlie Chaplin, Hollywood, 1928.",
            "You write a film about a tramp and a blind girl. Meanwhile the cinemas put up loudspeakers, and everybody wants to hear people talk. Your tramp has never said a word, and the whole world understands him. What do you do?",
            [took("Not one word, but music and noises on the film", "The words stood on cards. For the music he hummed his tunes, and Arthur Johnston wrote them down: more than a hundred pieces, and the first score of his own. He gave the talking films three years. In that he was wrong, and his silent film still brought in more than four million dollars."),
             perhaps("Let them all speak, the tramp too", "Perhaps people would have come to hear him once. But he belongs to no country, and with his first sentence he would have come from somewhere. Chaplin was worried about that himself."),
             perhaps("Let the others speak, and only he is silent", "Perhaps it would have been the clever way between the two. But then he is a man who cannot speak, and no longer one who does not have to.")],
            lesson: "What is new is no order. Ask what your story gains by it and what it loses. And see to it that the answer is yours to give: Chaplin could say no, because he paid for his film himself, and a part of the company that showed it was his.",
            source: "https://en.wikipedia.org/wiki/City_Lights"
        ),
        Crossroad(
            "citylights.girl", "You are Charlie Chaplin, November 1929.",
            "You have been filming for almost a year. In the middle of a scene your leading lady asks whether she may go, because she has an appointment with her hairdresser. She is the girl on whom the whole film depends, and the two of you do not like each other. What do you do?",
            [took("Call her back, and pay her more", "Virginia Cherrill came back, asked for more money and got 75 dollars a week. Then they shot the end, and with that Chaplin was happy, and with her."),
             tried("Take somebody else for the part", "He did that first. He sent her away and tried it with Georgia Hale, and seven minutes of it still exist. But with a new girl he would have had to shoot a year of work again."),
             perhaps("Say nothing, and let her go for an hour", "Perhaps the day would have been saved. Nobody knows whether she would have asked again the next day.")],
            lesson: "What is on film already weighs more than who was right. Before you send somebody away, count the scenes in which one can see them.",
            source: "https://en.wikipedia.org/wiki/City_Lights"
        ),

        // MARK: Haji Agha

        Crossroad(
            "haji.camera", "You are Ovanes Ohanian, Tehran, June 1932.",
            "You teach acting, and with your pupils you want to make a film. Your camera is more than twenty years old, and there is no money for another one.",
            [
                took("Begin with the camera that is there", "They shot with the old Pathé, and one can see it. The film did not earn much, because of its technical weaknesses. But it is one of the very few silent films of Iran that are left, and you can walk about in it here."),
                perhaps("Wait until there is money for a better one", "Perhaps next year, perhaps never. The pupils would have found other work, and there would be nothing for us to look at today."),
                perhaps("Play it in a theatre instead", "It would have been a nice evening. But the film is about a man who sees himself on a screen for the first time, and without a screen there is no story."),
            ],
            lesson: "Nobody remembers the camera that somebody waited for. A film that exists beats a better one that does not.",
            source: "https://en.wikipedia.org/wiki/Haji_Agha,_the_Cinema_Actor"
        ),
        Crossroad(
            "haji.sound", "You are Ovanes Ohanian, Tehran, 1933.",
            "Your film is done, and it is silent. In the same months the first film in which people speak Persian comes to the cinemas: The Lor Girl. It was made in Bombay, and every seat is sold.",
            [
                took("Show the film, silent as it is", "People wanted to hear somebody speak, and the silent film did badly beside it. Ohanian left Iran afterwards and went to India. But his film is still here."),
                perhaps("Keep it back until the noise is over", "But the noise was not over. After the first film that speaks nobody goes back to reading cards. One year later it would have been one year older."),
                perhaps("Give it voices", "The other film was made in India, by a studio that knew how. It would have cost you more than your whole film."),
            ],
            lesson: "Technology does not wait until you have finished. What stays of a film is what it wanted to say, and this one asked a whole country whether the cinema is something good.",
            source: "https://en.wikipedia.org/wiki/Ovanes_Ohanian"
        ),

        // MARK: His Girl Friday

        Crossroad(
            "friday.hildy", "You are Howard Hawks, 1939.",
            "You want to show somebody how good the words of a certain play are. An editor does not want to lose his best reporter, and both of them are men. There is no second man in the room, so a woman reads the reporter.",
            [
                took("From now on the reporter is a woman", "Hawks found that it was better like that, and the authors of the play agreed. Then the man who wrote the script, Charles Lederer, had one more idea: the two of them have just been divorced. Since then every sentence about work is one about love as well."),
                perhaps("It was fun, but they stay two men", "That film existed already. It had been made in 1931, from the same play, and it was a good one."),
                perhaps("Then the editor becomes a woman", "A woman who runs a newspaper, in a film of 1940: that would have been something new. Nobody seems to have thought of it."),
            ],
            lesson: "Let the wrong person read a part aloud once. What nobody can think of at a desk one hears in a minute.",
            source: "https://www.tcm.com/articles/89285/the-big-idea-his-girl-friday"
        ),
        Crossroad(
            "friday.voices", "You are Howard Hawks, 1939.",
            "Your actors all talk at once, as people do. You want it like that. But under one microphone it becomes a noise in which nobody understands a word.",
            [
                took("Many microphones, and somebody who switches", "Over their heads hung several microphones. The sound mixer turned them on and off while they played, up to thirty-five times in one scene. It is one of the fastest films that there are."),
                perhaps("One after the other, please", "One would have understood every word, and nobody would have believed that these two were once married."),
                perhaps("Record the voices again later", "It can be done. But they are so fast because each of them wants to win against the other. Alone before a microphone there is nobody to win against."),
            ],
            lesson: "When two people speak at once, each voice needs a microphone of its own. And the word that counts stands where nobody interrupts it.",
            source: "https://en.wikipedia.org/wiki/His_Girl_Friday"
        ),
        Crossroad(
            "friday.lines", "You are Rosalind Russell, 1939.",
            "In a newspaper you read that you were not the first choice for this part, and not the fifth either. Now you count the lines, and find that Cary Grant has the better ones.",
            [
                took("Pay a writer of your own", "She hired somebody who wrote lines for her. Hawks let his actors try out what they liked, and so they came into the film."),
                perhaps("Go to the director and complain", "He would have asked her what she would rather say. It is better to have the answer in one’s bag already."),
                perhaps("Play what stands in the script", "It would have been a good film with a strong man in it. That it has two winners comes from what she brought along."),
            ],
            lesson: "A part is as large as somebody makes it. But bring your ideas before the take, and not as a surprise: others have to react to them, focus on them and cut them.",
            source: "https://en.wikipedia.org/wiki/His_Girl_Friday"
        ),

        // MARK: D.O.A.

        Crossroad(
            "doa.beginning", "You are Rudolph Maté, 1949.",
            "A man has been poisoned. He has a few days left, and looks for whoever did it. Where does the film begin?",
            [
                took("With the end: he reports his own murder", "We walk behind him through the corridors of a police station. He wants to report a murder. Who was murdered? He was. Everything else is told from there, looking back."),
                perhaps("One day before, and then one thing after the other", "A man goes on a holiday and looks at San Francisco. For twenty minutes nobody would know why we have to watch him."),
                perhaps("With the glass in which the poison is", "That is exciting. But then we only ask who did it, and not how much time he has left."),
            ],
            lesson: "Whoever gives away the end does not lose the tension, but changes the question. It is no longer what will happen, but how it could come to that.",
            source: "https://en.wikipedia.org/wiki/D.O.A._(1950_film)"
        ),
        Crossroad(
            "doa.street", "You are Rudolph Maté, 1949.",
            "He has just heard that he is going to die, and runs out into the street. It has to be a real one, full of people. To close such a street costs more than you have.",
            [
                took("Let him run, and film it without asking", "The city had not allowed it. The people on Market Street did not know anything about a film, and one can see it on the faces of those whom he runs into. In the trade that is called a stolen shot."),
                perhaps("Ask the city, and bring people of your own", "Nobody gets hurt, and you can do it again. A hundred people who have learnt to look surprised cost a lot of money. Today it is done like that, or with a few of them close to the actor."),
                perhaps("Run in the studio, before a picture of the street", "He could have run all day, and safely. But nobody in the picture behind him would have turned round."),
            ],
            lesson: "It looks real because it was. It is also forbidden nearly everywhere, and for good reasons: somebody can fall, and nobody has asked those people. For a small camera in the hand many cities give a permit for little money.",
            source: "https://en.wikipedia.org/wiki/D.O.A._(1950_film)"
        ),

        // MARK: Night of the Living Dead

        Crossroad(
            "livingdead.ben", "You are George Romero, 1967.",
            "Your hero is a rough, angry truck driver. That is how he stands in the script. The best one who comes to read for him is Duane Jones. He is quiet and clever, and he is black. In the films of these years somebody like him hardly ever tells the others what to do.",
            [
                took("Take him, and let him change the words", "Romero always said that he took him because he was the best. Jones rewrote what he had to say, until it was a man whom he believed himself. Nobody in the film says a word about the colour of his skin, and everybody who sees it thinks about it."),
                perhaps("Take him, and write a story about it", "Then the film would say what it means. Now it says nothing, and one cannot stop thinking about it."),
                perhaps("Go on looking for a truck driver", "You would have found one, and he would have been exactly what is on the page. One of the reasons why people still talk about this film would not be there."),
            ],
            lesson: "Take the one who is best, and then listen to what they make of it. A script knows a part. An actor knows a person.",
            source: "https://www.mentalfloss.com/article/91635/10-facts-about-night-living-dead"
        ),
        Crossroad(
            "livingdead.ending", "You are George Romero, 1968.",
            "Your film is finished. It cost about 114,000 dollars, and some of that belongs to your friends. Nobody has bought it. One company would perhaps take it, if it were less hard and you shot the last scene again.",
            [
                took("The ending stays", "They did not change it, and the company did not take it. Another one had not wanted it either, because it has no colours. In the end somebody showed it as it was, and it earned more than a hundred times what it had cost."),
                perhaps("Shoot a kinder ending", "It would have been in the cinemas sooner. Duane Jones, who plays the hero, was against it himself. People would have gone home, slept well, and forgotten it."),
                perhaps("Make two, and let every cinema choose", "Then nobody would know which of them is the film, and you would not know it either."),
            ],
            lesson: "Before you give in, ask what somebody would still remember of the film afterwards. If it is the thing that you are to take out, leave it in.",
            source: "https://en.wikipedia.org/wiki/Night_of_the_Living_Dead"
        ),
        Crossroad(
            "livingdead.title", "You show the film in the cinemas, 1968.",
            "It is called Night of the Flesh Eaters. But there is another film called The Flesh Eaters, and its lawyers write a letter. There is very little time left.",
            [
                took("Put in another title, quickly", "The new title came in, and with the old one a small line went out: the one that says to whom the film belongs. By the law of those days that was enough, and it belonged to everybody. That is why you may walk about in it here."),
                perhaps("Put in another title, and look at the whole roll once more", "Five minutes, and it would have stayed their film. On the other hand every television showed it because it cost nothing, and that made it famous."),
                perhaps("Keep the title, and go to court", "A year of letters about a few words. The film would lie in a cupboard, and be right."),
            ],
            lesson: "The last hour before something leaves the house is the most dangerous one. That is what lists are for: one person reads aloud, and another one looks.",
            source: "https://www.mentalfloss.com/article/91635/10-facts-about-night-living-dead"
        ),
    ]
}
