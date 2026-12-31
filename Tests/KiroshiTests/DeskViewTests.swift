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

    // MARK: Opening with a double click

    func testDoubleClickOnTheEmptyDeskOpensATerminalThere() async throws {
        try await click(600, 700, times: 2)
        XCTAssertEqual(controller.desk.panes.count, 3)
        let opened = try XCTUnwrap(controller.desk.panes.last)
        XCTAssertEqual(opened.frame.origin, CGPoint(x: 600, y: 700))
        XCTAssertNil(opened.groupID)
        XCTAssertEqual(controller.focusedPaneID, opened.id)
        XCTAssertTrue(window.firstResponder === controller.sessions[opened.id]?.surface.focusTarget)
    }

    func testTwoSlowClicksOnTheEmptyDeskOpenNothing() async throws {
        try await click(600, 700)
        try await click(600, 700)
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
    }

    func testDoubleClickOnTheMessageOpensTheFirstTerminal() async throws {
        ids.forEach(controller.closePane)
        try await settle()
        window.contentView?.layoutSubtreeIfNeeded()
        XCTAssertTrue(window.contentView?.superview?.hitTest(NSPoint(x: 600, y: 400)) is NSTextField)
        try await click(600, 400, times: 2)
        XCTAssertEqual(controller.desk.panes.map(\.frame.origin), [CGPoint(x: 600, y: 400)])
    }

    func testTheMessageFitsInANarrowDesk() async throws {
        window.setContentSize(NSSize(width: 420, height: 800))
        ids.forEach(controller.closePane)
        try await settle()
        window.contentView?.layoutSubtreeIfNeeded()
        let message = try XCTUnwrap(window.contentView?.subviews.compactMap { $0 as? NSTextField }.first)
        XCTAssertTrue(message.stringValue.contains("dois cliques"), message.stringValue)
        XCTAssertGreaterThanOrEqual(message.frame.minX, 0)
        XCTAssertLessThanOrEqual(message.frame.maxX, 420)
    }

    func testDoubleClickInsideAGroupOpensTheTerminalInIt() async throws {
        controller.createGroup(with: [ids[0]], name: "Feature")
        try await Task.sleep(for: .milliseconds(260))
        let area = onScreen(100, 330)
        try await click(area.x, area.y, times: 2)
        XCTAssertEqual(controller.desk.panes.count, 3)
        XCTAssertEqual(controller.desk.panes.last?.groupID, controller.desk.groups[0].id)
    }

    func testDoubleClickOnTheGroupNameOpensNothing() async throws {
        controller.createGroup(with: ids, name: "Feature")
        try await Task.sleep(for: .milliseconds(260))
        let title = onScreen(20, -12)
        try await click(title.x, title.y, times: 2)
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
    }

    func testDoubleClickOnACardOnlyOpensTheCard() async throws {
        controller.zoom(by: 0.5, around: .zero)
        try await settle()
        try await click(60, 60, times: 2)
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
        XCTAssertEqual(controller.focusedPaneID, ids[0])
    }

    func testDoubleClickOnATerminalThatLeavesHalfwayOpensNothing() async throws {
        try await click(200, 40)
        controller.closePane(ids[0])
        try await settle()
        send(.leftMouseDown, CGPoint(x: 200, y: 40), clicks: 2)
        send(.leftMouseUp, CGPoint(x: 200, y: 40), clicks: 2)
        XCTAssertEqual(controller.desk.panes.map(\.id), [ids[1]])
    }

    func testDoubleClickOnANoticeOpensNothing() async throws {
        controller.notify("Grupo desfeito, terminais mantidos")
        try await settle()
        window.contentView?.layoutSubtreeIfNeeded()
        let notice = try XCTUnwrap(window.contentView?.subviews.compactMap { $0 as? NoticeView }.first)
        try await click(notice.frame.minX + 6, notice.frame.midY, times: 2)
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
    }

    func testDoubleClickAroundAnEnlargedTerminalOpensNothing() async throws {
        controller.toggleEnlarged(ids[0])
        try await Task.sleep(for: .milliseconds(260))
        try await click(5, 400, times: 2)
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
        XCTAssertEqual(controller.enlargedPaneID, ids[0])
    }

    func testAShakyDoubleClickOpensWithoutMovingTheDesk() async throws {
        let camera = controller.desk.camera
        try await click(600, 700)
        send(.leftMouseDown, CGPoint(x: 600, y: 700), clicks: 2)
        send(.leftMouseDragged, CGPoint(x: 602, y: 702))
        XCTAssertEqual(controller.desk.camera, camera)
        send(.leftMouseUp, CGPoint(x: 602, y: 702), clicks: 2)
        XCTAssertEqual(controller.desk.panes.count, 3)
    }

    func testDraggingOnTheSecondClickMovesTheDeskInstead() async throws {
        let camera = controller.desk.camera
        try await click(600, 600)
        send(.leftMouseDown, CGPoint(x: 600, y: 600), clicks: 2)
        send(.leftMouseDragged, CGPoint(x: 625, y: 590))
        send(.leftMouseDragged, CGPoint(x: 650, y: 580))
        send(.leftMouseUp, CGPoint(x: 650, y: 580))
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
        XCTAssertEqual(controller.desk.camera.origin, CGPoint(x: camera.origin.x - 50, y: camera.origin.y + 20))
    }

    func testAThirdClickLeavesTheKeyboardWithTheNewTerminal() async throws {
        try await click(600, 700, times: 2)
        let opened = try XCTUnwrap(controller.desk.panes.last?.id)
        XCTAssertFalse(ids.contains(opened))
        send(.leftMouseDown, CGPoint(x: 600, y: 700), clicks: 3)
        send(.leftMouseUp, CGPoint(x: 600, y: 700), clicks: 3)
        XCTAssertEqual(controller.focusedPaneID, opened)
        XCTAssertEqual(controller.desk.panes.count, 3)
    }

    /// Shift and click selects terminals, and a miss lands on the desk.
    func testDoubleClickWithShiftOpensNothing() async throws {
        send(.leftMouseDown, CGPoint(x: 100, y: 35), modifiers: .shift)
        for count in 1...2 {
            send(.leftMouseDown, CGPoint(x: 600, y: 700), clicks: count, modifiers: .shift)
            send(.leftMouseUp, CGPoint(x: 600, y: 700), clicks: count, modifiers: .shift)
        }
        XCTAssertEqual(controller.desk.panes.map(\.id), ids)
        XCTAssertEqual(controller.selection, [ids[0]])
    }

    // MARK: Groups

    func testShiftClickSelectsAndAPlainClickForgets() async throws {
        send(.leftMouseDown, CGPoint(x: 100, y: 35), modifiers: .shift)
        send(.leftMouseDown, CGPoint(x: 600, y: 200), modifiers: .shift)
        XCTAssertEqual(controller.selection, Set(ids))
        XCTAssertEqual(menuTitles(at: CGPoint(x: 600, y: 200)), ["Criar grupo com 2 terminais…", "Limpar seleção"])
        try await click(600, 700)
        XCTAssertEqual(controller.selection, [])
    }

    func testShiftClickInTheTerminalInUseBelongsToItsText() async throws {
        try await click(200, 200)
        send(.leftMouseDown, CGPoint(x: 200, y: 200), modifiers: .shift)
        XCTAssertEqual(controller.selection, [])
        send(.leftMouseDown, CGPoint(x: 600, y: 200), modifiers: .shift)
        send(.leftMouseDown, CGPoint(x: 200, y: 200), modifiers: .shift)
        XCTAssertEqual(controller.selection, Set(ids), "Com a seleção começada, o clique soma")
    }

    func testTheMenuDependsOnWhatIsUnderThePointer() async throws {
        XCTAssertEqual(menuTitles(at: CGPoint(x: 100, y: 200)), ["Ampliar", "Criar grupo…", "Renomear…", "Duplicar", "Fechar"])
        controller.createGroup(with: [ids[0]], name: "Feature")
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertEqual(menuTitles(at: onScreen(100, 200)), ["Ampliar", "Tirar do grupo", "Renomear…", "Duplicar", "Fechar"])
        XCTAssertEqual(menuTitles(at: onScreen(600, 200)), [
            "Ampliar", "Criar grupo…", "Mover para Feature", "Renomear…", "Duplicar", "Fechar",
        ])
        XCTAssertEqual(menuTitles(at: onScreen(100, 330)), ["Novo terminal no grupo", "Pausar tudo", "Renomear…", "Desagrupar"])
        XCTAssertEqual(menuTitles(at: onScreen(600, 700)), ["Terminal", "Criar atalho…", "Reabrir o último fechado"])
    }

    func testDraggingTheGroupNameMovesEveryTerminalOfTheGroup() async throws {
        controller.createGroup(with: ids, name: "Feature")
        try await Task.sleep(for: .milliseconds(260))
        let frames = controller.desk.panes.map(\.frame)
        let title = onScreen(20, -12)
        try await drag(from: title, to: CGPoint(x: title.x + 40, y: title.y + 30))
        XCTAssertEqual(controller.desk.panes.map(\.frame), frames.map { $0.offsetBy(dx: 40, dy: 30) })
    }

    func testCommandZUndoesTheDeskUntilTheUserTypes() async throws {
        try await drag(from: CGPoint(x: 100, y: 35), to: CGPoint(x: 150, y: 435))
        let terminal = try XCTUnwrap(controller.sessions[ids[0]]?.surface as? FakeSurface)
        XCTAssertTrue(window.firstResponder === terminal.focusTarget)
        press("z", .command)
        XCTAssertEqual(terminal.keys, [])
        XCTAssertEqual(controller.desk.panes[0].frame.origin, CGPoint(x: 20, y: 20))
        press("a")
        press("z", .command)
        XCTAssertEqual(terminal.keys, ["a", "z"])
    }

    private func onScreen(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        controller.desk.camera.toScreen(CGPoint(x: x, y: y))
    }

    private func menuTitles(at point: CGPoint) -> [String]? {
        let menu = window.contentView?.menu(for: mouseEvent(.rightMouseDown, point))
        return menu?.items.filter { !$0.isSeparatorItem }.map(\.title)
    }

    /// A window in use offers the key to its views as a shortcut first. This one is never in use.
    private func press(_ key: String, _ modifiers: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil,
            characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: key == "z" ? 6 : 0
        )!
        guard modifiers.isEmpty || !window.performKeyEquivalent(with: event) else { return }
        NSApplication.shared.sendEvent(event)
    }

    func testEachTerminalSaysItsStatus() async throws {
        controller.sessions[ids[0]]?.surface.onEvent?(.agent(.working))
        controller.sessions[ids[1]]?.surface.onEvent?(.agent(.permission))
        try await settle()
        XCTAssertEqual(visibleStatuses(), ["Trabalhando", "Pede permissão"])
        controller.zoom(by: 0.5, around: .zero)
        try await settle()
        XCTAssertEqual(visibleStatuses(), ["Trabalhando", "Pede permissão"])
    }

    func testTheResumeButtonRunsTheCommandAndLeaves() async throws {
        controller.desk.panes.forEach { controller.sessions[$0.id]?.surface.onEvent?(.signal(.commandStarted("npm run dev"))) }
        controller.createGroup(with: ids, name: "Feature")
        controller.pause(groupID: controller.desk.groups[0].id)
        try await Task.sleep(for: .milliseconds(260))
        XCTAssertEqual(menuTitles(at: onScreen(100, 330)), ["Novo terminal no grupo", "Retomar tudo", "Renomear…", "Desagrupar"])

        let button = try XCTUnwrap(resumeButton(at: onScreen(220, 295)))
        XCTAssertEqual(button.title, "Rodar npm run dev")
        XCTAssertGreaterThan(button.frame.width, button.attributedTitle.size().width, "texto cortado")
        button.performClick(nil)
        try await settle()
        XCTAssertNil(resumeButton(at: onScreen(220, 295)))
        XCTAssertNotNil(resumeButton(at: onScreen(640, 295)))
        XCTAssertEqual((controller.sessions[ids[0]]?.surface as? FakeSurface)?.sent, ["npm run dev\r"])
        XCTAssertEqual(menuTitles(at: onScreen(100, 330)), [
            "Novo terminal no grupo", "Pausar tudo", "Retomar tudo", "Renomear…", "Desagrupar",
        ])
    }

    /// Two conversations of the same program have the same title.
    func testTheWholeCommandIsShownWhenThePointerRests() {
        let button = ResumeButton {}, area = CGRect(x: 0, y: 0, width: 400, height: 300)
        button.show("Retomar codex", detail: "codex resume 1", in: area)
        XCTAssertEqual([button.title, button.toolTip], ["Retomar codex", "codex resume 1"])
        button.show("Retomar codex", detail: "codex resume 2", in: area)
        XCTAssertEqual(button.toolTip, "codex resume 2")
        button.show("Rodar make", detail: nil, in: area)
        XCTAssertEqual(button.toolTip, "Rodar make")
    }

    func testTheResumeButtonIsNotDrawnOverACard() async throws {
        controller.createGroup(with: ids, name: "Feature")
        controller.pause(groupID: controller.desk.groups[0].id)
        try await Task.sleep(for: .milliseconds(260))
        let button = try XCTUnwrap(resumeButton(at: onScreen(220, 295)))
        controller.zoom(by: 0.5, around: .zero)
        try await settle()
        XCTAssertTrue(button.isHiddenOrHasHiddenAncestor)
        controller.zoom(by: 2, around: .zero)
        try await settle()
        XCTAssertFalse(button.isHiddenOrHasHiddenAncestor)
    }

    func testALongCommandFitsInItsTerminal() async throws {
        controller.sessions[ids[0]]?.surface.onEvent?(.signal(.commandStarted("npm run dev -- " + String(repeating: "longo ", count: 40))))
        controller.createGroup(with: [ids[0]], name: "Feature")
        controller.pause(groupID: controller.desk.groups[0].id)
        try await Task.sleep(for: .milliseconds(260))
        let button = try XCTUnwrap(resumeButton(at: onScreen(220, 295)))
        XCTAssertLessThanOrEqual(button.frame.width, 400 - 28)
        XCTAssertGreaterThanOrEqual(button.frame.minX, 14)
    }

    func testALongNoticeFitsInANarrowDesk() async throws {
        window.setContentSize(NSSize(width: 440, height: 800))
        controller.notify("Não consegui ler a mesa salva. Guardei o arquivo antigo em ~/Library/Application Support/Kiroshi/state-corrompido-2026-12-26-120000.json.")
        try await settle()
        window.contentView?.layoutSubtreeIfNeeded()
        let notice = try XCTUnwrap(window.contentView?.subviews.compactMap { $0 as? NoticeView }.first)
        XCTAssertGreaterThanOrEqual(notice.frame.minX, 10)
        XCTAssertLessThanOrEqual(notice.frame.maxX, 430)
        XCTAssertGreaterThan(notice.frame.height, 50)
        XCTAssertLessThanOrEqual(notice.frame.maxY, 800)
    }

    // MARK: Helpers

    private func visibleStatuses() -> [String] {
        func labels(in view: NSView) -> [StatusLabel] {
            (view as? StatusLabel).map { [$0] } ?? view.subviews.flatMap(labels)
        }
        let visible = window.contentView.map(labels)?.filter { !$0.isHiddenOrHasHiddenAncestor && !$0.frame.isEmpty } ?? []
        return visible.sorted { $0.convert(CGPoint.zero, to: nil).x < $1.convert(CGPoint.zero, to: nil).x }.map(\.text)
    }

    private func resumeButton(at point: CGPoint) -> ResumeButton? {
        window.contentView?.superview?.hitTest(NSPoint(x: point.x, y: 800 - point.y)) as? ResumeButton
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(20))
    }

    /// Desk coordinates grow downwards, window coordinates upwards.
    private func mouseEvent(
        _ type: NSEvent.EventType,
        _ point: CGPoint,
        clicks: Int = 1,
        modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: NSPoint(x: point.x, y: 800 - point.y), modifierFlags: modifiers, timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1
        )!
    }

    private func send(_ type: NSEvent.EventType, _ point: CGPoint, clicks: Int = 1, modifiers: NSEvent.ModifierFlags = []) {
        NSApplication.shared.sendEvent(mouseEvent(type, point, clicks: clicks, modifiers: modifiers))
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
