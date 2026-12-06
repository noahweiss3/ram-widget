# RAMDeck

A calm little macOS desktop widget that shows how much memory you have left and which apps are using it.

RAMDeck sits on your wallpaper, under your windows, on every Space. At the top, a soft ring shows overall
memory use and how much is **available**. Below it are the eight hungriest apps as quiet capsule bars, with every
helper process folded into the app it belongs to: all of Chrome's renderers count as "Google Chrome",
and VS Code's plugin hosts count as "Visual Studio Code". A small footer shows swap, compressed and cached memory.

## What it shows

| Area | Contents |
|---|---|
| Ring | Memory in use out of total RAM. Green, amber or red follows macOS memory pressure (normal / warning / critical). The centre shows how much is available. |
| Apps | Top 8 apps by memory, with their real icons, then one "Other" row for the rest. Helpers, XPC services and login items are counted under their parent `.app`. |
| Footer | Swap used (hidden when zero), compressed memory and cached files. |

It refreshes every 2 seconds and stops sampling while it's hidden or the displays are asleep.

**Moving it:** hold **⌥ Option** and drag the card. The position is remembered. Choose **Lock Position** in the
menu bar item to stop it moving at all.

**Menu bar** (the memory chip icon): Show/Hide Widget, Lock/Unlock Position, Launch at Login, Quit.
RAMDeck has no Dock icon.

## Building on macOS

Requirements: macOS 13 Ventura or later, Swift 6 toolchain (Xcode 16 or later, or the matching Command Line Tools).

```sh
git clone https://github.com/noahweiss3/ram-widget.git
cd ram-widget

swift build -c release          # builds .build/release/RAMDeck
swift test                      # runs the RAMCore unit tests
```

If `swift test` reports that it cannot find `Testing` with the standalone Apple Command Line Tools,
point Swift at the framework and runtime bundled with the tools:

```sh
RAMDECK_CLT=/Library/Developer/CommandLineTools/Library/Developer
swift test \
  -Xswiftc -F -Xswiftc "$RAMDECK_CLT/Frameworks" \
  -Xlinker -rpath -Xlinker "$RAMDECK_CLT/Frameworks" \
  -Xlinker -rpath -Xlinker "$RAMDECK_CLT/usr/lib"
```

### Making the .app

A bare binary runs fine (`.build/release/RAMDeck`), but Launch at Login needs a real app bundle. The script does it all:

```sh
scripts/bundle.sh               # → ./RAMDeck.app (ad-hoc signed)
open RAMDeck.app
mv RAMDeck.app /Applications/   # recommended before enabling Launch at Login
```

Options: `--universal` builds arm64 + x86_64 (needs full Xcode), `--output DIR` picks the destination, and
`SIGN_IDENTITY="Developer ID Application: …"` signs with your certificate instead of ad-hoc.

If you'd rather do it by hand, an app bundle is just this layout:

```
RAMDeck.app/
└── Contents/
    ├── Info.plist        ← Support/Info.plist (CFBundleExecutable=RAMDeck, LSUIElement=true)
    └── MacOS/
        └── RAMDeck       ← .build/release/RAMDeck
```

`LSUIElement = true` in `Info.plist` makes RAMDeck an agent app: no Dock icon and no app menu, only the menu bar item.
The app also calls `NSApp.setActivationPolicy(.accessory)` so `swift run` behaves the same way.

Want to see it without your real numbers? `RAMDeck --demo` (or `swift run RAMDeck --demo`) shows a fixed sample of a 16 GB Mac.

## Why "footprint" and not RSS

RAMDeck reports each process's **physical footprint** (`ri_phys_footprint` from `proc_pid_rusage`), the same number
Activity Monitor shows in its Memory column. Resident set size (RSS) is misleading on macOS:

- it counts shared pages (frameworks, the dyld shared cache) in full for every process that maps them, so adding up RSS
  across Chrome's twenty helpers counts the same memory many times over;
- it leaves out memory that has been compressed, so a process can look small just because macOS squeezed it;
- it includes clean file-backed pages that the system can drop at any moment.

Footprint counts what a process is actually responsible for: its dirty private memory, including the compressed
part, plus things like IOKit and GPU allocations charged to it. That's what grows when an app leaks, and it's what
adds up sensibly when we group helpers into one app.

System totals follow Activity Monitor too: *used* = app memory + wired + compressed, *cached* = file-backed + purgeable,
and *available* = total − used.

## Project layout

```
Package.swift
Sources/
  RAMCore/          Pure Swift, no Foundation, no Darwin. All the logic, fully unit-tested.
    AppGrouper        process list → one group per app (outermost .app wins, name fallbacks for helpers)
    MemorySummary     vm_statistics64-style counters → total / used / cached / available / compressed / swap
    TopNRanker        top N + "Other", stable order for ties
    ByteFormatter     "812 MB", "3.4 GB"
    PressureLevel     kern.memorystatus_vm_pressure_level → normal / warning / critical → color role
    MemorySource      the protocol the app reads from; FakeMemorySource for tests, previews and --demo
  RAMDeckApp/       macOS only (#if os(macOS)): AppKit panel, menu bar item, SwiftUI views,
                    DarwinMemorySource (the proc_pid_rusage / host_statistics64 / sysctl calls)
Tests/RAMCoreTests/ Swift Testing suite for RAMCore
Support/Info.plist  bundle metadata used by scripts/bundle.sh
scripts/bundle.sh   release build → RAMDeck.app
docs/API-REVIEW.md  every Darwin/AppKit call used, and why its signature is believed correct
```

RAMCore builds and tests on Linux as well as macOS (`swift build && swift test`). On Linux the `RAMDeck`
executable builds as a stub that prints a message.

## Verified on macOS

RAMDeck has been built, packaged, and run on an Apple silicon Mac. The widget supports wallpaper
blur and Option-drag, and the ring changed from amber to green as macOS memory pressure returned
to normal. All 46 RAMCore tests passed using the standalone Command Line Tools.

## License

RAMDeck is available under the [MIT License](LICENSE).
