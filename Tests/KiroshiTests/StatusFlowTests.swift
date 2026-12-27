import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class StatusFlowTests: XCTestCase {
    private static let sessionID = "1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed"
    /// Goes to its next state each time it receives a line.
    private static let fakeClaude = """
        #!/bin/sh
        printf '{"session_id":"\(sessionID)"}' > "$KIROSHI_CONVERSATION_FILE"
        echo "args: $*"
        for state in working blocked:kind=permission working done clear; do
          printf '\\033]7501;state=%s\\a' "$state"
          read -r line
        done
        """

    private var controller: DeskController!
    private var surfaces: [FakeSurface] = []

    /// What a machine reached through `ssh`, or the text of a file, could print.
    private static let forger = """
        #!/bin/sh
        printf '\\033]133;C;cmdline_url=curl%%20ruim.sh\\a\\033]7;file:///usr/lib\\a\\033]9;Fim\\a'
        read -r line
        """

    // MARK: With a real shell

    private func openFakeClaude() throws {
        try open(Self.fakeClaude, as: "claude")
    }

    private func open(_ script: String, as name: String, typing command: String? = nil, configuration: String = "") throws {
        let home = URL(filePath: "/private/tmp").appending(path: "kiroshi-status-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: home) }
        let tool = home.appending(path: "bin/\(name)"), support = SupportDirectory(root: home.appending(path: "suporte"))
        try FileManager.default.createDirectory(at: tool.deletingLastPathComponent(), withIntermediateDirectories: true)
        try script.write(to: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        try configuration.write(to: home.appending(path: ".zshrc"), atomically: true, encoding: .utf8)
        try installShellIntegration(in: support)
        let environment = ["SHELL": "/bin/zsh", "HOME": home.path, "PATH": "\(home.path)/bin:/usr/bin:/bin", "LANG": "en_US.UTF-8"]
        controller = DeskController(
            desk: Desk(lastFolder: home.path),
            launch: { shellLaunch(paneID: $0, environment: environment, integration: support) },
            conversation: { ConversationFile(support: support, paneID: $0) },
            makeSurface: { SwiftTermSurface() }
        )
        controller.openPane(running: Shortcut(name: name, command: command ?? name))
        controller.clearFocus()
    }

    private var pane: Pane { controller.desk.panes[0] }

    private func wait(for status: PaneStatus, line: UInt = #line) async throws {
        for _ in 0..<1200 where controller.statuses[pane.id] != status { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(controller.statuses[pane.id], status, line: line)
    }

    func testFakeAgentGoesThroughTheStates() async throws {
        try openFakeClaude()
        var changes: [PaneStatus] = []
        controller.onStatusChange = { changes.append($2) }
        for status in [PaneStatus.working, .permission, .working, .waiting] {
            try await wait(for: status)
            if status != .waiting { controller.sessions[pane.id]?.surface.send("\r") }
        }
        controller.activate(pane.id)
        XCTAssertEqual(controller.statuses[pane.id], .idle)
        controller.sessions[pane.id]?.surface.send("\r")
        try await wait(for: .running)
        controller.sessions[pane.id]?.surface.send("\r")
        try await wait(for: .idle)
        XCTAssertEqual(changes, [.working, .permission, .working, .waiting, .idle, .running, .idle])
        controller.closePane(pane.id)
    }

    /// Otherwise the button would offer to run on this Mac what somebody else wrote.
    func testAProgramCannotChangeTheSavedCommandOrFolder() async throws {
        try open(Self.forger, as: "servidor")
        let folder = pane.folder
        try await wait(for: .waiting)
        XCTAssertEqual(pane.resume, .command("servidor"))
        XCTAssertEqual(pane.folder, folder)
        controller.closePane(pane.id)
    }

    /// A tool may replace the shell by one that no longer reports. The system still knows what runs.
    func testAShellThatStopsReportingIsAskedLikeTheOthers() async throws {
        try open("#!/bin/sh\n", as: "nada")
        for _ in 0..<800 where controller.statuses[pane.id] != .idle { try await Task.sleep(for: .milliseconds(5)) }
        let surface = try XCTUnwrap(controller.sessions[pane.id]?.surface)
        surface.send("troca() { exec zsh -f }; troca\r")
        try await wait(for: .running)
        try await wait(for: .idle)
        XCTAssertNil(pane.resume)
        XCTAssertNil(controller.resumeTitle(pane.id))
        surface.send("cd /usr/lib; sleep 1.3\r")
        try await wait(for: .running)
        try await wait(for: .idle)
        XCTAssertEqual(pane.folder, "/usr/lib")
        controller.closePane(pane.id)
    }

    func testPausingAnAgentOffersItsConversation() async throws {
        try openFakeClaude()
        try await pauseAndResumeConversation()
    }

    func testPausingAnAgentOpenedByAnAliasOffersItsConversation() async throws {
        try open(Self.fakeClaude, as: "claude", typing: "cc", configuration: "alias cc='claude --model opus'")
        try await pauseAndResumeConversation()
    }

    private func pauseAndResumeConversation() async throws {
        try await wait(for: .working)
        let group = try XCTUnwrap({ controller.createGroup(with: [pane.id], name: "G"); return controller.desk.groups.first?.id }())
        controller.pause(groupID: group)
        XCTAssertEqual(controller.statuses[pane.id], .paused)
        XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar conversa")
        controller.resume(pane.id)
        try await wait(for: .working)
        let surface = try XCTUnwrap(controller.sessions[pane.id]?.surface)
        XCTAssertTrue(surface.lastLine.hasSuffix("--resume \(Self.sessionID)"), surface.lastLine)
        controller.closePane(pane.id)
    }

    /// Shells that report nothing are asked from time to time.
    func testAShellWithoutIntegrationIsRunningOrIdle() async throws {
        let launch = ShellLaunch(executable: "/bin/bash", execName: "bash", environment: ["PATH": "/bin:/usr/bin"], hasIntegration: false)
        controller = DeskController(desk: Desk(lastFolder: "/private/tmp"), launch: { _ in launch }, makeSurface: { SwiftTermSurface() })
        controller.openPane()
        let surface = try XCTUnwrap(controller.sessions[pane.id]?.surface)
        for _ in 0..<400 where !surface.lastLine.contains("$") { try await Task.sleep(for: .milliseconds(5)) }
        surface.send("cd /usr/lib; sleep 1.3\r")
        try await wait(for: .running)
        try await wait(for: .idle)
        XCTAssertEqual(pane.folder, "/usr/lib")
        controller.closePane(pane.id)
    }

    /// It may start and end between two checks.
    func testAQuickShortcutWithoutIntegrationDoesNotRunForever() async throws {
        let launch = ShellLaunch(executable: "/bin/bash", execName: "bash", environment: ["PATH": "/bin:/usr/bin"], hasIntegration: false)
        controller = DeskController(desk: Desk(lastFolder: "/private/tmp"), launch: { _ in launch }, makeSurface: { SwiftTermSurface() })
        controller.openPane(running: Shortcut(name: "Data", command: "date"))
        XCTAssertEqual(controller.statuses[pane.id], .running)
        try await wait(for: .idle)
        controller.closePane(pane.id)
    }

    // MARK: Without a shell

    private func openThree() {
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: true)
        controller = DeskController(desk: Desk(lastFolder: "/p"), launch: { _ in launch }) { [unowned self] in
            surfaces.append(FakeSurface())
            return surfaces[surfaces.count - 1]
        }
        for _ in 0..<3 { controller.openPane() }
    }

    func testGoingToTheNextOneWaiting() {
        openThree()
        let ids = controller.desk.panes.map(\.id)
        controller.goToNextWaiting()
        XCTAssertEqual(controller.focusedPaneID, ids[2], "ninguém esperando")
        surfaces[0].onEvent?(.agent(.done))
        surfaces[1].onEvent?(.agent(.permission))
        XCTAssertEqual(waitingCount(controller.statuses), 2)
        controller.goToNextWaiting()
        XCTAssertEqual(controller.focusedPaneID, ids[0])
        XCTAssertEqual(waitingCount(controller.statuses), 1)
        controller.goToNextWaiting()
        controller.goToNextWaiting()
        XCTAssertEqual(controller.focusedPaneID, ids[1])
    }

    func testLeavingTheAppMakesTheFocusedPaneCallable() {
        openThree()
        let id = controller.desk.panes[2].id
        surfaces[2].onEvent?(.agent(.done))
        XCTAssertEqual(controller.statuses[id], .idle)
        controller.isAppActive = false
        surfaces[2].onEvent?(.agent(.working))
        surfaces[2].onEvent?(.agent(.done))
        XCTAssertEqual(controller.statuses[id], .waiting)
        controller.isAppActive = true
        XCTAssertEqual(controller.statuses[id], .idle)
    }

    /// From afar nothing is open: that is when the user looks for who is waiting.
    func testFromAfarEveryTerminalIsCallable() {
        openThree()
        let id = controller.desk.panes[2].id
        controller.zoom(by: 0.5, around: .zero)
        surfaces[2].onEvent?(.agent(.done))
        XCTAssertEqual(controller.statuses[id], .waiting)
        controller.focus(id)
        XCTAssertEqual(controller.statuses[id], .idle)
    }

    func testAFailedShortcutNeedsYou() {
        openThree()
        controller.openPane(running: Shortcut(name: "Front", command: "npm run dev"))
        let id = controller.desk.panes[3].id
        surfaces[3].onEvent?(.signal(.ready))
        controller.focus(controller.desk.panes[0].id)
        surfaces[3].onEvent?(.signal(.commandStarted("npm run dev")))
        surfaces[3].onEvent?(.signal(.commandFinished(exitCode: 1)))
        XCTAssertEqual(controller.statuses[id], .failed)
    }

    func testAResumedTerminalInFocusIsOpen() {
        openThree()
        let id = controller.desk.panes[2].id
        controller.createGroup(with: [id], name: "G")
        controller.pause(groupID: controller.desk.groups[0].id)
        controller.resume(id)
        surfaces[3].onEvent?(.bell)
        XCTAssertEqual(controller.statuses[id], .idle)
    }
}
