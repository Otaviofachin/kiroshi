import AppKit
import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class DeskViewTests: XCTestCase {
    private var controller: DeskController!
    private var window: NSWindow!
    private var ids: [UUID] = []

    /// Two terminals side by side, at 100% and with the desk origin at the window corner.
    override func setUp() async throws {
        var desk = Desk(lastFolder: "/tmp")
        desk.panes = [
            Pane(title: "Um", folder: "/tmp", frame: CGRect(x: 20, y: 20, width: 400, height: 300), lastUsed: 1),
            Pane(title: "Dois", folder: "/tmp", frame: CGRect(x: 440, y: 20, width: 400, height: 300), lastUsed: 2),
        ]
        desk.useCounter = 2
        ids = desk.panes.map(\.id)
        let launch = ShellLaunch(executable: "/bin/sh", execName: "sh", environment: [:], hasIntegration: false)
        controller = DeskController(desk: desk, launch: { _ in launch }, makeSurface: { FakeSurface() })
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = DeskView(controller: controller)
        // Windows that are not on screen ignore the mouse.
        window.alphaValue = 0
        window.orderBack(nil)
        try await settle()
    }

    override func tearDown() async throws {
        window.orderOut(nil)
        window.contentView = nil
        window = nil
        controller = nil
    }

    func testClickingInsideATerminalFocusesIt() async throws {
        try await click(200, 200)
        XCTAssertEqual(controller.focusedPaneID, ids[0])
        XCTAssertTrue(window.firstResponder === controller.sessions[ids[0]]?.surface.focusTarget)
    }

    func testClickingATerminalTakesTheKeyboardBackFromATextField() async throws {
        try await click(200, 200)
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
        window.contentView?.addSubview(field)
        window.makeFirstResponder(field)
        try await click(200, 200)
        XCTAssertTrue(window.firstResponder === controller.sessions[ids[0]]?.surface.focusTarget)
    }

    func testClickingTheEmptyDeskLeavesEveryTerminal() async throws {
        try await click(200, 200)
        try await click(600, 700)
        XCTAssertNil(controller.focusedPaneID)
        XCTAssertTrue(window.firstResponder === window.contentView)
    }

    func testClickingTheCornerNeitherFocusesNorMovesTheCamera() async throws {
        let camera = controller.desk.camera
        try await click(415, 315)
        XCTAssertNil(controller.focusedPaneID)
        XCTAssertEqual(controller.desk.camera, camera)
    }

    func testDoubleClickOnTheCornerGrowsInPlace() async throws {
        try await click(415, 315, times: 2)
        XCTAssertNotNil(controller.desk.panes[0].expansion)
        XCTAssertNil(controller.enlargedPaneID)
        XCTAssertGreaterThan(controller.desk.panes[1].frame.minX, controller.desk.panes[0].frame.maxX)
    }

    func testDoubleClickOnTheTitleFillsTheDeskAndGoesBack() async throws {
        let desk = controller.desk.panes.map(\.frame)
        try await click(200, 40, times: 2)
        XCTAssertEqual(controller.enlargedPaneID, ids[0])
        try await click(200, 30, times: 2)
        XCTAssertNil(controller.enlargedPaneID)
        XCTAssertEqual(controller.desk.panes.map(\.frame), desk)
    }

    func testDoubleClickOnTheTextDoesNotFillTheDesk() async throws {
        try await click(200, 62, times: 2)
        try await click(200, 200, times: 2)
        XCTAssertNil(controller.enlargedPaneID)
    }

    func testDraggingTheTitleMovesTheTerminal() async throws {
        try await drag(from: CGPoint(x: 200, y: 40), to: CGPoint(x: 250, y: 440))
        XCTAssertEqual(controller.desk.panes[0].frame.origin, CGPoint(x: 70, y: 420))
        XCTAssertNil(controller.enlargedPaneID)
    }

    func testDraggingAnEdgePushesTheNeighbor() async throws {
        try await drag(from: CGPoint(x: 418, y: 150), to: CGPoint(x: 518, y: 150))
        XCTAssertEqual(controller.desk.panes[0].frame.width, 500)
        XCTAssertGreaterThanOrEqual(controller.desk.panes[1].frame.minX, 520)
    }

    func testDraggingTheDeskMovesTheCamera() async throws {
        let camera = controller.desk.camera
        try await drag(from: CGPoint(x: 600, y: 600), to: CGPoint(x: 650, y: 580))
        XCTAssertEqual(controller.desk.camera.origin, CGPoint(x: camera.origin.x - 50, y: camera.origin.y + 20))
    }

    func testFarAwayACardOpensWithAClick() async throws {
        controller.zoom(by: 0.5, around: .zero)
        try await settle()
        XCTAssertTrue(window.firstResponder === window.contentView)
        try await click(100, 100)
        XCTAssertEqual(controller.focusedPaneID, ids[0])
        XCTAssertFalse(controller.desk.camera.showsCards)
    }

    // MARK: Helpers

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(20))
    }

    /// Desk coordinates grow downwards, window coordinates upwards.
    private func send(_ type: NSEvent.EventType, _ point: CGPoint, clicks: Int = 1) {
        let event = NSEvent.mouseEvent(
            with: type, location: NSPoint(x: point.x, y: 800 - point.y), modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        )!
        NSApplication.shared.sendEvent(event)
    }

    private func click(_ x: CGFloat, _ y: CGFloat, times: Int = 1) async throws {
        for count in 1...times {
            send(.leftMouseDown, CGPoint(x: x, y: y), clicks: count)
            send(.leftMouseUp, CGPoint(x: x, y: y), clicks: count)
            try await settle()
        }
        try await Task.sleep(for: .milliseconds(260))
    }

    private func drag(from start: CGPoint, to end: CGPoint) async throws {
        send(.leftMouseDown, start)
        for step in 1...4 {
            let progress = CGFloat(step) / 4
            send(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * progress, y: start.y + (end.y - start.y) * progress))
            try await settle()
        }
        send(.leftMouseUp, end)
        try await settle()
    }
}
