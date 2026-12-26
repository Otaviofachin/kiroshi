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

    override func setUp() async throws {
        let launch = ShellLaunch(executable: "/bin/sh", execName: "sh", environment: [:], hasIntegration: false)
        controller = DeskController(desk: Desk(lastFolder: "/tmp"), launch: { _ in launch }, makeSurface: { FakeSurface() })
        controller.openPane()
        windowController = DeskWindowController(controller: controller)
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
