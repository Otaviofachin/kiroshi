import AppKit
import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class DeskControllerTests: XCTestCase {
    private var surfaces: [FakeSurface] = []
    private var clock = Date(timeIntervalSince1970: 0)

    private func makeController(desk: Desk = Desk(lastFolder: "/p")) -> DeskController {
        surfaces = []
        let controller = DeskController(desk: desk, launch: testLaunch, now: { [unowned self] in clock }) { [unowned self] in
            surfaces.append(FakeSurface())
            return surfaces[surfaces.count - 1]
        }
        controller.viewport = CGSize(width: 1200, height: 800)
        return controller
    }

    private func testLaunch(_ paneID: UUID) -> ShellLaunch {
        ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: ["PANE": paneID.uuidString], hasIntegration: true)
    }

    func testNewPaneOpensInTheFolderOfTheLastUsedPane() {
        let controller = makeController()
        controller.openPane()
        XCTAssertEqual(surfaces[0].folders, ["/p"])
        surfaces[0].onEvent?(.signal(.folder("/p/painel")))
        controller.openPane()
        XCTAssertEqual(surfaces[1].folders, ["/p/painel"])
        XCTAssertEqual(controller.desk.panes.map(\.folder), ["/p/painel", "/p/painel"])
    }

    func testNewPaneIsFocusedVisibleAndFree() throws {
        let controller = makeController()
        controller.openPane()
        controller.openPane()
        let pane = try XCTUnwrap(controller.desk.panes.last)
        XCTAssertEqual(controller.focusedPaneID, pane.id)
        XCTAssertFalse(pane.frame.intersects(controller.desk.panes[0].frame))
        let camera = controller.desk.camera
        let visible = CGRect(origin: camera.toWorld(.zero), size: CGSize(width: 1200 / camera.zoom, height: 800 / camera.zoom))
        XCTAssertTrue(visible.contains(pane.frame))
        XCTAssertFalse(camera.showsCards)
    }

    func testEnlargingDoesNotChangeTheDesk() {
        let controller = makeController()
        controller.openPane()
        controller.openPane()
        let first = controller.desk.panes[0], second = controller.desk.panes[1]
        controller.toggleEnlarged(second.id)
        let before = controller.desk
        XCTAssertEqual(controller.enlargedPaneID, second.id)
        XCTAssertEqual(controller.focusedPaneID, second.id)
        XCTAssertEqual(controller.visibleCamera.zoom, 1)
        let shown = controller.visibleFrame(of: second)
        XCTAssertEqual(controller.visibleCamera.toScreen(shown.origin), CGPoint(x: 14, y: 14))
        XCTAssertEqual(shown.size, CGSize(width: 1172, height: 772))
        controller.pan(by: CGSize(width: 50, height: 50))
        controller.zoom(by: 2, around: .zero)
        controller.toggleEnlarged(second.id)
        XCTAssertNil(controller.enlargedPaneID)
        XCTAssertEqual(controller.desk, before)
        XCTAssertEqual(controller.visibleFrame(of: first), first.frame)
    }

    func testGoingToAnotherPaneLeavesTheEnlargedOne() {
        let controller = makeController()
        controller.openPane()
        controller.openPane()
        let ids = controller.desk.panes.map(\.id)
        controller.toggleEnlarged(ids[0])
        controller.focus(ids[1])
        XCTAssertNil(controller.enlargedPaneID)
        XCTAssertEqual(controller.focusedPaneID, ids[1])
    }

    func testClickingATerminalDoesNotMoveTheCamera() {
        let controller = makeController()
        controller.openPane()
        controller.openPane()
        let camera = controller.desk.camera
        controller.activate(controller.desk.panes[0].id)
        XCTAssertEqual(controller.focusedPaneID, controller.desk.panes[0].id)
        XCTAssertEqual(controller.desk.camera, camera)
        XCTAssertGreaterThan(controller.desk.panes[0].lastUsed, controller.desk.panes[1].lastUsed)
    }

    func testClosingEndsTheShellAndKeepsThePaneReopenable() async throws {
        let launch = ShellLaunch(executable: "/bin/sh", execName: "sh", environment: ["PATH": "/bin"], hasIntegration: false)
        let controller = DeskController(desk: Desk(lastFolder: "/private/tmp"), launch: { _ in launch }, makeSurface: { SwiftTermSurface() })
        controller.openPane()
        let id = controller.desk.panes[0].id
        let shell = try XCTUnwrap(controller.sessions[id]?.surface.process)
        for _ in 0..<200 where shell.folder != "/private/tmp" { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(shell.folder, "/private/tmp")

        controller.closePane(id)
        XCTAssertTrue(controller.desk.panes.isEmpty)
        XCTAssertEqual(controller.desk.closedPanes.map(\.id), [id])
        XCTAssertNil(controller.sessions[id])
        XCTAssertNil(controller.focusedPaneID)
        for _ in 0..<200 where shell.folder != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(shell.folder)
    }

    func testReopenedPaneStartsAFreshShellInTheSameFolder() {
        let controller = makeController()
        controller.openPane()
        surfaces[0].onEvent?(.signal(.folder("/p/loja")))
        let id = controller.desk.panes[0].id
        controller.closePane(id)
        controller.reopenLastClosed()
        XCTAssertEqual(surfaces.count, 2)
        XCTAssertEqual(surfaces[1].folders, ["/p/loja"])
        XCTAssertEqual(surfaces[1].launches, [testLaunch(id)])
        XCTAssertEqual(surfaces[1].sent, [])
        XCTAssertEqual(controller.focusedPaneID, id)
    }

    func testLateEventsFromAClosedPaneAreIgnored() {
        let controller = makeController()
        controller.openPane()
        controller.closePane(controller.desk.panes[0].id)
        let desk = controller.desk
        surfaces[0].onEvent?(.signal(.folder("/outra")))
        XCTAssertEqual(controller.desk, desk)
    }

    func testExpandingNearbyKeepsThePaneVisible() {
        let controller = makeController()
        controller.openPane()
        let id = controller.desk.panes[0].id
        controller.pan(by: CGSize(width: 300, height: 200))
        controller.toggleExpansion(id)
        let frame = controller.desk.panes[0].frame, camera = controller.desk.camera
        XCTAssertGreaterThan(frame.width, 640)
        XCTAssertGreaterThanOrEqual(camera.toScreen(frame.origin).x, 0)
        XCTAssertGreaterThanOrEqual(camera.toScreen(frame.origin).y, 0)
        XCTAssertNil(surfaces[0].sent.first)
    }

    func testPanningFollowsTheFingersAtAnyZoom() {
        let controller = makeController()
        controller.zoom(by: 0.5, around: .zero)
        controller.pan(by: CGSize(width: 10, height: -20))
        XCTAssertEqual(controller.desk.camera.toScreen(.zero), CGPoint(x: 10, y: -20))
    }

    func testShowAllFramesEveryPane() {
        let controller = makeController()
        (0..<4).forEach { _ in controller.openPane() }
        controller.showAll()
        let camera = controller.desk.camera
        for pane in controller.desk.panes {
            let corner = camera.toScreen(CGPoint(x: pane.frame.maxX, y: pane.frame.maxY))
            XCTAssertTrue(corner.x <= 1200 && corner.y <= 800 && camera.toScreen(pane.frame.origin).x >= 0)
        }
    }

    func testExistingPanesOpenTheirShellsWithoutRunningAnything() {
        var desk = Desk(lastFolder: "/p")
        desk.panes = [
            Pane(title: "Front", folder: "/p/web", frame: CGRect(x: 0, y: 0, width: 600, height: 400), resume: .command("npm run dev")),
        ]
        let controller = makeController(desk: desk)
        XCTAssertEqual(surfaces[0].folders, ["/p/web"])
        XCTAssertEqual(surfaces[0].sent, [])
        XCTAssertEqual(controller.desk.panes, desk.panes)
    }

    func testFolderLabelStartsAtTheRepository() {
        let controller = makeController()
        controller.openPane()
        let session = controller.sessions[controller.desk.panes[0].id]
        surfaces[0].onEvent?(.signal(.folder(NSHomeDirectory())))
        XCTAssertEqual(session?.folderLabel, "~")
    }

    func testAPaneClosedDuringADragStaysClosed() {
        let controller = makeController()
        controller.openPane()
        controller.openPane()
        let ids = controller.desk.panes.map(\.id), start = controller.desk
        surfaces[1].onEvent?(.signal(.folder("/p/nova")))
        controller.closePane(ids[0])
        controller.move([ids[1]], from: start, by: CGSize(width: 40, height: 0))
        controller.resize(ids[1], edges: .right, from: start, by: CGSize(width: 40, height: 0))
        XCTAssertEqual(controller.desk.panes.map(\.id), [ids[1]])
        XCTAssertEqual(controller.desk.panes[0].folder, "/p/nova")
    }

    func testOnlyJumpsOfTheCameraGlide() {
        let controller = makeController()
        controller.openPane()
        let id = controller.desk.panes[0].id, before = controller.glideCount
        controller.pan(by: CGSize(width: 5, height: 5))
        controller.zoom(by: 1.1, around: .zero)
        controller.move([id], from: controller.desk, by: CGSize(width: 40, height: 0))
        XCTAssertEqual(controller.glideCount, before)
        controller.showAll()
        XCTAssertGreaterThan(controller.glideCount, before)
    }

    func testTypingExitClosesTheTerminal() {
        let controller = makeController()
        controller.openPane()
        clock += 60
        surfaces[0].onEvent?(.exited(0))
        XCTAssertTrue(controller.desk.panes.isEmpty)
        XCTAssertEqual(controller.desk.closedPanes.count, 1)
    }

    func testAShellThatDiesAtStartStaysOnTheDesk() {
        let controller = makeController()
        controller.openPane()
        clock += 1
        surfaces[0].onEvent?(.exited(1))
        XCTAssertEqual(controller.desk.panes.count, 1)
        XCTAssertEqual(controller.sessions[controller.desk.panes[0].id]?.isPaused, true)
    }

    func testClosingAnIdlePaneDoesNotAsk() async throws {
        let (controller, id, _) = try await makeShell(running: nil)
        var questions: [String] = []
        controller.confirmClosing = { questions.append($0.title); return false }
        controller.requestClose(id)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(questions, [])
        XCTAssertTrue(controller.desk.panes.isEmpty)
    }

    func testClosingABusyPaneAsksFirst() async throws {
        let (controller, id, shell) = try await makeShell(running: "sleep 63.13")
        var answer = false, questions: [String] = []
        controller.confirmClosing = { questions.append($0.title); return answer }
        controller.requestClose(id)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertEqual(questions, ["Terminal"])
        XCTAssertEqual(controller.desk.panes.map(\.id), [id])
        XCTAssertTrue(shell.isBusy)

        answer = true
        controller.requestClose(id)
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertTrue(controller.desk.panes.isEmpty)
        for _ in 0..<200 where shell.folder != nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNil(shell.folder)
    }

    func testThemeIsKeptInTheDesk() {
        let controller = makeController()
        controller.setTheme(.dark)
        XCTAssertEqual(controller.desk.theme, .dark)
    }

    private func makeShell(running command: String?) async throws -> (DeskController, UUID, ShellProcess) {
        let launch = ShellLaunch(executable: "/bin/bash", execName: "bash", environment: ["PATH": "/bin", "HOME": "/var/empty"], hasIntegration: false)
        let controller = DeskController(desk: Desk(lastFolder: "/private/tmp"), launch: { _ in launch }, makeSurface: { SwiftTermSurface() })
        controller.openPane()
        let surface = try XCTUnwrap(controller.sessions[controller.desk.panes[0].id]?.surface)
        let shell = try XCTUnwrap(surface.process)
        for _ in 0..<300 where !surface.lastLine.contains("$") { try await Task.sleep(for: .milliseconds(10)) }
        if let command {
            surface.send(command + "\r")
            for _ in 0..<300 where !shell.isBusy { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertTrue(shell.isBusy)
        }
        return (controller, controller.desk.panes[0].id, shell)
    }
}
