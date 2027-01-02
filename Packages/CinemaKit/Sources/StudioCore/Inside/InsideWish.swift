import FilmScience
import Foundation
import simd
import StageModel
import Wording

/// Something that a director wants people to feel. Nobody says how it is done, because there is always more than one way.
public struct InsideWish: Hashable, Identifiable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case small, strong, thought, doubt, wrong, monster, stranger, lonely, listener, ending, whole

        /// Where the needles have to be.
        public var targets: [Impression.Needle: ClosedRange<Double>] {
            switch self {
            case .small: [.strength: 0 ... 0.3]
            case .strong: [.strength: 0.6 ... 1]
            case .thought: [.nearness: 0.8 ... 1, .secret: 0 ... 0.35]
            case .doubt: [.secret: 0.5 ... 1]
            case .wrong: [.unease: 0.5 ... 1]
            case .monster: [.strength: 0.6 ... 1, .unease: 0.5 ... 1]
            case .stranger: [.secret: 0.7 ... 1]
            // From above there is floor all round somebody. From below there is only a giant.
            case .lonely: [.nearness: 0 ... 0.49, .strength: 0 ... 0.6]
            case .listener, .ending, .whole: [:]
            }
        }

        /// One way to do it, for whoever has done it for years. The first of many.
        var recipe: [Variation.Station: String] {
            switch self {
            case .small: [.camera: "high"]
            case .strong: [.camera: "low"]
            case .thought: [.camera: "near", .light: "front"]
            case .doubt: [.light: "side"]
            case .wrong: [.light: "below"]
            case .monster: [.camera: "low", .light: "below"]
            case .stranger: [.light: "behind"]
            case .lonely: [.camera: "far"]
            case .listener: [.cuts: "listener"]
            case .ending: [.hour: "evening"]
            case .whole: [.cuts: "never"]
            }
        }

        /// Where to begin, for whoever has tried a few times.
        public var tip: String {
            switch self {
            case .small: "Begin with the camera. How high does it stand, and how much room is there round them?"
            case .strong: "Begin with the camera. How high does it stand?"
            case .thought: "Begin with the camera. How near may it come? And then give the eyes some light."
            case .doubt, .stranger: "Begin with the light. Which half of a face do we not see?"
            case .wrong: "Begin with the light. From where does it never come in life?"
            case .monster: "It takes two things: somebody who is taller than I am, and something that is not right about them."
            case .lonely: "Begin with the camera, and go away from them."
            case .listener: "Begin with the cuts. To whom do they go?"
            case .ending: "Begin with the hour."
            case .whole: "Begin with the cuts. How many does a scene need?"
            }
        }
    }

    public let kind: Kind
    /// The part it is about.
    public let about: String
    /// What the director says.
    public let ask: String

    public var id: String { "\(kind.rawValue).\(about)" }

    init(_ kind: Kind, _ about: String, _ ask: String) { (self.kind, self.about, self.ask) = (kind, about, ask) }

    /// What there is to do, in a few words. `name` is what the part is called.
    public func title(_ name: String) -> String {
        switch kind {
        case .small: say("Make \(name.within) small")
        case .strong: say("Make \(name.within) strong")
        case .thought: say("Let me see what \(name.within) thinks")
        case .doubt: say("\(name) hides something")
        case .wrong: "Something is wrong here".said
        case .monster: say("Make me afraid of \(name.within)")
        case .stranger: say("Nobody may know \(name.within) yet")
        case .lonely: say("Leave \(name.within) all alone")
        case .listener: say("Show me \(name.within), who has to hear it")
        case .ending: "Something comes to an end".said
        case .whole: "Do not help us with a cut".said
        }
    }

    /// What the director says when it is there, and why it works.
    func praise(_ name: String) -> String {
        switch kind {
        case .small: say("Yes. Now I look down on \(name.within), and I am a little ashamed of it.")
        case .strong: say("Yes. I have to look up. \(name) needs no loud voice any more.")
        case .thought: say("Yes. Now I know it before \(name.within) says a word.")
        case .doubt: say("Yes. I see half of \(name.within), and I begin to ask myself questions.")
        case .wrong: "Yes. Nothing has happened yet, and I want to leave already.".said
        case .monster: say("Yes. Now I am afraid of \(name.within), and nobody has raised a hand.")
        case .stranger: "Yes. An edge of light and no name. More I do not want to know.".said
        case .lonely: say("Yes. A lot of nothing, and \(name.within) in the middle of it. I want to call out.")
        case .listener: say("Yes. I hear the words, and in the face of \(name.within) I see what they do.")
        case .ending: "Yes. Nobody has to say that it is over. The light says it.".said
        case .whole: "Yes. Nobody shows me where to look, so I look for myself. Now it is happening here.".said
        }
    }

    // MARK: What is wished for in which scene

    /// Out of the story of each film, in the order in which they get harder. On every other set they ask for the things that one always needs, and there
    /// are more of them than somebody will ask for, because some scenes have a few of them already.
    public static func of(_ scene: ScriptScene) -> [InsideWish] {
        if let own = films[scene.id] { return own }
        let parts = scene.marks.keys.sorted(), first = parts.first ?? "a", second = parts.last ?? "a"
        return [
            InsideWish(.small, second, "Whoever has just lost something looks small. Show me that before anybody says it."),
            InsideWish(.doubt, first, "Not everything that is said here is true. I want to feel it, and I do not want to hear it."),
            InsideWish(.thought, second, "There is a moment in which everything changes, and it happens behind the eyes. Take me there."),
            InsideWish(.wrong, first, "Nobody has noticed it yet, but this will not end well. Let me feel it first."),
            InsideWish(.lonely, second, "For one moment nobody in this world is there for them. How much room is that?"),
            InsideWish(.strong, first, "One of them decides here what happens next. I want to see at once who it is."),
        ]
    }

    static let films: [String: [InsideWish]] = [
        "subject1": [
            InsideWish(.lonely, "a", "He beats his head against a wall, and in the whole house nobody has an idea. Let me see how alone he is with that."),
            InsideWish(.strong, "b", "The Director finds nothing, and Parviz has it. In this moment he is the bigger one of the two."),
            InsideWish(.doubt, "b", "Parviz wants to marry the daughter, and he does not say so. I want to feel that he has something else in mind."),
            InsideWish(.thought, "a", "“What could be better.” A man gets the idea of his life. I want to be there when it comes."),
        ],
        "secret1": [
            InsideWish(.lonely, "a", "She sits and waits, and she can tell nobody in this house what for. Let me see how alone she is with it."),
            InsideWish(.listener, "a", "He promises her the impossible. I know the words. Show me whether she believes him."),
            InsideWish(.thought, "b", "A moment ago they were both afraid. Now he has a plan. Come so near to him that I can watch it grow in his head."),
            InsideWish(.doubt, "b", "“The rest you will understand later.” I want to feel that he does not quite know it himself yet."),
        ],
        "screen1": [
            InsideWish(.stranger, "b", "Somebody in the dark says his name, and nobody knows who it was. Show me that somebody is there, and no more."),
            InsideWish(.thought, "a", "He sees himself up there, larger than life. I want to be there when he understands it."),
            InsideWish(.small, "a", "On the screen he is a giant, and down here the whole hall looks at him. Make him as small as he feels."),
            InsideWish(.wrong, "a", "He thought that he knew the world, and now it has made a film of him. Take the floor away from under him."),
        ],
        "cure1": [
            InsideWish(.doubt, "b", "He has filmed this man in secret, and one thing he has not told him yet. I want to see that he still keeps something back."),
            InsideWish(.listener, "a", "The Director tells him what his old servant earns now. I want to see it arrive in his master’s face."),
            InsideWish(.whole, "b", "All of them have worked for this moment. Do not choose anybody, and let them all be in it."),
            InsideWish(.thought, "a", "He has seen himself on the screen, as everybody sees him. Bring me so near that I can read in his eyes what he thinks now."),
        ],
        "suitor1": [
            InsideWish(.strong, "a", "It is his house, his daughter and his beard. Haji Agha rules in here, and I want to see it."),
            InsideWish(.small, "b", "Parviz has come as a bridegroom, and he is told off like a schoolboy. Make him one."),
            InsideWish(.listener, "a", "Parviz talks about the cinema. I know those words. Show me what they do to her father."),
            InsideWish(.wrong, "a", "He is going to tell everybody! For Haji Agha the floor gives way. I want to feel that too."),
        ],
        "lesson1": [
            InsideWish(.monster, "a", "For somebody who has not learned anything every teacher is a giant. Show him to me as a bad pupil sees him."),
            InsideWish(.listener, "b", "The teacher speaks about what lasts for ever. The joke is sitting among those who listen. Show him to me."),
            InsideWish(.thought, "b", "He asks about nuts, and he is quite serious. Let me see that he has really thought about it."),
            InsideWish(.small, "a", "One question about nuts, and all of Art falls over. Make the teacher small now."),
        ],
        "enlist1": [
            InsideWish(.small, "b", "They do not take him, and nobody tells him why. I want to see how small one can get before a table."),
            InsideWish(.strong, "a", "For Johnnie this man with his pen is the gate to everything, and it is shut. Nobody gets past him."),
            InsideWish(.doubt, "a", "He knows why they cannot take Johnnie, and he does not say it. I want to feel that he keeps something back."),
            InsideWish(.stranger, "b", "He comes back as William Brown, and nobody may know him. I do not want to know him at once either."),
        ],
        "uniform1": [
            InsideWish(.strong, "a", "She is the judge here, and he has no witness. Let her look down on all of us."),
            InsideWish(.thought, "b", "She says that he lies, and he has told her the truth. I want to be so near that I see it arrive."),
            InsideWish(.lonely, "b", "She has gone, and he stays where he is. How much room does somebody leave who goes away?"),
            InsideWish(.ending, "b", "For him it is all over. Let the day be over too."),
        ],
        "author1": [
            InsideWish(.small, "b", "He came in as Shakespeare, and now he is a boy with a flower. I want to see how far one can fall in one chair’s width."),
            InsideWish(.monster, "a", "This man ends a dream with one sentence, and then he goes to lunch. Make me afraid of him."),
            InsideWish(.thought, "b", "“It’s a joke!” Everybody hears it. I want to see it, in his face."),
            InsideWish(.whole, "b", "Nobody in this room helps him. So do not help him with a cut either."),
        ],
        "park1": [
            InsideWish(.doubt, "b", "He lies to her because he loves her. She must not see it, but I have to."),
            InsideWish(.listener, "a", "He says the worst sentence of his life. I know what he looks like. Show me where it lands."),
            InsideWish(.lonely, "b", "He has just sent away the only person who believed in him. How large is this park now?"),
            InsideWish(.ending, "a", "They think that they will never meet again. Let it be the last light of that day."),
        ],
        "murder1": [
            InsideWish(.stranger, "b", "A man comes in, and we do not know who he is. Do not tell me yet. Let me only see that somebody is there."),
            InsideWish(.lonely, "b", "He walks about and speaks, and he is dead already. Nobody in the world is as alone as he is."),
            InsideWish(.wrong, "a", "Somebody reports his own murder. The captain has seen everything, but not that. Take the floor away from under him."),
            InsideWish(.thought, "b", "“I was.” Two words, and I want to see nothing else but the man who says them."),
        ],
        "ring1": [
            InsideWish(.strong, "b", "She has come to win this one, and she has the ring to prove it. Let her win."),
            InsideWish(.listener, "a", "She is getting married, and he goes on joking. I do not believe him. Show me his face while she talks."),
            InsideWish(.doubt, "a", "He says newspaper, and he means himself. Let me feel that there is something behind it."),
            InsideWish(.whole, "b", "These two have known each other for years, and nobody gets a word in between. No cut does either."),
        ],
        "thousand1": [
            InsideWish(.monster, "a", "Harold gets fifteen dollars a week, and this man is angry. Show him to me as Harold sees him."),
            InsideWish(.listener, "b", "The manager only shouts. The event is the one behind the door, who hears what an idea is worth. Show me him."),
            InsideWish(.thought, "b", "Now he gets the idea that nearly kills him later. I want to be there."),
            InsideWish(.wrong, "b", "For this idea he will hang from the hand of a clock, high above the street. He does not know it yet. Let me feel it now."),
        ],
        "mask1": [
            InsideWish(.listener, "a", "He plays with his back to her and speaks of love. I want to see the face that he does not see."),
            InsideWish(.thought, "a", "Her hands know it before she does. I want to be there when she makes up her mind."),
            InsideWish(.monster, "b", "The mask is off. Show him to me as she sees him from down there."),
            InsideWish(.stranger, "b", "As long as he wears the mask, nobody knows who he is. Let me wonder with her."),
        ],
        "oath1": [
            InsideWish(.small, "b", "A whole opera trembles before him, and he cannot keep one girl. Make him as small as he feels."),
            InsideWish(.lonely, "b", "He leans against a stone, because there is nobody else to lean against. Show me how large this vault is."),
            InsideWish(.listener, "a", "He gives her the world back and takes a man away from her. I want to see her while he says it."),
            InsideWish(.wrong, "a", "She swears it, and we know that she will break her word. Let me feel it now."),
        ],
        "arrival1": [
            InsideWish(.listener, "b", "Renfield talks without a stop. I want to see the one who listens to him, and what he has in mind."),
            InsideWish(.wrong, "a", "He is glad that somebody is at home. We know better. Let me feel it now."),
            InsideWish(.stranger, "b", "“I am Dracula.” He gives us a name. More than this name nobody is to know yet."),
            InsideWish(.thought, "a", "“It’s really good to see you.” I want to be near enough to see whether he means it."),
        ],
        "rooftop1": [
            InsideWish(.small, "a", "They think that they are alone up here. Let me feel that somebody looks down on them."),
            InsideWish(.thought, "a", "“I have seen the Phantom!” She whispers it. I want to be near enough to hear a whisper."),
            InsideWish(.listener, "b", "She speaks of a monster, and he does not know yet whether he believes her. Show me his face while she tells him."),
            InsideWish(.wrong, "a", "Below this roof lives a monster, and it is listening. Even the stones should know it."),
        ],
        "alive1": [
            InsideWish(.strong, "a", "For half a minute he is the most powerful man in the world. Let me look up to him."),
            InsideWish(.listener, "b", "Everybody looks at the hand. Show me the one who only looks at his friend."),
            InsideWish(.wrong, "a", "He is happy, and it will cost him everything. I want to feel it before he does."),
            InsideWish(.small, "b", "He wants to take his friend home, and nobody listens to him. Show me how small he is in this room."),
        ],
        "star1": [
            InsideWish(.small, "a", "All these people, all this light, and she has nobody any more. Show me how alone she is."),
            InsideWish(.thought, "a", "She has just read his name in the pavement. Do not show me the stone. Let me see it in her face."),
            InsideWish(.listener, "b", "He has called her “Miss Lester”, and now she says another name. Show me the moment when he understands."),
            InsideWish(.strong, "a", "Two sentences, and the whole square is hers. Let me look up to her."),
        ],
        "flower1": [
            InsideWish(.doubt, "a", "“Yes, I can see now.” Is she happy, or had she hoped for somebody else? She does not know it herself. Do not tell me."),
            InsideWish(.small, "b", "He stands before her in rags, and he would like to sink into the ground. Make him as small as he feels."),
            InsideWish(.listener, "b", "“You?” It is her word, and his face is the answer. I want to see him while she says it."),
            InsideWish(.stranger, "b", "For her he is a hat and an old coat, and nothing else. Show him to me as she sees him before she takes his hand."),
        ],
        "cemetery1": [
            InsideWish(.listener, "a", "He makes his joke, and she is the one who is afraid. I want to see her while he talks."),
            InsideWish(.monster, "b", "He only plays the ghost. But for one moment she sees a real one. Let me see it with her."),
            InsideWish(.lonely, "a", "In a minute she will be alone out here. Show me how far it is to the next house."),
            InsideWish(.wrong, "b", "It begins as a joke. I want to know before they do that it is none."),
        ],
    ]
}

