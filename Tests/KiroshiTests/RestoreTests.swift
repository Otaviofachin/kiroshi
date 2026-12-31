import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class RestoreTests: XCTestCase {
    private var surfaces: [FakeSurface] = []
    private var controller: DeskController!
    private let group = PaneGroup(name: "Loja")

    private func open(_ panes: [Pane], hasIntegration: Bool = true, existingFolder: @escaping (String) -> String = { $0 }) {
        var desk = Desk(lastFolder: "/p")
        desk.panes = panes
        desk.groups = [group]
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: hasIntegration)
        controller = DeskController(desk: desk, launch: { _ in launch }, existingFolder: existingFolder) { [unowned self] in
            surfaces.append(FakeSurface())
            return surfaces[surfaces.count - 1]
        }
    }

    private func pane(_ title: String, folder: String = "/p/web", resume: ResumeAction? = nil) -> Pane {
        Pane(title: title, folder: folder, groupID: group.id, frame: CGRect(x: 0, y: 0, width: 600, height: 400), resume: resume)
    }

    // MARK: Reopening

    func testNothingRunsWhenReopening() {
        open([pane("Front", resume: .command("npm run dev"))])
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(surfaces[0].sent, [])
        XCTAssertEqual(controller.resumeTitle(controller.desk.panes[0].id), "Rodar npm run dev")
    }

    /// Shells without integration do not say which command runs, only that one does.
    func testNothingIsTypedIntoARunningProgram() {
        open([pane("Front", resume: .command("npm run dev"))], hasIntegration: false)
        let id = controller.desk.panes[0].id
        controller.sessions[id]?.note(.busy(true), at: .now)
        XCTAssertNil(controller.resumeTitle(id))
        controller.resume(id)
        XCTAssertEqual(surfaces[0].sent, [])
    }

    func testResumeButtonRunsTheSavedCommand() {
        open([pane("Front", resume: .command("npm run dev"))])
        let id = controller.desk.panes[0].id
        controller.resume(id)
        XCTAssertEqual(surfaces[0].sent, [])
        XCTAssertNil(controller.resumeTitle(id), "um segundo clique digitaria dentro do programa")
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(surfaces[0].sent, ["npm run dev\r"])
        XCTAssertEqual(controller.focusedPaneID, id)
    }

    func testResumeErasesWhatWasBeingTyped() {
        open([pane("Front", resume: .command("npm run dev"))])
        surfaces[0].onEvent?(.signal(.ready))
        controller.resume(controller.desk.panes[0].id)
        XCTAssertEqual(surfaces[0].sent, ["\u{15}npm run dev\r"])
    }

    func testRunningSomethingElseDismissesTheButton() {
        open([pane("Front", resume: .command("npm run dev"))])
        let id = controller.desk.panes[0].id
        surfaces[0].onEvent?(.signal(.commandStarted("ls")))
        XCTAssertNil(controller.resumeTitle(id))
        surfaces[0].onEvent?(.signal(.commandFinished(exitCode: 0)))
        XCTAssertNil(controller.resumeTitle(id))
        XCTAssertNil(controller.desk.panes[0].resume)
    }

    func testReopeningTwiceKeepsTheButton() throws {
        open([pane("Front", resume: .command("npm run dev")), pane("Claude", resume: .conversation(id: nil))])
        surfaces.forEach { $0.onEvent?(.signal(.ready)) }
        let saved = try JSONDecoder().decode(Desk.self, from: JSONEncoder().encode(controller.desk))
        XCTAssertEqual(saved.panes.map(\.resume), [.command("npm run dev"), .conversation(id: nil)])
    }

    func testTheLatestConversationIsResumed() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "kiroshi-conversa-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let support = SupportDirectory(root: root)
        try installShellIntegration(in: support)
        var desk = Desk(lastFolder: "/p")
        desk.panes = [pane("Claude", resume: .conversation(id: nil))]
        let id = desk.panes[0].id, file = support.conversations.appending(path: "\(id.uuidString).json")
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: true)
        let surface = FakeSurface()
        controller = DeskController(
            desk: desk, launch: { _ in launch }, conversation: { ConversationFile(support: support, paneID: $0) }, makeSurface: { surface }
        )
        try "{\"session_id\":\"1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed\"}".write(to: file, atomically: true, encoding: .utf8)
        surface.onEvent?(.signal(.ready))
        controller.resume(id)
        XCTAssertEqual(surface.sent, ["\u{15}claude --resume 1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed\r"])

        controller.closePane(id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "ainda da para reabrir")
        for _ in 0..<10 {
            controller.openPane()
            controller.closePane(controller.desk.panes[0].id)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testAMissingFolderIsReplacedAndSaid() {
        open([pane("Front", folder: "/p/loja-api"), pane("Back", folder: "/p")]) { $0 == "/p/loja-api" ? "/p" : $0 }
        XCTAssertEqual(surfaces.map(\.folders), [["/p"], ["/p"]])
        XCTAssertEqual(controller.desk.panes.map(\.folder), ["/p", "/p"])
        XCTAssertEqual(controller.notice?.text, "A pasta loja-api não existe mais. Abri em /p.")
    }

    func testSeveralMissingFoldersMakeASingleNotice() {
        open([pane("Front", folder: "/p/a"), pane("Back", folder: "/p/b")]) { _ in "/p" }
        XCTAssertEqual(controller.notice?.text, "2 pastas não existem mais. Abri as mais próximas.")
    }

    func testTheTerminalUsedLastGetsTheKeyboardBackWithoutMovingTheDesk() {
        var panes = [pane("A"), pane("B"), pane("C")]
        panes[1].lastUsed = 5
        panes[2].lastUsed = 9
        panes[2].frame.origin.x = 9000
        open(panes)
        let camera = controller.desk.camera
        controller.focusLastUsed()
        XCTAssertNil(controller.focusedPaneID, "o último usado está fora da tela")
        controller.pan(by: CGSize(width: -9000, height: 0))
        controller.focusLastUsed()
        XCTAssertEqual(controller.focusedPaneID, panes[2].id)
        XCTAssertNotEqual(controller.desk.camera, camera)
        XCTAssertEqual(controller.desk.camera.origin.x, 9000)
    }

    func testATerminalSentToTheBackStaysThereWhenTheAppOpensAgain() {
        var panes = [pane("A"), pane("B")]
        panes[0].lastUsed = 5
        panes[1].lastUsed = 9
        panes[1].stackOrder = -1
        open(panes)
        controller.focusLastUsed()
        XCTAssertEqual(controller.desk.panesFromBackToFront.map(\.id), [panes[1].id, panes[0].id])
        XCTAssertNil(controller.focusedPaneID, "o teclado não vai para quem está escondido")
    }

    // MARK: While running

    func testTheRunningCommandIsRemembered() {
        open([pane("Front")])
        surfaces[0].onEvent?(.signal(.commandStarted("cd web && npm run dev")))
        XCTAssertEqual(controller.desk.panes[0].resume, .command("npm run dev"))
        surfaces[0].onEvent?(.signal(.commandFinished(exitCode: 130)))
        XCTAssertNil(controller.desk.panes[0].resume)
    }

    func testQuittingListsWhatIsRunning() {
        open([pane("Front"), pane("Parado", resume: .command("ls")), pane("Back")])
        surfaces[0].onEvent?(.signal(.commandStarted(" npm run dev")))
        surfaces[2].onEvent?(.signal(.commandStarted("npm run start:dev")))
        XCTAssertEqual(controller.runningCommands, ["Front: npm run dev", "Back: npm run start:dev"])
    }

    // MARK: Pausing

    func testPausingAGroupEndsItsShellsAndKeepsTheButtons() async throws {
        let launch = ShellLaunch(executable: "/bin/bash", execName: "bash", environment: ["PATH": "/bin"], hasIntegration: false)
        var desk = Desk(lastFolder: "/private/tmp")
        desk.panes = [pane("Front", folder: "/private/tmp"), pane("Back", folder: "/private/tmp")]
        desk.groups = [group]
        controller = DeskController(desk: desk, launch: { _ in launch }, makeSurface: { SwiftTermSurface() })
        let ids = desk.panes.map(\.id)
        let shells = try ids.map { try XCTUnwrap(controller.sessions[$0]?.surface.process) }
        controller.sessions[ids[0]]?.surface.onEvent?(.signal(.commandStarted("npm run dev")))

        controller.pause(groupID: group.id)
        XCTAssertEqual(ids.map(controller.resumeTitle), ["Rodar npm run dev", "Abrir terminal"])
        XCTAssertEqual(controller.runningCommands, [])
        for _ in 0..<300 where shells.contains(where: { $0.folder != nil }) { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(shells.map(\.folder), [nil, nil])
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(controller.desk.panes.map(\.id), ids, "terminal pausado continua na mesa")
    }

    func testResumingAGroupRunsEveryButton() {
        open([pane("Front"), pane("Back"), pane("Outro", resume: .command("make"))])
        surfaces[0].onEvent?(.signal(.commandStarted("npm run dev")))
        controller.pause(groupID: group.id)
        XCTAssertTrue(controller.canResume(groupID: group.id))
        XCTAssertFalse(controller.canPause(groupID: group.id))

        controller.resumeAll(groupID: group.id)
        XCTAssertEqual(surfaces.count, 6)
        surfaces.dropFirst(3).forEach { $0.onEvent?(.signal(.ready)) }
        XCTAssertEqual(surfaces.dropFirst(3).map(\.sent), [["npm run dev\r"], [], ["make\r"]])
        XCTAssertFalse(controller.canResume(groupID: group.id))
        XCTAssertTrue(controller.canPause(groupID: group.id))
    }

    func testAPausedTerminalIsNotRunningAnything() {
        open([pane("Front")])
        surfaces[0].onEvent?(.signal(.commandStarted("npm run dev")))
        controller.pause(groupID: group.id)
        var questions = 0
        controller.confirmClosing = { _ in questions += 1; return false }
        controller.requestClose(controller.desk.panes[0].id)
        XCTAssertEqual(questions, 0)
        XCTAssertTrue(controller.desk.panes.isEmpty)
    }

    func testEndingEverythingLeavesTheDeskAsItWas() async throws {
        open([pane("Front")])
        surfaces[0].onEvent?(.signal(.commandStarted("npm run dev")))
        let desk = controller.desk
        await controller.endAll()
        surfaces[0].onEvent?(.exited(0))
        XCTAssertEqual(controller.desk, desk)
    }
}
