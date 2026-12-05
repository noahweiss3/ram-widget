#if os(macOS)
import Darwin
import RAMCore

/// Reads real memory numbers from the kernel. Lives on the sampler's background queue.
///
/// Per process: `proc_listallpids` → `proc_pid_rusage(RUSAGE_INFO_V4)` for `ri_phys_footprint`
/// (Activity Monitor's "Memory" column), plus `proc_pidpath` / `proc_name` for grouping.
/// System-wide: `host_statistics64(HOST_VM_INFO64)`, `host_page_size`, and the sysctls
/// `hw.memsize`, `vm.swapusage` and `kern.memorystatus_vm_pressure_level`.
///
/// To keep each 2-second pass cheap, buffers are reused and the path/name of a process is
/// looked up only once, keyed by pid + start time (so a recycled pid is never mislabelled).
final class DarwinMemorySource: MemorySource {
    private let host: host_t = mach_host_self()

    private var pidBuffer: [pid_t] = []
    /// PROC_PIDPATHINFO_MAXSIZE is 4 * MAXPATHLEN = 4096. Written out because the C macro
    /// is an expression and not guaranteed to be imported into Swift.
    private var pathBuffer = [CChar](repeating: 0, count: 4096)
    /// proc_name returns at most 2 * MAXCOMLEN (32) characters.
    private var nameBuffer = [CChar](repeating: 0, count: 64)
    private var samples: [ProcessSample] = []

    private struct CachedIdentity {
        var startTime: UInt64
        var name: String
        var path: String?
        var lastSeenPass: UInt64
    }
    private var identityCache: [pid_t: CachedIdentity] = [:]
    private var pass: UInt64 = 0

    // MARK: Processes

    func processes() -> [ProcessSample] {
        pass &+= 1

        // With a nil buffer, proc_listallpids returns the number of pids currently running.
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        let capacity = Int(estimate) + 64   // headroom for processes started in between
        if pidBuffer.count < capacity {
            pidBuffer = [pid_t](repeating: 0, count: capacity * 2)
        }
        let count = pidBuffer.withUnsafeMutableBytes { raw in
            proc_listallpids(raw.baseAddress, Int32(raw.count))
        }
        guard count > 0 else { return [] }

        samples.removeAll(keepingCapacity: true)
        for index in 0..<min(Int(count), pidBuffer.count) {
            let pid = pidBuffer[index]
            guard let usage = Self.resourceUsage(of: pid) else {
                // EPERM for processes we may not inspect (other users, most root daemons),
                // ESRCH if it exited since the pid list was taken. Either way: skip it.
                continue
            }
            let identity = identity(of: pid, startTime: usage.ri_proc_start_abstime)
            samples.append(ProcessSample(
                pid: pid,
                name: identity.name,
                executablePath: identity.path,
                footprintBytes: usage.ri_phys_footprint
            ))
        }

        // Every ~minute, forget processes that have exited.
        if pass % 30 == 0 {
            identityCache = identityCache.filter { $0.value.lastSeenPass == pass }
        }
        return samples
    }

    /// `proc_pid_rusage` takes a `rusage_info_t *` (a `void **` in C), so the struct pointer
    /// is rebound to `rusage_info_t?` as Apple's headers expect.
    private static func resourceUsage(of pid: pid_t) -> rusage_info_v4? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { rebound in
                proc_pid_rusage(pid, RUSAGE_INFO_V4, rebound)
            }
        }
        return result == 0 ? info : nil
    }

    private func identity(of pid: pid_t, startTime: UInt64) -> CachedIdentity {
        if var cached = identityCache[pid], cached.startTime == startTime {
            cached.lastSeenPass = pass
            identityCache[pid] = cached
            return cached
        }

        let path: String? = pathBuffer.withUnsafeMutableBufferPointer { buffer in
            let length = proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count))
            return length > 0 ? String(cString: buffer.baseAddress!) : nil
        }
        let name: String = nameBuffer.withUnsafeMutableBufferPointer { buffer in
            let length = proc_name(pid, buffer.baseAddress, UInt32(buffer.count))
            return length > 0 ? String(cString: buffer.baseAddress!) : ""
        }

        let fresh = CachedIdentity(
            startTime: startTime,
            name: name.isEmpty ? (pid == 0 ? "kernel_task" : "") : name,
            path: path,
            lastSeenPass: pass
        )
        identityCache[pid] = fresh
        return fresh
    }

    // MARK: System counters

    func counters() -> VMCounters? {
        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }

        var stats = vm_statistics64()
        // HOST_VM_INFO64_COUNT is a sizeof-based C macro that Swift doesn't import.
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size
        )
        let status = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                host_statistics64(host, HOST_VM_INFO64, rebound, &count)
            }
        }
        guard status == KERN_SUCCESS else { return nil }

        var memsize: UInt64 = 0
        guard Self.sysctl("hw.memsize", into: &memsize), memsize > 0 else { return nil }

        // Swap is optional: a failure here just hides the swap line.
        var swap = xsw_usage()
        let hasSwap = Self.sysctl("vm.swapusage", into: &swap)

        return VMCounters(
            pageSize: UInt64(pageSize),
            physicalMemory: memsize,
            freeCount: UInt64(stats.free_count),
            activeCount: UInt64(stats.active_count),
            inactiveCount: UInt64(stats.inactive_count),
            speculativeCount: UInt64(stats.speculative_count),
            wireCount: UInt64(stats.wire_count),
            compressorPageCount: UInt64(stats.compressor_page_count),
            purgeableCount: UInt64(stats.purgeable_count),
            externalPageCount: UInt64(stats.external_page_count),
            internalPageCount: UInt64(stats.internal_page_count),
            throttledCount: UInt64(stats.throttled_count),
            swapUsedBytes: hasSwap ? swap.xsu_used : 0,
            swapTotalBytes: hasSwap ? swap.xsu_total : 0
        )
    }

    func pressureLevelRawValue() -> Int32? {
        var level: Int32 = 0
        return Self.sysctl("kern.memorystatus_vm_pressure_level", into: &level) ? level : nil
    }

    /// Reads a fixed-size sysctl value by name. Fails if the kernel returns a different size.
    private static func sysctl<T>(_ name: String, into value: inout T) -> Bool {
        var size = MemoryLayout<T>.size
        let result = sysctlbyname(name, &value, &size, nil, 0)
        return result == 0 && size == MemoryLayout<T>.size
    }
}
#endif
