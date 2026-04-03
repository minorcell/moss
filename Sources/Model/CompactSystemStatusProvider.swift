import Darwin
import Foundation
import IOKit.ps

struct CompactSystemStatusSnapshot: Sendable {
    let symbolName: String
    let valueText: String
    let accessibilityLabel: String
}

enum CompactSystemStatusProvider {
    static func snapshot(for option: CompactSystemStatusOption, now: Date = .now) -> CompactSystemStatusSnapshot {
        switch option {
        case .clock:
            return clockSnapshot(now: now)
        case .battery:
            return batterySnapshot()
        case .cpuLoad:
            return cpuSnapshot()
        case .memory:
            return memorySnapshot()
        }
    }

    private static func clockSnapshot(now: Date) -> CompactSystemStatusSnapshot {
        let time = now.formatted(date: .omitted, time: .shortened)
        return CompactSystemStatusSnapshot(
            symbolName: "clock",
            valueText: time,
            accessibilityLabel: "Current time \(time)"
        )
    }

    private static func batterySnapshot() -> CompactSystemStatusSnapshot {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return CompactSystemStatusSnapshot(
                symbolName: "powerplug",
                valueText: "AC",
                accessibilityLabel: "Battery status unavailable"
            )
        }

        let sourceList = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]

        for source in sourceList {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let current = description[kIOPSCurrentCapacityKey as String] as? Int,
                  let maxCapacity = description[kIOPSMaxCapacityKey as String] as? Int,
                  maxCapacity > 0 else {
                continue
            }

            let percent = Int((Double(current) / Double(maxCapacity) * 100).rounded())
            let isCharging = description[kIOPSIsChargingKey as String] as? Bool ?? false
            let sourceState = description[kIOPSPowerSourceStateKey as String] as? String
            let onAC = sourceState == (kIOPSACPowerValue as String)

            let symbolName: String
            if isCharging {
                symbolName = "bolt.fill"
            } else if percent >= 75 {
                symbolName = "battery.100"
            } else if percent >= 50 {
                symbolName = "battery.75"
            } else if percent >= 25 {
                symbolName = "battery.50"
            } else {
                symbolName = "battery.25"
            }

            let displayPercent = Swift.max(0, Swift.min(percent, 100))
            let display = "\(displayPercent)%"
            let stateLabel = onAC ? "on power adapter" : "on battery"
            return CompactSystemStatusSnapshot(
                symbolName: symbolName,
                valueText: display,
                accessibilityLabel: "Battery \(display), \(stateLabel)"
            )
        }

        return CompactSystemStatusSnapshot(
            symbolName: "powerplug",
            valueText: "AC",
            accessibilityLabel: "Power adapter status"
        )
    }

    private static func cpuSnapshot() -> CompactSystemStatusSnapshot {
        var loads = [Double](repeating: 0, count: 3)
        let loadedCount = getloadavg(&loads, Int32(loads.count))

        guard loadedCount > 0 else {
            return CompactSystemStatusSnapshot(
                symbolName: "cpu",
                valueText: "--",
                accessibilityLabel: "CPU load unavailable"
            )
        }

        let processorCount = max(ProcessInfo.processInfo.activeProcessorCount, 1)
        let normalized = max(0, loads[0] / Double(processorCount))
        let percent = Int((normalized * 100).rounded())
        let displayPercent = max(0, min(percent, 999))
        let display = "\(displayPercent)%"

        return CompactSystemStatusSnapshot(
            symbolName: "cpu",
            valueText: display,
            accessibilityLabel: "CPU load \(display)"
        )
    }

    private static func memorySnapshot() -> CompactSystemStatusSnapshot {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)

        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return CompactSystemStatusSnapshot(
                symbolName: "memorychip",
                valueText: "--",
                accessibilityLabel: "Memory usage unavailable"
            )
        }

        let usedPages = UInt64(stats.active_count) +
            UInt64(stats.inactive_count) +
            UInt64(stats.wire_count) +
            UInt64(stats.compressor_page_count)
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else {
            return CompactSystemStatusSnapshot(
                symbolName: "memorychip",
                valueText: "--",
                accessibilityLabel: "Memory usage unavailable"
            )
        }

        let pageSizeBytes = UInt64(pageSize)
        let used = usedPages * pageSizeBytes
        let total = ProcessInfo.processInfo.physicalMemory

        guard total > 0 else {
            return CompactSystemStatusSnapshot(
                symbolName: "memorychip",
                valueText: "--",
                accessibilityLabel: "Memory usage unavailable"
            )
        }

        let percent = Int((Double(used) / Double(total) * 100).rounded())
        let displayPercent = max(0, min(percent, 100))
        let display = "\(displayPercent)%"

        return CompactSystemStatusSnapshot(
            symbolName: "memorychip",
            valueText: display,
            accessibilityLabel: "Memory usage \(display)"
        )
    }
}
