#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class GroupingTests: XCTestCase {
    private let size = CGSize(width: 640, height: 430)

    // MARK: Creating

    func testGroupingScatteredPanesBringsThemTogether() throws {
        var desk = looseDesk(at: [CGPoint(x: 0, y: 0), CGPoint(x: 700, y: 0), CGPoint(x: 3000, y: 2000)])
        let (first, stranger, last) = (desk.panes[0].id, desk.panes[1].id, desk.panes[2].id)
        let group = desk.createGroup(with: [first, last], name: "Feature")
        XCTAssertEqual(desk.panes(in: group).map(\.id), [first, last])
        XCTAssertEqual(desk.groups, [PaneGroup(id: group, name: "Feature")])
        XCTAssertEqual(desk[first].frame.origin, .zero)
        let outline = try XCTUnwrap(desk.outline(of: group))
        XCTAssertLessThan(outline.height, 1000)
        XCTAssertFalse(outline.intersects(desk[stranger].frame))
        XCTAssertEqual(desk.overlaps, [])
    }

    func testNeighborsStayWhereTheyAreWhenGrouped() {
        var desk = looseDesk(at: [CGPoint(x: 0, y: 0), CGPoint(x: 700, y: 0)])
        let frames = desk.panes.map(\.frame)
        _ = desk.createGroup(with: desk.panes.map(\.id), name: "Feature")
        XCTAssertEqual(desk.panes.map(\.frame), frames)
    }

    func testAnyPairOfACrowdedDeskCanBeGrouped() throws {
        let origins = (0..<9).map { CGPoint(x: CGFloat($0 % 3) * 700, y: CGFloat($0 / 3) * 490) }
        for first in 0..<9 {
            for second in 0..<9 where second != first {
                var desk = looseDesk(at: origins)
                let ids = [desk.panes[first].id, desk.panes[second].id]
                let group = desk.createGroup(with: ids, name: "Feature")
                let outline = try XCTUnwrap(desk.outline(of: group))
                XCTAssertEqual(desk.overlaps, [], "\(first) com \(second)")
                XCTAssertEqual(desk.panes(in: nil).filter { $0.frame.intersects(outline) }.map(\.title), [], "\(first) com \(second)")
                XCTAssertTrue(outline.width <= 1380 && outline.height <= 960, "\(first) com \(second): \(outline)")
            }
        }
    }

    func testGroupingMovesPanesOutOfTheirOldGroups() {
        var desk = sampleDesk
        let group = desk.createGroup(with: [a1, b1], name: "Nova")
        XCTAssertEqual(desk.groups.map(\.id), [groupA, group])
        XCTAssertEqual(desk.panes(in: groupA).map(\.id), [a2, a3])
        XCTAssertEqual(desk.overlaps, [])
    }

    // MARK: Moving, leaving and ending

    func testGroupWithoutPanesDisappears() {
        var removed = sampleDesk, moved = sampleDesk, closed = sampleDesk
        removed.removeFromGroup(b1)
        moved.movePane(b1, to: groupA)
        closed.closePane(b1)
        for desk in [removed, moved, closed] { XCTAssertEqual(desk.groups.map(\.id), [groupA]) }
        XCTAssertEqual(moved.panes(in: groupA).map(\.id), [a1, a2, a3, b1])
        XCTAssertEqual(moved.overlaps, [])
        XCTAssertEqual(removed[b1].frame, sampleDesk[b1].frame)
    }

    func testMovingToAGroupThatDoesNotExistChangesNothing() {
        var desk = sampleDesk
        desk.movePane(b1, to: UUID())
        XCTAssertEqual(desk, sampleDesk)
    }

    func testRemovedPaneLandsOutsideEveryGroup() throws {
        for id in [a1, a2, a3] {
            var desk = sampleDesk
            desk.removeFromGroup(id)
            XCTAssertNil(desk[id].groupID)
            XCTAssertEqual(desk.overlaps, [])
            for group in [groupA, groupB] {
                XCTAssertFalse(try XCTUnwrap(desk.outline(of: group)).intersects(desk[id].frame))
            }
        }
    }

    func testUngroupingLeavesEveryPaneInPlace() {
        var desk = sampleDesk
        desk.ungroup(groupA)
        XCTAssertEqual(desk.groups.map(\.id), [groupB])
        XCTAssertEqual(desk.panes(in: nil).map(\.id), [a1, a2, a3])
        XCTAssertEqual(desk.panes.map(\.frame), sampleDesk.panes.map(\.frame))
    }

    func testDuplicateStartsWithoutResumeOrExpansion() throws {
        var desk = sampleDesk
        desk[a2].resume = .command("npm run dev")
        desk[a2].program = ResumableProgram(arguments: ["codex"], folder: nil)
        desk.toggleExpansion(a2)
        let copy = desk[try XCTUnwrap(desk.duplicatePane(a2))]
        XCTAssertEqual([copy.title, copy.folder], ["Front", "/u/p/loja-web"])
        XCTAssertEqual(copy.groupID, groupA)
        XCTAssertEqual(copy.frame.size, sampleDesk[a2].frame.size)
        XCTAssertNil(copy.resume)
        XCTAssertNil(copy.program)
        XCTAssertNil(copy.expansion)
        XCTAssertEqual(desk.overlaps, [])
        XCTAssertNil(desk.duplicatePane(UUID()))
    }

    // MARK: Dropping

    func testDroppingNearAGroupJoinsIt() {
        for (distance, change) in [(10, GroupChange.joined(groupB)), (30, nil)] as [(CGFloat, GroupChange?)] {
            var desk = sampleDesk
            let edge = sampleDesk[b1].frame.maxX
            let loose = Pane(title: "Solto", folder: "/", frame: CGRect(x: edge + distance, y: 0, width: 300, height: 200))
            desk.panes.append(loose)
            XCTAssertEqual(desk.dropPane(loose.id), change)
            XCTAssertEqual(desk[loose.id].groupID, change == nil ? nil : groupB)
        }
    }

    func testDraggingFarFromTheGroupLeavesIt() {
        for (distance, change) in [(30, nil), (50, GroupChange.left(groupA))] as [(CGFloat, GroupChange?)] {
            var desk = sampleDesk
            desk[a3].frame.origin.y = sampleDesk[a1].frame.maxY + distance
            XCTAssertEqual(desk.dropPane(a3), change)
            XCTAssertEqual(desk[a3].groupID, change == nil ? groupA : nil)
        }
    }

    func testDraggingFromOneGroupToAnotherJoinsTheSecond() {
        var desk = sampleDesk
        desk[a3].frame.origin = CGPoint(x: 1000, y: 370)
        XCTAssertEqual(desk.dropPane(a3), .joined(groupB))
        XCTAssertEqual(desk.panes(in: groupB).map(\.id), [a3, b1])
    }

    func testTheOnlyPaneOfAGroupTakesTheGroupAlong() {
        var desk = sampleDesk
        desk[b1].frame.origin = CGPoint(x: 5000, y: 5000)
        XCTAssertNil(desk.dropPane(b1))
        XCTAssertEqual(desk[b1].groupID, groupB)
    }

    // MARK: Making room for what was dropped

    func testAMatePartlyUnderTheDroppedPaneMovesAside() {
        let desk = dropping(a2, at: CGPoint(x: 430, y: 0))
        XCTAssertEqual(desk[a2].frame.origin, CGPoint(x: 430, y: 0), "Fica onde foi solto")
        XCTAssertEqual(desk[a1].frame.origin, CGPoint(x: -50, y: 0))
        XCTAssertEqual(desk[a3], sampleDesk[a3])
    }

    func testAMateFullyUnderTheDroppedPaneTakesItsPlace() {
        let desk = dropping(a2, at: CGPoint(x: 490, y: 200))
        XCTAssertEqual(desk[a3].frame.origin, sampleDesk[a2].frame.origin)
        XCTAssertEqual(desk[a1], sampleDesk[a1])
    }

    /// Nobody drops at the exact pixel, so the place left behind is rarely free to the last point.
    func testTradingPlacesDoesNotNeedAnExactDrop() {
        let size = CGSize(width: 660, height: 442)
        for offset in [CGPoint(x: 20, y: 10), CGPoint(x: -20, y: 10), CGPoint(x: 60, y: -40)] {
            var desk = sampleDesk
            desk.panes.removeAll { $0.id == a3 }
            desk[a1].frame = CGRect(origin: .zero, size: size)
            desk[a2].frame = CGRect(origin: CGPoint(x: 680, y: 0), size: size)
            desk[b1].frame.origin.x = 5000
            let start = desk
            desk[a2].frame.origin = offset
            desk.makeRoomForDropped(a2, since: start)
            XCTAssertEqual(desk[a1].frame.origin, CGPoint(x: max(680, offset.x + 680), y: 0), "\(offset)")
        }
    }

    func testThePlaceLeftInAnotherGroupIsNotOffered() {
        var start = sampleDesk
        start[b1].frame = CGRect(x: 1000, y: 0, width: 380, height: 170)
        start[a2].groupID = groupB
        var desk = start
        desk[a2].frame.origin = CGPoint(x: 490, y: 200)
        desk[a2].groupID = groupA
        desk.makeRoomForDropped(a2, since: start)
        XCTAssertNotEqual(desk[a3].frame.origin, start[a2].frame.origin)
        XCTAssertEqual(desk.overlaps, [])
    }

    func testOtherGroupsMakeRoomWhenThisOneGrows() {
        let desk = dropping(a1, at: CGPoint(x: 100, y: 0))
        XCTAssertEqual([desk[a2].frame.minX, desk[a3].frame.minX], [580, 580])
        XCTAssertEqual(desk[b1].frame.minX, 1040)
    }

    func testDroppingBesideAMateMovesNobody() {
        let desk = dropping(a2, at: CGPoint(x: 465, y: 0))
        XCTAssertEqual([desk[a1], desk[a3]], [sampleDesk[a1], sampleDesk[a3]])
    }

    func testLoosePanesMayStayOnTopOfEachOther() {
        var desk = looseDesk(at: [.zero, CGPoint(x: 1000, y: 0)])
        let start = desk
        desk.panes[1].frame.origin = CGPoint(x: 50, y: 50)
        let dropped = desk
        desk.makeRoomForDropped(desk.panes[1].id, since: start)
        XCTAssertEqual(desk, dropped)
    }

    func testNoDropInsideAGroupLeavesAMateCovered() {
        for id in [a1, a2, a3] {
            for x in stride(from: CGFloat(-300), through: 900, by: 70) {
                for y in stride(from: CGFloat(-300), through: 500, by: 50) {
                    let desk = dropping(id, at: CGPoint(x: x, y: y))
                    let mates = Desk(panes: desk.panes(in: groupA), lastFolder: "/")
                    XCTAssertEqual(mates.overlaps, [], "\(sampleDesk[id].title) em \(x), \(y)")
                    XCTAssertEqual(desk[id].frame.origin, CGPoint(x: x, y: y))
                }
            }
        }
    }

    /// Two mates may be closer than usual, side by side or in a desk from an older version.
    func testMatesAwayFromTheDropKeepTheirPlace() {
        var start = sampleDesk
        start[a3].frame.origin.y = 175
        var desk = start
        desk[a1].frame.origin = CGPoint(x: 100, y: -250)
        desk.makeRoomForDropped(a1, since: start)
        XCTAssertEqual(desk[a2].frame.origin, CGPoint(x: 580, y: 0))
        XCTAssertEqual(desk[a3], start[a3])
    }

    func testAMateThatMovesKeepsTheUsualSpaceFromTheOthers() {
        var start = sampleDesk
        start[a3].frame.origin = CGPoint(x: 965, y: 0)
        start[b1].frame.origin.x = 5000
        var desk = start
        desk[a1].frame.origin.x = 85
        desk.makeRoomForDropped(a1, since: start)
        XCTAssertEqual([desk[a2].frame.minX, desk[a3].frame.minX], [565, 965])
        desk = start
        desk[a1].frame.origin.x = 100
        desk.makeRoomForDropped(a1, since: start)
        XCTAssertEqual([desk[a2].frame.minX, desk[a3].frame.minX], [580, 980])
    }

    func testAMateIsNeverPushedOverAnotherGroup() {
        var start = sampleDesk
        start[a1].frame = CGRect(x: 0, y: 0, width: 460, height: 590)
        start[a2].frame = CGRect(x: 0, y: 610, width: 810, height: 150)
        start[a3].frame = CGRect(x: 480, y: 0, width: 620, height: 580)
        start[b1].frame = CGRect(x: 0, y: 870, width: 850, height: 320)
        var desk = start
        desk[a3].frame.origin = CGPoint(x: -320, y: 310)
        desk.makeRoomForDropped(a3, since: start)
        XCTAssertEqual(desk.overlaps, [])
        XCTAssertEqual(desk[a3].frame.origin, CGPoint(x: -320, y: 310))
    }

    private func dropping(_ id: UUID, at point: CGPoint) -> Desk {
        var desk = sampleDesk
        desk[id].frame.origin = point
        desk.makeRoomForDropped(id, since: sampleDesk)
        return desk
    }

    // MARK: Everyone else

    func testNewLoosePaneStaysOutOfTheEmptySpaceOfAGroup() throws {
        var desk = sampleDesk
        desk[a3].frame.origin.y = 2000
        let clicked = desk.frameForNewPane(size: size, in: nil, near: CGPoint(x: 100, y: 900))
        XCTAssertFalse(try XCTUnwrap(desk.outline(of: groupA)).intersects(clicked))
    }

    private func looseDesk(at origins: [CGPoint]) -> Desk {
        let panes = origins.enumerated().map { Pane(title: "T\($0)", folder: "/", frame: CGRect(origin: $1, size: size)) }
        return Desk(panes: panes, lastFolder: "/")
    }
}
