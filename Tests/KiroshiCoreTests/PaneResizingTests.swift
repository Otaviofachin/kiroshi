#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class PaneResizingTests: XCTestCase {
    func testNeighborsMakeRoom() {
        let desk = sampleDesk.resizing(a1, edges: [.right, .bottom], by: CGSize(width: 170, height: 100))
        XCTAssertEqual(desk[a1].frame, CGRect(x: 0, y: 0, width: 630, height: 460))
        XCTAssertEqual(desk[a2].frame.minX, 650)
        XCTAssertEqual(desk[a3].frame.minX, 650)
        XCTAssertEqual(desk[b1].frame.minX, 1110)
    }

    func testDraggingSnapsToTens() {
        let desk = sampleDesk.resizing(b1, edges: .right, by: CGSize(width: 14, height: 0))
        XCTAssertEqual(desk[b1].frame.width, 470)
    }

    func testMovingBackToTheStartRestoresEverything() {
        XCTAssertEqual(sampleDesk.resizing(a1, edges: [.right, .bottom], by: .zero), sampleDesk)
    }

    func testPullingTheLeftEdgeKeepsTheRightEdge() {
        let desk = sampleDesk.resizing(b1, edges: .left, by: CGSize(width: -60, height: 0))
        XCTAssertEqual(desk[b1].frame, CGRect(x: 940, y: 0, width: 520, height: 360))
    }

    func testPullingTheLeftEdgePushesNeighborsLeft() {
        let desk = sampleDesk.resizing(b1, edges: .left, by: CGSize(width: -100, height: 0))
        XCTAssertEqual(desk[a2].frame.maxX, 820)
        XCTAssertEqual(desk[a1].frame.minX, -40)
        XCTAssertEqual(desk.overlaps, [])
    }

    func testPullingTheTopEdgeKeepsTheBottomEdge() {
        let desk = sampleDesk.resizing(b1, edges: .top, by: CGSize(width: 0, height: -40))
        XCTAssertEqual(desk[b1].frame, CGRect(x: 1000, y: -40, width: 460, height: 400))
    }

    func testSizeNeverGoesBelowTheMinimum() {
        let desk = sampleDesk.resizing(a1, edges: [.right, .bottom], by: CGSize(width: -900, height: -900))
        XCTAssertEqual(desk[a1].frame, CGRect(x: 0, y: 0, width: 240, height: 150))
    }

    func testExpandingGrowsInPlace() {
        var desk = sampleDesk
        desk.toggleExpansion(a2)
        XCTAssertEqual(desk[a2].frame, CGRect(x: 480, y: 0, width: 640, height: 420))
        XCTAssertEqual(desk[a3].frame.origin, CGPoint(x: 480, y: 440))
        XCTAssertEqual(desk[b1].frame.minX, 1200)
        XCTAssertEqual(desk[a2].groupID, groupA)
    }

    func testDefaultSizeGrowsByOnePointSix() {
        var desk = sampleDesk
        desk[b1].frame.size = CGSize(width: 640, height: 430)
        desk.toggleExpansion(b1)
        XCTAssertEqual(desk[b1].frame.size, CGSize(width: 1020, height: 690))
    }

    func testExpandingTwiceRestoresEverything() {
        for pane in sampleDesk.panes {
            var desk = sampleDesk
            desk.toggleExpansion(pane.id)
            XCTAssertNotEqual(desk, sampleDesk)
            XCTAssertEqual(desk.overlaps, [], pane.title)
            desk.toggleExpansion(pane.id)
            XCTAssertEqual(desk, sampleDesk, pane.title)
        }
    }

    func testManualResizeForgetsTheExpansion() {
        var desk = sampleDesk
        desk.toggleExpansion(a2)
        XCTAssertNil(desk.resizing(a2, edges: .right, by: CGSize(width: 50, height: 0))[a2].expansion)
    }

    func testNeighborMovedMeanwhileStaysWhereItWasPut() {
        var desk = sampleDesk
        desk.toggleExpansion(a2)
        desk[a3].frame.origin = CGPoint(x: 2000, y: 2000)
        desk.toggleExpansion(a2)
        XCTAssertEqual(desk[a3].frame.origin, CGPoint(x: 2000, y: 2000))
        XCTAssertEqual(desk[a2].frame, sampleDesk[a2].frame)
        XCTAssertEqual(desk[b1].frame, sampleDesk[b1].frame)
    }

    func testShrinkingNeverCreatesOverlap() {
        var desk = sampleDesk
        desk.toggleExpansion(a2)
        desk.panes.append(Pane(title: "Novo", folder: "/", frame: CGRect(x: 1130, y: 0, width: 60, height: 100)))
        desk.toggleExpansion(a2)
        XCTAssertEqual(desk[a2].frame, sampleDesk[a2].frame)
        XCTAssertEqual(desk.overlaps, [])
    }

    func testNoResizeCoversANeighbor() {
        let handles: [(ResizeEdges, CGFloat, CGFloat)] = [
            (.right, 1, 0), (.left, -1, 0), (.top, 0, -1), (.bottom, 0, 1),
            ([.right, .bottom], 1, 1), ([.left, .top], -1, -1), ([.right, .top], 1, -1), ([.left, .bottom], -1, 1),
        ]
        var desk = sampleDesk
        desk.panes.append(Pane(title: "Solto", folder: "/", frame: CGRect(x: 0, y: 500, width: 460, height: 300)))
        for pane in desk.panes {
            for (edges, x, y) in handles {
                for distance in stride(from: CGFloat(50), through: 1000, by: 95) {
                    let resized = desk.resizing(pane.id, edges: edges, by: CGSize(width: x * distance, height: y * distance))
                    XCTAssertEqual(resized.overlaps, [], "\(pane.title) \(edges.rawValue) \(distance)")
                }
            }
        }
    }
}
