import Darwin
import Foundation
import IOKit
import IOKit.ps

public struct SystemReadingError: Error, CustomStringConvertible, Equatable {
    public var description: String
}

public struct CPUTicks: Equatable {
    public var busy: UInt64
    public var total: UInt64
}

public enum MemoryPressure: String {
    case normal = "Normal", warning = "Warning", critical = "Critical"
}

public struct MemoryReading: Equatable {
    public var apps: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    public var cached: UInt64
    public var swapUsed: UInt64
    public var total: UInt64
    public var pressure: MemoryPressure
    public var used: UInt64 { apps + wired + compressed }
}

public struct StorageReading: Equatable {
    public var total: Int64
    public var available: Int64
    public var free: Int64
    public var volumeName: String
}

public enum PowerState {
    case charging, charged, onBattery, pluggedInNotCharging
}

public struct BatteryReading: Equatable {
    public var percent: Int
    public var state: PowerState
    public var minutes: Int?
    public var cycles: Int
}

public struct CoreGroup: Equatable {
    public var name: String
    public var count: Int
}

public struct MachineFacts: Equatable {
    public var chip: String
    public var macOS: String
    public var coreGroups: [CoreGroup]
    public var memoryTotal: UInt64
}

public struct SystemReading: Equatable {
    public var cores: [Double]?
    public var loadAverage: [Double]
    public var memory: MemoryReading
    public var storage: StorageReading
    public var battery: BatteryReading?
    public var bootDate: Date

    public init(cores: [Double]?, loadAverage: [Double], memory: MemoryReading, storage: StorageReading, battery: BatteryReading?, bootDate: Date) {
        self.cores = cores
        self.loadAverage = loadAverage
        self.memory = memory
        self.storage = storage
        self.battery = battery
        self.bootDate = bootDate
    }
}

public enum SystemInfo {
    public static func shares(from before: [CPUTicks], to after: [CPUTicks]) throws -> [Double] {
        guard before.count == after.count else {
            throw SystemReadingError(description: "the number of cores changed from \(before.count) to \(after.count)")
        }
        return zip(before, after).map { old, new in
            guard new.total > old.total, new.busy >= old.busy else { return 0 }
            return Double(new.busy - old.busy) / Double(new.total - old.total)
        }
    }

    public static func items(_ reading: SystemReading, facts: MachineFacts, now: Date, timeZone: TimeZone) -> [ProviderItem] {
        func item(_ title: String, _ subtitle: String?, _ icon: String, _ detail: [DetailBlock]) -> ProviderItem {
            ProviderItem(
                title: title, subtitle: subtitle, icon: icon, tone: "mac",
                action: .action(Action(kind: .copy, value: title, label: ActionKind.copy.defaultLabel)), alt: nil, detail: detail
            )
        }
        func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
        func memorySize(_ bytes: UInt64) -> String {
            let text = String(format: "%.1f", Double(bytes) / 1_073_741_824)
            return (text.hasSuffix(".0") ? String(text.dropLast(2)) : text) + " GB"
        }
        func storageSize(_ bytes: Int64) -> Int { Int((Double(bytes) / 1_000_000_000).rounded()) }
        func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }

        let machine: [DetailBlock] = [
            .label(title: "Chip", text: facts.chip),
            .label(title: "Cores", text: facts.coreGroups.map { "\($0.count) \($0.name)" }.joined(separator: ", ")),
            .label(title: "Load average", text: reading.loadAverage.map { String(format: "%.2f", $0) }.joined(separator: ", ")),
        ]
        var items: [ProviderItem]
        if let cores = reading.cores, let busiest = cores.max() {
            let average = cores.reduce(0, +) / Double(cores.count)
            items = [item(
                "CPU \(percent(average))", "Average of \(cores.count) cores, busiest at \(percent(busiest))", "cpu",
                [.meter(title: "All \(cores.count) cores", text: percent(average), value: average), .meter(title: "Busiest core", text: percent(busiest), value: busiest), .separator]
                    + machine
            )]
        } else {
            items = [item("CPU", "Measuring", "cpu", machine)]
        }

