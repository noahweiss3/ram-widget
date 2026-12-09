#if os(macOS)
import Foundation
import Testing
import RAMCore
@testable import RAMDeckApp

@Suite("Appearance model")
struct AppearanceModelTests {
    @Test @MainActor func defaultsAndPersistenceRoundTrip() throws {
        let suite = "AppearanceModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = WidgetModel(source: FakeMemorySource.demo(), defaults: defaults)
        #expect(model.appearance == WidgetAppearance(chartStyle: .ring, appCount: 8, showsFooterStats: true))
        let changed = WidgetAppearance(chartStyle: .stacked, appCount: 4, showsFooterStats: false)
        model.updateAppearance(changed)
        #expect(model.appearance == changed)
        #expect(defaults.string(forKey: "widgetChartStyle") == "stacked")
        #expect(defaults.integer(forKey: "widgetAppCount") == 4)
        #expect(defaults.bool(forKey: "widgetShowsFooterStats") == false)
        let reloaded = WidgetModel(source: FakeMemorySource.demo(), defaults: defaults)
        #expect(reloaded.appearance == changed)
    }

    @Test @MainActor func invalidSavedStyleFallsBackAndCountClamps() throws {
        let suite = "AppearanceModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("unknown", forKey: "widgetChartStyle")
        defaults.set(100, forKey: "widgetAppCount")
        defaults.set(false, forKey: "widgetShowsFooterStats")
        let high = WidgetModel(source: FakeMemorySource.demo(), defaults: defaults)
        #expect(high.appearance == WidgetAppearance(chartStyle: .ring, appCount: 10, showsFooterStats: false))
        defaults.set(-9, forKey: "widgetAppCount")
        let low = WidgetModel(source: FakeMemorySource.demo(), defaults: defaults)
        #expect(low.appearance.appCount == 1)
        low.updateAppearance(WidgetAppearance(chartStyle: .ranked, appCount: 50, showsFooterStats: true))
        #expect(low.appearance.appCount == 10)
        #expect(defaults.integer(forKey: "widgetAppCount") == 10)
    }

    @Test @MainActor func changingCountImmediatelyRebuildsFromCachedTopTen() async throws {
        let suite = "AppearanceModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let source = FakeMemorySource.demo()
        let expected = try #require(SnapshotBuilder(ranker: TopNRanker(limit: 10)).snapshot(from: FakeMemorySource.demo()))
        let model = WidgetModel(source: source, defaults: defaults)
        model.start()
        defer { model.stop() }
        for _ in 0..<100 where model.snapshot == nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let original = try #require(model.snapshot)
        #expect(original.apps == expected.apps.limited(to: 8))
        model.updateAppearance(WidgetAppearance(chartStyle: .ranked, appCount: 2, showsFooterStats: false))
        #expect(model.snapshot?.apps == expected.apps.limited(to: 2))
        #expect(model.snapshot?.summary == original.summary)
        model.updateAppearance(WidgetAppearance(chartStyle: .ring, appCount: 10, showsFooterStats: true))
        #expect(model.snapshot?.apps == expected.apps)
    }
}
#endif
