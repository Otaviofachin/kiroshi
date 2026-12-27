import XCTest
@testable import KiroshiCore

final class AttentionTests: XCTestCase {
    func testQueueGoesAroundInSidebarOrder() {
        let first = PaneGroup(name: "A"), second = PaneGroup(name: "B")
        var desk = Desk(groups: [first, second], lastFolder: "/p")
        desk.panes = [nil, second.id, first.id, first.id].map { Pane(title: "T", folder: "/p", groupID: $0, frame: .zero) }
        let (loose, inSecond, a, b) = (desk.panes[0].id, desk.panes[1].id, desk.panes[2].id, desk.panes[3].id)
        let statuses: [UUID: PaneStatus] = [loose: .waiting, inSecond: .failed, a: .permission, b: .working]

        XCTAssertEqual(nextWaiting(in: desk, statuses: statuses, after: nil), a)
        XCTAssertEqual(nextWaiting(in: desk, statuses: statuses, after: a), inSecond)
        XCTAssertEqual(nextWaiting(in: desk, statuses: statuses, after: b), inSecond)
        XCTAssertEqual(nextWaiting(in: desk, statuses: statuses, after: inSecond), loose)
        XCTAssertEqual(nextWaiting(in: desk, statuses: statuses, after: loose), a)
        XCTAssertEqual(nextWaiting(in: desk, statuses: [a: .permission], after: a), a)
        XCTAssertNil(nextWaiting(in: desk, statuses: [b: .working], after: a))
        XCTAssertEqual(waitingCount(statuses), 3)
    }

    private func notice(_ title: String, in group: String? = nil, from old: PaneStatus, to new: PaneStatus, isAppActive: Bool = false) -> String? {
        notificationText(paneTitle: title, groupName: group, from: old, to: new, isAppActive: isAppActive)
    }

    func testNotificationText() {
        let group = "Exportar pedidos em CSV"
        XCTAssertEqual(notice("Claude", in: group, from: .working, to: .permission), "Claude pede permissão · Exportar pedidos em CSV")
        XCTAssertEqual(notice("Claude", in: group, from: .working, to: .waiting), "Claude está esperando você · Exportar pedidos em CSV")
        XCTAssertEqual(notice("Back", from: .running, to: .failed), "Back falhou")
    }

    func testOnlyWhoNeedsYouNotifies() {
        for status in [PaneStatus.idle, .running, .working, .paused] {
            XCTAssertNil(notice("Claude", from: .waiting, to: status), status.label)
        }
    }

    func testNoNotificationWithTheAppInFront() {
        XCTAssertNil(notice("Claude", from: .working, to: .permission, isAppActive: true))
    }

    func testNoSecondNotificationWhileAlreadyWaiting() {
        XCTAssertNil(notice("Claude", from: .waiting, to: .permission))
    }
}
