import Foundation
import KiroshiCore
import SwiftTerm
@testable import KiroshiSystem

/// Throwaway home folder, so tests never touch the user's own configuration.
final class TestHome {
    let url: URL
    let support: SupportDirectory

    init(files: [String: String] = [:]) throws {
        // The system reports the real path, while the temporary folder is behind a symbolic link.
        let temporary = realpath(FileManager.default.temporaryDirectory.path, nil).map { pointer in
            defer { free(pointer) }
            return String(cString: pointer)
        }
        url = URL(filePath: temporary ?? NSTemporaryDirectory()).appending(path: "kiroshi \(UUID().uuidString)")
        support = SupportDirectory(root: url.appending(path: "Application Support/Kiroshi"))
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for (path, contents) in files { try write(contents, to: path) }
        try installShellIntegration(in: support)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func write(_ contents: String, to path: String, executable: Bool = false) throws {
        let file = url.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try contents.write(to: file, atomically: true, encoding: .utf8)
        if executable { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path) }
    }

    func launch(shell: String = "/bin/zsh", paneID: UUID = UUID(), extra: [String: String] = [:]) -> ShellLaunch {
        var environment = ["SHELL": shell, "HOME": url.path, "PATH": "\(url.path)/bin:/usr/bin:/bin", "LANG": "en_US.UTF-8"]
        environment.merge(extra) { $1 }
        return shellLaunch(paneID: paneID, environment: environment, integration: support)
    }
}

/// A real shell in a pseudo terminal, without any window.
final class TestShell: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TestShell")
    private let lock = NSLock()
    private var received: [TerminalSignal] = []
    private var observation: TerminalOscObservation?
    private let headless: HeadlessTerminal

    init(_ launch: ShellLaunch, folder: String) {
        headless = HeadlessTerminal(queue: queue, options: TerminalOptions(cols: 200, rows: 50)) { _ in }
        observation = headless.terminal.observeOscEvents(codes: [7, 133]) { [weak self, token = launch.token] event in
            guard let self, let signal = terminalSignal(code: event.code, payload: event.payload, token: token) else { return }
            lock.withLock { self.received.append(signal) }
        }
        headless.process.startProcess(
            executable: launch.executable,
            args: [],
            environment: launch.environment.map { "\($0.key)=\($0.value)" },
            execName: launch.execName,
            currentDirectory: folder
        )
    }

    deinit {
        for target in hangUpTargets(shell: headless.process.shellPid, foreground: -1) { kill(-target, SIGKILL) }
    }

    var signals: [TerminalSignal] { lock.withLock { received } }
    var descriptor: Int32 { headless.process.childfd }
    var process: ShellProcess { process(on: descriptor) }

    var screen: String {
        queue.sync {
            (0..<50).compactMap { headless.terminal.getLine(row: $0)?.translateToString(trimRight: true) }.joined(separator: "\n")
        }
    }

    func process(on descriptor: Int32) -> ShellProcess {
        ShellProcess(shellPID: headless.process.shellPid, descriptor: descriptor)
    }

    func type(_ line: String) {
        queue.sync { headless.send(line + "\r") }
    }

    func wait(_ seconds: TimeInterval = 5, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.01)
        }
        return condition()
    }

    func waitUntilReady() -> Bool {
        wait { signals.contains(.ready) }
    }

    /// Runs a command to its end and returns its exit code.
    func run(_ line: String) -> Int? {
        let before = signals.count
        type(line)
        var exitCode: Int?
        _ = wait {
            exitCode = signals.dropFirst(before).lazy.compactMap { signal in
                if case .commandFinished(let code) = signal { code } else { nil }
            }.first
            return exitCode != nil
        }
        return exitCode
    }
}
