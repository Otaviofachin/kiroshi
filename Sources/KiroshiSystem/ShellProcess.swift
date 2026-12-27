import Darwin
import Foundation

/// A running shell and the pseudo terminal it is attached to.
public struct ShellProcess: Sendable {
    private let shellPID: pid_t
    private let descriptor: Int32

    public init(shellPID: pid_t, descriptor: Int32) {
        self.shellPID = shellPID
        self.descriptor = descriptor
    }

    /// Whether something other than the shell itself is in the foreground.
    public var isBusy: Bool {
        let foreground = tcgetpgrp(descriptor)
        return foreground > 1 && foreground != shellPID
    }

    /// Current folder according to the system, for shells that do not report it.
    public var folder: String? {
        guard shellPID > 1 else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(shellPID, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafeBytes(of: info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Ask while the terminal is open: once it closes, its descriptor number goes to the next one opened.
    public var ending: EndingShell {
        EndingShell(groups: hangUpTargets(shell: shellPID, foreground: tcgetpgrp(descriptor)))
    }
}

/// What has to end with a shell, whatever happens to its terminal.
public struct EndingShell: Sendable {
    fileprivate let groups: [pid_t]

    /// Hangs up like a closed window would. Interactive shells ignore a polite termination request.
    public func end(gracePeriod: Duration) async {
        var remaining = groups
        remaining.forEach { kill(-$0, SIGHUP) }
        let deadline = ContinuousClock.now + gracePeriod
        while ContinuousClock.now < deadline {
            remaining = remaining.filter(isGroupAlive)
            if remaining.isEmpty { return }
            try? await Task.sleep(for: .milliseconds(20))
        }
        remaining.filter(isGroupAlive).forEach { kill(-$0, SIGKILL) }
    }

    private func isGroupAlive(_ group: pid_t) -> Bool {
        kill(-group, 0) == 0
    }
}

/// Process groups to signal. Ids below 2 are dropped: `kill(-1)` would reach every process the user owns.
public func hangUpTargets(shell: pid_t, foreground: pid_t) -> [pid_t] {
    (foreground == shell ? [shell] : [foreground, shell]).filter { $0 > 1 }
}
