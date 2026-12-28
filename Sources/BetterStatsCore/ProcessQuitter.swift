import Darwin

/// Tells one process from a later one that got the same process ID.
public struct ProcessIdentity: Equatable, Sendable {
    public let pid: pid_t
    let userID: uid_t
    /// In microseconds since 1970.
    let startTime: UInt64

    init(pid: pid_t, userID: uid_t, startTime: UInt64) {
        self.pid = pid
        self.userID = userID
        self.startTime = startTime
    }

    /// Nil when the process has ended or belongs to another user.
    init?(pid: pid_t) {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        self.init(pid: pid, userID: info.pbi_uid, startTime: info.pbi_start_tvsec * 1_000_000 + info.pbi_start_tvusec)
    }
}

/// Decides which processes the user may quit from a panel, and quits them.
public enum ProcessQuitter {
    public enum Method: Sendable {
        /// The process can save its work, or ignore the request.
        case quit
        /// Ends the process at once.
        case forceQuit
    }

    public enum Failure: Error, Equatable {
        /// The process has ended. Its number may already belong to another one.
        case ended
        case refused
    }

    /// Nil when the process must not be quit: it belongs to another user, to macOS, or is Better Stats itself.
    static func identity(ofQuittable pid: pid_t, path: String) -> ProcessIdentity? {
        guard !isSystem(path), let identity = ProcessIdentity(pid: pid),
              allows(identity, user: getuid(), ownPID: getpid()) else { return nil }
        return identity
    }

    static func allows(_ identity: ProcessIdentity, user: uid_t, ownPID: pid_t) -> Bool {
        identity.pid > 1 && identity.userID == user && identity.pid != ownPID
    }

    /// Parts of macOS also run as the user. Ending `loginwindow` would log them out and lose unsaved work.
    static func isSystem(_ path: String) -> Bool {
        ["/System/Library/", "/Library/Apple/"].contains(where: path.contains)
            || ["/usr/libexec/", "/usr/sbin/", "/sbin/"].contains(where: path.hasPrefix)
    }

    /// - Parameter quitApp: asks an app to quit in its own way, so it can offer to save documents. Returns false when the
    ///   process is not an app, which then gets a signal.
    public static func quit(
        _ identity: ProcessIdentity, _ method: Method, quitApp: (pid_t, Method) -> Bool
    ) throws(Failure) {
        try quit(identity, method, current: ProcessIdentity.init(pid:), quitApp: quitApp, signal: { kill($0, $1) == 0 })
    }

    static func quit(
        _ identity: ProcessIdentity, _ method: Method,
        current: (pid_t) -> ProcessIdentity?,
        quitApp: (pid_t, Method) -> Bool,
        signal: (pid_t, Int32) -> Bool
    ) throws(Failure) {
        // Minutes may have passed since the list was made, and macOS uses process IDs again.
        guard current(identity.pid) == identity else { throw .ended }
        if quitApp(identity.pid, method) { return }
        guard signal(identity.pid, method == .quit ? SIGTERM : SIGKILL) else { throw .refused }
    }
}
