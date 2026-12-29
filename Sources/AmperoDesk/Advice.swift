import Foundation

/// Simple, one-click setups for using the Ampero Control with an Ampero II Stomp.
/// Each goal points at a prepared Stomp template so the user does not have to
/// build four footswitches and MIDI messages by hand.
struct StompGoal: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let why: String
    let icon: String
    let templateID: String
    let isRecommended: Bool

    static let all: [StompGoal] = [
        StompGoal(
            id: "easy",
            title: "Easy patch setup",
            subtitle: "Patch − · Patch + · Stomp/Patch mode · Tap tempo",
            why: "Best first setup. Change patches, switch what the Stomp footswitches do, and tap tempo from four switches.",
            icon: "bolt.fill",
            templateID: "stomp-live",
            isRecommended: true
        ),
        StompGoal(
            id: "scenes",
            title: "Scenes 1–4",
            subtitle: "Scene 1 · Scene 2 · Scene 3 · Scene 4",
            why: "Good for one song. Each switch picks a scene in the current patch.",
            icon: "square.stack.3d.up.fill",
            templateID: "stomp-scenes",
            isRecommended: false
        ),
        StompGoal(
            id: "fx",
            title: "FX on and off",
            subtitle: "Toggle slots A1 · A2 · A3 · A4",
            why: "Good for building a tone. Each switch turns one effect block on or off.",
            icon: "slider.vertical.3",
            templateID: "stomp-fx",
            isRecommended: false
        ),
        StompGoal(
            id: "footswitches",
            title: "FS 1–3 + Tuner",
            subtitle: "FS 1 slot · FS 2 slot · FS 3 slot · Tuner",
            why: "Turn the effects on FS 1, FS 2 and FS 3 of the Stomp on and off, and open the Tuner.",
            icon: "hand.tap.fill",
            templateID: "stomp-footswitches",
            isRecommended: false
        ),
        StompGoal(
            id: "navigate",
            title: "Browse patches",
            subtitle: "Bank − · Bank + · Patch − · Tap tempo",
            why: "Good for finding patches. Jump banks, step patches, and set tempo.",
            icon: "arrow.left.arrow.right",
            templateID: "stomp-navigate",
            isRecommended: false
        ),
        StompGoal(
            id: "looper",
            title: "Use the looper",
            subtitle: "Record · Play/Stop · Undo/Redo · Clear",
            why: "Good for practice and solo work. All four looper controls on the Control.",
            icon: "repeat",
            templateID: "stomp-looper",
            isRecommended: false
        ),
        StompGoal(
            id: "tune",
            title: "Tune, tap and switch",
            subtitle: "Tuner · Record · Play/Stop · Tap tempo",
            why: "A simple stage setup. Tune, use the looper, and set tempo.",
            icon: "waveform",
            templateID: "stomp-studio",
            isRecommended: false
        )
    ]

    static func template(for goal: StompGoal) -> ControlTemplate? {
        ControlTemplate.all.first { $0.id == goal.templateID }
    }
}
