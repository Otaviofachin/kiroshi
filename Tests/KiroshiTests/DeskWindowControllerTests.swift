import AppKit
import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class DeskWindowControllerTests: XCTestCase {
    private var controller: DeskController!
    private var windowController: DeskWindowController!
    private var window: NSWindow!
    private var quitRequests = 0

    override func setUp() async throws {
        let launch = ShellLaunch(executable: "/bin/sh", execName: "sh", environment: [:], hasIntegration: false)
        controller = DeskController(desk: Desk(lastFolder: "/tmp"), launch: { _ in launch }, makeSurface: { FakeSurface() })
        controller.openPane()
        windowController = DeskWindowController(controller: controller) { [unowned self] in quitRequests += 1 }
        window = try XCTUnwrap(windowController.window)
        window.alphaValue = 0
        window.orderBack(nil)
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window = nil
        windowController = nil
        controller = nil
    }

    /// Otherwise the window would be gone by the time the user gives up on quitting.
    func testClosingTheWindowAsksToQuitAndKeepsIt() {
        window.performClose(nil)
        XCTAssertEqual(quitRequests, 1)
        XCTAssertTrue(window.isVisible)
    }

    func testTheQuestionListsWhatIsRunning() {
        XCTAssertEqual(quitQuestion(running: ["Front: npm run dev", "Back: make"]), """
            Estes comandos serão encerrados:

            Front: npm run dev
            Back: make
            """)
        let many = quitQuestion(running: (1...12).map { "T\($0): " + String(repeating: "x", count: 200) })
        XCTAssertTrue(many.hasSuffix("e mais 4"))
        XCTAssertTrue(many.split(separator: "\n").allSatisfy { $0.count <= 60 })
    }

    func testTheBarCountsWhoIsWaiting() async throws {
        let button = try XCTUnwrap(window.toolbar?.items.compactMap { $0.view as? WaitingButton }.first)
        XCTAssertEqual(button.title, "Nada esperando")
        XCTAssertFalse(button.isEnabled)
        controller.clearFocus()
        controller.sessions.values.first?.surface.onEvent?(.bell)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(button.title, "1 esperando você")
        XCTAssertTrue(button.isEnabled)
        button.performClick(nil)
        XCTAssertEqual(controller.focusedPaneID, controller.desk.panes[0].id)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(button.title, "Nada esperando")
    }

    func testUndoWorksWithTheFocusOutsideATerminal() throws {
        let undo = NSMenuItem("Desfazer", Selector(("undo:")))
        window.makeFirstResponder(nil)
        XCTAssertFalse(window.validateMenuItem(undo))
        controller.renamePane(controller.desk.panes[0].id, to: "Outro")
        XCTAssertTrue(window.validateMenuItem(undo))
        XCTAssertEqual(undo.title, "Desfazer")
        XCTAssertTrue(window.tryToPerform(Selector(("undo:")), with: undo))
        XCTAssertEqual(controller.desk.panes[0].title, "Terminal")
    }
}