extension String {
    /// “The Director”, as one writes it in the middle of an English sentence.
    var within: String { hasPrefix("The ") ? "t" + dropFirst() : self }
}

/// What a director says to a version of a scene.
public struct InsideAnswer: Hashable, Sendable {
    public var isMet: Bool
    public var words: String
}

extension InsideScene {
    /// Everybody at a few moments of the play, to look at a whole version at once.
    struct Moment: Sendable {
        var time: Double
        var people: People
    }

    /// Twelve moments from the first word to the last, as `troupe` plays them.
    func moments(_ troupe: Troupe) -> [Moment] {
        (0 ..< 12).map { i in
            let time = work.range.lowerBound + (Double(i) + 0.5) / 12 * (work.range.upperBound - work.range.lowerBound)
            return Moment(time: time, people: people(troupe, at: time))
        }
    }

    /// Everybody with a part at a moment of the play.
    func people(_ troupe: Troupe, at time: Double, play: Performance? = nil) -> People {
        guard let play = play ?? work.performance else { return [:] }
        let poses = troupe.poses(film.actors, performance: play, time: time)
        var out: People = [:]
        for actor in film.actors where !actor.isExtra { if let pose = poses[actor.id], let rig = troupe.rigs[actor.cast] { out[actor.id] = rig.landmarks(pose) } }
        return out
    }

