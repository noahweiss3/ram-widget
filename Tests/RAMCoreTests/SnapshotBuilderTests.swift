import Testing
@testable import RAMCore

private let mib: UInt64 = 1 << 20

@Suite("SnapshotBuilder")
struct SnapshotBuilderTests {
    @Test func demoProducesEightRankedAppsPlusOtherRow() throws {
        // Demo group footprints (MB): Chrome 1700 (4 processes), VS Code 1180, Photos 710, Slack 700,
        // Notes 460, node 360 (2 processes), Mail 310, Music 190, Finder 140, Dock 90, Spotlight 70, trustd 30.
        let snapshot = try #require(SnapshotBuilder().snapshot(from: FakeMemorySource.demo()))
        let top = snapshot.apps.top

        #expect(top.count == 8)
        #expect(top.map(\.displayName) == [
            "Google Chrome", "Visual Studio Code", "Photos", "Slack", "Notes", "node", "Mail", "Music",
        ])
        #expect(top.first?.footprintBytes == 1700 * mib)
        #expect(zip(top, top.dropFirst()).allSatisfy { $0.footprintBytes >= $1.footprintBytes })
        // Finder + Dock + Spotlight + trustd = 140 + 90 + 70 + 30 MB.
        #expect(snapshot.apps.other == OtherBucket(footprintBytes: 330 * mib, appCount: 4))
    }

    @Test func demoRingFractionIsInRangeAndPressureIsNormal() throws {
        let snapshot = try #require(SnapshotBuilder().snapshot(from: FakeMemorySource.demo()))
        // Demo used = 655 000 of 1 048 576 pages, about 0.625.
        #expect(snapshot.summary.usedFraction > 0.5)
        #expect(snapshot.summary.usedFraction < 0.75)
        #expect(snapshot.summary.total == 16 * ByteFormatter.gibibyte)
        #expect(snapshot.summary.showsSwap)
        #expect(snapshot.pressure == .normal)
    }

    @Test func missingCountersGiveNilSnapshot() {
        let source = FakeMemorySource(processes: FakeMemorySource.demo().processList, counters: nil)
        #expect(SnapshotBuilder().snapshot(from: source) == nil)
    }

    @Test func missingPressureReadingDefaultsToNormal() throws {
        let source = FakeMemorySource.demo()
        source.pressureRaw = nil
        let snapshot = try #require(SnapshotBuilder().snapshot(from: source))
        #expect(snapshot.pressure == .normal)
    }

    @Test func rawPressureFourIsCritical() throws {
        let source = FakeMemorySource.demo()
        source.pressureRaw = 4
        let snapshot = try #require(SnapshotBuilder().snapshot(from: source))
        #expect(snapshot.pressure == .critical)
    }
}
