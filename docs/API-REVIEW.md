# API self-review: RAMDeckApp

RAMDeck was written on Linux, so `Sources/RAMDeckApp` has **never been compiled**. This file lists every Darwin,
Mach, AppKit, SwiftUI and ServiceManagement API the app target uses, with the signature as Swift imports it and
why I believe the call is correct. It's meant to make the first macOS build fast to check and fast to fix.

Confidence: **High** means a long-standing, widely used API whose Swift signature I'm sure of. **Medium** means
the API is real and current, but there's a specific detail worth checking on the first build or run.

## Darwin / Mach (`DarwinMemorySource.swift`)

| Call | Swift signature (as imported) | Why it's right | Confidence |
|---|---|---|---|
| `mach_host_self()` | `func mach_host_self() -> mach_port_t` | Standard host port. Called **once** and stored, because each call adds a send right. `host_t` is a typealias of `mach_port_t`. | High |
| `host_page_size(_:_:)` | `(host_t, UnsafeMutablePointer<vm_size_t>!) -> kern_return_t` | Same call `vm_stat` uses to size its page counts. `vm_size_t` is `UInt`. | High |
| `host_statistics64(_:_:_:_:)` | `(host_t, host_flavor_t, host_info64_t!, UnsafeMutablePointer<mach_msg_type_number_t>!) -> kern_return_t` | `host_info64_t` is `UnsafeMutablePointer<integer_t>`, so the `vm_statistics64` struct is rebound to `integer_t`. `HOST_VM_INFO64` imports as an `Int32` constant. `HOST_VM_INFO64_COUNT` is a `sizeof` macro Swift can't import, so the count is computed as `MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size`, the usual Swift idiom. | High |
| `vm_statistics64` fields | `free_count`, `active_count`, `inactive_count`, `speculative_count`, `wire_count`, `compressor_page_count`, `purgeable_count`, `external_page_count`, `internal_page_count`, `throttled_count`: all `natural_t` (`UInt32`) | Field names match `<mach/vm_statistics.h>`. Each is widened to `UInt64` before any multiplication. | High |
| `KERN_SUCCESS` | `Int32` constant | Compared against `kern_return_t` (`Int32`). | High |
| `sysctlbyname(_:_:_:_:_:)` | `(UnsafePointer<CChar>!, UnsafeMutableRawPointer!, UnsafeMutablePointer<Int>!, UnsafeMutableRawPointer!, Int) -> Int32` | A Swift `String` bridges to `UnsafePointer<CChar>`. `&value` of any `inout T` converts to a raw pointer, and `size_t` is `Int`. The helper also checks the returned size, so a type mismatch fails cleanly. | High |
| `hw.memsize` | `UInt64` | Documented 64-bit installed RAM. | High |
| `vm.swapusage` → `xsw_usage` | `xsu_total`, `xsu_avail`, `xsu_used`: `UInt64`, `xsu_pagesize: UInt32`, `xsu_encrypted: boolean_t` | Struct from `<sys/sysctl.h>`, imported with a zero-initialising `init()`. The size check covers padding. | High |
| `kern.memorystatus_vm_pressure_level` | `Int32` | The kernel exports an `int` holding `1`/`2`/`4` (normal/warn/critical, the dispatch memory-pressure flags). Mapping is in RAMCore's `PressureLevel`. | Medium: readable without root on current macOS as far as I know. If it isn't, the app falls back to `.normal`. |
| `proc_listallpids(_:_:)` | `(UnsafeMutableRawPointer!, Int32) -> Int32` | From `<libproc.h>`. It returns the **number of pids** (not bytes), and with a `nil` buffer it returns the current count, which sizes the buffer. The buffer size argument is in **bytes** (`raw.count`). | High |
| `proc_pid_rusage(_:_:_:)` | `(Int32, Int32, UnsafeMutablePointer<rusage_info_t?>!) -> Int32` | `rusage_info_t` is `UnsafeMutableRawPointer`, so the C parameter `rusage_info_t *` becomes `UnsafeMutablePointer<rusage_info_t?>`. The `rusage_info_v4` struct pointer is rebound to that type, the established Swift pattern for this call. `RUSAGE_INFO_V4` imports as `Int32`. Returns 0 on success. | High |
| `rusage_info_v4.ri_phys_footprint` | `UInt64` | Physical footprint, the Activity Monitor "Memory" value. | High |
| `rusage_info_v4.ri_proc_start_abstime` | `UInt64` | Used with the pid as a cache key, so a recycled pid never inherits an old name. | High |
| `proc_pidpath(_:_:_:)` | `(Int32, UnsafeMutableRawPointer!, UInt32) -> Int32` | Buffer is 4096 bytes (`PROC_PIDPATHINFO_MAXSIZE` = 4 × `MAXPATHLEN`, written out because the macro is an expression). Returns the path length, or ≤ 0 on failure. | High |
| `proc_name(_:_:_:)` | `(Int32, UnsafeMutableRawPointer!, UInt32) -> Int32` | 64-byte buffer (the kernel returns at most 2 × `MAXCOMLEN` = 32 chars). | High |
| `String(cString:)` | `init(cString: UnsafePointer<CChar>)` | Pointer overload, not the `[CChar]` one that's deprecated in Swift 6. Both buffers are NUL-terminated by the kernel. | High |

