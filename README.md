<div align="center">

# RAMDeck

**A desktop widget for macOS that shows how much memory is free and which apps are using it, updated live.**

[![CI](https://github.com/noahweiss3/ram-widget/actions/workflows/ci.yml/badge.svg)](https://github.com/noahweiss3/ram-widget/actions/workflows/ci.yml)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

![The RAMDeck widget on a Mac desktop, showing available memory, the apps using the most memory, and the Appearance settings window](docs/ramdeck-demo.gif)

</div>

RAMDeck puts a small frosted card on your desktop. It sits above your wallpaper and below your windows, on every Space, with no Dock icon. At a glance it tells you how much memory is available, how much is in use, how much pressure macOS is under, and which apps are using the most. The demo above uses sample data.

## Contents

- [Features](#features)
- [Install](#install)
- [Using RAMDeck](#using-ramdeck)
- [Troubleshooting and FAQ](#troubleshooting-and-faq)
- [How memory is measured](#how-memory-is-measured)
- [Development](#development)
- [License](#license)

## Features

### Three chart styles

![RAMDeck switching between its three chart styles: Ring, Stacked Bar and Compact Ranked Bars](docs/chart-styles.gif)

- **Ring** (the default): a ring that fills as memory is used, with the available amount in the middle. Each app row shows its icon, its size and a bar.
- **Stacked Bar**: one bar split into the apps shown, other apps, system and unassigned memory, and available memory, with a scale and a legend.
- **Compact Ranked Bars**: a large available number and a thin usage bar, with a compact app list that puts each app's size first.

### Choose how many apps to show

![The RAMDeck app list growing and shrinking as the number of top apps shown is changed](docs/top-apps.gif)

Show anywhere from 1 to 10 apps. The default is 8. Everything else is added together in one **Other** row, which says how many apps it contains.

### Also included

- **Memory pressure at a glance.** In Ring and Compact Ranked Bars, color follows macOS memory pressure: green for normal, amber for elevated, red for high.
- **Footer stats.** Compressed memory, cached memory, and swap. Swap only appears when it is in use. You can turn the footer off.
- **Collapsible app list.** Click **Memory Breakdown** to hide or show the list. The summary and footer stay visible.
- **Stays out of the way.** Clicks pass through the card to your desktop, except on its own buttons. The card never takes focus from the app you are using.
- **Light and dark mode.** Colors adjust automatically to your Mac's appearance.
- **Light on resources.** RAMDeck checks memory every two seconds and stops checking while the widget is hidden or your displays are asleep.
- **Accessible.** VoiceOver labels on the charts and rows. The update animation turns off when Reduce Motion is on.
- **Private.** RAMDeck has no network code. It reads memory statistics and process names from macOS, on your Mac.

## Install

There is no prebuilt download yet. You build RAMDeck from its source code on your own Mac with one script. It takes a few steps in Terminal, and you only need to copy and paste.

### What you need

- A Mac running **macOS 13 Ventura or later**.
- **Apple's Command Line Tools** (free) or **Xcode**, with Swift 6 or later. Step 1 below installs the Command Line Tools if you don't have them.

### Step 1: Install Apple's developer tools

1. Open **Terminal**: press Command-Space, type `Terminal`, and press Return.
2. Copy this line, paste it into Terminal, and press Return:

   ```sh
   xcode-select --install
   ```

3. A window appears asking to install the tools. Click **Install** and wait for it to finish. If Terminal says the tools are already installed, that is fine. Move on.
4. Check your Swift version:

   ```sh
   swift --version
   ```

   Look for `Swift version 6` or later in the output, for example `Apple Swift version 6.1`. If the version starts with 5, your tools are too old to build RAMDeck. Update them in **System Settings > General > Software Update**, or install the latest Xcode from the App Store.

### Step 2: Download and build RAMDeck

Paste these lines into Terminal and press Return:

```sh
git clone https://github.com/noahweiss3/ram-widget.git
cd ram-widget
scripts/bundle.sh --output /Applications
```

This downloads the source into a folder named `ram-widget` in your home folder, builds the app, and puts `RAMDeck.app` in your Applications folder. The first build can take a few minutes. You will see progress lines that start with `==>`. When it finishes, you will see this line:

```text
Built /Applications/RAMDeck.app
```

### Step 3: Open RAMDeck

```sh
open /Applications/RAMDeck.app
```

You can also double-click RAMDeck in your Applications folder.

**What you should see:** the RAMDeck card in the top-right corner of your main screen, just below the menu bar. It lives on the desktop, so your windows can cover it. Move or minimize them to see it. There is no Dock icon and no menu bar icon while the widget is showing. That is expected.

To start RAMDeck automatically when you log in, see [Launch at Login](#using-ramdeck).

### Update

1. Quit RAMDeck: click the **ellipsis (...)** button on the card, then **Quit RAMDeck**. If the widget is hidden, click the memory chip in the menu bar first to bring it back.
2. In Terminal, run:

   ```sh
   cd ~/ram-widget
   git pull
   scripts/bundle.sh --output /Applications
   open /Applications/RAMDeck.app
   ```

The script replaces the old app with the new one. Your settings and widget position are kept.

### Uninstall

1. If you turned on Launch at Login, turn it off first: click the **ellipsis (...)** button, then **Launch at Login**.
2. Quit RAMDeck: click the **ellipsis (...)** button, then **Quit RAMDeck**.
3. Drag **RAMDeck** from your Applications folder to the Trash.
4. Optional: remove saved settings and the source folder:

   ```sh
   defaults delete io.github.noahweiss3.RAMDeck
   rm -rf ~/ram-widget
   ```

## Using RAMDeck

The card has two buttons in its top-right corner: the **gear** (far right) and the **ellipsis (...)** next to it.

| To do this | Do this |
|---|---|
| Change the chart style, number of apps, or footer | Click the **gear** to open **Appearance**. Changes show up immediately and are saved for next time. |
| Move the widget | Hold **Option (⌥)** and drag the card. Its edge brightens while it can be moved. RAMDeck remembers where you put it. |
| Show or hide the app list | Click **Memory Breakdown**. |
| Stop the widget from being moved | Click the **ellipsis**, then **Lock Position**. Choose **Unlock Position** to undo it. |
| Hide the widget | Click the **ellipsis**, then **Hide Widget**. A memory chip icon appears in the menu bar. Click it to bring the widget back. The chip goes away while the widget is showing. |
| Start RAMDeck when you log in | Click the **ellipsis**, then **Launch at Login**. macOS may ask you to allow it in **System Settings > General > Login Items**. RAMDeck opens that page for you if it does. |
| Quit | Click the **ellipsis**, then **Quit RAMDeck**. |

Want to try it with fixed sample data, like the demo? Quit RAMDeck, then run:

```sh
/Applications/RAMDeck.app/Contents/MacOS/RAMDeck --demo
```

## Troubleshooting and FAQ

<details>
<summary><strong>I opened RAMDeck but I can't see the widget</strong></summary>

- **It may be behind your windows.** RAMDeck sits on the desktop, below all windows. Move or minimize windows to check.
- **It may be hidden.** Look for a memory chip icon in the menu bar. If it is there, the widget is hidden. Click the icon to show it. RAMDeck remembers that it was hidden, even after you quit and reopen it.
- **It may not be running.** Run `open /Applications/RAMDeck.app` again.
- **You unplugged a display.** If the saved position is no longer on any screen, RAMDeck moves the widget back to the top-right corner of your main screen.

</details>

<details>
<summary><strong>Launch at Login stopped working after I moved or updated the app</strong></summary>

Turn on Launch at Login only after `RAMDeck.app` is where you want to keep it, normally your Applications folder. If you moved or rebuilt the app afterward:

1. Open RAMDeck from its new location.
2. Click the **ellipsis**, then turn **Launch at Login** off and back on.
3. Check **System Settings > General > Login Items** and remove any old RAMDeck entry.

Launch at Login is greyed out when RAMDeck is not running from an app bundle, for example with `swift run`.

</details>

<details>
<summary><strong>Option-drag doesn't move the widget</strong></summary>

The position is probably locked. Click the **ellipsis**. If you see **Unlock Position**, click it, then try again.

</details>

<details>
<summary><strong><code>swift test</code> fails with "no such module 'Testing'"</strong></summary>

This happens with the standalone Command Line Tools, which ship the Swift Testing framework in a place Swift does not search by default. It only affects running the tests. Building and installing the app work without it. See [Tests](#tests) for the command that fixes it.

</details>

<details>
<summary><strong>The numbers don't match Activity Monitor</strong></summary>

They should be close, but they won't always match exactly:

- **Per-app numbers add up helper processes.** Activity Monitor lists each process on its own row. RAMDeck adds an app's helpers (for example, a browser's renderer processes) into one row, so the app's number is usually larger than its main process alone.
- **Some processes can't be read.** macOS does not let RAMDeck inspect processes owned by other users or most system daemons. They are left out of the app list, but still count toward used memory.
- **Timing.** RAMDeck and Activity Monitor take their readings at different moments, and memory changes constantly.
- **Units.** RAMDeck uses 1 GB = 1024 x 1024 x 1024 bytes, the same way macOS reports installed RAM.

See [How memory is measured](#how-memory-is-measured) for the details.

</details>

<details>
<summary><strong>Building into /Applications fails with "Permission denied"</strong></summary>

Your account can't write to the Applications folder. Build into your own Applications folder instead:

```sh
mkdir -p ~/Applications
scripts/bundle.sh --output ~/Applications
open ~/Applications/RAMDeck.app
```

</details>

<details>
<summary><strong>Why is there no download?</strong></summary>

There is no prebuilt release yet, so for now you build RAMDeck yourself with one script. The script signs the app ad hoc, which is enough to run it on your own Mac.

</details>

## How memory is measured

RAMDeck reads memory counters from the macOS kernel and uses the same definitions as Activity Monitor's Memory tab.

| Number | How it is calculated |
|---|---|
| **Used** | App memory + wired memory + compressed memory |
| **Available** | Total installed memory - used |
| **Cached** | File-backed pages + purgeable pages. macOS can reclaim these at any time, so they count as available. |
| **Compressed** | Physical memory occupied by the memory compressor |
| **Swap** | Swap space in use. Shown only when it is more than zero. |
| **Memory pressure** | Read from macOS (`kern.memorystatus_vm_pressure_level`). If it can't be read, RAMDeck shows normal. |

**Per-app numbers.** Each app's number is the sum of the physical footprints of all its processes. Physical footprint is the value Activity Monitor shows in its Memory column. It includes compressed memory charged to the app and avoids some of the double counting that makes resident set size (RSS) misleading.

**How processes are grouped into apps:**

1. A process inside an `.app` bundle belongs to the outermost app. Helpers, extensions and services shipped inside an app are counted with that app.
2. `kernel_task` gets its own row.
3. Other processes, including ones whose location macOS won't reveal, are grouped by name. `Slack Helper` becomes `Slack`, ten `node` processes become one `node` row, and WebKit's shared helper processes share one `WebKit` row.
4. A name-based group that matches an app's name is folded into that app.

**About the Stacked Bar.** App footprints can overlap, so the Stacked Bar is an estimated composition. When the app footprints add up to more than the used memory, the bar segments are scaled down to fit. The numbers in the list are always the reported footprints.

## Development

Developers: everything you need to build, test and change RAMDeck.

### Build and run

```sh
git clone https://github.com/noahweiss3/ram-widget.git
cd ram-widget
swift build                   # debug build
swift run RAMDeck --demo      # run with fixed sample data
swift build -c release        # release build at .build/release/RAMDeck
```

`swift run` has no app bundle, so Launch at Login is disabled there. The app still runs without a Dock icon.

### Build the app bundle

```sh
scripts/bundle.sh [--universal] [--output DIR]
```

- Builds a release binary and wraps it in `RAMDeck.app`, in the repository root by default.
- `--output DIR` puts the app somewhere else. An existing `RAMDeck.app` there is replaced.
- `--universal` builds for both Apple silicon (arm64) and Intel (x86_64). This needs full Xcode, not just the Command Line Tools.
- The app is signed ad hoc by default. Set `SIGN_IDENTITY="Developer ID Application: ..."` to sign with your own certificate.

### Tests

```sh
swift test
```

The tests use Swift Testing. `RAMCoreTests` covers the memory math, grouping, ranking and formatting. `RAMDeckAppTests` drives the real widget, its menu and the Appearance settings window.

When you run the tests with Swift 6.3, check the final test summary for the result. Swift 6.3 has a [reported test runner early-exit issue](https://github.com/swiftlang/swift/issues/91716).

If the standalone Command Line Tools can't find `Testing`, point Swift at the bundled framework and runtime:

```sh
RAMDECK_CLT=/Library/Developer/CommandLineTools/Library/Developer
swift test \
  -Xswiftc -F -Xswiftc "$RAMDECK_CLT/Frameworks" \
  -Xlinker -rpath -Xlinker "$RAMDECK_CLT/Frameworks" \
  -Xlinker -rpath -Xlinker "$RAMDECK_CLT/usr/lib"
```

### Continuous integration

[GitHub Actions](.github/workflows/ci.yml) runs on every push to `main` and on every pull request:

- **macOS** (`macos-15`, 15-minute timeout): `swift build`, `swift test`, then `scripts/bundle.sh`. Two tests are skipped: `testGearOpensTheSettingsMenuAndCanHideTheWidget` and `nativeGearAppliesAndPersistsAppearance`. They click the widget's header buttons, which open a real popup menu and settings window, and that blocks on a headless runner. They can also stall locally, so they need a rewrite that checks the menu without opening it.
- **Linux** (`swift:6.1` container): `swift build` and `swift test`. This checks that RAMCore stays platform independent.

To run the macOS test step the same way CI does:

```sh
swift test --skip 'testGearOpensTheSettingsMenuAndCanHideTheWidget|nativeGearAppliesAndPersistsAppearance'
```

### Project layout

```text
Sources/
  RAMCore/         Platform-independent logic: memory math, app grouping, ranking, formatting
  RAMDeckApp/      The macOS app: AppKit panel, SwiftUI views, Darwin memory source
Tests/
  RAMCoreTests/    Unit tests for RAMCore
  RAMDeckAppTests/ Tests that drive the real widget, menus and settings window
Support/
  Info.plist       App bundle metadata
scripts/
  bundle.sh        Builds and signs RAMDeck.app
docs/
  API-REVIEW.md    Notes on every Darwin, AppKit, SwiftUI and ServiceManagement call
.github/workflows/
  ci.yml           CI for macOS and Linux
```

`RAMCore` uses only the Swift standard library, so it builds and tests on Linux with `swift build && swift test`. Every file in `RAMDeckApp` is wrapped in `#if os(macOS)`, so on Linux the `RAMDeck` executable is a stub that prints a message. The package uses the Swift 5 language mode to keep the AppKit code free of strict-concurrency churn across SDK versions.

See [the API review](docs/API-REVIEW.md) for the Darwin and AppKit calls, their Swift signatures, and the behavior RAMDeck expects from each.

## License

RAMDeck is available under the [MIT License](LICENSE).
