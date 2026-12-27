import StageModel

/// Everything somebody has to think of before, during and after a real shoot. What the film in the game already answers is
/// ticked by itself; the rest waits for a person.
public struct Checklist: Hashable, Identifiable, Sendable {
    public struct Item: Hashable, Identifiable, Sendable {
        public var id: String
        public var title: String
        public var why: String
    }

    public var id: String
    public var name: String
    public var symbol: String
    public var items: [Item]

    /// The lists for one film: nothing about rain when it does not rain.
    public static func lists(for film: FilmProject, plan: ProductionPlan) -> [Checklist] {
        let facts = Fact.all(in: film, plan: plan)
        return all.map { list in
            var list = list
            list.items.removeAll { item in needs[item.id].map { !facts.contains($0) } ?? false }
            return list
        }
    }

    /// Items that the film in the game has answered.
    public static func answered(in film: FilmProject, plan: ProductionPlan) -> Set<String> {
        var out: Set<String> = []
        if !film.script.logline.isEmpty { out.insert("sentence") }
        if film.own?.change.map({ !$0.isEmpty }) ?? true { out.insert("change") }
        if !plan.warnings.contains(where: { ["blank", "line"].contains($0.id.prefix { $0 != "." }) }) { out.insert("draft") }
        if !plan.warnings.contains(where: { $0.id.hasPrefix("aim") }) { out.insert("purpose") }
        if film.isPlayers(.casting) { out.insert("faces") }
        if film.isPlayers(.direction) { out.formUnion(["reading", "blocking"]) }
        if film.isPlayers(.design) { out.insert("palette") }
        let pages = film.script.scenes
        if !pages.isEmpty, pages.allSatisfy({ $0.objects?.isEmpty == false }) { out.insert("proplist") }
        if !pages.isEmpty, pages.allSatisfy({ page in page.marks.keys.allSatisfy { page.clothes?[page.character($0)]?.isEmpty == false } }) { out.insert("days") }
        if film.isPlayers(.camera) { out.formUnion(["shots", "storyboard"]) }
        if film.isPlayers(.lighting) { out.insert("lightplan") }
        if film.isPlayers(.editing) { out.insert("animatic") }
        if film.isPlayers(.music) { out.insert("temp") }
        if film.isPlayers(.release) { out.insert("audience") }
        return out
    }

    enum Fact: Hashable {
        case outside, inside, night, wet, mist, fire, car, lamps, rails, walks

        static func all(in film: FilmProject, plan: ProductionPlan) -> Set<Fact> {
            var out: Set<Fact> = []
            for scene in plan.scenes {
                let work = film.scenes[scene.index], page = work.script
                out.insert(scene.isExterior ? .outside : .inside)
                if scene.light != .day { out.insert(.night) }
                if page.weather == .wet { out.insert(.wet) }
                if page.weather == .mist { out.insert(.mist) }
                let location = film.own?.location(page.set)
                if location.map({ $0.pieces.contains { $0.prop == "fire" } }) ?? (page.set == "desert"), work.state.practicals["fire"]?.isOn != false, !work.state.struck.contains("fire") { out.insert(.fire) }
                if scene.isExterior, location.map({ $0.pieces.contains { $0.prop == "car" } }) ?? ["alley", "desert"].contains(page.set), !work.state.struck.contains("covered car") { out.insert(.car) }
                if !scene.lamps.isEmpty { out.insert(.lamps) }
                if scene.setups.contains(where: { $0.move == .travel }) { out.insert(.rails) }
                if page.beats.contains(where: { if case .walk = $0.kind { true } else { false } }) { out.insert(.walks) }
            }
            return out
        }
    }

    static let needs: [String: Fact] = [
        "cover": .outside, "neighbours": .outside, "toilets": .outside, "sunpath": .outside, "warm": .night, "torches": .night, "water": .wet, "doubles": .wet, "smoke": .mist, "firewatch": .fire, "carpapers": .car,
        "fuses": .inside, "fridge": .inside, "blackout": .inside, "lamporder": .lamps, "cables": .lamps, "rails": .rails, "radio": .walks,
    ]

    private static func item(_ id: String, _ title: String, _ why: String) -> Item { Item(id: id, title: title, why: why) }

