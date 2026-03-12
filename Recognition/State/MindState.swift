import Foundation

enum MindState: Int, CaseIterable, Comparable {
    case agitated = 0    // chaotic, fast, grasping
    case restless = 1    // moving but not settled
    case present = 2     // here, aware, body felt
    case still = 3       // quiet, membrane barely moving
    case open = 4        // receptive, the own tone

    var label: String {
        switch self {
        case .agitated: "agitated"
        case .restless: "restless"
        case .present: "present"
        case .still: "still"
        case .open: "open"
        }
    }

    /// How chaotic the membrane should look (1.0 = max chaos)
    var membraneEnergy: Float {
        switch self {
        case .agitated: 0.9
        case .restless: 0.6
        case .present: 0.3
        case .still: 0.08
        case .open: 0.02
        }
    }

    /// How much dust is visually emphasized
    var dustVisibility: Float {
        switch self {
        case .agitated: 1.0
        case .restless: 0.7
        case .present: 0.4
        case .still: 0.15
        case .open: 0.0
        }
    }

    /// Damping factor for wave equation (higher = waves persist longer)
    var damping: Float {
        switch self {
        case .agitated: 0.999
        case .restless: 0.997
        case .present: 0.993
        case .still: 0.985
        case .open: 0.97
        }
    }

    static func < (lhs: MindState, rhs: MindState) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