        let memory = reading.memory
        func memoryShare(_ bytes: UInt64) -> Double { Double(bytes) / Double(memory.total) }
        items.append(item(
            "Memory \(memorySize(memory.used)) of \(memorySize(memory.total))", "\(percent(memoryShare(memory.used))) used", "memorychip",
            [
                .meter(title: "Used", text: memorySize(memory.used), value: memoryShare(memory.used)),
                .meter(title: "Apps", text: memorySize(memory.apps), value: memoryShare(memory.apps)),
                .meter(title: "Wired", text: memorySize(memory.wired), value: memoryShare(memory.wired)),
                .meter(title: "Compressed", text: memorySize(memory.compressed), value: memoryShare(memory.compressed)),
                .separator,
                .label(title: "Cached files", text: memorySize(memory.cached)),
                .label(title: "Swap used", text: memorySize(memory.swapUsed)),
                .label(title: "Pressure", text: memory.pressure.rawValue),
            ]
        ))

        let storage = reading.storage
        let used = storage.total - storage.available
        let usedShare = Double(used) / Double(storage.total)
        items.append(item(
            "Storage \(storageSize(used))/\(storageSize(storage.total)) GB - \(storageSize(storage.available)) GB available",
            nil, "internaldrive",
            [
                .meter(title: "Used", text: "\(storageSize(used)) GB", value: usedShare),
                .separator,
                .label(title: "Available", text: "\(storageSize(storage.available)) GB"),
                .label(title: "Free", text: "\(storageSize(storage.free)) GB"),
                .label(title: "macOS can clear", text: "\(storageSize(storage.available - storage.free)) GB"),
                .label(title: "Volume", text: storage.volumeName),
            ]
        ))

        if let battery = reading.battery {
            let status: String
            var time: (summary: String, title: String, text: String)?
            switch battery.state {
            case .charging:
                status = "Charging"
                if let minutes = battery.minutes { time = ("\(clock(minutes)) until full", "Time to full", clock(minutes)) }
            case .onBattery:
                status = "On battery"
                if let minutes = battery.minutes { time = ("\(clock(minutes)) remaining", "Time remaining", clock(minutes)) }
            case .charged:
                status = "Charged"
            case .pluggedInNotCharging:
                status = "Plugged in, not charging"
            }
            var detail: [DetailBlock] = [.meter(title: "Charge", text: "\(battery.percent)%", value: Double(battery.percent) / 100), .separator, .label(title: "Status", text: status)]
            if let time { detail.append(.label(title: time.title, text: time.text)) }
            detail.append(.label(title: "Cycles", text: "\(battery.cycles)"))
            items.append(item(
                "Battery \(battery.percent)%", ([status] + [time?.summary].compactMap { $0 }).joined(separator: ", "), "battery.75percent", detail
            ))
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let booted = formatter.string(from: reading.bootDate)
        let seconds = Int(now.timeIntervalSince(reading.bootDate))
        let uptime = seconds >= 86400 ? "\(seconds / 86400) d \(seconds % 86400 / 3600) h" : "\(seconds / 3600) h \(seconds % 3600 / 60) min"
        items.append(item(
            "Up \(uptime)", "Since \(booted)", "clock.arrow.circlepath",
            [
                .label(title: "Booted", text: booted),
                .label(title: "macOS", text: facts.macOS),
                .label(title: "Chip", text: facts.chip),
                .label(title: "Memory", text: memorySize(facts.memoryTotal)),
            ]
        ))
        return items
    }
}

public enum SystemReadings {
    private static let host = mach_host_self()

    private static func failure(_ what: String) -> SystemReadingError {
        SystemReadingError(description: "\(what) failed: \(String(cString: strerror(errno)))")
    }

