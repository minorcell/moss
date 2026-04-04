import Darwin
import Foundation
import IOKit.ps

struct CompactSystemStatusSnapshot: Sendable {
    let symbolName: String
    let symbolVariableValue: Double?
    let isCharging: Bool
    let valueText: String
    let accessibilityLabel: String
}

@MainActor
enum CompactSystemStatusProvider {
    private static var previousNetworkSample: NetworkCounterSample?
    private static var previousCPUSample: CPUTickSample?

    static func snapshot(for option: CompactSystemStatusOption, now: Date = .now) -> CompactSystemStatusSnapshot {
        switch option {
        case .clock:
            return clockSnapshot(now: now)
        case .battery:
            return batterySnapshot()
        case .networkSpeed:
            return networkSpeedSnapshot(now: now)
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
            symbolVariableValue: nil,
            isCharging: false,
            valueText: time,
            accessibilityLabel: "Current time \(time)"
        )
    }

    private static func batterySnapshot() -> CompactSystemStatusSnapshot {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
            return CompactSystemStatusSnapshot(
                symbolName: "powerplug",
                symbolVariableValue: nil,
                isCharging: false,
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

            let displayPercent = Swift.max(0, Swift.min(percent, 100))
            let display = "\(displayPercent)%"
            let symbolName = batteryRangeSymbolName(for: displayPercent)
            let stateLabel = onAC ? "on power adapter" : "on battery"
            let chargeLabel = isCharging ? ", charging" : ""
            return CompactSystemStatusSnapshot(
                symbolName: symbolName,
                symbolVariableValue: nil,
                isCharging: isCharging,
                valueText: display,
                accessibilityLabel: "Battery \(display), \(stateLabel)\(chargeLabel)"
            )
        }

        return CompactSystemStatusSnapshot(
            symbolName: "powerplug",
            symbolVariableValue: nil,
            isCharging: false,
            valueText: "AC",
            accessibilityLabel: "Power adapter status"
        )
    }

    private static func networkSpeedSnapshot(now: Date) -> CompactSystemStatusSnapshot {
        guard let currentSample = readNetworkCounterSample(now: now) else {
            previousNetworkSample = nil
            return CompactSystemStatusSnapshot(
                symbolName: "network",
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Network speed unavailable"
            )
        }

        guard let previousSample = previousNetworkSample else {
            previousNetworkSample = currentSample
            return CompactSystemStatusSnapshot(
                symbolName: "network",
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Collecting network speed"
            )
        }

        previousNetworkSample = currentSample

        let interval = currentSample.date.timeIntervalSince(previousSample.date)
        guard interval > 0.05 else {
            return CompactSystemStatusSnapshot(
                symbolName: "network",
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Collecting network speed"
            )
        }

        let inboundDelta = currentSample.inboundBytes > previousSample.inboundBytes
            ? currentSample.inboundBytes - previousSample.inboundBytes
            : 0
        let outboundDelta = currentSample.outboundBytes > previousSample.outboundBytes
            ? currentSample.outboundBytes - previousSample.outboundBytes
            : 0

        let inboundBytesPerSecond = Double(inboundDelta) / interval
        let outboundBytesPerSecond = Double(outboundDelta) / interval
        let totalBytesPerSecond = inboundBytesPerSecond + outboundBytesPerSecond

        let display = formatBytesPerSecond(totalBytesPerSecond)
        let inboundLabel = formatBytesPerSecond(inboundBytesPerSecond)
        let outboundLabel = formatBytesPerSecond(outboundBytesPerSecond)

        return CompactSystemStatusSnapshot(
            symbolName: "network",
            symbolVariableValue: nil,
            isCharging: false,
            valueText: display,
            accessibilityLabel: "Network speed down \(inboundLabel), up \(outboundLabel)"
        )
    }

