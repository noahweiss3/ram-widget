/// A `MemorySource` with hand-set values. Used by the tests, SwiftUI previews and `RAMDeck --demo`.
public final class FakeMemorySource: MemorySource {
    public var processList: [ProcessSample]
    public var vmCounters: VMCounters?
    public var pressureRaw: Int32?
    /// How many times each method was called, so tests can check refresh behaviour.
    public private(set) var processCalls = 0
    public private(set) var counterCalls = 0

    public init(processes: [ProcessSample], counters: VMCounters?, pressureRaw: Int32? = 1) {
        self.processList = processes
        self.vmCounters = counters
        self.pressureRaw = pressureRaw
    }

    public func processes() -> [ProcessSample] {
        processCalls += 1
        return processList
    }

    public func counters() -> VMCounters? {
        counterCalls += 1
        return vmCounters
    }

    public func pressureLevelRawValue() -> Int32? { pressureRaw }
}

extension FakeMemorySource {
    /// A believable 16 GB Apple-silicon Mac in the middle of a workday.
    public static func demo() -> FakeMemorySource {
        let mb: UInt64 = 1 << 20
        func p(_ pid: Int32, _ path: String, _ megabytes: UInt64) -> ProcessSample {
            let name = String(path.split(separator: "/").last ?? "")
            return ProcessSample(pid: pid, name: name, executablePath: path, footprintBytes: megabytes * mb)
        }
        let chrome = "/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Versions/131.0.6778.86/Helpers"
        let processes: [ProcessSample] = [
            p(101, "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", 420),
            p(102, chrome + "/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", 610),
            p(103, chrome + "/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)", 380),
            p(104, chrome + "/Google Chrome Helper (GPU).app/Contents/MacOS/Google Chrome Helper (GPU)", 290),
            p(201, "/Applications/Slack.app/Contents/MacOS/Slack", 180),
            p(202, "/Applications/Slack.app/Contents/Frameworks/Slack Helper (Renderer).app/Contents/MacOS/Slack Helper (Renderer)", 520),
            p(301, "/Applications/Visual Studio Code.app/Contents/MacOS/Electron", 210),
            p(302, "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper (Plugin).app/Contents/MacOS/Code Helper (Plugin)", 640),
            p(303, "/Applications/Visual Studio Code.app/Contents/Frameworks/Code Helper (Renderer).app/Contents/MacOS/Code Helper (Renderer)", 330),
            p(401, "/System/Applications/Mail.app/Contents/MacOS/Mail", 310),
            p(501, "/System/Applications/Photos.app/Contents/MacOS/Photos", 150),
            p(502, "/System/Applications/Photos.app/Contents/XPCServices/com.apple.photos.ImageConversionService.xpc/Contents/MacOS/com.apple.photos.ImageConversionService", 560),
            p(601, "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", 140),
            p(701, "/System/Applications/Notes.app/Contents/MacOS/Notes", 460),
            p(801, "/opt/homebrew/bin/node", 240),
            p(802, "/opt/homebrew/bin/node", 120),
            p(901, "/System/Applications/Music.app/Contents/MacOS/Music", 190),
            p(902, "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock", 90),
            p(903, "/System/Library/CoreServices/Spotlight.app/Contents/MacOS/Spotlight", 70),
            p(904, "/usr/libexec/trustd", 30),
        ]
        // 16 GB = 1 048 576 pages of 16 KB. The page counts add up the way a real Mac's do:
        // free (incl. speculative) + active + inactive + wired + compressor = total.
        // Result: ~10.0 GB used, ~6.0 GB available, ~4.7 GB cached, a little swap.
        let counters = VMCounters(
            pageSize: 16_384, physicalMemory: 16 * (1 << 30),
            freeCount: 84_576, activeCount: 370_000, inactiveCount: 354_000, speculativeCount: 6_000,
            wireCount: 170_000, compressorPageCount: 70_000, purgeableCount: 9_000,
            externalPageCount: 300_000, internalPageCount: 424_000, throttledCount: 0,
            swapUsedBytes: 412 * mb, swapTotalBytes: 2048 * mb
        )
        return FakeMemorySource(processes: processes, counters: counters, pressureRaw: 1)
    }
}
