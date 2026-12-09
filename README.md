# RAMDeck

RAMDeck is a macOS desktop widget that shows available memory and the apps using it, updated live.

![macOS 13 or later](https://img.shields.io/badge/macOS-13%2B-blue) ![Swift 6](https://img.shields.io/badge/Swift-6-orange) ![License MIT](https://img.shields.io/badge/license-MIT-green)

![RAMDeck desktop widget showing its memory charts and Appearance settings](docs/ramdeck-demo.gif)

The demo uses sample data. RAMDeck sits above your wallpaper and below your windows on every Space, with no Dock icon.

## Quick start

You'll need macOS 13 Ventura or later and a Swift 6 toolchain, such as Xcode 16 or later or matching Command Line Tools. Build and install from source. Quit any older RAMDeck instance before replacing it.

```sh
git clone https://github.com/noahweiss3/ram-widget.git
cd ram-widget
scripts/bundle.sh
mv RAMDeck.app /Applications/
open /Applications/RAMDeck.app
```

The bundle is ad-hoc signed. Put it in its final location before enabling Launch at Login. For a universal arm64 and x86_64 build, pass `--universal` to `scripts/bundle.sh` with full Xcode installed. Use `--output DIR` to choose a destination or `SIGN_IDENTITY="Developer ID Application: …"` to sign with your certificate.

## Make it yours

Click the **gear** to open Appearance. Changes appear immediately and are saved for your next launch.

- Choose **Ring**, **Stacked Bar**, or **Compact Ranked Bars**. Ring is the default.
- Show 1–10 top apps. The default is 8, and remaining apps are grouped into **Other**.
- Show or hide the footer with swap, compressed memory, and cached files. Swap appears when it is in use.

Click **Memory Breakdown** to collapse or expand the app list. The summary and any enabled footer stats stay visible. The summary shows used and available memory, with a color based on macOS memory pressure.

Hold **⌥ Option** and drag the card to move it. Your position is remembered. The **ellipsis menu** contains Lock Position, Hide Widget, Launch at Login, and Quit. When the widget is hidden, click the memory chip in the menu bar to bring it back. The chip disappears while the widget is visible.

RAMDeck samples memory every two seconds and pauses sampling while hidden or when displays are asleep. To preview fixed sample data, run `.build/release/RAMDeck --demo` after building, or `swift run RAMDeck --demo`.

## How memory is measured

Each app's number is the sum of its processes' physical footprints, including helper processes grouped under their parent app. Physical footprint includes charged compressed memory and avoids some of the double counting that makes resident set size (RSS) misleading. Processes macOS does not allow RAMDeck to inspect are omitted.

System used memory is app memory plus wired and compressed memory. Cached memory includes file-backed and purgeable pages, and available memory is total minus used. App footprints can overlap, so the Stacked Bar is an estimated composition. When summed footprints exceed system used memory, segment widths are scaled to fit. Displayed app numbers remain the reported footprints.

## Development

```sh
swift build -c release
swift test
```

Check the final test summary for the result. Swift 6.3 has a [reported test runner early-exit issue](https://github.com/swiftlang/swift/issues/91716).

If standalone Apple Command Line Tools cannot find `Testing`, point Swift at the bundled framework and runtime.

```sh
RAMDECK_CLT=/Library/Developer/CommandLineTools/Library/Developer
swift test \
  -Xswiftc -F -Xswiftc "$RAMDECK_CLT/Frameworks" \
  -Xlinker -rpath -Xlinker "$RAMDECK_CLT/Frameworks" \
  -Xlinker -rpath -Xlinker "$RAMDECK_CLT/usr/lib"
```

`Sources/RAMCore` contains the platform-independent memory calculations and grouping logic. `Sources/RAMDeckApp` contains the macOS interface and data source. RAMCore also builds and tests on Linux with `swift build && swift test`. The RAMDeck executable is a stub there. See [the API review](docs/API-REVIEW.md) for the Darwin and AppKit calls.

## License

RAMDeck is available under the [MIT License](LICENSE).