Expected runtime behaviour, not a signature problem: `proc_pid_rusage` returns `EPERM` for processes owned by other
users (and for most root daemons) when RAMDeck runs unprivileged. Those processes are skipped and are still part of
the system totals.

## AppKit

| Call | Where | Why it's right | Confidence |
|---|---|---|---|
| `NSApplication.shared`, `.delegate`, `.run()` | `RAMDeck.swift` | Classic manual app startup from a `@main @MainActor` type. The delegate is kept alive with `withExtendedLifetime` because `NSApplication.delegate` is weak. | High |
| `setActivationPolicy(.accessory)` | `RAMDeck.swift` | No Dock icon when run unbundled. Mirrors `LSUIElement`. | High |
| `NSPanel(contentRect:styleMask:backing:defer:)` | `DesktopPanel.make` | Inherited designated initializer. `DesktopPanel` declares no initializers, so it inherits all of `NSPanel`'s and nothing has to be overridden. | High |
| `.borderless`, `.nonactivatingPanel` style masks | `DesktopPanel` | `NSWindow.StyleMask` members. A non-activating panel never brings RAMDeck forward. | High |
| `isOpaque`, `backgroundColor = .clear`, `hasShadow`, `hidesOnDeactivate`, `isReleasedWhenClosed`, `isMovable`, `animationBehavior` | `DesktopPanel` | Standard `NSWindow`/`NSPanel` properties. `hidesOnDeactivate` must be `false` because `NSPanel` defaults it to `true`. | High |
| `CGWindowLevelForKey(.desktopIconWindow)` | `DesktopPanel` | `(CGWindowLevelKey) -> CGWindowLevel` (`Int32`), wrapped as `NSWindow.Level(rawValue: Int(...) + 1)`. | High |
| `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]` | `DesktopPanel` | `NSWindow.CollectionBehavior` members: every Space, unaffected by Mission Control, skipped by ⌘\`. | High |
| `ignoresMouseEvents` | `DesktopPanel`, `PanelController` | `true` normally. Flipped to `false` only while Option is held and the position is unlocked. | High |
| `canBecomeKey` / `canBecomeMain` overrides | `DesktopPanel` | Read-only `NSWindow` properties, overridden to return `false`. | High |
| `NSWindow.performDrag(with:)` | `DragHandleView.mouseDown` | macOS 10.11+. Runs the system drag loop, snapping and all. | High |
| `NSView.acceptsFirstMouse(for:)` | `DragHandleView` | `(NSEvent?) -> Bool`. Lets the first click start the drag on a window that is never key. | High |
| `orderFrontRegardless()`, `orderOut(_:)`, `setFrameTopLeftPoint(_:)`, `frame` | `PanelController` | `orderFrontRegardless` shows the panel without activating the app. | High |
| `NSWindow.didMoveNotification`, `NSApplication.didChangeScreenParametersNotification` | `PanelController` | Selector-based observers on an `NSObject` subclass, which avoids closure-isolation issues. | High |
| `NSWorkspace.shared.notificationCenter` + `screensDidSleepNotification` / `screensDidWakeNotification` | `PanelController` | Workspace notifications are only posted on the workspace's own center, which is the one used. | High |
| `NSEvent.addGlobalMonitorForEvents(matching:handler:)` / `addLocalMonitorForEvents(matching:handler:)` | `PanelController` | Return `Any?`. Handlers are `(NSEvent) -> Void` and `(NSEvent) -> NSEvent?`, called on the main thread, so `MainActor.assumeIsolated` is safe. | Medium: whether **global** `.flagsChanged` monitoring needs Accessibility permission on current macOS is the main open question (see README). |
| `NSEvent.modifierFlags` (class property), `.contains(.option)` | `PanelController` | Current modifier state, used when the lock is toggled. | High |
| `NSScreen.main`, `NSScreen.screens`, `visibleFrame` | `PanelController` | Used to place the panel and to recover it after a display is unplugged. | High |
| `NSHostingView(rootView:)` | `PanelController` | SwiftUI → AppKit bridge. Used as-is, not subclassed, so no override questions. | High |
| `autoresizingMask = [.width, .height]` | `PanelController` | Pins the hosting view and drag handle to the container. | High |
| `NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)` | `StatusMenuController` | Standard menu bar item. The controller keeps a strong reference. | High |
| `NSImage(systemSymbolName:accessibilityDescription:)`, `isTemplate` | `StatusMenuController` | macOS 11+, failable. `"memorychip"` is an SF Symbol available since SF Symbols 2 (macOS 11). | High |
| `NSMenu`, `NSMenuItem(title:action:keyEquivalent:)`, `.separator()`, `target`, `state`, `isHidden`, `isEnabled`, `autoenablesItems` | `StatusMenuController` | Classic API. Items are built in `init` rather than as property defaults to sidestep isolated-default-value rules. | High |
| `NSMenuDelegate.menuNeedsUpdate(_:)` | `StatusMenuController` | Refreshes titles and check marks just before the menu opens. | High |
| `#selector(NSApplication.terminate(_:))` with a nil target | `StatusMenuController` | Goes up the responder chain to `NSApp`, the standard Quit item. | High |
| `NSAlert`, `runModal()`, `NSApp.activate(ignoringOtherApps:)` | `StatusMenuController` | Only on a Launch at Login error. `activate(ignoringOtherApps:)` is deprecated in macOS 14 but still works and keeps macOS 13 support. Expect a deprecation **warning**. | High |
| `NSWorkspace.shared.icon(forFile:)` | `AppIconCache` | Returns the bundle's icon as a multi-resolution `NSImage`, cached per path. | High |
| `NSColor(name:dynamicProvider:)`, `NSAppearance.bestMatch(from:)`, `NSColor(srgbRed:green:blue:alpha:)` | `Palette` | macOS 10.15+. The provider is re-run whenever the effective appearance changes, which gives automatic light/dark. | High |
| `UserDefaults.standard` `array(forKey:)`, `bool(forKey:)`, `object(forKey:)`, `set(_:forKey:)` | `Preferences` | The position is stored as `[Double]`, a plist-safe type. | High |
| `CommandLine.arguments` | `AppDelegate` | Stdlib. Enables `--demo`. | High |

