import Testing
@testable import RAMCore

private let gib: UInt64 = 1 << 30
private let mib: UInt64 = 1 << 20

/// A 16 GB Apple-silicon Mac with 16 KB pages.
/// Page counts add up as a real machine's do:
/// free (incl. speculative) + active + inactive + wired + compressor = 1_048_576 pages,
/// internal + external = active + inactive.
private func appleSilicon16GB(swapUsed: UInt64 = 0, swapTotal: UInt64 = 0) -> VMCounters {
    VMCounters(
        pageSize: 16_384, physicalMemory: 16 * gib,
        freeCount: 88_576, activeCount: 380_000, inactiveCount: 340_000, speculativeCount: 6_000,
        wireCount: 180_000, compressorPageCount: 60_000, purgeableCount: 20_000,
        externalPageCount: 300_000, internalPageCount: 420_000,
        swapUsedBytes: swapUsed, swapTotalBytes: swapTotal
    )
}

@Suite("MemorySummary")
struct MemorySummaryTests {
    // Hand-computed from appleSilicon16GB():
    //   app        = (420_000 − 20_000) × 16_384                 = 6_553_600_000
    //   wired      = 180_000 × 16_384                            = 2_949_120_000
    //   compressed = 60_000 × 16_384                             =   983_040_000
    //   used       = 640_000 pages × 16_384                      = 10_485_760_000
    //   total      = 1_048_576 pages × 16_384                    = 17_179_869_184
    //   available  = total − used                                =  6_694_109_184
    //   cached     = (300_000 + 20_000) × 16_384                 =  5_242_880_000
    //   free       = (88_576 − 6_000) × 16_384                   =  1_352_925_184

    @Test func sixteenGBFixtureMatchesHandComputedBytes() {
        let s = MemorySummary(counters: appleSilicon16GB())
        #expect(s.total == 17_179_869_184)
        #expect(s.app == 6_553_600_000)
        #expect(s.wired == 2_949_120_000)
        #expect(s.compressed == 983_040_000)
        #expect(s.used == 10_485_760_000)
        #expect(s.cached == 5_242_880_000)
        #expect(s.available == 6_694_109_184)
        #expect(s.free == 1_352_925_184)
    }

    @Test func sixteenGBUsedPlusAvailableIsTotalAndFreePlusCachedIsWithinTwoPercent() {
        let s = MemorySummary(counters: appleSilicon16GB())
        #expect(s.used + s.available == s.total)
        #expect(s.free + s.cached <= s.available)
        // Free + cached is short of available only by the speculative pages (6 000 × 16 KB, about 1.5%).
        #expect(Double(s.free + s.cached) >= Double(s.available) * 0.98)
        #expect(s.usedFraction == 0.6103515625) // 640 000 / 1 048 576, exact in binary
    }

    @Test func intelEightGBFourKilobytePagesMatchHandComputedBytes() {
        // 8 GiB / 4 096 = 2 097 152 pages. free 247 152 (incl. 6 000 speculative) + active 900 000
        // + inactive 600 000 + wired 250 000 + compressor 100 000 = 2 097 152.
        let c = VMCounters(
            pageSize: 4_096, physicalMemory: 8 * gib,
            freeCount: 247_152, activeCount: 900_000, inactiveCount: 600_000, speculativeCount: 6_000,
            wireCount: 250_000, compressorPageCount: 100_000, purgeableCount: 20_000,
            externalPageCount: 700_000, internalPageCount: 800_000
        )
        let s = MemorySummary(counters: c)
        #expect(s.total == 8_589_934_592)
        // app = (800 000 − 20 000) × 4 096
        #expect(s.app == 3_194_880_000)
        // wired = 250 000 × 4 096
        #expect(s.wired == 1_024_000_000)
        // compressed = 100 000 × 4 096
        #expect(s.compressed == 409_600_000)
        // used = 1 130 000 pages × 4 096
        #expect(s.used == 4_628_480_000)
        // available = 967 152 pages × 4 096
        #expect(s.available == 3_961_454_592)
        // cached = (700 000 + 20 000) × 4 096
        #expect(s.cached == 2_949_120_000)
        // free = (247 152 − 6 000) × 4 096
        #expect(s.free == 987_758_592)
        #expect(s.used + s.available == s.total)
    }

    @Test func doublingThePageSizeExactlyQuadruplesEveryByteValue() {
        let sixteenK = appleSilicon16GB()
        var fourK = sixteenK
        fourK.pageSize = 4_096

        let big = MemorySummary(counters: sixteenK)
        let small = MemorySummary(counters: fourK)
        // Same page counts, same RAM. None of these values is clamped, so 16 KB pages give exactly 4x.
        #expect(big.app == 4 * small.app)
        #expect(big.wired == 4 * small.wired)
        #expect(big.compressed == 4 * small.compressed)
        #expect(big.used == 4 * small.used)
        #expect(big.cached == 4 * small.cached)
        #expect(big.free == 4 * small.free)
    }

