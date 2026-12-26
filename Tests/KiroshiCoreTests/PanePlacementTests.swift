#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class PanePlacementTests: XCTestCase {
    private let size = CGSize(width: 640, height: 430)

    func testFirstPaneStartsAtOrigin() {
        XCTAssertEqual(Desk(lastFolder: "/").frameForNewPane(size: size, in: nil, near: nil), CGRect(origin: .zero, size: size))
    }

    func testNewPaneInGroupGoesRightBelowIt() {
        XCTAssertEqual(sampleDesk.frameForNewPane(size: size, in: groupA, near: nil).origin, CGPoint(x: 0, y: 380))
    }

    func testNewPaneInACrowdedGroupLooksForTheNextFreeSide() {
        var desk = sampleDesk
        desk.panes.append(Pane(title: "Solto", folder: "/", frame: CGRect(x: 0, y: 460, width: 460, height: 360)))
        desk.panes.append(Pane(title: "Novo", folder: "/", groupID: groupA, frame: desk.frameForNewPane(size: size, in: groupA, near: nil)))
        XCTAssertEqual(desk.overlaps, [])
    }

    func testNewLoosePaneKeepsDistanceFromEveryone() {
        let frame = sampleDesk.frameForNewPane(size: size, in: nil, near: nil)
        XCTAssertEqual(frame.origin, CGPoint(x: 0, y: 470))
    }

    func testNewPaneUsesTheClickedPointWhenFree() {
        let frame = sampleDesk.frameForNewPane(size: size, in: nil, near: CGPoint(x: 1803, y: 28))
        XCTAssertEqual(frame.origin, CGPoint(x: 1800, y: 30))
    }

    func testClickedPointTooCloseToSomeoneIsIgnored() {
        let frame = sampleDesk.frameForNewPane(size: size, in: nil, near: CGPoint(x: 900, y: 300))
        XCTAssertEqual(frame.origin, CGPoint(x: 0, y: 470))
    }

    func testManyLoosePanesFormAGridInsteadOfATower() throws {
        var desk = Desk(lastFolder: "/")
        for _ in 0..<10 {
            desk.panes.append(Pane(title: "T", folder: "/", frame: desk.frameForNewPane(size: size, in: nil, near: nil)))
            XCTAssertEqual(desk.overlaps, [])
        }
        let bounds = try XCTUnwrap(desk.bounds(of: desk.panes.map(\.id)))
        XCTAssertGreaterThan(Camera.fitting(bounds, in: CGSize(width: 1280, height: 776)).zoom, 0.3)
        XCTAssertTrue((1.0...2.6).contains(bounds.width / bounds.height), "\(bounds)")
    }

    func testAGroupGrowsAsAGridToo() throws {
        var desk = Desk(groups: [PaneGroup(id: groupA, name: "A")], lastFolder: "/")
        for _ in 0..<4 {
            desk.panes.append(Pane(title: "T", folder: "/", groupID: groupA, frame: desk.frameForNewPane(size: size, in: groupA, near: nil)))
        }
        XCTAssertEqual(desk.panes.map(\.frame.origin), [
            .zero, CGPoint(x: 660, y: 0), CGPoint(x: 0, y: 450), CGPoint(x: 660, y: 450),
        ])
    }
}