    private static func sysctlString(_ name: String) throws -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0 else { throw failure("sysctl \(name)") }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { throw failure("sysctl \(name)") }
        return String(cString: buffer)
    }

    private static func sysctlValue<Value>(_ name: String, _ initial: Value) throws -> Value {
        var value = initial
        var size = MemoryLayout<Value>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { throw failure("sysctl \(name)") }
        return value
    }

    public static func cpuTicks() throws -> [CPUTicks] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { throw SystemReadingError(description: "host_processor_info failed with \(result)") }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)) }
        return (0..<Int(count)).map { core in
            func ticks(_ state: Int32) -> UInt64 { UInt64(UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)])) }
            let busy = ticks(CPU_STATE_USER) + ticks(CPU_STATE_SYSTEM) + ticks(CPU_STATE_NICE)
            return CPUTicks(busy: busy, total: busy + ticks(CPU_STATE_IDLE))
        }
    }

    public static func memory() throws -> MemoryReading {
        var stats = vm_statistics64()
        var size = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) { host_statistics64(host, HOST_VM_INFO64, $0, &size) }
        }
        guard result == KERN_SUCCESS else { throw SystemReadingError(description: "host_statistics64 failed with \(result)") }
        let page = UInt64(vm_kernel_page_size)
        let pressure: MemoryPressure
        switch try sysctlValue("kern.memorystatus_vm_pressure_level", Int32(0)) {
        case 1: pressure = .normal
        case 2: pressure = .warning
        case 4: pressure = .critical
        case let level: throw SystemReadingError(description: "kern.memorystatus_vm_pressure_level is \(level), expected 1, 2 or 4")
        }
        return MemoryReading(
            apps: (UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count)) * page,
            wired: UInt64(stats.wire_count) * page,
            compressed: UInt64(stats.compressor_page_count) * page,
            cached: (UInt64(stats.external_page_count) + UInt64(stats.purgeable_count)) * page,
            swapUsed: try sysctlValue("vm.swapusage", xsw_usage()).xsu_used,
            total: ProcessInfo.processInfo.physicalMemory,
            pressure: pressure
        )
    }

    public static func storage() throws -> StorageReading {
        let values = try URL(fileURLWithPath: "/").resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey, .volumeNameKey,
        ])
        guard let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacityForImportantUsage,
              let free = values.volumeAvailableCapacity, let name = values.volumeName else {
            throw SystemReadingError(description: "the startup disk gave no capacity or name")
        }
        return StorageReading(total: Int64(total), available: available, free: Int64(free), volumeName: name)
    }

    public static func battery() throws -> BatteryReading? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        let descriptions = sources.compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
        guard let description = descriptions.first(where: { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }) else { return nil }
        guard let current = description[kIOPSCurrentCapacityKey] as? Int, let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0,
              let source = description[kIOPSPowerSourceStateKey] as? String else {
            throw SystemReadingError(description: "the battery gave no capacity or power source")
        }
        let state: PowerState
        var minutes: Int?
        if description[kIOPSIsChargingKey] as? Bool == true {
            state = .charging
            minutes = description[kIOPSTimeToFullChargeKey] as? Int
        } else if source == kIOPSACPowerValue {
            state = description[kIOPSIsChargedKey] as? Bool == true ? .charged : .pluggedInNotCharging
        } else {
            state = .onBattery
            minutes = description[kIOPSTimeToEmptyKey] as? Int
        }
        if let known = minutes, known < 0 { minutes = nil }

        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { throw SystemReadingError(description: "AppleSmartBattery is missing from the I/O Registry") }
        defer { IOObjectRelease(service) }
        guard let cycles = IORegistryEntryCreateCFProperty(service, "CycleCount" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int else {
            throw SystemReadingError(description: "AppleSmartBattery has no CycleCount")
        }
        return BatteryReading(percent: Int((Double(current) / Double(maximum) * 100).rounded()), state: state, minutes: minutes, cycles: cycles)
    }

    public static func bootDate() throws -> Date {
        let boot = try sysctlValue("kern.boottime", timeval())
        return Date(timeIntervalSince1970: TimeInterval(boot.tv_sec) + TimeInterval(boot.tv_usec) / 1_000_000)
    }

    public static func loadAverage() throws -> [Double] {
        var values = [Double](repeating: 0, count: 3)
        guard getloadavg(&values, 3) == 3 else { throw SystemReadingError(description: "getloadavg failed") }
        return values
    }

    public static func facts() throws -> MachineFacts {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let number = version.patchVersion == 0 ? "\(version.majorVersion).\(version.minorVersion)" : "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        let levels = try sysctlValue("hw.nperflevels", Int32(0))
        let groups = try (0..<Int(levels)).map {
            CoreGroup(name: try sysctlString("hw.perflevel\($0).name"), count: Int(try sysctlValue("hw.perflevel\($0).logicalcpu", Int32(0))))
        }
        return MachineFacts(
            chip: try sysctlString("machdep.cpu.brand_string"), macOS: "\(number) (\(try sysctlString("kern.osversion")))",
            coreGroups: groups, memoryTotal: ProcessInfo.processInfo.physicalMemory
        )
    }
}
