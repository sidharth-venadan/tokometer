import Darwin

enum KernelProcess {
    enum Lookup {
        case found(kinfo_proc)
        case notFound
        /// `sysctl` failed, so whether it's running isn't known.
        case unknown
    }

    static func lookup(_ pid: pid_t) -> Lookup {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return .unknown }
        return size > 0 ? .found(info) : .notFound
    }
}
