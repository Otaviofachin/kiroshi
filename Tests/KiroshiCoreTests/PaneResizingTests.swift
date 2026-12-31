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

    // MARK: Lining up

    /// Sizes outside the grid of ten, as they are after opening at 80 columns by 24 lines.
    private var unevenDesk: Desk {
        var desk = sampleDesk
        desk[a1].frame = CGRect(x: 0, y: 0, width: 660, height: 703)
        desk[a2].frame = CGRect(x: 680, y: 2, width: 610, height: 332)
        desk[a3].frame = CGRect(x: 680, y: 353, width: 610, height: 402)
        desk[b1].frame.origin.x = 3000
        return desk
    }

    func testAnEdgeStopsWhereTheNeighborEnds() {
        for movement in [-58, -52, -46] as [CGFloat] {
            let desk = unevenDesk.resizing(a3, edges: .bottom, by: CGSize(width: 0, height: movement))
            XCTAssertEqual(desk[a3].frame.maxY, unevenDesk[a1].frame.maxY, "\(movement)")
        }
    }

    func testAnEdgeStopsAtTheUsualGapFromTheNeighbor() {
        let desk = unevenDesk.resizing(a2, edges: .bottom, by: CGSize(width: 0, height: -6))
        XCTAssertEqual(desk[a2].frame.maxY, unevenDesk[a3].frame.minY - 20)
        XCTAssertEqual(desk[a3], unevenDesk[a3])
    }

    func testAwayFromNeighborsAnEdgeFollowsTheGrid() {
        for (movement, end) in [(-41, 710), (-30, 730), (47, 800)] as [(CGFloat, CGFloat)] {
            let desk = unevenDesk.resizing(a3, edges: .bottom, by: CGSize(width: 0, height: movement))
            XCTAssertEqual(desk[a3].frame.maxY, end, "\(movement)")
        }
    }

    func testEverySideLinesUp() {
        let pane = Pane(title: "Solto", folder: "/", frame: CGRect(x: 50, y: 50, width: 250, height: 250))
        let sides: [(ResizeEdges, CGRect, CGSize, CGRect)] = [
            (.right, CGRect(x: 3, y: 500, width: 330, height: 200), CGSize(width: 29, height: 0), CGRect(x: 50, y: 50, width: 283, height: 250)),
            (.left, CGRect(x: 3, y: 500, width: 330, height: 200), CGSize(width: -49, height: 0), CGRect(x: 3, y: 50, width: 297, height: 250)),
            (.bottom, CGRect(x: 500, y: 3, width: 200, height: 330), CGSize(width: 0, height: 29), CGRect(x: 50, y: 50, width: 250, height: 283)),
            (.top, CGRect(x: 500, y: 3, width: 200, height: 330), CGSize(width: 0, height: -49), CGRect(x: 50, y: 3, width: 250, height: 297)),
        ]
        for (edges, neighbor, movement, expected) in sides {
            let desk = Desk(panes: [pane, Pane(title: "Vizinho", folder: "/", frame: neighbor)], lastFolder: "/")
            XCTAssertEqual(desk.resizing(pane.id, edges: edges, by: movement)[pane.id].frame, expected, "\(edges.rawValue)")
        }
    }

    func testAShakyHandDoesNotResize() {
        XCTAssertEqual(unevenDesk.resizing(a3, edges: [.right, .bottom], by: CGSize(width: 4, height: -4)), unevenDesk)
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
