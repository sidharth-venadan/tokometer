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

    /// The processes above `pid`, nearest first. Bounded, in case IDs are reused on the way up.
    static func ancestors(of pid: pid_t) -> [pid_t] {
        var found: [pid_t] = []
        var current = pid
        while found.count < 32, case .found(let info) = lookup(current),
            info.kp_eproc.e_ppid > 1
        {
            current = info.kp_eproc.e_ppid
            found.append(current)
        }
        return found
    }

    static func tty(of pid: pid_t) -> String? {
        guard case .found(let info) = lookup(pid), info.kp_eproc.e_tdev != -1,
            let name = devname(info.kp_eproc.e_tdev, mode_t(S_IFCHR))
        else { return nil }
        return "/dev/" + String(cString: name)
    }
}
