public struct MemorySegment: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case app(AppGroup)
        case other
        case systemAndUnassigned
        case available
    }

    public let kind: Kind
    /// The reported bytes, before normalizing any overlapping app footprints.
    public let bytes: UInt64
    /// The share of physical capacity used to draw this segment.
    public let fraction: Double
}

/// Divides physical memory into the ranked apps, Other, remaining used memory, and available memory.
public struct MemoryComposition: Equatable, Sendable {
    public let segments: [MemorySegment]

    public init(summary: MemorySummary, apps: RankedApps) {
        guard summary.total > 0 else {
            segments = []
            return
        }

        let total = Double(summary.total)
        let available = min(summary.available, summary.total)
        let used = summary.total - available
        var result: [MemorySegment] = []

        if used > 0 {
            var footprints: [(kind: MemorySegment.Kind, bytes: UInt64)] = apps.top
                .filter { $0.footprintBytes > 0 }
                .map { (.app($0), $0.footprintBytes) }
            if let other = apps.other, other.footprintBytes > 0 {
                footprints.append((.other, other.footprintBytes))
            }

            var unassigned = used
            var exceedsUsed = false
            for footprint in footprints {
                // Track the remaining capacity so large sums cannot overflow UInt64.
                guard footprint.bytes <= unassigned else {
                    exceedsUsed = true
                    break
                }
                unassigned -= footprint.bytes
            }

            if exceedsUsed {
                let footprintTotal = footprints.reduce(0.0) { $0 + Double($1.bytes) }
                let usedFraction = Double(used) / total
                result = footprints.map {
                    MemorySegment(kind: $0.kind, bytes: $0.bytes,
                                  fraction: Double($0.bytes) / footprintTotal * usedFraction)
                }
            } else {
                result = footprints.map {
                    MemorySegment(kind: $0.kind, bytes: $0.bytes, fraction: Double($0.bytes) / total)
                }
                if unassigned > 0 {
                    result.append(MemorySegment(kind: .systemAndUnassigned, bytes: unassigned,
                                                fraction: Double(unassigned) / total))
                }
            }
        }

        if available > 0 {
            result.append(MemorySegment(kind: .available, bytes: available, fraction: Double(available) / total))
        }
        segments = result
    }
}
