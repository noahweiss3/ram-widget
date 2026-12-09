import Testing
@testable import RAMCore

private func appearanceApp(_ name: String, _ bytes: UInt64) -> AppGroup {
    AppGroup(id: name, displayName: name, kind: .process, footprintBytes: bytes, processCount: 1)
}

private func appearanceSummary(total: UInt64, used: UInt64) -> MemorySummary {
    MemorySummary(total: total, used: used, app: used, wired: 0, compressed: 0,
                  cached: 0, available: total - used, free: 0, swapUsed: 0, swapTotal: 0)
}

@Suite("Appearance data")
struct MemoryAppearanceDataTests {
    @Test func limitingPreservesOrderAndFoldsIntoExistingOther() {
        let apps = [appearanceApp("A", 90), appearanceApp("B", 60), appearanceApp("C", 30)]
        let ranked = RankedApps(top: apps, other: OtherBucket(footprintBytes: 10, appCount: 2))
        let limited = ranked.limited(to: 1)
        #expect(limited.top == [apps[0]])
        #expect(limited.other == OtherBucket(footprintBytes: 100, appCount: 4))
        #expect(ranked.limited(to: 10) == ranked)
        #expect(ranked.limited(to: 0) == RankedApps(top: [], other: OtherBucket(footprintBytes: 190, appCount: 5)))
        #expect(ranked.limited(to: -1) == ranked.limited(to: 0))
        #expect(ranked.top == apps)
    }

    @Test func limitingSaturatesFootprintSum() {
        let ranked = RankedApps(top: [appearanceApp("A", .max), appearanceApp("B", 3)],
                                other: OtherBucket(footprintBytes: 7, appCount: 1))
        #expect(ranked.limited(to: 0).other == OtherBucket(footprintBytes: .max, appCount: 3))
    }

    @Test func compositionAllocatesFootprintsSystemAndAvailable() {
        let a = appearanceApp("A", 30)
        let b = appearanceApp("B", 20)
        let ranked = RankedApps(top: [a, b], other: OtherBucket(footprintBytes: 10, appCount: 2))
        let segments = MemoryComposition(summary: appearanceSummary(total: 100, used: 80), apps: ranked).segments
        #expect(segments.map(\.kind) == [.app(a), .app(b), .other, .systemAndUnassigned, .available])
        #expect(segments.map(\.fraction) == [0.3, 0.2, 0.1, 0.2, 0.2])
        #expect(segments.map(\.bytes) == [30, 20, 10, 20, 20])
        #expect(abs(segments.reduce(0) { $0 + $1.fraction } - 1) < 1e-12)
    }

    @Test func overlapScalesFootprintsWithoutStealingAvailableMemory() {
        let a = appearanceApp("A", 90)
        let b = appearanceApp("B", 60)
        let ranked = RankedApps(top: [a, b], other: OtherBucket(footprintBytes: 50, appCount: 1))
        let segments = MemoryComposition(summary: appearanceSummary(total: 100, used: 80), apps: ranked).segments
        #expect(segments.map(\.kind) == [.app(a), .app(b), .other, .available])
        #expect(segments.map(\.bytes) == [90, 60, 50, 20])
        #expect(abs(segments[0].fraction - 0.36) < 1e-12)
        #expect(abs(segments[1].fraction - 0.24) < 1e-12)
        #expect(abs(segments[2].fraction - 0.20) < 1e-12)
        #expect(abs(segments[3].fraction - 0.20) < 1e-12)
        #expect(abs(segments.reduce(0) { $0 + $1.fraction } - 1) < 1e-12)
        #expect(ranked.top.map(\.footprintBytes) == [90, 60])
    }

    @Test func noTotalOrZeroSegmentsAreOmitted() {
        let zero = appearanceApp("Zero", 0)
        let ranked = RankedApps(top: [zero], other: OtherBucket(footprintBytes: 0, appCount: 1))
        #expect(MemoryComposition(summary: appearanceSummary(total: 0, used: 0), apps: ranked).segments.isEmpty)
        let segments = MemoryComposition(summary: appearanceSummary(total: 100, used: 0), apps: ranked).segments
        #expect(segments.map(\.kind) == [.available])
        #expect(segments.map(\.fraction) == [1])
    }
}
