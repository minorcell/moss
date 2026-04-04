import Foundation

enum CompactSystemStatusOption: String, CaseIterable, Identifiable, Sendable {
    case clock
    case battery
    case networkSpeed = "network_speed"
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
        case .networkSpeed:
            return "Network"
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
            return .seconds(5)
        case .networkSpeed:
            return .seconds(3)
        case .cpuLoad:
            return .seconds(3)
        case .memory:
            return .seconds(3)
        }
    }
}
