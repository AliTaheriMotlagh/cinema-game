import FilmScience
import simd
import StageModel
import Wording

// Real films. Every line of these scenes is said in the film, or stands on one of its cards, and Docs/Transcripts says at
// which second. Nobody writes a line here. What is told differently from the film stands in the `action`, and never in a word.

public extension Story {
    static let films: [Story] = [
        Story(id: "subject", title: "Haji Agha: The Subject", logline: "A film director looks for a subject. A friend has found one: his future father-in-law, who hates the cinema.", genre: "Silent comedy",
              parts: ["a": "The Director, who finds nothing", "b": "Parviz, who wants to marry Parvin"], scenes: [subjectDesk], look: "nitrate"),
    ] + furtherFilms

    private static let subjectDesk = ScriptScene(
        id: "subject1", set: "bureau", heading: "INT. THE FILM COMPANY, DIRECTOR’S ROOM — DAY", action: "Printed cotton on the wall, paper on the table. The DIRECTOR stands behind it with his head against the wall. PARVIZ comes in, makes him sit down and sits down beside him. In the corner somebody types.",
        hour: 11, mood: .day, marks: ["a": "wall", "b": "door"], beats: [
            p("a", 3.0, .sad),
            w("b", "beside", .nervous),
            l("b", "Why are you beating your head against the wall?", .nervous),
            w("a", "desk", .sad),
            w("b", "guest", .warm),
            l("a", "I want to get a subject out of my brain.", .sad),
            p("b", 2.6, .suspicious),
            l("b", "I have found the subject that you wanted. Haji Agha, Parvin’s father, dislikes the cinema. How about making a film of him?", .amused),
            p("a", 1.8, .suspicious),
            l("b", "If we could film Haji Agha without his noticing it, and he then sees himself on the screen, I think we shall succeed.", .determined),
            p("a", 2.8, .determined),
            l("a", "Well done, Parviz … “Haji Agha, the Cinema Actor” – what could be better.", .amused),
            p("a", 4.6, .warm),
            l("a", "Go and bring Haji Agha quickly to the place where we film.", .determined),
            p("b", 1.4, .warm),
            w("b", "beside", .afraid),
            l("b", "It has caught fire … Bring water, quickly!", .afraid),
        ]
    )
}

extension FilmSource {
    /// By the id of the story.
    static let byStory: [String: FilmSource] = ["subject": haji].merging(furtherFilms) { mine, _ in mine }

    static let haji = FilmSource(
        "haji", writers: "Written by Ovanes Ohanian, who directed it and plays the director himself.", language: .persian,
        freedom: "Iran protects a film for thirty years after it was first shown, and a script for fifty years after its writer has died. Ohanian died in 1961 at the latest. Iran and the United States have no treaty about copyright.",
        witness: "Read from the cards of the film. A card stands there in Persian and, after it, in Russian and French.", isSilent: true
    )
}

extension Critics {
    /// Who the parts need, by story and part.
    static let needs: [String: [String: Need]] = [
        "subject": ["a": (40, 0.55, 0.35, 0.45), "b": (28, 0.75, 0.3, 0.45)],
    ].merging(furtherNeeds) { mine, _ in mine }
}

