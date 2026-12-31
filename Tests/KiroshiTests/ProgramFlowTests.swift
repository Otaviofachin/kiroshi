import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

/// Any program can say how to bring it back, without the app knowing which one it is.
@MainActor
final class ProgramFlowTests: XCTestCase {
    /// Says it has a session, and obeys each line it receives. Files in the home folder change how it starts.
    private static let fakeAgent = #"""
        #!/bin/sh
        encoded() { printf %s "$1" | base64 | tr -d '\n'; }
        report() {
          body="pid=$$:time=$(date +%s):$1"
          signature=$(printf '%s:%s' "$body" "${2-$OSC7577_TOKEN}" | shasum -a 256 | cut -c1-64)
          printf '\033]7577;%s:mac=%s\a' "$body" "$signature"
        }
        session() { report "argv=$(encoded agente),$(encoded --session),$(encoded "$1")" "${2-$OSC7577_TOKEN}"; }
        [ -e ~/teimoso ] && trap '' HUP
        echo $$ > ~/pid
        echo "args: $*"
        [ "$1" = calado ] || [ -e ~/mudo ] || session "${SESSAO-a b; \$(touch invadiu)}"
        while read -r line; do
          case $line in
            clear) report clear=1 ;;
            forge) session invadida outro-token-qualquer-aqui; echo forjou ;;
            again) session outra; echo de novo ;;
            inside) agente ;;
            quit) exit ;;
          esac
        done
        [ -e ~/teimoso ] && sleep 30
        """#
    private static let session = ["agente", "--session", "a b; $(touch invadiu)"]

    private var controller: DeskController!
    private var home: URL!

    private func open(typing command: String) throws {
        home = URL(filePath: "/private/tmp").appending(path: "kiroshi-programa-\(UUID().uuidString)")
        addTeardownBlock { [home] in try? FileManager.default.removeItem(at: home!) }
        let tool = home.appending(path: "bin/agente"), support = SupportDirectory(root: home.appending(path: "suporte"))
        try FileManager.default.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.fakeAgent.write(to: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        try "".write(to: home.appending(path: ".zshrc"), atomically: true, encoding: .utf8)
        try installShellIntegration(in: support)
        let environment = ["SHELL": "/bin/zsh", "HOME": home.path, "PATH": "\(home.path)/bin:/usr/bin:/bin", "LANG": "en_US.UTF-8"]
        controller = DeskController(
            desk: Desk(lastFolder: home.path),
            launch: { shellLaunch(paneID: $0, environment: environment, integration: support) },
            makeSurface: { SwiftTermSurface() }
        )
        controller.openPane(running: Shortcut(name: "Agente", command: command))
    }

    private var pane: Pane { controller.desk.panes[0] }
    private var surface: TerminalSurface { controller.sessions[pane.id]!.surface }

    private func wait(line: UInt = #line, until isTrue: () -> Bool) async throws {
        for _ in 0..<1200 where !isTrue() { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(isTrue(), "\(pane) \(surface.lastLine)", line: line)
    }

    private func pause() {
        if controller.desk.groups.isEmpty { controller.createGroup(with: [pane.id], name: "G") }
        controller.pause(groupID: controller.desk.groups[0].id)
    }

    func testAProgramComesBackWithTheArgumentsItAskedFor() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        XCTAssertEqual(pane.program, ResumableProgram(arguments: Self.session, folder: nil, lastFolder: home.path))
        // Twice, since the program that comes back has to be able to ask again.
        for _ in 1...2 {
            pause()
            XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar agente")
            controller.resume(pane.id)
            XCTAssertNil(controller.resumeTitle(pane.id))
            try await wait { surface.lastLine == "args: --session a b; $(touch invadiu)" }
            XCTAssertEqual(pane.program?.arguments, Self.session)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: home.appending(path: "invadiu").path))
        controller.closePane(pane.id)
    }

    func testWhatWasTypedIsOfferedWhenTheProgramHasNothingToResume() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        surface.send("clear\r")
        try await wait { pane.program == nil }
        pause()
        XCTAssertEqual(controller.resumeTitle(pane.id), "Rodar agente")
        controller.closePane(pane.id)
    }

    /// It may be killed, or end without a word.
    func testAProgramThatEndedIsNotOfferedWhileTheCommandGoesOn() async throws {
        try open(typing: "agente; sleep 30")
        try await wait { pane.program != nil }
        surface.send("quit\r")
        try await wait { pane.program == nil }
        XCTAssertEqual(pane.resume, .command("agente; sleep 30"))
        XCTAssertNotNil(controller.sessions[pane.id]?.runningCommand)
        controller.closePane(pane.id)
    }

    func testNothingIsOfferedAfterTheCommand() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        surface.send("quit\r")
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
        XCTAssertNil(pane.program)
        XCTAssertNil(controller.resumeTitle(pane.id))
        controller.closePane(pane.id)
    }

    /// Anything can be printed, even by a machine reached through `ssh`.
    func testTextThatDoesNotKnowTheTokenChangesNothing() async throws {
        try open(typing: "agente calado")
        try await wait { surface.lastLine == "args: calado" }
        surface.send("forge\r")
        try await wait { surface.lastLine == "forjou" }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertNil(pane.program)
        controller.closePane(pane.id)
    }

    func testAProgramSurvivesBeingSuspended() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        for command in ["\u{1A}", "true\r"] {
            surface.send(command)
            try await wait { controller.sessions[pane.id]?.runningCommand == nil }
            XCTAssertEqual(pane.program?.arguments, Self.session)
            XCTAssertNil(controller.resumeTitle(pane.id), "ele ainda está aberto")
        }
        surface.send("fg\r")
        try await wait { controller.sessions[pane.id]?.runningCommand == "fg" }
        pause()
        XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar agente")
        controller.closePane(pane.id)
    }

    func testASuspendedProgramThatIsKilledIsForgotten() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        surface.send("\u{1A}")
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
        surface.send("kill -9 %1\r")
        try await wait { pane.program == nil }
        controller.closePane(pane.id)
    }

    /// It takes the place of the shell, which then has nothing else to report.
    func testAProgramThatReplacedTheShellIsNotForgotten() async throws {
        try open(typing: "exec agente")
        try await wait { pane.program != nil }
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
        XCTAssertEqual(pane.program?.arguments, Self.session)
        XCTAssertNil(controller.resumeTitle(pane.id), "ele ainda está aberto")
        surface.send("again\r")
        try await wait { pane.program?.arguments.last == "outra" }
        pause()
        XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar agente")
        controller.closePane(pane.id)
    }

    func testAPrivateCommandIsNotKeptAfterBeingSuspended() async throws {
        try open(typing: " agente")
        try await wait { surface.lastLine.hasPrefix("args:") }
        surface.send("\u{1A}")
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
        surface.send("fg\r")
        try await wait { controller.sessions[pane.id]?.runningCommand == "fg" }
        surface.send("again\r")
        try await wait { surface.lastLine == "de novo" }
        surface.send("inside\r")
        try await wait { surface.lastLine == "args:" }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertNil(pane.program)
        controller.closePane(pane.id)
    }

    /// Only then is it known who speaks for it.
    func testAProgramThatCameBackCanTakeItsRequestBack() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        pause()
        controller.resume(pane.id)
        try await wait { surface.lastLine.hasPrefix("args: --session") }
        surface.send("clear\r")
        try await wait { pane.program == nil }
        controller.closePane(pane.id)
    }

    private func suspend() async throws {
        surface.send("\u{1A}")
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
    }

    /// There are many ways to bring a program back, and only the system knows for sure.
    func testAProgramIsSavedHoweverItComesToTheFront() async throws {
        try open(typing: "alias f=fg")
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
        surface.send("agente\r")
        try await wait { pane.program != nil }
        for command in ["f", "clear; fg", "%", "fg"] {
            try await suspend()
            surface.send(command + "\r")
            try await wait { controller.sessions[pane.id]?.runningCommand == command }
            try await wait { pane.program != nil }
        }
        controller.closePane(pane.id)
    }

    /// The app looks from time to time, and the last look may have been before.
    func testLeavingRightAfterAProgramCameToTheFrontSavesIt() async throws {
        try await bringToTheFrontWithoutWaiting()
        controller.checkPrograms()
        XCTAssertEqual(pane.program?.arguments, Self.session)
        controller.closePane(pane.id)
    }

    func testClosingRightAfterAProgramCameToTheFrontSavesIt() async throws {
        try await bringToTheFrontWithoutWaiting()
        controller.closePane(pane.id)
        controller.reopenLastClosed()
        XCTAssertEqual(pane.program?.arguments, Self.session)
        controller.closePane(pane.id)
    }

    func testPausingRightAfterAProgramCameToTheFrontSavesIt() async throws {
        try await bringToTheFrontWithoutWaiting()
        pause()
        XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar agente")
        controller.closePane(pane.id)
    }

    private func bringToTheFrontWithoutWaiting() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        let program = try agentProcess()
        try await suspend()
        surface.send("clear; fg\r")
        try await wait { controller.sessions[pane.id]?.runningCommand == "clear; fg" && surface.process?.isInFront(program) == true }
    }

    private func agentProcess() throws -> pid_t {
        let written = try String(contentsOf: home.appending(path: "pid"), encoding: .utf8)
        return try XCTUnwrap(pid_t(written.trimmingCharacters(in: .whitespacesAndNewlines)))
    }

    func testOfTwoSuspendedProgramsTheOneInFrontIsSaved() async throws {
        try open(typing: "SESSAO=primeira agente")
        try await wait { pane.program?.arguments.last == "primeira" }
        try await suspend()
        surface.send("SESSAO=segunda agente\r")
        try await wait { pane.program?.arguments.last == "segunda" }
        try await suspend()
        surface.send("fg %1\r")
        try await wait { controller.sessions[pane.id]?.runningCommand == "fg %1" }
        try await wait { pane.program?.arguments.last == "primeira" }
        surface.send("quit\r")
        try await wait { pane.program?.arguments.last == "segunda" }
        controller.closePane(pane.id)
    }

    func testASuspendedProgramIsNotWhatAnotherCommandBringsBack() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        try await suspend()
        surface.send("sleep 30\r")
        try await wait { pane.program == nil }
        pause()
        XCTAssertEqual(controller.resumeTitle(pane.id), "Rodar sleep 30")
        controller.closePane(pane.id)
    }

    /// To suspend a function the shell opens a copy of itself, newer than the program.
    func testAProgramThatCameBackIsFollowedEvenIfSuspendedBeforeItSpeaks() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        pause()
        try "".write(to: home.appending(path: "mudo"), atomically: true, encoding: .utf8)
        controller.resume(pane.id)
        try await wait { surface.lastLine.hasPrefix("args: --session") }
        try await suspend()
        XCTAssertEqual(pane.program?.arguments, Self.session)
        surface.send("fg\r")
        try await wait { controller.sessions[pane.id]?.runningCommand == "fg" }
        try await wait { pane.program?.arguments == Self.session }
        surface.send("clear\r")
        try await wait { pane.program == nil }
        controller.closePane(pane.id)
    }

    func testAPrivateCommandDoesNotHideAProgramThatWasAlreadyOpen() async throws {
        try open(typing: "agente")
        try await wait { pane.program != nil }
        surface.send("clear\r")
        try await wait { pane.program == nil }
        try await suspend()
        for command in [" true", "fg"] {
            surface.send(command + "\r")
            try await wait { controller.sessions[pane.id]?.runningCommand == (command == "fg" ? "fg" : nil) }
        }
        surface.send("again\r")
        try await wait { pane.program?.arguments.last == "outra" }
        controller.closePane(pane.id)
    }

    func testAProgramWhoseLauncherIsGoneStillCounts() async throws {
        try open(typing: "sh -c '(agente < /dev/tty &); sleep 30'")
        try await wait { pane.program != nil }
        controller.closePane(pane.id)
    }

    /// The app is about to offer to open it again, and two copies would share a session.
    func testPausingEndsASuspendedProgramThatIgnoresTheHangUp() async throws {
        try open(typing: "touch ~/teimoso")
        try await wait { controller.sessions[pane.id]?.runningCommand == nil }
        surface.send("agente\r")
        try await wait { pane.program != nil }
        try await suspend()
        let pid = try agentProcess()
        addTeardownBlock { kill(pid, SIGKILL) }
        pause()
        XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar agente")
        try await wait { kill(pid, 0) != 0 }
        controller.closePane(pane.id)
    }

    /// A space at the start is how the user asks for a command not to be kept.
    func testAPrivateCommandIsNotKept() async throws {
        try open(typing: " agente")
        try await wait { surface.lastLine.hasPrefix("args:") }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNil(pane.program)
        XCTAssertNil(pane.resume)
        controller.closePane(pane.id)
    }
}