    @Test func purgeableAboveInternalGivesZeroAppMemory() {
        // Purgeable pages are a subset of internal pages in theory; a mid-update sample can invert them.
        let c = VMCounters(
            pageSize: 16_384, physicalMemory: 16 * gib,
            freeCount: 500_000, activeCount: 100_000, inactiveCount: 100_000, speculativeCount: 0,
            wireCount: 50_000, compressorPageCount: 10_000, purgeableCount: 1_500,
            externalPageCount: 199_000, internalPageCount: 1_000
        )
        let s = MemorySummary(counters: c)
        #expect(s.app == 0)
        #expect(s.wired == 819_200_000)
        #expect(s.compressed == 163_840_000)
        #expect(s.used == 983_040_000)
        // Cached still counts purgeable pages: (199 000 + 1 500) × 16 384.
        #expect(s.cached == 3_284_992_000)
    }

    @Test func overcommittedCountersClampUsedToTotalAndKeepRatiosInRange() {
        // 1 GiB Mac = 65 536 pages. Raw used is 80 000 pages, which is more than the machine has.
        let c = VMCounters(
            pageSize: 16_384, physicalMemory: gib,
            freeCount: 0, activeCount: 30_000, inactiveCount: 30_000, speculativeCount: 0,
            wireCount: 10_000, compressorPageCount: 10_000, purgeableCount: 0,
            externalPageCount: 1_000, internalPageCount: 60_000
        )
        let s = MemorySummary(counters: c)
        #expect(s.used == s.total)
        #expect(s.available == 0)
        #expect(s.cached == 0)
        #expect(s.free == 0)
        #expect(s.usedFraction == 1.0)
        #expect(s.usedFraction >= 0 && s.usedFraction <= 1)
    }

    @Test func zeroPhysicalMemoryGivesZeroFractionWithoutTrapping() {
        let c = VMCounters(
            pageSize: 16_384, physicalMemory: 0,
            freeCount: 100, activeCount: 100, inactiveCount: 0, speculativeCount: 0,
            wireCount: 10, compressorPageCount: 0, purgeableCount: 0,
            externalPageCount: 0, internalPageCount: 100
        )
        let s = MemorySummary(counters: c)
        #expect(s.total == 0)
        #expect(s.used == 0)
        #expect(s.available == 0)
        #expect(s.usedFraction == 0)
    }

    @Test func ram192GBDoesNotOverflow() {
        // 192 GiB / 16 KiB = 12 582 912 pages.
        // free 1 582 912 (incl. 50 000 speculative) + active 5 000 000 + inactive 4 000 000
        // + wired 1 500 000 + compressor 500 000 = 12 582 912.
        let c = VMCounters(
            pageSize: 16_384, physicalMemory: 192 * gib,
            freeCount: 1_582_912, activeCount: 5_000_000, inactiveCount: 4_000_000, speculativeCount: 50_000,
            wireCount: 1_500_000, compressorPageCount: 500_000, purgeableCount: 100_000,
            externalPageCount: 2_000_000, internalPageCount: 7_000_000
        )
        let s = MemorySummary(counters: c)
        #expect(s.total == 206_158_430_208)
        #expect(s.app == 113_049_600_000)          // 6 900 000 pages
        #expect(s.wired == 24_576_000_000)         // 1 500 000 pages
        #expect(s.compressed == 8_192_000_000)     //   500 000 pages
        #expect(s.used == 145_817_600_000)         // 8 900 000 pages
        #expect(s.cached == 34_406_400_000)        // 2 100 000 pages
        #expect(s.available == 60_340_830_208)     // 3 682 912 pages
        #expect(s.free == 25_115_230_208)          // 1 532 912 pages
        #expect(s.used + s.available == s.total)
        #expect(abs(s.usedFraction - 8_900_000.0 / 12_582_912.0) < 1e-12)
    }

    @Test func swapIsShownOnlyWhenSomethingIsSwappedOut() {
        let none = MemorySummary(counters: appleSilicon16GB(swapUsed: 0, swapTotal: 0))
        #expect(none.showsSwap == false)
        #expect(none.swapUsed == 0)

        let some = MemorySummary(counters: appleSilicon16GB(swapUsed: 412 * mib, swapTotal: 2048 * mib))
        #expect(some.showsSwap == true)
        #expect(some.swapUsed == 432_013_312)
        #expect(some.swapTotal == 2_147_483_648)
    }
}
