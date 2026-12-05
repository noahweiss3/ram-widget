# RAMDeck

A calm little macOS desktop widget that shows how much memory you have left and which apps are using it.

RAMDeck sits on your wallpaper, under your windows, on every Space. At the top, a soft ring shows overall
memory use and how much is **available**. Below it are the eight hungriest apps as quiet capsule bars, with every
helper process folded into the app it belongs to: all of Chrome's renderers count as "Google Chrome",
and VS Code's plugin hosts count as "Visual Studio Code". A small footer shows swap, compressed and cached memory.

![RAMDeck on the desktop](docs/screenshot.png)
<!-- Screenshot placeholder: run `RAMDeck --demo` on a Mac, capture the widget, save it as docs/screenshot.png. -->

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

## Unverified on Linux

RAMDeck was written on Linux, where AppKit, SwiftUI and the Darwin kernel APIs don't exist. RAMCore and its tests
were built and run on Linux; nothing in `Sources/RAMDeckApp` has been compiled for macOS or run on a Mac yet.
Specifically:

- **The macOS app target has never been compiled.** Every file in `Sources/RAMDeckApp` sits inside `#if os(macOS)`,
  so on Linux the compiler skips it. The API calls were checked by hand against Apple's headers and documentation
  (see [docs/API-REVIEW.md](docs/API-REVIEW.md)), but expect a first build on a Mac to need small fixes. Strict
  concurrency differences between SDK versions are the most likely source; the package uses Swift 5 language mode to keep those to warnings.
- **`DarwinMemorySource` has never run.** Footprint values, the pid-list sizing and the page-size math are untested
  against a real kernel. In particular, `proc_pid_rusage` is expected to fail (EPERM) for processes owned by other users
  and most root daemons, so `kernel_task`, `WindowServer` and similar won't appear in the app list when RAMDeck runs as
  a normal user. They are still counted in the system totals and the ring.
- **The window behaviour is untested:** desktop-level placement, staying put across Spaces and Mission Control, click-through,
  and Option-drag. One open question: whether a global `.flagsChanged` monitor fires without Accessibility permission on
  current macOS. If Option-drag does nothing, granting RAMDeck Accessibility access in System Settings › Privacy & Security
  should fix it.
- **The look is unverified.** It's untested whether `.ultraThinMaterial` blurs the wallpaper behind a transparent
  desktop-level panel (if it shows flat grey, swap in an `NSVisualEffectView` with `.behindWindow` blending), and the
  spacing, light/dark colors, icon rendering and spring animations have never been seen on screen. There is no real screenshot yet.
- **Launch at Login (`SMAppService.mainApp`)** has not been exercised, and it needs the bundled `.app`, ideally in `/Applications`.
- **`scripts/bundle.sh`** has only been syntax-checked (`bash -n`). It has not run `swift build`, `codesign` or `plutil` on a Mac.
- **Swift Testing on macOS:** the tests use Swift Testing (`import Testing`). They pass on Linux with Swift 6.4.3;
  on macOS they need Xcode 16+ or the Swift 6 Command Line Tools.