    /// One way to have a wish in hand, and nothing else changed. Where the film plays in the last sun already, the day ends with the blue hour.
    public func solution(to wish: InsideWish) -> Version {
        var out = Version(about: wish.kind.targets.isEmpty ? nil : wish.about)
        for (station, way) in wish.kind.recipe { out[station] = variation(station, way) == nil && station == .hour ? "dusk" : way }
        return out
    }

    /// Those of the wishes that are a question here: the film does not answer them already, and somebody who knows how can. The wishes of a film were chosen
    /// for it, and somebody has looked whether there is more than one way to them. On every other set that is found out here.
    func questions(_ wishes: [InsideWish], at moments: [Moment]) -> [InsideWish] {
        let isChosen = InsideWish.films[work.script.id] != nil
        return Array(wishes.lazy.filter { wish in
            !answer(wish, Version(), at: moments).isMet && (wish.kind.targets.isEmpty || !answer(wish, Version(about: wish.about), at: moments).isMet) && answer(wish, solution(to: wish), at: moments).isMet
                && (isChosen || changes(for: wish).lazy.filter { answer(wish, $0, at: moments).isMet }.prefix(2).count == 2)
        }.prefix(4))
    }

    /// Everything that one can do to a scene with one hand, for this wish.
    private func changes(for wish: InsideWish) -> [Version] {
        [Variation.Station.camera, .light, .cuts, .hour, .lens].flatMap { station in
            variations(station).dropFirst().filter { $0.way != Variation.hand }.map { one in
                var out = Version(about: wish.kind.targets.isEmpty ? nil : wish.about)
                out[station] = one.way
                return out
            }
        }
    }

