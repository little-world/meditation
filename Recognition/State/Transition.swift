import Foundation

/// A single instruction the app gives to guide you toward stillness.
struct Transition: Identifiable {
    let id = UUID()
    let instruction: String
    let kind: Kind
    let duration: TimeInterval?  // nil = until detected
    let hapticPattern: HapticPattern

    enum Kind {
        case physical    // stand up, walk, lie down
        case breath      // breathing exercise
        case attention   // feel your feet, touch something cold
        case surrender   // put phone down, close eyes
        case silence     // do nothing — the app disappears
    }

    enum HapticPattern {
        case heartbeat(bpm: Double)
        case breathe(inhale: TimeInterval, exhale: TimeInterval)
        case tap
        case doubleTap
        case longFade
        case none
    }
}

/// All possible transitions between states.
struct TransitionLibrary {

    // MARK: - Agitated → Restless

    static let agitatedToRestless: [Transition] = [
        Transition(
            instruction: "Stand up.",
            kind: .physical,
            duration: nil,  // detected via accelerometer
            hapticPattern: .doubleTap
        ),
        Transition(
            instruction: "Take three deep breaths.",
            kind: .breath,
            duration: 18,
            hapticPattern: .breathe(inhale: 4, exhale: 5)
        ),
        Transition(
            instruction: "Walk to the nearest window.",
            kind: .physical,
            duration: nil,
            hapticPattern: .tap
        ),
        Transition(
            instruction: "Shake your hands for ten seconds.",
            kind: .physical,
            duration: 10,
            hapticPattern: .heartbeat(bpm: 120)
        ),
        Transition(
            instruction: "Put both feet flat on the floor.",
            kind: .attention,
            duration: 10,
            hapticPattern: .tap
        ),
    ]

    // MARK: - Restless → Present

    static let restlessToPresent: [Transition] = [
        Transition(
            instruction: "Stand still. Feel your weight.",
            kind: .attention,
            duration: 15,
            hapticPattern: .breathe(inhale: 4, exhale: 6)
        ),
        Transition(
            instruction: "Sit down.",
            kind: .physical,
            duration: nil,
            hapticPattern: .tap
        ),
        Transition(
            instruction: "Touch something cold.",
            kind: .attention,
            duration: 10,
            hapticPattern: .tap
        ),
        Transition(
            instruction: "Listen. What do you hear?",
            kind: .attention,
            duration: 15,
            hapticPattern: .none
        ),
        Transition(
            instruction: "Feel the phone in your hand. Its weight. Its temperature.",
            kind: .attention,
            duration: 10,
            hapticPattern: .longFade
        ),
    ]

    // MARK: - Present → Still

    static let presentToStill: [Transition] = [
        Transition(
            instruction: "Lay your phone face down.",
            kind: .surrender,
            duration: nil,
            hapticPattern: .breathe(inhale: 5, exhale: 7)
        ),
        Transition(
            instruction: "Close your eyes.",
            kind: .surrender,
            duration: 60,
            hapticPattern: .breathe(inhale: 5, exhale: 8)
        ),
        Transition(
            instruction: "Lie down.",
            kind: .physical,
            duration: nil,
            hapticPattern: .longFade
        ),
        Transition(
            instruction: "Follow the vibration. Nothing else.",
            kind: .breath,
            duration: 45,
            hapticPattern: .breathe(inhale: 6, exhale: 8)
        ),
    ]

    // MARK: - Still → Open

    static let stillToOpen: [Transition] = [
        Transition(
            instruction: "",  // no instruction — silence
            kind: .silence,
            duration: nil,
            hapticPattern: .none
        ),
    ]

    /// Returns appropriate transitions for moving from current state toward stillness.
    static func transitions(from state: MindState) -> [Transition] {
        switch state {
        case .agitated: agitatedToRestless
        case .restless: restlessToPresent
        case .present: presentToStill
        case .still: stillToOpen
        case .open: []  // nowhere to go — you're here
        }
    }
}