extension Staging {
    /// By the id of the scene. The acts are what one sees in the film.
    static let films: [String: Staging] = [
        "subject1": Staging(moves: [], wants: [
            "a": "You are the Director. You have a camera, a company and no idea. You want one before this wall gives way.",
            "b": "You are Parviz. You want to marry Parvin, and her father is in the way. You want this film to be made.",
        ], acts: [
            // He beats his head against the wall.
            0: Act(again: 1.15, lean: 0.95, rise: 0.45, looks: SIMD3(0.35, 0.9, -2.3)),
            // Parviz takes him by the shoulders.
            2: Act(lean: 0.12, left: SIMD3(0.14, 1.34, 0.6), right: SIMD3(-0.16, 1.3, 0.56)),
            5: Act("gestic_talk_excited_01", from: 4.4), 6: Act(lean: 0.5, looks: SIMD3(0.3, 0.75, -0.6)), 7: Act("gestic_talk_excited_01", from: 9), 8: Act("sit_chair_gestic_thoughtful", from: 3), 9: Act("gestic_talk_cool", from: 9),
            // He thinks, and his head goes down on the table.
            10: Act(lean: 0.85, looks: SIMD3(-0.2, 0.7, -0.5)), 11: Act("claphands_01", from: 0.4),
            // He writes it down at once.
            12: Act(lean: 0.62, looks: SIMD3(-0.15, 0.75, -0.7)), 13: Act("gestic_talk_left_01", from: 6), 14: Act(lean: 0.3), 16: Act("gestic_talk_excited_01", from: 2),
        ], averted: ["a"], rests: [
            "desk": Act(lean: 0.36, left: SIMD3(0.2, 0.785, 0.34), right: SIMD3(-0.04, 0.785, 0.36)),
            "guest": Act(lean: 0.3, left: SIMD3(0.12, 0.785, 0.36), right: SIMD3(-0.16, 0.785, 0.33)),
        ], extras: [
            Extra("typist", "The typist, who works too much", played: "julian", at: "typist", [
                0: Act("work_table", from: 1, lean: 0.25, looks: SIMD3(-1.9, 0.85, -1.4)),
                12: Act(lean: 1.25, left: SIMD3(0.12, 0.78, 0.5), right: SIMD3(-0.2, 0.78, 0.45), looks: SIMD3(-1.85, 0.3, -1.3)),
            ]),
        ]),
    ].merging(furtherFilms) { mine, _ in mine }
}

extension Original {
    /// By the id of the scene.
    static let scenes: [String: Original] = [
        "subject1": Original(
            from: 491, to: 648.5,
            views: [
                View("Both behind the table", .master, from: SIMD3(0.05, 1.32, 1.05), to: SIMD3(0.05, 1.17, -1.22), lens: 40),
                View("The Director at the wall", .closeA, from: SIMD3(0.02, 1.32, 1.05), to: SIMD3(-0.05, 1.20, -1.6), lens: 38),
                View("The corner where somebody types", .insert, from: SIMD3(-0.7, 1.5, 0.75), to: SIMD3(-2.07, 1.22, -1.5), lens: 38),
                View("Both, from the left", .overB, from: SIMD3(-1.0, 1.36, 0.62), to: SIMD3(0.42, 1.12, -1.3), lens: 32),
                View("The typist, worn out", .insert, from: SIMD3(-2.52, 1.16, -0.42), to: SIMD3(-1.6, 1.0, -1.6), lens: 45),
                View("Parviz takes him by the shoulders", .master, from: SIMD3(0.1, 1.5, 1.35), to: SIMD3(-0.03, 1.4, -1.65), lens: 32),
            ],
            cuts: [
                Cut(.opening, 1, film: 491.5),
                Cut(.during(2), 5, film: 495, why: "He takes him by the shoulders. A touch needs both people in the picture, and so the film shows both."), Cut(.before(5, 0.8), 0, film: 501.5),
                Cut(.after(5, 0.1), 2, film: 516, why: "He looks for a subject, and in the corner somebody works. The film looks away for a moment, and gets a joke ready."), Cut(.before(7, 0.4), 0, film: 519.5),
                Cut(.after(11, 0.9), 2, film: 607.5),
                Cut(.after(11, 2.6), 4, film: 611, why: "There is the joke. One man has found his idea, and the other one has worked until he fell over."), Cut(.before(13, 0.7), 3, film: 614.5), Cut(.after(13, 0.5), 4, film: 641), Cut(.before(16, 1.1), 3, film: 643),
            ],
            cards: [2: 3, 5: 3.5, 7: 7.5, 9: 8.7, 11: 5, 13: 3.5, 16: 2.5], brightness: 0.75
        ),
    ].merging(furtherFilms) { mine, _ in mine }
}
