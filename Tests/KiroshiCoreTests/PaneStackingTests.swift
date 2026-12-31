#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class PaneStackingTests: XCTestCase {
    private let first = UUID(), second = UUID(), far = UUID()

    /// The second is partly over the first, and the third is away from both.
    private var desk: Desk {
        Desk(panes: [
            Pane(id: first, title: "Um", folder: "/", frame: CGRect(x: 0, y: 0, width: 600, height: 400), lastUsed: 1),
            Pane(id: second, title: "Dois", folder: "/", frame: CGRect(x: 300, y: 200, width: 600, height: 400), lastUsed: 2),
            Pane(id: far, title: "Longe", folder: "/", frame: CGRect(x: 2000, y: 0, width: 600, height: 400), lastUsed: 3),
        ], lastFolder: "/")
    }

    func testWithoutAnOrderTheLastUsedIsInFront() {
        XCTAssertEqual(order(desk), [first, second, far])
    }

    func testBringingToTheFrontLeavesFolderAndUseAlone() {
        var changed = desk
        changed.bringToFront([first])
        XCTAssertEqual(order(changed), [second, far, first])
        XCTAssertEqual(changed[first].lastUsed, 1)
        XCTAssertEqual(changed.useCounter, desk.useCounter)
    }

    func testPanesRaisedTogetherKeepTheirOwnOrder() {
        var changed = desk
        changed.bringToFront([second, first])
        XCTAssertEqual(order(changed), [far, first, second])
    }

    func testRaisingWhatIsAlreadyInFrontChangesNothing() {
        var changed = desk
        changed.bringToFront([far])
        XCTAssertEqual(changed, desk)
    }

    func testAPaneSentToTheBackCanComeToTheFrontAgain() {
        var changed = desk
        changed.sendToBack(far)
        XCTAssertEqual(order(changed), [far, first, second])
        changed.sendToBack(second)
        XCTAssertEqual(order(changed), [second, far, first])
        changed.bringToFront([far])
        XCTAssertEqual(order(changed), [second, first, far])
    }

    func testOnlyPanesOnTopOfEachOtherCoverAndAreCovered() {
        XCTAssertEqual([first, second, far].map(desk.isCovered), [true, false, false])
        XCTAssertEqual([first, second, far].map(desk.isCovering), [false, true, false])
        var changed = desk
        changed.sendToBack(second)
        XCTAssertEqual([first, second, far].map(changed.isCovered), [false, true, false])
        XCTAssertEqual([first, second, far].map(changed.isCovering), [true, false, false])
    }

    func testTheOrderIsSavedAndADeskWithoutItStillOpens() throws {
        var changed = desk
        changed.sendToBack(far)
        let saved = try JSONDecoder().decode(Desk.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(order(saved), [far, first, second])
        let older = try JSONEncoder().encode(desk)
        XCTAssertFalse(try XCTUnwrap(String(data: older, encoding: .utf8)).contains("stackOrder"))
        XCTAssertEqual(order(try JSONDecoder().decode(Desk.self, from: older)), [first, second, far])
    }

    private func order(_ desk: Desk) -> [UUID] {
        desk.panesFromBackToFront.map(\.id)
    }
}
