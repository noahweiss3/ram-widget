import Testing
@testable import RAMCore

@Suite("ByteFormatter")
struct ByteFormatterTests {
    private let mib = ByteFormatter.mebibyte
    private let gib = ByteFormatter.gibibyte

    @Test func zeroAndSubMegabyteValues() {
        #expect(ByteFormatter.string(fromBytes: 0) == "0 MB")
        #expect(ByteFormatter.string(fromBytes: 100 * 1024) == "< 1 MB")
    }

    @Test func wholeMegabytesBelowOneThousand() {
        #expect(ByteFormatter.string(fromBytes: 812 * mib) == "812 MB")
        #expect(ByteFormatter.string(fromBytes: 999 * mib) == "999 MB")
    }

    @Test func oneThousandMegabytesSwitchToGigabytesWithOneDecimal() {
        #expect(ByteFormatter.string(fromBytes: 1000 * mib) == "1.0 GB")
        // 3.4 GiB = 3 650 722 201.6 bytes, so the nearest whole byte count is 3 650 722 202.
        #expect(ByteFormatter.string(fromBytes: 3_650_722_202) == "3.4 GB")
    }

    @Test func halfTenthBoundaryRoundsUp() {
        // 3.45 GiB = 3 704 409 292.8 bytes. The smallest whole byte count at or above it is 3 704 409 293.
        #expect(ByteFormatter.string(fromBytes: 3_704_409_293) == "3.5 GB")
        #expect(ByteFormatter.gigabytes(fromBytes: 3_704_409_293) == "3.5 GB")
    }

    // Regression: an earlier version divided by `gibibyte / 10`, which truncates 107 374 182.4
    // to 107 374 182 and pushed values just below a half-tenth boundary up. 3 704 409 292 bytes
    // is 34.4999999… tenths of a GiB, so it must round down to "3.4 GB".
    @Test func oneByteBelowHalfTenthRoundsDown() {
        #expect(ByteFormatter.gigabytes(fromBytes: 3_704_409_292) == "3.4 GB")
        #expect(ByteFormatter.string(fromBytes: 3_704_409_292) == "3.4 GB")
    }

    @Test func gigabytesFormatsSubGigabyteAndWholeGigabyteValues() {
        #expect(ByteFormatter.gigabytes(fromBytes: 600 * mib) == "0.6 GB")
        // From 100 GB up the decimal is dropped, and 128 GiB is shown as "128 GB".
        #expect(ByteFormatter.gigabytes(fromBytes: 128 * gib) == "128 GB")
        #expect(ByteFormatter.string(fromBytes: 128 * gib) == "128 GB")
    }

    @Test func uint64MaxFormatsWithoutTrapping() {
        // (2^64 − 1) / 2^30 rounds up to 2^34 = 17 179 869 184 GB.
        #expect(ByteFormatter.gigabytes(fromBytes: .max) == "17179869184 GB")
        #expect(ByteFormatter.string(fromBytes: .max) == "17179869184 GB")
    }
}