    /// The same for whoever wants to know what will be asked before anybody has walked in.
    public func questions(played troupe: Troupe) -> [InsideWish] { questions(InsideWish.of(work.script), at: moments(troupe)) }

    /// How a version feels to somebody who watches it to the end, as long as it is about this part.
    public func feeling(_ version: Version, about part: String, played troupe: Troupe) -> Impression? { feeling(version, about: part, at: moments(troupe)) }

    /// Which ways lead to a wish: the film itself, what somebody would do who has done this for years, everything that does it alone, and, with `pairs`, every
    /// two things together of which neither does it alone. There has to be more than one way, or it is no question.
    public func ways(to wish: InsideWish, played troupe: Troupe, pairs: Bool = false) -> (isMetByFilm: Bool, isMetByRecipe: Bool, single: [Version], double: [Version]) {
        let moments = moments(troupe)
        func isMet(_ version: Version) -> Bool { answer(wish, version, at: moments).isMet }
        func about(_ version: Version) -> Version {
            var out = version
            out.about = wish.kind.targets.isEmpty ? nil : wish.about
            return out
        }
        let all = changes(for: wish), stays = Version(about: wish.about), isStaying = wish.kind.targets.isEmpty && isMet(stays)
        let single = (isStaying ? [stays] : []) + all.filter(isMet), failed = all.filter { !single.contains($0) }
        var double: [Version] = []
        if pairs {
            for (i, a) in failed.enumerated() {
                for b in failed[(i + 1)...] where b.changed != a.changed {
                    var version = a
                    for station in b.changed { version[station] = b[station] }
                    if isMet(version) { double.append(version) }
                }
                // To stay with one of them is something that one can do as well.
                if wish.kind.targets.isEmpty, !isStaying {
                    var version = a
                    version.about = wish.about
                    if isMet(version) { double.append(version) }
                }
            }
        }
        return (isMet(Version()) || !wish.kind.targets.isEmpty && isMet(about(Version())), isMet(solution(to: wish)), single, double)
    }

