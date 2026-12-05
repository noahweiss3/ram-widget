import Testing
@testable import RAMCore

private func app(_ id: String, _ name: String, _ bytes: UInt64) -> AppGroup {
    AppGroup(id: id, displayName: name, kind: .process, footprintBytes: bytes, processCount: 1)
}

@Suite("TopNRanker")
struct TopNRankerTests {
    @Test func topEightThenOtherBucketSumsTheRest() {
        // Ten groups: A = 1000 … J = 100. Input is shuffled to show that the ranker sorts it.
        let groups = [
            app("j", "J", 100), app("c", "C", 800), app("a", "A", 1000), app("h", "H", 300),
            app("e", "E", 600), app("i", "I", 200), app("b", "B", 900), app("g", "G", 400),
            app("d", "D", 700), app("f", "F", 500),
        ]
        let ranked = TopNRanker().rank(groups)
        #expect(ranked.top.map(\.displayName) == ["A", "B", "C", "D", "E", "F", "G", "H"])
        // Other = I (200) + J (100), two app groups.
        #expect(ranked.other == OtherBucket(footprintBytes: 300, appCount: 2))
        #expect(ranked.largestRowBytes == 1000)
    }

    @Test func otherBucketIsAbsentWhenNothingIsLeftOver() {
        let three = TopNRanker().rank([app("a", "A", 3), app("b", "B", 2), app("c", "C", 1)])
        #expect(three.top.count == 3)
        #expect(three.other == nil)

        let exactlyEight = (1...8).map { app("id\($0)", "App\($0)", UInt64($0) * 10) }
        let ranked8 = TopNRanker().rank(exactlyEight)
        #expect(ranked8.top.count == 8)
        #expect(ranked8.other == nil)

        // Nine groups, but the ninth is zero bytes, so there is nothing worth an "Other" row.
        let nineWithZero = exactlyEight + [app("zero", "Zero", 0)]
        let ranked9 = TopNRanker().rank(nineWithZero)
        #expect(ranked9.top.count == 8)
        #expect(ranked9.other == nil)
    }

    @Test func zeroLimitPutsEverythingInOtherAndNegativeLimitClampsToZero() {
        let groups = [app("a", "A", 300), app("b", "B", 200), app("c", "C", 100)]

        let zero = TopNRanker(limit: 0).rank(groups)
        #expect(zero.top.isEmpty)
        #expect(zero.other == OtherBucket(footprintBytes: 600, appCount: 3))

        let negative = TopNRanker(limit: -4)
        #expect(negative.limit == 0)
        #expect(negative.rank(groups) == zero)
    }

    @Test func negativeLimitAssignedAfterInitDoesNotTrap() {
        let groups = [app("a", "A", 300), app("b", "B", 200)]
        var ranker = TopNRanker(limit: 8)
        ranker.limit = -1
        let ranked = ranker.rank(groups)
        #expect(ranked.top.isEmpty)
        #expect(ranked.other == OtherBucket(footprintBytes: 500, appCount: 2))
    }

    @Test func tiesAreBrokenByNameThenIdIndependentlyOfInputOrder() {
        let forward = [
            app("notes-2", "Notes", 500),
            app("b.mail", "Mail", 500),
            app("c.books", "Books", 500),
            app("notes-1", "Notes", 500),
            app("a.calendar", "Calendar", 500),
        ]
        let expected = ["c.books", "a.calendar", "b.mail", "notes-1", "notes-2"]
        #expect(TopNRanker().rank(forward).top.map(\.id) == expected)
        #expect(TopNRanker().rank(Array(forward.reversed())).top.map(\.id) == expected)
        let shuffled = [forward[3], forward[0], forward[4], forward[2], forward[1]]
        #expect(TopNRanker().rank(shuffled).top.map(\.id) == expected)
    }

    @Test func barFractionScalesToTheLargestRowAndClampsToOne() {
        let flat = TopNRanker().rank([app("a", "A", 1000), app("b", "B", 500), app("c", "C", 250)])
        #expect(flat.largestRowBytes == 1000)
        #expect(flat.barFraction(for: 1000) == 1.0)
        #expect(flat.barFraction(for: 500) == 0.5)
        #expect(flat.barFraction(for: 250) == 0.25)
        #expect(flat.barFraction(for: 2000) == 1.0)

        // With limit 1 the Other row (60 + 50 + 40 = 150) is bigger than the top row (100),
        // so it becomes the largest row and sets the scale.
        let withOther = TopNRanker(limit: 1).rank([app("a", "A", 100), app("b", "B", 60), app("c", "C", 50), app("d", "D", 40)])
        #expect(withOther.other == OtherBucket(footprintBytes: 150, appCount: 3))
        #expect(withOther.largestRowBytes == 150)
        #expect(withOther.barFraction(for: 150) == 1.0)
        #expect(abs(withOther.barFraction(for: 100) - 100.0 / 150.0) < 1e-12)
    }

    @Test func emptyRankingHasNoRowsAndZeroBars() {
        let ranked = TopNRanker().rank([])
        #expect(ranked == RankedApps.empty)
        #expect(ranked.largestRowBytes == 0)
        #expect(ranked.barFraction(for: 500) == 0)
    }
}