## ServiceManagement

| Call | Why it's right | Confidence |
|---|---|---|
| `SMAppService.mainApp` | macOS 13+, the modern replacement for `SMLoginItemSetEnabled`. | High |
| `register()` / `unregister()` | Both `throws`, called inside `do/catch`. | High |
| `status == .enabled` / `.requiresApproval` | `SMAppService.Status` cases. | High |
| `SMAppService.openSystemSettingsLoginItems()` | Static, macOS 13+. Opens Login Items when the user must approve. | High |

## SwiftUI

| API | Availability / note |
|---|---|
| `ObservableObject`, `@Published`, `@ObservedObject` | macOS 10.15. Chosen over `@Observable` (macOS 14) to keep macOS 13 support. |
| `@Environment(\.accessibilityReduceMotion)` | macOS 10.15. Turns the spring animation off. |
| `.background { }`, `.overlay { }` (view-builder forms) | macOS 12 |
| `Shape.fill(.ultraThinMaterial)` | macOS 12. **Medium** confidence on the *look*: see README for the behind-window blur question. |
| `RoundedRectangle(cornerRadius:style: .continuous)`, `.strokeBorder(_:lineWidth:)`, `Circle().trim(from:to:)`, `StrokeStyle(lineWidth:lineCap:)` | macOS 10.15 |
| `.fontDesign(.rounded)` | macOS 13. Every `Text` also gets an explicit `.system(size:weight:design: .rounded)` through `Font.rounded`. |
| `.monospacedDigit()` on `View` | macOS 12 |
| `.foregroundStyle(.secondary / .tertiary)` | macOS 12 |
| `.animation(_:value:)`, `Animation.spring(response:dampingFraction:)` | macOS 10.15 / 12 |
| `.transition(.opacity)`, `ForEach` over `Identifiable` | macOS 10.15. Ids are stable (bundle path or name), so rows animate when they reorder. |
| `ProgressView().controlSize(.small)` | macOS 11 |
| `GeometryReader`, `Capsule`, `Divider` | macOS 10.15 |
| `Image(nsImage:)`, `.resizable()`, `.interpolation(.high)`, `Image(systemName:)` | macOS 10.15 / 11 |
| `.accessibilityElement(children:)`, `.accessibilityLabel(_:)` | macOS 11 |
| `PreviewProvider` | Works with any Xcode. `#Preview` would need macOS 14. |

## Concurrency notes (Swift 5 language mode)

- `AppDelegate`, `PanelController`, `StatusMenuController`, `WidgetModel` and `AppIconCache` are `@MainActor`.
  AppKit calls into them on the main thread.
- `MemorySampler` and `DarwinMemorySource` are deliberately **not** actor-isolated. They run on one serial utility
  queue. The snapshot callback is `@Sendable` and hops to the main actor with `Task { @MainActor in … }`.
  `MemorySnapshot` and everything inside it is `Sendable`.
- Event-monitor closures read `event.modifierFlags` first, then call into the controller via `MainActor.assumeIsolated`
  (back-deployed, `@_alwaysEmitIntoClient`).
- The most likely first-build issues are concurrency **warnings** from SDK annotations newer than this code assumes.
  Swift 5 mode keeps them from being errors.