    /// How a version feels as long as the picture is about one of them. Nil when it hardly ever is.
    func feeling(_ version: Version, about part: String, at moments: [Moment]) -> Impression? {
        let version = settled(version), mine = moments.filter { subject(version, at: $0.time) == part }
        guard mine.count * 8 >= moments.count, !mine.isEmpty else { return nil }
        return .mean(mine.map { impression(setup(version, at: $0.time, people: $0.people), version, people: $0.people, about: part) })
    }

    /// For how much of what the others say one sees this one.
    func listening(_ version: Version, _ part: String) -> Double {
        let others = (work.performance?.lines ?? []).filter { $0.actor != part && work.range.contains($0.line.time) }
        guard !others.isEmpty else { return 0 }
        return Double(others.count { subject(version, at: $0.line.time + $0.line.duration / 2) == part }) / Double(others.count)
    }

    /// Whether a version makes somebody feel what a director wants, and what they say about it.
    func answer(_ wish: InsideWish, _ version: Version, at moments: [Moment]) -> InsideAnswer {
        let name = story.character(wish.about).said, version = settled(version)
        func no(_ words: String) -> InsideAnswer { InsideAnswer(isMet: false, words: words) }
        switch wish.kind {
        // Whoever stays with somebody sees them listen as well.
        case .listener: if listening(version, wish.about) < 0.7 { return no(say("You show me the one who talks. Where is \(name.within)?")) }
        case .ending: if !["evening", "dusk"].contains(version[.hour]) { return no("For me it is still the middle of the day. Nothing ends here.".said) }
        case .whole: if !jumps(version).isEmpty { return no("There was a cut again. I saw it, and I was out of it at once.".said) }
        default:
            guard let feeling = feeling(version, about: wish.about, at: moments) else { return no(say("I hardly ever see \(name.within). Whom is your picture about?")) }
            // The one that is furthest away from where it should be is what somebody feels first.
            let misses = wish.kind.targets.map { needle, range -> (needle: Impression.Needle, off: Double) in
                let value = feeling[needle]
                return (needle, value < range.lowerBound ? value - range.lowerBound : value > range.upperBound ? value - range.upperBound : 0)
            }
            if let worst = misses.filter({ $0.off != 0 }).max(by: { (abs($0.off), $1.needle.rawValue) < (abs($1.off), $0.needle.rawValue) }) {
                return no(objection(worst.needle, isTooMuch: worst.off > 0, at: feeling[worst.needle], name))
            }
        }
        return InsideAnswer(isMet: true, words: wish.praise(name))
    }

    /// What is missing, as somebody says it who only feels it.
    private func objection(_ needle: Impression.Needle, isTooMuch: Bool, at value: Double, _ name: String) -> String {
        switch (needle, isTooMuch) {
        case (.strength, true) where value > 0.6: say("Not yet. I look up at \(name.within), and nobody looks up at somebody who is lost.")
        case (.strength, true): say("Not yet. \(name) still looks me in the eye.")
        case (.strength, false): say("Not yet. I am as tall as \(name.within), and I am not afraid.")
        case (.nearness, true): say("Not yet. I am much too near. Where is the room round \(name.within)?")
        case (.nearness, false): "Not yet. From here I cannot read a thought.".said
        case (.secret, true): say("Not yet. I do not see the eyes of \(name.within).")
        case (.secret, false): say("Not yet. I can read everything in the face of \(name.within). Hide something from me.")
        case (.unease, true): "Not yet. Why am I so uneasy? Somebody is tilting the world.".said
        case (.unease, false): "Not yet. I still feel quite comfortable.".said
        }
    }
}
