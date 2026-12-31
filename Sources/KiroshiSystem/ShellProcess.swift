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

    /// When a process started, which tells it from a later one with the same number. Nil when it does not run in this
    /// terminal as the same user.
    public func start(of process: pid_t) -> Date? {
        guard process > 1, let shell = processInfo(shellPID), let other = processInfo(process),
              other.e_tdev == shell.e_tdev, other.pbi_uid == shell.pbi_uid
        else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(other.pbi_start_tvsec) + TimeInterval(other.pbi_start_tvusec) / 1_000_000)
    }

    /// Everything that runs in this terminal, except the shell.
    public var programs: [pid_t] {
        guard let terminal = processInfo(shellPID)?.e_tdev else { return [] }
        let size = Int32(MemoryLayout<pid_t>.size)
        // Others may open between the two questions.
        let count = proc_listpids(UInt32(PROC_TTY_ONLY), terminal, nil, 0) / size + 16
        var processes = [pid_t](repeating: 0, count: Int(count))
        let written = proc_listpids(UInt32(PROC_TTY_ONLY), terminal, &processes, count * size)
        return processes.prefix(Int(max(0, written / size))).filter { $0 > 1 && $0 != shellPID }
    }

    /// Whether it has the keyboard, by itself or through something it opened.
    public func isInFront(_ process: pid_t) -> Bool {
        let foreground = tcgetpgrp(descriptor)
        guard foreground > 1 else { return false }
        if group(of: process) == foreground { return true }
        return programs.contains { group(of: $0) == foreground && line(to: $0).contains(process) }
    }

    /// Short name of what it runs.
    public func name(of process: pid_t) -> String? {
        processInfo(process).map { information in
            withUnsafeBytes(of: information.pbi_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        }
    }

    private func group(of process: pid_t) -> pid_t? {
        processInfo(process).map { pid_t($0.pbi_pgid) }
    }

    /// As with Ctrl+Z.
    public func isSuspended(_ process: pid_t) -> Bool {
        processInfo(process)?.pbi_status == UInt32(SSTOP)
    }

    /// Whether it is the shell, or what took its place, or was opened by it without anything in between.
    public func isOpenedByShell(_ process: pid_t) -> Bool {
        process == shellPID || processInfo(process).map { pid_t($0.pbi_ppid) } == shellPID
    }

    /// From the shell down to a process, both included. Starts later when who opened it is gone.
    public func line(to process: pid_t) -> [pid_t] {
        var line = [process]
        while let first = line.first, first != shellPID, let parent = processInfo(first).map({ pid_t($0.pbi_ppid) }),
              parent > 1, !line.contains(parent) {
            line.insert(parent, at: 0)
        }
        return line
    }

    /// Current folder according to the system, for shells that do not report it.
    public var folder: String? { folder(of: shellPID) }

    public func folder(of process: pid_t) -> String? {
        guard process > 1 else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(process, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafeBytes(of: info.pvi_cdir.vip_path) { bytes in
            String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Ask while the terminal is open: once it closes, its descriptor number goes to the next one opened.
    /// - Parameter programs: also have to end, even if they are suspended or in the background.
    public func ending(with programs: [pid_t] = []) -> EndingShell {
        let groups = hangUpTargets(shell: shellPID, foreground: tcgetpgrp(descriptor))
        let others = Set(programs.compactMap(group)).subtracting(groups)
        return EndingShell(groups: groups + others.filter { $0 > 1 })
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

private func processInfo(_ process: pid_t) -> proc_bsdinfo? {
    var info = proc_bsdinfo()
    let size = Int32(MemoryLayout<proc_bsdinfo>.size)
    return proc_pidinfo(process, PROC_PIDTBSDINFO, 0, &info, size) == size ? info : nil
}

/// Process groups to signal. Ids below 2 are dropped: `kill(-1)` would reach every process the user owns.
public func hangUpTargets(shell: pid_t, foreground: pid_t) -> [pid_t] {
    (foreground == shell ? [shell] : [foreground, shell]).filter { $0 > 1 }
}