    private static func cpuSnapshot() -> CompactSystemStatusSnapshot {
        guard let currentSample = readCPUTickSample() else {
            previousCPUSample = nil
            return CompactSystemStatusSnapshot(
                symbolName: "cpu",
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "CPU usage unavailable"
            )
        }

        guard let previousSample = previousCPUSample else {
            previousCPUSample = currentSample
            return CompactSystemStatusSnapshot(
                symbolName: "cpu",
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Collecting CPU usage"
            )
        }

        previousCPUSample = currentSample

        let userTicks = currentSample.userTicks > previousSample.userTicks
            ? currentSample.userTicks - previousSample.userTicks
            : 0
        let systemTicks = currentSample.systemTicks > previousSample.systemTicks
            ? currentSample.systemTicks - previousSample.systemTicks
            : 0
        let idleTicks = currentSample.idleTicks > previousSample.idleTicks
            ? currentSample.idleTicks - previousSample.idleTicks
            : 0
        let niceTicks = currentSample.niceTicks > previousSample.niceTicks
            ? currentSample.niceTicks - previousSample.niceTicks
            : 0

        let totalTicks = userTicks + systemTicks + idleTicks + niceTicks
        guard totalTicks > 0 else {
            return CompactSystemStatusSnapshot(
                symbolName: "cpu",
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Collecting CPU usage"
            )
        }

        let busyTicks = userTicks + systemTicks + niceTicks
        let usage = Double(busyTicks) / Double(totalTicks)
        let percent = Int((usage * 100).rounded())
        let displayPercent = max(0, min(percent, 100))
        let display = "\(displayPercent)%"

        return CompactSystemStatusSnapshot(
            symbolName: "cpu",
            symbolVariableValue: nil,
            isCharging: false,
            valueText: display,
            accessibilityLabel: "CPU usage \(display)"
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
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Memory usage unavailable"
            )
        }

        let activePages = UInt64(max(Int64(stats.active_count) - Int64(stats.speculative_count), 0))
        let usedPages = activePages +
            UInt64(stats.wire_count) +
            UInt64(stats.compressor_page_count)
        var pageSize: vm_size_t = 0
        guard host_page_size(mach_host_self(), &pageSize) == KERN_SUCCESS else {
            return CompactSystemStatusSnapshot(
                symbolName: "memorychip",
                symbolVariableValue: nil,
                isCharging: false,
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
                symbolVariableValue: nil,
                isCharging: false,
                valueText: "--",
                accessibilityLabel: "Memory usage unavailable"
            )
        }

        let percent = Int((Double(used) / Double(total) * 100).rounded())
        let displayPercent = max(0, min(percent, 100))
        let display = "\(displayPercent)%"

        return CompactSystemStatusSnapshot(
            symbolName: "memorychip",
            symbolVariableValue: nil,
            isCharging: false,
            valueText: display,
            accessibilityLabel: "Memory usage \(display)"
        )
    }

    private static func readCPUTickSample() -> CPUTickSample? {
        var cpuInfo = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size
        )

        let result = withUnsafeMutablePointer(to: &cpuInfo) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, rebound, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return nil
        }

        return CPUTickSample(
            userTicks: UInt64(cpuInfo.cpu_ticks.0),
            systemTicks: UInt64(cpuInfo.cpu_ticks.1),
            idleTicks: UInt64(cpuInfo.cpu_ticks.2),
            niceTicks: UInt64(cpuInfo.cpu_ticks.3)
        )
    }

    private static func readNetworkCounterSample(now: Date) -> NetworkCounterSample? {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else {
            return nil
        }
        defer {
            freeifaddrs(pointer)
        }

        var inboundBytes: UInt64 = 0
        var outboundBytes: UInt64 = 0

        var current: UnsafeMutablePointer<ifaddrs>? = first
        while let node = current {
            let flags = Int32(node.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            guard isUp, isRunning, isLoopback == false else {
                current = node.pointee.ifa_next
                continue
            }

            if let interfaceData = node.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                inboundBytes += UInt64(interfaceData.pointee.ifi_ibytes)
                outboundBytes += UInt64(interfaceData.pointee.ifi_obytes)
            }

            current = node.pointee.ifa_next
        }

        return NetworkCounterSample(
            date: now,
            inboundBytes: inboundBytes,
            outboundBytes: outboundBytes
        )
    }

    private static func formatBytesPerSecond(_ bytesPerSecond: Double) -> String {
        var value = Swift.max(0, bytesPerSecond)
        let units = ["B/s", "KB/s", "MB/s", "GB/s"]
        var unitIndex = 0

        while value >= 1024, unitIndex < units.count - 1 {
            value /= 1024
            unitIndex += 1
        }

        let formatted: String
        if unitIndex == 0 || value >= 100 {
            formatted = value.formatted(.number.precision(.fractionLength(0)))
        } else {
            formatted = value.formatted(.number.precision(.fractionLength(1)))
        }

        return "\(formatted)\(units[unitIndex])"
    }

    private static func batteryRangeSymbolName(for percent: Int) -> String {
        switch percent {
        case ...25:
            return "battery.25"
        case 26...50:
            return "battery.50"
        case 51...75:
            return "battery.75"
        default:
            return "battery.100"
        }
    }
}

private struct NetworkCounterSample {
    let date: Date
    let inboundBytes: UInt64
    let outboundBytes: UInt64
}

private struct CPUTickSample {
    let userTicks: UInt64
    let systemTicks: UInt64
    let idleTicks: UInt64
    let niceTicks: UInt64
}
