import KiroshiCore
import XCTest
@testable import KiroshiSystem

final class ShellProcessTests: XCTestCase {
    func testEnvironmentForAGraphicalApp() throws {
        let home = try TestHome()
        let environment = ["SHELL": "/bin/zsh", "HOME": home.url.path, "CLAUDECODE": "1", "CLAUDE_CODE_ENTRYPOINT": "cli", "TMUX": "x", "TERM_SESSION_ID": "y"]
        let launch = shellLaunch(paneID: UUID(), environment: environment, integration: home.support)
        XCTAssertEqual(launch.executable, "/bin/zsh")
        XCTAssertEqual(launch.execName, "-zsh")
        XCTAssertTrue(launch.hasIntegration)
        XCTAssertEqual(launch.environment["TERM"], "xterm-256color")
        XCTAssertEqual(launch.environment["TERM_PROGRAM"], "Kiroshi")
        XCTAssertEqual(launch.environment["COLORTERM"], "truecolor")
        for leftover in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "TMUX", "TERM_SESSION_ID"] {
            XCTAssertNil(launch.environment[leftover], leftover)
        }
        XCTAssertTrue(try XCTUnwrap(launch.environment["LANG"]).hasSuffix(".UTF-8"))
    }

    func testEachTerminalHasItsOwnToken() throws {
        let home = try TestHome()
        XCTAssertNotNil(home.launch().token)
        XCTAssertNotEqual(home.launch().token, home.launch().token)
        XCTAssertNil(home.launch(shell: "/bin/bash").token)
    }

    func testAnInvalidSystemLocaleFallsBackToEnglish() {
        XCTAssertEqual(shellLanguage(systemLocale: "pt_BR"), "pt_BR.UTF-8")
        XCTAssertEqual(shellLanguage(systemLocale: "en_XX"), "en_US.UTF-8")
    }

    func testOtherShellsRunWithoutIntegration() throws {
        let launch = try TestHome().launch(shell: "/bin/bash")
        XCTAssertEqual(launch.execName, "-bash")
        XCTAssertFalse(launch.hasIntegration)
        XCTAssertNil(launch.environment["ZDOTDIR"])
    }

    func testIntegrationCanBeTurnedOff() {
        let launch = shellLaunch(paneID: UUID(), environment: ["SHELL": "/bin/zsh"], integration: nil)
        XCTAssertFalse(launch.hasIntegration)
        XCTAssertNil(launch.environment["ZDOTDIR"])
    }

    func testInvalidProcessIDsNeverBecomeSignals() {
        XCTAssertEqual(hangUpTargets(shell: 0, foreground: -1), [])
        XCTAssertEqual(hangUpTargets(shell: 1, foreground: 1), [])
        XCTAssertEqual(hangUpTargets(shell: 500, foreground: 500), [500])
        XCTAssertEqual(hangUpTargets(shell: 500, foreground: 620), [620, 500])
    }

    func testKnowsWhetherACommandIsRunningAndWhere() throws {
        let home = try TestHome(files: ["web/nada": ""])
        let shell = TestShell(home.launch(shell: "/bin/bash"), folder: home.url.path)
        XCTAssertTrue(shell.wait { shell.process.folder == home.url.path })
        XCTAssertFalse(shell.process.isBusy)
        shell.type("cd web; sleep 30")
        XCTAssertTrue(shell.wait { shell.process.isBusy })
        XCTAssertEqual(shell.process.folder, home.url.path + "/web")
    }

    /// A shell that says it runs something while the system sees it waiting is taken as one that stopped reporting.
    func testTheSystemSeesEveryKindOfRunningCommand() throws {
        let home = try TestHome()
        try home.write("#!/bin/sh\nsleep 30\n", to: "bin/claude", executable: true)
        let commands = [
            "claude", "(cd /; sleep 30)", "sleep 30 | cat", "sleep 30 | while read -r line; do echo $line; done",
            "demora() { sleep 30 }; demora", "while true; do sleep 1; done", "cd / && sleep 30", "eval 'sleep 30'",
        ]
        let shells = commands.map { _ in TestShell(home.launch(), folder: home.url.path) }
        for (shell, command) in zip(shells, commands) {
            XCTAssertTrue(shell.waitUntilReady())
            shell.type(command)
        }
        for (shell, command) in zip(shells, commands) { XCTAssertTrue(shell.wait { shell.process.isBusy }, command) }
        var idleChecks = commands.map { _ in 0 }
        for _ in 0..<150 {
            for (index, shell) in shells.enumerated() where !shell.process.isBusy { idleChecks[index] += 1 }
            Thread.sleep(forTimeInterval: 0.02)
        }
        for (command, count) in zip(commands, idleChecks) { XCTAssertLessThan(count, 15, command) }
    }

    func testEndKillsTheRunningCommandToo() async throws {
        let home = try TestHome()
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        shell.type("sleep 61.37")
        XCTAssertTrue(shell.wait { shell.process.isBusy })
        let started = Date()
        await shell.process.ending.end(gracePeriod: .seconds(3))
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
        XCTAssertEqual(try runningProcesses(matching: "sleep 61.37"), 0)
    }

    func testEndForcesAProcessThatIgnoresHangUp() async throws {
        let home = try TestHome()
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        shell.type("sh -c 'trap \"\" HUP; sleep 62.41; true'")
        XCTAssertTrue(shell.wait { (try? runningProcesses(matching: "sleep 62.41")) ?? 0 > 0 })
        let started = Date()
        await shell.process.ending.end(gracePeriod: .milliseconds(300))
        XCTAssertLessThan(Date().timeIntervalSince(started), 1)
        XCTAssertEqual(try runningProcesses(matching: "sleep 62.41"), 0)
    }

    /// The system gives the descriptor number of a closed terminal to the next one opened.
    func testEndNeverReachesTheTerminalThatTookTheNumber() async throws {
        let home = try TestHome()
        let closing = TestShell(home.launch(), folder: home.url.path), opened = TestShell(home.launch(), folder: home.url.path)
        for (shell, command) in [(closing, "sleep 63.17"), (opened, "sleep 64.29")] {
            XCTAssertTrue(shell.waitUntilReady())
            shell.type(command)
            XCTAssertTrue(shell.wait { shell.process.isBusy })
        }
        let number = dup(closing.descriptor)
        defer { close(number) }
        let ending = closing.process(on: number).ending
        XCTAssertEqual(dup2(opened.descriptor, number), number)

        await ending.end(gracePeriod: .seconds(3))
        XCTAssertEqual(try runningProcesses(matching: "sleep 63.17"), 0)
        XCTAssertEqual(try runningProcesses(matching: "sleep 64.29"), 1)
    }

    private func runningProcesses(matching pattern: String) throws -> Int {
        let output = Pipe(), process = Process()
        process.executableURL = URL(filePath: "/usr/bin/pgrep")
        process.arguments = ["-f", "^\(pattern)"]
        process.standardOutput = output
        try process.run()
        process.waitUntilExit()
        let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return text.split(separator: "\n").count
    }
}
