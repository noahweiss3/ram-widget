/// Collapses a flat process list into one entry per app.
///
/// Rules, in order:
/// 1. **Bundle.** If the executable path contains a `.app` directory, the *outermost* one wins.
///    That folds Chrome/Electron helpers (`…/Google Chrome.app/…/Google Chrome Helper (Renderer).app/…`),
///    login items, app extensions and XPC services shipped inside an app into the app itself.
/// 2. **Kernel.** pid 0 / `kernel_task` gets its own system group.
/// 3. **Name fallback.** Without a bundle (or without a readable path) the executable name is used:
///    `"<App> Helper…"` is trimmed to `"<App>"`, a few known short names are expanded
///    (`Code` → `Visual Studio Code`), and WebKit's shared XPC services become one `WebKit` group.
///    Plain CLI tools simply group by executable name, so ten `node` processes become one row.
/// 4. **Merge.** A name-fallback group whose name matches a bundle group's name is folded into it.
///    That catches helpers whose path the OS would not reveal.
public struct AppGrouper: Sendable {
    /// Short helper base names mapped to the app's real display name.
    public var aliases: [String: String]

    public static let defaultAliases: [String: String] = [
        "Code": "Visual Studio Code",
        "Code - Insiders": "Visual Studio Code - Insiders",
        "Chrome": "Google Chrome",
    ]

    public init(aliases: [String: String] = AppGrouper.defaultAliases) {
        self.aliases = aliases
    }

    /// Who a single process belongs to.
    public struct Identity: Equatable, Sendable {
        public var id: String
        public var displayName: String
        public var kind: AppGroup.Kind
    }

    // MARK: - Grouping

    /// Groups `processes` and returns the groups sorted by footprint, largest first
    /// (ties broken by name, then id, so the order is fully deterministic).
    public func group(_ processes: [ProcessSample]) -> [AppGroup] {
        var byID: [String: AppGroup] = [:]
        byID.reserveCapacity(processes.count / 2)

        for process in processes {
            let identity = identify(process)
            if var existing = byID[identity.id] {
                existing.footprintBytes = existing.footprintBytes.addingSaturating(process.footprintBytes)
                existing.processCount += 1
                byID[identity.id] = existing
            } else {
                byID[identity.id] = AppGroup(
                    id: identity.id,
                    displayName: identity.displayName,
                    kind: identity.kind,
                    footprintBytes: process.footprintBytes,
                    processCount: 1
                )
            }
        }

        mergeNameGroupsIntoBundles(&byID)
        return byID.values.sorted(by: AppGroup.rankedBefore)
    }

    /// Fold `.process` groups into a `.bundle` group with the same display name.
    private func mergeNameGroupsIntoBundles(_ byID: inout [String: AppGroup]) {
        var bundleIDByName: [String: String] = [:]
        for group in byID.values {
            guard case .bundle = group.kind else { continue }
            let key = group.displayName.lowercased()
            // Two bundles with the same name (e.g. two copies of an app): pick deterministically.
            if let current = bundleIDByName[key], current < group.id { continue }
            bundleIDByName[key] = group.id
        }
        guard !bundleIDByName.isEmpty else { return }

        for (id, group) in byID where group.kind == .process {
            guard let targetID = bundleIDByName[group.displayName.lowercased()],
                  var target = byID[targetID] else { continue }
            target.footprintBytes = target.footprintBytes.addingSaturating(group.footprintBytes)
            target.processCount += group.processCount
            byID[targetID] = target
            byID[id] = nil
        }
    }

    // MARK: - Identity

    /// Works out which group a single process belongs to.
    public func identify(_ process: ProcessSample) -> Identity {
        if let path = process.executablePath, let bundle = Self.outermostAppBundle(in: path) {
            return Identity(id: bundle.path, displayName: bundle.name, kind: .bundle(path: bundle.path))
        }

        if process.pid == 0 || process.name == "kernel_task" {
            return Identity(id: "system:kernel_task", displayName: "kernel_task", kind: .system)
        }

        let base = Self.executableName(path: process.executablePath, fallback: process.name)
        let name = friendlyName(forExecutable: base)
        return Identity(id: "name:" + name.lowercased(), displayName: name, kind: .process)
    }

    /// Name-based rules for processes with no enclosing `.app`.
    public func friendlyName(forExecutable executable: String) -> String {
        let trimmed = executable.trimmingSpaces()
        guard !trimmed.isEmpty else { return "Unknown" }

        // WebKit runs its web content / networking / GPU processes as shared XPC services
        // (com.apple.WebKit.WebContent, .Networking, .GPU). They cannot be attributed to
        // one app from the path alone, so they share a single row.
        if trimmed.hasPrefix("com.apple.WebKit") {
            return "WebKit"
        }

        // "Slack Helper", "Google Chrome Helper (Renderer)", "Code Helper (Plugin)" → app name.
        var base = trimmed
        // `firstRange(of:)` is stdlib (Swift 5.7+), not Foundation.
        if let range = trimmed.firstRange(of: " Helper") {
            let prefix = String(trimmed[..<range.lowerBound]).trimmingSpaces()
            if !prefix.isEmpty { base = prefix }
        }

        return aliases[base] ?? base
    }

    // MARK: - Path helpers (no Foundation needed)

    /// Finds the outermost `.app` directory in an absolute or relative path.
    /// `/Applications/Slack.app/Contents/Frameworks/Slack Helper.app/Contents/MacOS/Slack Helper`
    /// → (`/Applications/Slack.app`, `Slack`).
    public static func outermostAppBundle(in path: String) -> (path: String, name: String)? {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        // The last component is the executable itself, never a bundle directory.
        for index in components.indices.dropLast() {
            let component = components[index]
            guard component.count > 4, component.hasSuffix(".app") else { continue }
            let bundlePath = components[...index].joined(separator: "/")
            let name = String(component.dropLast(4))
            return (bundlePath, name)
        }
        return nil
    }

    /// Last path component of `path`, or `fallback` when the path is missing or empty.
    static func executableName(path: String?, fallback: String) -> String {
        guard let path, let last = path.split(separator: "/").last, !last.isEmpty else {
            return fallback
        }
        return String(last)
    }
}

extension AppGroup {
    /// Total order used everywhere a list of groups is shown: bytes descending,
    /// then name (case-insensitive), then id. Equal inputs always give equal output.
    public static func rankedBefore(_ lhs: AppGroup, _ rhs: AppGroup) -> Bool {
        if lhs.footprintBytes != rhs.footprintBytes { return lhs.footprintBytes > rhs.footprintBytes }
        let lName = lhs.displayName.lowercased(), rName = rhs.displayName.lowercased()
        if lName != rName { return lName < rName }
        return lhs.id < rhs.id
    }
}

extension UInt64 {
    @inlinable func addingSaturating(_ other: UInt64) -> UInt64 {
        let (sum, overflow) = addingReportingOverflow(other)
        return overflow ? .max : sum
    }

    @inlinable func multipliedSaturating(by other: UInt64) -> UInt64 {
        let (product, overflow) = multipliedReportingOverflow(by: other)
        return overflow ? .max : product
    }

    @inlinable func subtractingClamped(_ other: UInt64) -> UInt64 {
        self > other ? self - other : 0
    }
}

extension String {
    /// Trims ASCII spaces and tabs (Foundation-free).
    func trimmingSpaces() -> String {
        let isSpace: (Character) -> Bool = { $0 == " " || $0 == "\t" }
        guard let first = firstIndex(where: { !isSpace($0) }),
              let last = lastIndex(where: { !isSpace($0) }) else { return "" }
        return String(self[first...last])
    }
}
