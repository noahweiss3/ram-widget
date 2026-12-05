#if os(macOS)
import Foundation
import RAMCore

/// What the SwiftUI view observes. Updated on the main thread at most every 2 seconds,
/// and only when the numbers actually changed.
@MainActor
final class WidgetModel: ObservableObject {
    @Published private(set) var snapshot: MemorySnapshot?
    /// True while Option is held and the position is unlocked: the card shows a faint outline.
    @Published var isMovable = false

    private let sampler: MemorySampler

    init(source: MemorySource, builder: SnapshotBuilder = SnapshotBuilder()) {
        sampler = MemorySampler(source: source, builder: builder)
        // Called on the sampler's background queue; hop to the main actor to publish.
        // (`model` is a `let`, so the @Sendable Task closure captures no mutable state.)
        sampler.onSnapshot = { [weak self] snapshot in
            guard let model = self else { return }
            Task { @MainActor in model.apply(snapshot) }
        }
    }

    func start() { sampler.start() }
    func stop() { sampler.stop() }

    private func apply(_ new: MemorySnapshot) {
        // Skipping identical snapshots means SwiftUI does no work at all when nothing moved.
        if snapshot != new { snapshot = new }
    }
}

/// Polls a `MemorySource` every 2 seconds on a background utility queue.
///
/// A `DispatchSourceTimer` with leeway lets the system coalesce wake-ups; there is no
/// faster polling anywhere in the app and no per-frame work.
final class MemorySampler {
    static let interval: DispatchTimeInterval = .seconds(2)

    /// Called on the sampler queue. `@Sendable` so it is never inferred to be main-actor isolated.
    var onSnapshot: (@Sendable (MemorySnapshot) -> Void)?

    private let source: MemorySource
    private let builder: SnapshotBuilder
    private let queue = DispatchQueue(label: "RAMDeck.sampler", qos: .utility)
    private var timer: DispatchSourceTimer?

    init(source: MemorySource, builder: SnapshotBuilder) {
        self.source = source
        self.builder = builder
    }

    /// Starts sampling immediately, then every 2 s. Calling it twice is harmless.
    func start() {
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.interval, leeway: .milliseconds(300))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    private func tick() {
        guard let snapshot = builder.snapshot(from: source) else { return }
        onSnapshot?(snapshot)
    }
}
#endif
