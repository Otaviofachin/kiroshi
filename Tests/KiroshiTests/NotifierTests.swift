import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class NotifierTests: XCTestCase {
    private enum Action: Equatable {
        case post(UUID, String), withdraw(UUID)
    }

    private var controller: DeskController!
    private var surface: FakeSurface!
    private var actions: [Action] = []
    private var id: UUID { controller.desk.panes[0].id }

    override func setUp() async throws {
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: true)
        surface = FakeSurface()
        controller = DeskController(desk: Desk(lastFolder: "/p"), launch: { _ in launch }) { [surface] in surface! }
        controller.openPane()
        connectNotifier(to: controller, post: { self.actions.append(.post($0, $1)) }, withdraw: { self.actions.append(.withdraw($0)) })
    }

    func testCallsFromTheBackgroundAndTakesItBackWhenOpened() {
        controller.createGroup(with: [id], name: "Exportar")
        controller.isAppActive = false
        surface.onEvent?(.agent(.working))
        surface.onEvent?(.agent(.done))
        XCTAssertEqual(actions, [.post(id, "Terminal está esperando você · Exportar")])
        controller.isAppActive = true
        XCTAssertEqual(actions.last, .withdraw(id))
        XCTAssertEqual(actions.count, 2)
    }

    func testAnsweredElsewhereTakesItBack() {
        controller.isAppActive = false
        surface.onEvent?(.agent(.permission))
        surface.onEvent?(.agent(.working))
        XCTAssertEqual(actions, [.post(id, "Terminal pede permissão"), .withdraw(id)])
    }

    /// It still needs an answer, but the user is already looking at it.
    func testOpeningAPermissionTakesItsNoticeAway() {
        controller.isAppActive = false
        surface.onEvent?(.agent(.permission))
        controller.isAppActive = true
        XCTAssertEqual(controller.statuses[id], .permission)
        XCTAssertEqual(actions, [.post(id, "Terminal pede permissão"), .withdraw(id)])
    }

    func testSilentWithTheAppInFront() {
        controller.clearFocus()
        surface.onEvent?(.agent(.done))
        XCTAssertEqual(controller.statuses[id], .waiting)
        XCTAssertEqual(actions, [])
    }

    func testAClosedTerminalTakesItsNoticeAway() {
        controller.isAppActive = false
        surface.onEvent?(.agent(.done))
        let closed = id
        controller.closePane(closed)
        XCTAssertEqual(actions.last, .withdraw(closed))
    }

    func testQuittingTakesEveryNoticeAway() async {
        controller.isAppActive = false
        surface.onEvent?(.agent(.done))
        await controller.endAll()
        XCTAssertEqual(actions.last, .withdraw(id))
    }
}
