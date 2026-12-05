/// Raw counters as the kernel reports them: page counts from `host_statistics64(HOST_VM_INFO64)`
/// plus a few byte values from `sysctl`. All page counts are in units of `pageSize`.
///
/// Field names follow `vm_statistics64` so the mapping in the macOS source is one-to-one.
public struct VMCounters: Equatable, Sendable {
    /// Bytes per page (`host_page_size`). 16 384 on Apple silicon, 4 096 on Intel.
    public var pageSize: UInt64
    /// Installed RAM in bytes (`hw.memsize`).
    public var physicalMemory: UInt64

    /// `free_count`. Note: the kernel includes speculative pages in this number.
    public var freeCount: UInt64
    public var activeCount: UInt64
    public var inactiveCount: UInt64
    public var speculativeCount: UInt64
    public var wireCount: UInt64
    /// `compressor_page_count`: physical pages the compressor occupies.
    public var compressorPageCount: UInt64
    public var purgeableCount: UInt64
    /// `external_page_count`: file-backed pages (the "Cached Files" in Activity Monitor).
    public var externalPageCount: UInt64
    /// `internal_page_count`: anonymous pages (app memory, including purgeable).
    public var internalPageCount: UInt64
    public var throttledCount: UInt64

    /// `vm.swapusage.xsu_used` in bytes.
    public var swapUsedBytes: UInt64
    /// `vm.swapusage.xsu_total` in bytes.
    public var swapTotalBytes: UInt64

    public init(
        pageSize: UInt64, physicalMemory: UInt64,
        freeCount: UInt64, activeCount: UInt64, inactiveCount: UInt64, speculativeCount: UInt64,
        wireCount: UInt64, compressorPageCount: UInt64, purgeableCount: UInt64,
        externalPageCount: UInt64, internalPageCount: UInt64, throttledCount: UInt64 = 0,
        swapUsedBytes: UInt64 = 0, swapTotalBytes: UInt64 = 0
    ) {
        self.pageSize = pageSize
        self.physicalMemory = physicalMemory
        self.freeCount = freeCount
        self.activeCount = activeCount
        self.inactiveCount = inactiveCount
        self.speculativeCount = speculativeCount
        self.wireCount = wireCount
        self.compressorPageCount = compressorPageCount
        self.purgeableCount = purgeableCount
        self.externalPageCount = externalPageCount
        self.internalPageCount = internalPageCount
        self.throttledCount = throttledCount
        self.swapUsedBytes = swapUsedBytes
        self.swapTotalBytes = swapTotalBytes
    }
}

/// System memory in bytes, using the same definitions as Activity Monitor's Memory tab:
///
/// | Value        | Formula                                   |
/// |--------------|-------------------------------------------|
/// | app          | (internal − purgeable) × page             |
/// | wired        | wire × page                               |
/// | compressed   | compressor_page_count × page              |
/// | **used**     | app + wired + compressed                  |
/// | cached       | (external + purgeable) × page             |
/// | **available**| total − used                              |
///
/// Every value is clamped so nothing is negative and `used + available == total`,
/// even if the counters were sampled mid-update and disagree slightly.
public struct MemorySummary: Equatable, Sendable {
    public var total: UInt64
    public var used: UInt64
    public var app: UInt64
    public var wired: UInt64
    public var compressed: UInt64
    /// File-backed and purgeable memory. macOS can drop this at any time, so it counts as available.
    public var cached: UInt64
    public var available: UInt64
    /// Truly unused pages (free minus speculative).
    public var free: UInt64
    public var swapUsed: UInt64
    public var swapTotal: UInt64

    public init(counters c: VMCounters) {
        let page = c.pageSize
        func bytes(_ pages: UInt64) -> UInt64 { pages.multipliedSaturating(by: page) }

        total = c.physicalMemory
        app = bytes(c.internalPageCount.subtractingClamped(c.purgeableCount))
        wired = bytes(c.wireCount)
        compressed = bytes(c.compressorPageCount)

        let rawUsed = app.addingSaturating(wired).addingSaturating(compressed)
        used = min(rawUsed, total)
        available = total - used

        // Cached is part of "available"; never let it claim more than that.
        cached = min(bytes(c.externalPageCount.addingSaturating(c.purgeableCount)), available)
        free = min(bytes(c.freeCount.subtractingClamped(c.speculativeCount)), available)

        swapUsed = c.swapUsedBytes
        swapTotal = c.swapTotalBytes
    }

    public init(total: UInt64, used: UInt64, app: UInt64, wired: UInt64, compressed: UInt64,
                cached: UInt64, available: UInt64, free: UInt64, swapUsed: UInt64, swapTotal: UInt64) {
        self.total = total
        self.used = used
        self.app = app
        self.wired = wired
        self.compressed = compressed
        self.cached = cached
        self.available = available
        self.free = free
        self.swapUsed = swapUsed
        self.swapTotal = swapTotal
    }

    /// Share of RAM in use, `0...1`. Drives the ring gauge.
    public var usedFraction: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(used) / Double(total)))
    }

    /// The footer hides the swap item when nothing is swapped out.
    public var showsSwap: Bool { swapUsed > 0 }
}
