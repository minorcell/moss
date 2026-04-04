import Foundation

enum KeyboardTriggerMode: String, CaseIterable, Identifiable, Sendable {
    case disabled
    case functionKey = "function_key"
    case optionKey = "option_key"
    case controlKey = "control_key"

    static var defaultOption: KeyboardTriggerMode {
        .functionKey
    }

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .disabled:
            return "Off"
        case .functionKey:
            return "Hold Fn"
        case .optionKey:
            return "Hold Option"
        case .controlKey:
            return "Hold Control"
        }
    }
}

enum KeyboardTriggerTiming: String, CaseIterable, Identifiable, Sendable {
    case immediate
    case normal = "default"
    case extended

    static var defaultOption: KeyboardTriggerTiming {
        .normal
    }

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .immediate:
            return "Immediate"
        case .normal:
            return "Default"
        case .extended:
            return "Extended"
        }
    }

    var triggerDuration: Duration {
        switch self {
        case .immediate:
            return .zero
        case .normal:
            return .milliseconds(350)
        case .extended:
            return .milliseconds(700)
        }
    }
}
