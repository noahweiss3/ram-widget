// Entry point. The real app is macOS-only; on other platforms this target builds to a
// stub so `swift build` succeeds everywhere and RAMCore can be developed and tested on Linux.

#if os(macOS)
import AppKit

@main
@MainActor
enum RAMDeckEntry {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // No Dock icon or app menu. The bundled Info.plist also sets LSUIElement=true;
        // this line covers `swift run`, where there is no Info.plist.
        app.setActivationPolicy(.accessory)
        app.run()
        // NSApplication keeps only a weak reference to its delegate; this keeps it alive.
        withExtendedLifetime(delegate) {}
    }
}

#else

@main
enum RAMDeckEntry {
    static func main() {
        print("RAMDeck is a macOS app. On this platform only the RAMCore library and its tests are useful.")
    }
}

#endif
