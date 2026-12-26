#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import XCTest
@testable import KiroshiCore

final class PaneLifecycleTests: XCTestCase {
    func testClosedPaneCanBeReopenedWhereItWas() {
        var desk = sampleDesk
        let before = desk[a2]
        desk.closePane(a2)
        XCTAssertNil(desk.pane(a2))
        XCTAssertEqual(desk.reopenLastClosed(), a2)
        XCTAssertEqual(desk[a2].frame, before.frame)
        XCTAssertEqual(desk[a2].groupID, before.groupID)
        XCTAssertTrue(desk.closedPanes.isEmpty)
    }

    func testReopeningFindsRoomWhenThePlaceWasTaken() {
        var desk = sampleDesk
        let place = desk[a2].frame
        desk.closePane(a2)
        desk.panes.append(Pane(title: "Outro", folder: "/", frame: place))
        desk.reopenLastClosed()
        XCTAssertTrue(desk.panes.allSatisfy { $0.id == a2 || !$0.frame.intersects(desk[a2].frame) })
    }

    func testReopeningAfterTheGroupIsGoneLeavesThePaneLoose() {
        var desk = sampleDesk
        desk.closePane(b1)
        desk.groups.removeAll { $0.id == groupB }
        desk.reopenLastClosed()
        XCTAssertNil(desk[b1].groupID)
    }

    func testOnlyTheLastTenClosedPanesAreKept() {
        var desk = Desk(lastFolder: "/")
        let ids = (0..<12).map { _ in UUID() }
        for id in ids {
            desk.panes = [Pane(id: id, title: "T", folder: "/", frame: .zero)]
            desk.closePane(id)
        }
        XCTAssertEqual(desk.closedPanes.map(\.id), Array(ids.suffix(10)))
    }

    func testReopeningWithNothingClosedDoesNothing() {
        var desk = sampleDesk
        XCTAssertNil(desk.reopenLastClosed())
        XCTAssertEqual(desk, sampleDesk)
    }

    func testAReopenedPaneIsNotEnlarged() {
        var desk = sampleDesk
        let size = desk[a1].frame.size
        desk.toggleExpansion(a1)
        desk.closePane(a1)
        desk.reopenLastClosed()
        XCTAssertNil(desk[a1].expansion)
        XCTAssertEqual(desk[a1].frame.size, size)
    }

    func testChangingFolderInTheLastUsedPaneMovesTheDeskFolder() {
        var desk = sampleDesk
        desk.markUsed(a1)
        desk.changeFolder(of: a1, to: "/p/nova")
        XCTAssertEqual(desk[a1].folder, "/p/nova")
        XCTAssertEqual(desk.lastFolder, "/p/nova")
        desk.changeFolder(of: a2, to: "/p/outra")
        XCTAssertEqual(desk.lastFolder, "/p/nova")
    }

    func testMovingSnapsAndKeepsTheOthers() {
        let desk = sampleDesk.moving([a1, a2], by: CGSize(width: 13, height: -28))
        XCTAssertEqual(desk[a1].frame.origin, CGPoint(x: sampleDesk[a1].frame.minX + 10, y: sampleDesk[a1].frame.minY - 30))
        XCTAssertEqual(desk[a2].frame.origin.x, sampleDesk[a2].frame.minX + 10)
        XCTAssertEqual(desk[b1], sampleDesk[b1])
    }
}