    public static let all: [Checklist] = [
        Checklist(id: "idea", name: "The idea", symbol: "lightbulb", items: [
            item("sentence", "The film in one sentence", "Who wants what, and what is in the way. If it takes three sentences, it is three films."),
            item("change", "What is different at the end", "It is the only thing that everybody on the crew has to know by heart."),
            item("why", "Why you, and why now", "Somebody will ask before they give you money, a flat or a weekend."),
            item("rights", "It is yours to tell", "A song, a novel or a neighbour's life belongs to somebody. Ask in writing, and ask before you shoot."),
        ]),
        Checklist(id: "script", name: "The script", symbol: "doc.text", items: [
            item("draft", "Every line is written", "What is missing on paper is improvised at the most expensive moment."),
            item("purpose", "Every scene has a job", "If nothing has changed when it is over, it can go. That is a day you get back."),
            item("aloud", "Read aloud by other people", "Hear it from two people who do not know it. Where they stumble, the line is wrong."),
            item("clock", "Timed with a watch", "A page is about a minute. Festivals love twelve, and hardly anybody programmes forty."),
            item("numbers", "Scenes numbered and locked", "From the day the plan is made, a new scene is 3A and never the new 4."),
        ]),
        Checklist(id: "people", name: "Actors", symbol: "person.2", items: [
            item("faces", "Every part has a face", "Choose people who can listen. Talking comes by itself."),
            item("reading", "One reading with everybody at one table", "It is the first time that the film is heard. Bring biscuits and a pencil."),
            item("blocking", "Rehearsed on their feet", "They find out in an afternoon what would cost an hour on the day."),
            item("release", "Signed releases", "Name, picture and voice, for every country and for good. Without it no festival can show you."),
            item("minors", "Nobody under age without a guardian", "Shorter hours, a parent in the room, and a permit in most places."),
            item("allergies", "Allergies, fears and injuries", "Ask everybody, in private, before you write the scene with the dog."),
        ]),
        Checklist(id: "places", name: "Locations", symbol: "mappin.and.ellipse", items: [
            item("visit", "Seen at the hour of the shoot", "The same room is another room at four in the afternoon, and so is the traffic in front of it."),
            item("paper", "Permission on paper", "From whoever owns it, with the date, the hours and a telephone number. A nod is worth nothing at seven in the morning."),
            item("plan", "A floor plan with measures", "Doors, sockets, windows and which way is north. A lamp stand needs a metre, and so does the person behind it."),
            item("sunpath", "Where the sun is at every hour", "Look it up for the day of the shoot. It decides the order of your shots, and it does not negotiate."),
            item("fuses", "The fuse box, and what hangs on it", "Sixteen amperes is about three and a half kilowatts. The kettle counts."),
            item("fridge", "The refrigerator can be turned off", "You hear it on every word. Put your car keys in it, so that nobody forgets to turn it on again."),
            item("neighbours", "The neighbours know", "A letter with the hours and a number to call, three days before. Most trouble is somebody who was not asked."),
            item("toilets", "Toilets, water, shade and a table", "The first question of every person who arrives. Know the answer."),
            item("parking", "A place for the cars", "Close enough to carry a dolly, and far enough to be out of the picture."),
            item("cover", "A room to go to when it rains", "A scene that can be shot inside on the same day, with the same people. It has saved more films than money has."),
        ]),
        Checklist(id: "look", name: "Set and clothes", symbol: "paintbrush", items: [
            item("palette", "Two or three colours for the whole film", "Say them once, and everybody can shop for you."),
            item("proplist", "Every object that somebody touches", "Twice, if it can break. Three times, if it is eaten."),
            item("brands", "No logos, posters or paintings by others", "Whoever made them can stop your film. Turn them round, or draw your own."),
            item("days", "Clothes by the day of the story", "Not by the day of the shoot. Photograph everybody, from the front and the back, before they change."),
            item("doubles", "Dry clothes for the second take", "Two of everything that gets wet, and somebody with a hairdryer."),
            item("makeup", "Skin tested in front of the camera", "Under the lamps you will use. Powder shows, and so does its absence."),
        ]),
        Checklist(id: "camera", name: "Camera and light", symbol: "video", items: [
            item("shots", "A list of every setup", "In the order you will shoot them, and with the three you can lose marked before the day begins."),
            item("storyboard", "A picture for every setup", "Bad drawings are good enough. The gaffer needs to know where the window is."),
            item("lightplan", "A lighting plan for every scene", "Where the key comes from, and why. Then it still comes from there after lunch."),
            item("test", "One evening of tests", "This camera, these lenses, this lamp and that actor. Watch it on a large screen."),
            item("lamporder", "The lamps are ordered, with spare bulbs", "Collect them the day before, and switch on every single one at the counter."),
            item("cables", "Cable, tape and a mat over every cable", "Count the metres, and double them. Somebody always walks where the cable is."),
            item("rails", "Rails, wedges and four strong hands", "Lay it level before you lay it straight. And talcum powder for the squeak."),
            item("batteries", "Batteries for a day and a half", "Two chargers, one person who is responsible, and a plug that is not the one for the kettle."),
            item("cards", "Cards for the whole day", "Work out the gigabytes per hour of your format, and then add half."),
            item("blackout", "Black cloth, clamps and more black cloth", "Most lighting is taking light away. Windows, white walls, and the shine of the refrigerator."),
        ]),
        Checklist(id: "sound", name: "Sound", symbol: "waveform", items: [
            item("mixer", "Somebody who does nothing but sound", "The audience forgives a dark picture. It leaves when it cannot understand the words."),
            item("boom", "The microphone goes everywhere a face goes", "Look at every setup and ask where the boom comes from. In the widest one, it comes from nowhere."),
            item("radio", "A radio microphone for whoever walks", "And tape that sticks to skin, and clothes that do not rustle. Silk does."),
            item("tone", "A minute of silence in every room", "Everybody stands still, and nobody laughs. The editor lays it under every cut."),
            item("phones", "Telephones off, not silent", "They buzz in the microphone before they ring in your pocket."),
        ]),
        Checklist(id: "days", name: "Days and money", symbol: "calendar", items: [
            item("schedule", "A plan by place, and not by story", "Moving house costs two hours. The last scene is often shot on the first day."),
            item("callsheet", "A call sheet the evening before", "Address, hours, weather, nearest hospital, and who to call. One page, and everybody has it by six."),
            item("money", "What it costs, and who pays", "With a line for food, one for petrol, and ten per cent for whatever you have forgotten."),
            item("insurance", "Insurance for people and things", "The rental house will ask for it, and so will your conscience."),
            item("food", "One hot meal every six hours", "It is the cheapest thing that you can do for the picture."),
            item("rest", "Ten hours of work and eleven of rest", "Tired people drive home. That is the most dangerous stunt of any film."),
            item("firstaid", "A first aid kit, and somebody who can use it", "Write the address of the nearest emergency room on the call sheet."),
            item("firewatch", "Somebody who only watches the fire", "Two extinguishers, water, a permit, and no wind. If one of them is missing, use a lamp."),
            item("carpapers", "The car, its papers and its second key", "Insured for this, and with a driver who is not also the actor."),
            item("water", "Where the water comes from, and where it goes", "Wet ground dries between two takes. Electricity and puddles never meet."),
            item("smoke", "The smoke alarm, and whoever owns it", "Tell the house and the fire brigade beforehand, and turn it on again afterwards."),
            item("warm", "Something warm at three in the morning", "Soup, blankets, and a room with a heater. Night is colder than the forecast."),
            item("torches", "A head torch for everybody", "And white tape on every stand, cable and step."),
        ]),
        Checklist(id: "set", name: "On the day", symbol: "megaphone", items: [
            item("walk", "Walk through the first scene before anybody unpacks", "Director, camera, light and sound together. It takes ten minutes and saves an hour."),
            item("order", "Block, light, rehearse, shoot", "In this order, every time. Lamps for people who have not found their places are lit twice."),
            item("master", "The wide first", "If you lose the light or an actor, you still have the scene."),
            item("notes", "A script supervisor, or a telephone and good eyes", "Which hand, which button, how much was in the glass. Photograph the end of every take."),
            item("slate", "A slate on every take, and a report", "Scene, setup, take. Write down which one was good while you still know why."),
            item("safeword", "Anybody may call cut when it is dangerous", "Say it out loud in the morning, so that the youngest believes it."),
            item("copies", "Two copies before the card is erased", "On two different drives, that go home with two different people."),
        ]),
        Checklist(id: "after", name: "Afterwards", symbol: "scissors", items: [
            item("return", "Everything goes back cleaner than it was", "The next film will want that flat. It may be yours."),
            item("animatic", "A first cut of the whole film", "Rough and too long. Cut it once in the game, and you know what you will miss."),
            item("temp", "Music that you may use", "Written for you, or paid for. Temporary music that you love is a trap."),
            item("strangers", "Shown to five people who do not love you", "Do not explain anything. Watch where they look at the floor."),
            item("mix", "Heard on good speakers and on a telephone", "Every word has to come through on both."),
            item("grade", "One look, checked on two screens", "Skin first, then everything else."),
            item("subtitles", "Subtitles in a second language", "Most festivals ask for them, and so do a third of all people who can hear perfectly well."),
        ]),
        Checklist(id: "audience", name: "The audience", symbol: "ticket", items: [
            item("audience", "Who it is for, and where they are", "Festivals first, or the internet first. You can hardly do it the other way round later."),
            item("calendar", "Three festivals, with their closing dates", "They close half a year before they open. Some want to be the first to show it."),
            item("stills", "Ten photographs from the set", "Taken by somebody with time for it. No newspaper prints a frame from the film."),
            item("poster", "A poster that works as a stamp", "Most people will see it two centimetres high."),
        ]),
    ]
}
