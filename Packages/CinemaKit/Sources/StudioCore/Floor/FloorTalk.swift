import Wording

public extension CrewMember {
    /// How they say hello, and what they tell somebody who wants to know about their work. All of it is true on a real set.
    var greetings: [String] {
        switch id {
        case "nora": ["Good, you are early. Early is on time.", "Walk with me. We have four minutes.", "Mind the cable. What can I do for you?"]
        case "frank": ["Ah, there you are. I was thinking about you.", "Tell me something about this scene that I do not know.", "Sit down. No, stand. I think better when people stand."]
        case "viktor": ["Do not look into the lamp.", "You stand in my light. No, stay. It suits you.", "Hot. That one is hot."]
        case "leo": ["Say something. Good voice. Go on.", "One moment. Do you hear that? A fridge.", "If your telephone rings now, I will find you."]
        case "anna": ["Your collar was closed in the last take.", "Page four. You are on page four.", "Hello. You came in with the left foot, by the way."]
        case "helen": ["Come here into the light. Yes. You have not slept.", "Do not touch your face, my dear.", "Sit down, breathe out. Better."]
        case "bruno": ["Ciao. Careful, she is heavier than she looks.", "Do you want to see something nice? Look through there.", "The picture is good. The coffee is not."]
        case "mina": ["Hi! Second week. I have only lost one marker.", "Scene, shot, take. I dream about it.", "Stand back a little, or you are in the picture."]
        default: ["Hello."]
        }
    }

    var tips: [String] {
        switch id {
        case "nora": [
                "When the red lamp burns, we are rolling. Stand still, breathe, and leave every zip alone.", "One long bell means quiet. Two short ones, and you may talk again.",
                "Nobody runs on a set, unless somebody is bleeding. Walk fast instead.", "My job is the day. Theirs is the scene. If I do mine well, nobody notices it.",
            ]
        case "frank": [
                "Do not show me that you are sad. Want something, and do not get it.", "I give one note at a time. Nobody can play three.",
                "First I find out what the scene is about. Until then the camera is furniture.", "When a take feels a little wrong and you do not know why, print it. It may be the good one.",
            ]
        case "viktor": [
                "Light has a direction, a size and a colour. Find the direction first. The rest is cooking.", "Move a lamp twice as far away and you have a quarter of the light. That is two stops, for nothing.",
                "A big lamp near by is soft. The same lamp far away is hard. It is the size you see that counts.", "Every stand gets a sandbag. The lamp does not fall on the day you expect it.",
            ]
        case "leo": [
                "I point at the mouth, from above and a little in front. A hand further away is a room more.", "I put my car keys into the fridge when I switch it off. So nobody forgets to switch it on again.",
                "Before we leave a place I record half a minute of nothing. Every room has its own silence.", "If I hear a plane, I say so. Nobody can cut a plane out of a word.",
            ]
        case "anna": [
                "You drank before the word and not after it. Do it the same way every time, or nobody can cut.", "I photograph everything before anybody moves. Even your shoelaces.",
                "You look past the left side of the lens, the other one past the right side. Both past the same side, and you no longer look at each other.", "I note the good takes and why they are good. In the cutting room nobody remembers.",
            ]
        case "helen": [
                "Powder is for the lens and not for you. Skin shines, and the lamp finds it.", "Last looks take thirty seconds. In that time I see everything that a cinema would see.",
                "A scar has a side. I take a picture, or it wanders across your face.", "I am the first one you see in the morning. Half of my work is to be calm.",
            ]
        case "bruno": [
                "Leave room in front of the eyes. People look somewhere.", "When you walk, I start a little before you or a little after you. Never by accident.",
                "A short lens near by, and the room bends round you. A long one from far away, and the background comes to visit.", "If you cannot see the lens, the lens cannot see you.",
            ]
        case "mina": [
                "The clap is one picture and one sound in the same moment. With that somebody puts both together again.", "On a close-up I clap softly. The ear is right there.",
                "Say it once and clearly: scene, shot, take. Then out by the shortest way.", "If we forget it, we clap at the end and hold the slate upside down.",
            ]
        default: []
        }
    }
}
