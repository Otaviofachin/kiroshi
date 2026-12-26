import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class ShortcutTests: XCTestCase {
    private var surfaces: [FakeSurface] = []
    private var controller: DeskController!

    private func makeController(hasIntegration: Bool = true) -> DeskController {
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: hasIntegration)
        return DeskController(desk: Desk(lastFolder: "/p"), launch: { _ in launch }) { [unowned self] in
            surfaces.append(FakeSurface())
            return surfaces[surfaces.count - 1]
        }
    }

    func testShortcutWaitsForTheShellToBeReady() {
        controller = makeController()
        controller.openPane(running: Shortcut(name: "Front", command: "npm run dev"))
        XCTAssertEqual(surfaces[0].sent, [])
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(surfaces[0].sent, ["npm run dev\r"])
    }

    func testShortcutRunsOnlyOnce() {
        controller = makeController()
        controller.openPane(running: Shortcut(name: "Front", command: "npm run dev"))
        surfaces[0].onEvent?(.signal(.ready))
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(surfaces[0].sent.count, 1)
    }

    func testShellWithoutIntegrationReceivesTheCommandRightAway() {
        controller = makeController(hasIntegration: false)
        controller.openPane(running: Shortcut(name: "Front", command: "npm run dev"))
        XCTAssertEqual(surfaces[0].sent, ["npm run dev\r"])
    }

    func testAShellThatNeverSaysItIsReadyStillReceivesTheCommand() async throws {
        let surface = FakeSurface()
        let session = PaneSession(paneID: UUID(), surface: surface, patience: .milliseconds(10))
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: true)
        session.start(launch, folder: "/p", running: "claude", at: .now)
        XCTAssertEqual(surface.sent, [])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(surface.sent, ["claude\r"])
    }

    func testAPlainTerminalReceivesNothing() {
        controller = makeController()
        controller.openPane()
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(surfaces[0].sent, [])
    }

    func testTheTerminalTakesTheNameOfTheShortcut() {
        controller = makeController()
        controller.openPane(running: Shortcut(name: "Front", command: "npm run dev"))
        XCTAssertEqual(controller.desk.panes.map(\.title), ["Front"])
    }

    func testLineBreaksInACommandAreRemoved() {
        controller = makeController()
        controller.saveShortcut(Shortcut(name: " Dois\n", command: " a\nb\u{1B} "))
        XCTAssertEqual(controller.desk.shortcuts.map(\.name), ["Dois"])
        controller.openPane(running: controller.desk.shortcuts[0])
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(surfaces[0].sent, ["a b\r"])
    }

    func testShortcutNameFallsBackToTheCommand() {
        controller = makeController()
        controller.saveShortcut(Shortcut(name: "  ", command: "claude --continue"))
        XCTAssertEqual(controller.desk.shortcuts.map(\.name), ["claude --continue"])
    }

    func testAShortcutWithoutACommandIsNotSaved() {
        controller = makeController()
        XCTAssertNil(controller.saveShortcut(Shortcut(name: "Nada", command: " \n")))
        XCTAssertEqual(controller.desk.shortcuts, [])
    }

    func testSavingAnExistingShortcutChangesItInPlace() {
        controller = makeController()
        let first = Shortcut(name: "A", command: "a"), second = Shortcut(name: "B", command: "b")
        [first, second].forEach { controller.saveShortcut($0) }
        controller.saveShortcut(Shortcut(id: first.id, name: "C", command: "c"))
        XCTAssertEqual(controller.desk.shortcuts.map(\.command), ["c", "b"])
        controller.removeShortcut(first.id)
        XCTAssertEqual(controller.desk.shortcuts, [second])
    }

    func testInstalledToolsBecomeShortcutsOnlyOnce() {
        controller = makeController()
        controller.saveShortcut(Shortcut(name: "Meu", command: "claude"))
        controller.addShortcuts(forTools: ["claude", "codex"])
        XCTAssertEqual(controller.desk.shortcuts.map(\.name), ["Meu", "Codex"])
        XCTAssertEqual(controller.desk.shortcuts.map(\.command), ["claude", "codex"])
    }
}
