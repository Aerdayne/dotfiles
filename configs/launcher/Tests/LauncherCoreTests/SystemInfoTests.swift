import Foundation
import Testing
@testable import LauncherCore

private let gibibyte = 1_073_741_824.0
private let utc = TimeZone(identifier: "UTC")!
private let boot = DateComponents(calendar: Calendar(identifier: .gregorian), timeZone: utc, year: 2026, month: 12, day: 10, hour: 16, minute: 49, second: 10).date!

private let facts = MachineFacts(
    chip: "Apple M5 Pro", macOS: "27.2.1 (26C123)",
    coreGroups: [CoreGroup(name: "Super", count: 6), CoreGroup(name: "Performance", count: 12)],
    memoryTotal: UInt64(48 * gibibyte)
)

private func bytes(_ gigabytes: Double) -> UInt64 { UInt64(gigabytes * gibibyte) }

private func reading(cores: [Double]? = Array(repeating: 0.10, count: 17) + [0.38], battery: BatteryReading? = BatteryReading(percent: 63, state: .onBattery, minutes: 573, cycles: 11)) -> SystemReading {
    SystemReading(
        cores: cores,
        loadAverage: [2.1, 2.03, 1.914],
        memory: MemoryReading(apps: bytes(15.5), wired: bytes(4.2), compressed: bytes(4.7), cached: bytes(13.3), swapUsed: bytes(0.06), total: bytes(48), pressure: .normal),
        storage: StorageReading(total: 994_600_000_000, available: 566_700_000_000, free: 548_600_000_000, volumeName: "Macintosh HD"),
        battery: battery,
        bootDate: boot
    )
}

private func describe(_ items: [ProviderItem]) -> [String] {
    items.map { item in
        let blocks = (item.detail ?? []).map { block -> String in
            switch block {
            case .heading(let text): return "heading \(text)"
            case .label(let title, let text): return "\(title): \(text)"
            case .meter(let title, let text, let value): return "\(title) [\(String(format: "%.2f", value))] \(text)"
            case .separator: return "---"
            }
        }
        return ([item.title, item.subtitle ?? "", item.icon ?? ""] + blocks).joined(separator: " | ")
    }
}

private let later = boot.addingTimeInterval(((11 * 24 + 3) * 60 + 5) * 60)

@Test func readingBecomesRowsWithDetails() {
    let items = SystemInfo.items(reading(), facts: facts, now: later, timeZone: utc)
    #expect(describe(items) == [
        "CPU 12% | Average of 18 cores, busiest at 38% | cpu | All 18 cores [0.12] 12% | Busiest core [0.38] 38% | --- | Chip: Apple M5 Pro | Cores: 6 Super, 12 Performance | Load average: 2.10, 2.03, 1.91",
        "Memory 24.4 GB of 48 GB | 51% used | memorychip | Used [0.51] 24.4 GB | Apps [0.32] 15.5 GB | Wired [0.09] 4.2 GB | Compressed [0.10] 4.7 GB | --- | Cached files: 13.3 GB | Swap used: 0.1 GB | Pressure: Normal",
        "Storage 428/995 GB - 567 GB available |  | internaldrive | Used [0.43] 428 GB | --- | Available: 567 GB | Free: 549 GB | macOS can clear: 18 GB | Volume: Macintosh HD",
        "Battery 63% | On battery, 9:33 remaining | battery.75percent | Charge [0.63] 63% | --- | Status: On battery | Time remaining: 9:33 | Cycles: 11",
        "Up 11 d 3 h | Since 2026-12-10 16:49 | clock.arrow.circlepath | Booted: 2026-12-10 16:49 | macOS: 27.2.1 (26C123) | Chip: Apple M5 Pro | Memory: 48 GB",
    ])
    #expect(items.allSatisfy { $0.tone == "mac" && $0.action == .action(Action(kind: .copy, value: $0.title, label: "Copy")) })
}

@Test func batteryStatesAndNoBattery() {
    func battery(_ state: PowerState, minutes: Int?) -> String {
        describe(SystemInfo.items(reading(battery: BatteryReading(percent: 80, state: state, minutes: minutes, cycles: 11)), facts: facts, now: later, timeZone: utc))[3]
    }
    #expect(battery(.charging, minutes: 65) == "Battery 80% | Charging, 1:05 until full | battery.75percent | Charge [0.80] 80% | --- | Status: Charging | Time to full: 1:05 | Cycles: 11")
    #expect(battery(.charged, minutes: nil) == "Battery 80% | Charged | battery.75percent | Charge [0.80] 80% | --- | Status: Charged | Cycles: 11")
    #expect(battery(.pluggedInNotCharging, minutes: nil).hasPrefix("Battery 80% | Plugged in, not charging |"))
    #expect(battery(.onBattery, minutes: nil).hasPrefix("Battery 80% | On battery |"))
    let withoutBattery = SystemInfo.items(reading(battery: nil), facts: facts, now: later, timeZone: utc)
    #expect(withoutBattery.map(\.title) == ["CPU 12%", "Memory 24.4 GB of 48 GB", "Storage 428/995 GB - 567 GB available", "Up 11 d 3 h"])
}

@Test func cpuBeforeTheFirstShareAndShortUptime() {
    let items = SystemInfo.items(reading(cores: nil), facts: facts, now: boot.addingTimeInterval(3 * 3600 + 12 * 60), timeZone: utc)
    #expect(describe(items)[0] == "CPU | Measuring | cpu | Chip: Apple M5 Pro | Cores: 6 Super, 12 Performance | Load average: 2.10, 2.03, 1.91")
    #expect(items.last?.title == "Up 3 h 12 min")
}

@Test func cpuShareComesFromTwoTickReadings() throws {
    let before = [CPUTicks(busy: 100, total: 1000), CPUTicks(busy: 50, total: 500), CPUTicks(busy: 7, total: 70)]
    let after = [CPUTicks(busy: 200, total: 2000), CPUTicks(busy: 450, total: 1000), CPUTicks(busy: 7, total: 70)]
    #expect(try SystemInfo.shares(from: before, to: after) == [0.1, 0.8, 0])
    #expect(throws: SystemReadingError.self) { try SystemInfo.shares(from: before, to: Array(after.prefix(2))) }
}

@Test func readsThisMac() throws {
    let ticks = try SystemReadings.cpuTicks()
    #expect(ticks.count == ProcessInfo.processInfo.processorCount)
    #expect(ticks.allSatisfy { $0.busy <= $0.total && $0.total > 0 })
    let memory = try SystemReadings.memory()
    #expect(memory.total == ProcessInfo.processInfo.physicalMemory)
    #expect(memory.apps + memory.wired + memory.compressed < memory.total)
    let storage = try SystemReadings.storage()
    #expect(storage.available > 0 && storage.available < storage.total && storage.free <= storage.available)
    let facts = try SystemReadings.facts()
    #expect(facts.coreGroups.map(\.count).reduce(0, +) == ProcessInfo.processInfo.processorCount)
    #expect(facts.memoryTotal == ProcessInfo.processInfo.physicalMemory)
    #expect(try SystemReadings.bootDate() < Date())
    #expect(try SystemReadings.loadAverage().count == 3)
    if let battery = try SystemReadings.battery() { #expect((0...100).contains(battery.percent) && battery.cycles >= 0) }
}
