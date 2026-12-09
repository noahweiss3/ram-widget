/// Everything that did not make the top N, added up.
public struct OtherBucket: Equatable, Sendable {
    public var footprintBytes: UInt64
    /// How many app groups were folded into this row.
    public var appCount: Int

    public init(footprintBytes: UInt64, appCount: Int) {
        self.footprintBytes = footprintBytes
        self.appCount = appCount
    }
}

/// The list the widget draws: the biggest apps, then one "Other" row.
public struct RankedApps: Equatable, Sendable {
    public var top: [AppGroup]
    /// `nil` when nothing (or nothing with a non-zero footprint) was left over.
    public var other: OtherBucket?

    public init(top: [AppGroup], other: OtherBucket?) {
        self.top = top
        self.other = other
    }

    public static let empty = RankedApps(top: [], other: nil)

    /// Keeps the first `limit` rows and folds the remaining apps into Other.
    public func limited(to limit: Int) -> RankedApps {
        let count = max(0, limit)
        guard count < top.count else { return self }
        let remainder = top.dropFirst(count)
        let bytes = remainder.reduce(other?.footprintBytes ?? 0) { $0.addingSaturating($1.footprintBytes) }
        let (appCount, overflow) = (other?.appCount ?? 0).addingReportingOverflow(remainder.count)
        let bucket = bytes > 0 || other != nil
            ? OtherBucket(footprintBytes: bytes, appCount: overflow ? .max : appCount)
            : nil
        return RankedApps(top: Array(top.prefix(count)), other: bucket)
    }

    /// The largest single row, used to scale the bars so the biggest one fills the track.
    public var largestRowBytes: UInt64 {
        max(top.first?.footprintBytes ?? 0, other?.footprintBytes ?? 0)
    }

    /// A row's bar length in `0...1` relative to the largest row.
    public func barFraction(for bytes: UInt64) -> Double {
        let largest = largestRowBytes
        guard largest > 0 else { return 0 }
        return min(1, Double(bytes) / Double(largest))
    }
}

/// Picks the top N groups and puts the rest in an "Other" bucket.
///
/// Ordering is a total order (bytes ↓, name ↑, id ↑), so ties always come out the same
/// way no matter what order the processes were listed in. That keeps rows from
/// swapping places between refreshes when two apps use the same memory.
public struct TopNRanker: Sendable {
    public var limit: Int

    public init(limit: Int = 8) {
        self.limit = max(0, limit)
    }

    public func rank(_ groups: [AppGroup]) -> RankedApps {
        RankedApps(top: groups.sorted(by: AppGroup.rankedBefore), other: nil).limited(to: limit)
    }
}
