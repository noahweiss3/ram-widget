/// One running process as seen by a `MemorySource`.
///
/// This is deliberately platform-neutral: the macOS source fills it from
/// `proc_pidpath`, `proc_name` and `proc_pid_rusage`, and the tests fill it by hand.
public struct ProcessSample: Equatable, Sendable {
    /// Process identifier. `0` is `kernel_task` on macOS.
    public var pid: Int32
    /// Short process name (what `proc_name` returns). May be truncated by the kernel.
    public var name: String
    /// Absolute path of the executable, when the OS lets us read it.
    public var executablePath: String?
    /// Physical footprint in bytes (`ri_phys_footprint`), the number Activity Monitor shows.
    public var footprintBytes: UInt64

    public init(pid: Int32, name: String, executablePath: String?, footprintBytes: UInt64) {
        self.pid = pid
        self.name = name
        self.executablePath = executablePath
        self.footprintBytes = footprintBytes
    }
}

/// Every process that belongs to one user-facing app, added together.
public struct AppGroup: Equatable, Sendable, Identifiable {
    /// What the group represents. The UI uses this to pick an icon.
    public enum Kind: Equatable, Sendable {
        /// An app bundle. `path` is the outermost `.app` directory, e.g. `/Applications/Slack.app`.
        case bundle(path: String)
        /// A process that does not live inside an `.app` (CLI tools, daemons, XPC services).
        case process
        /// The kernel.
        case system
    }

    /// Stable key, unique per group. Bundle groups use their path; others use `name:<lowercased name>`.
    public let id: String
    public var displayName: String
    public var kind: Kind
    public var footprintBytes: UInt64
    public var processCount: Int

    public init(id: String, displayName: String, kind: Kind, footprintBytes: UInt64, processCount: Int) {
        self.id = id
        self.displayName = displayName
        self.kind = kind
        self.footprintBytes = footprintBytes
        self.processCount = processCount
    }

    /// The `.app` path for bundle groups, otherwise `nil`.
    public var bundlePath: String? {
        if case .bundle(let path) = kind { return path }
        return nil
    }
}
