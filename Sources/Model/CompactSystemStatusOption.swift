import Foundation

enum CompactSystemStatusOption: String, CaseIterable, Identifiable, Sendable {
    case clock
    case battery
    case cpuLoad = "cpu_load"
    case memory

    static var defaultOption: CompactSystemStatusOption {
        .clock
    }

    var id: String {
        rawValue
    }

    var displayName: String {
        switch self {
        case .clock:
            return "Clock"
        case .battery:
            return "Battery"
        case .cpuLoad:
            return "CPU"
        case .memory:
            return "Memory"
        }
    }

    var refreshInterval: Duration {
        switch self {
        case .clock:
            return .seconds(1)
        case .battery:
            return .seconds(30)
        case .cpuLoad, .memory:
            return .seconds(3)
        }
    }
}
