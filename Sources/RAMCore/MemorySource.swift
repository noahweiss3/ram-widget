/// Where memory numbers come from. On macOS this is `DarwinMemorySource` (in the app target),
/// which wraps `proc_pid_rusage`, `host_statistics64` and `sysctl`. Tests use `FakeMemorySource`.
///
/// Implementations are called from one background queue at a time and may keep caches.
public protocol MemorySource: AnyObject {
    /// All processes whose footprint could be read. Processes the OS won't let us inspect are skipped.
    func processes() -> [ProcessSample]
    /// System-wide counters, or `nil` if the kernel call failed.
    func counters() -> VMCounters?
    /// Raw `kern.memorystatus_vm_pressure_level`, or `nil` if unavailable.
    func pressureLevelRawValue() -> Int32?
}

/// Everything the widget shows for one refresh.
public struct MemorySnapshot: Equatable, Sendable {
    public var summary: MemorySummary
    public var pressure: PressureLevel
    public var apps: RankedApps

    public init(summary: MemorySummary, pressure: PressureLevel, apps: RankedApps) {
        self.summary = summary
        self.pressure = pressure
        self.apps = apps
    }
}

/// Reads a `MemorySource` once and turns it into a `MemorySnapshot`.
public struct SnapshotBuilder: Sendable {
    public var grouper: AppGrouper
    public var ranker: TopNRanker

    public init(grouper: AppGrouper = AppGrouper(), ranker: TopNRanker = TopNRanker(limit: 8)) {
        self.grouper = grouper
        self.ranker = ranker
    }

    /// Returns `nil` only when the system counters are unavailable (without them there is no ring).
    public func snapshot(from source: MemorySource) -> MemorySnapshot? {
        guard let counters = source.counters() else { return nil }
        let pressure = source.pressureLevelRawValue().map(PressureLevel.init(sysctlValue:)) ?? .normal
        let groups = grouper.group(source.processes())
        return MemorySnapshot(
            summary: MemorySummary(counters: counters),
            pressure: pressure,
            apps: ranker.rank(groups)
        )
    }
}
