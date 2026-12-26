#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class CameraTests: XCTestCase {
    private let viewport = CGSize(width: 1440, height: 860)

    func testScreenAndWorldAreOpposites() {
        let camera = Camera(origin: CGPoint(x: 100, y: -40), zoom: 0.5)
        XCTAssertEqual(camera.toWorld(CGPoint(x: 50, y: 20)), CGPoint(x: 200, y: 0))
        XCTAssertEqual(camera.toScreen(CGPoint(x: 200, y: 0)), CGPoint(x: 50, y: 20))
    }

    func testZoomKeepsThePointUnderTheCursor() {
        let camera = Camera(origin: .zero, zoom: 1).zoomed(by: 0.5, around: CGPoint(x: 100, y: 100))
        XCTAssertEqual(camera, Camera(origin: CGPoint(x: -100, y: -100), zoom: 0.5))
    }

    func testZoomStopsAtTheLimits() {
        XCTAssertEqual(Camera(origin: .zero, zoom: 1).zoomed(by: 100, around: .zero).zoom, 1.6)
        XCTAssertEqual(Camera(origin: .zero, zoom: 1).zoomed(by: 0.001, around: .zero).zoom, 0.15)
    }

    func testFittingCentersTheContentBelowTheTitles() {
        let camera = Camera.fitting(CGRect(x: 0, y: 0, width: 1000, height: 800), in: viewport)
        XCTAssertEqual(camera.zoom, 0.9325, accuracy: 0.0001)
        let center = camera.toScreen(CGPoint(x: 500, y: 400))
        XCTAssertEqual(center.x, 720, accuracy: 0.01)
        XCTAssertEqual(center.y, 439, accuracy: 0.01)
    }

    func testFittingNeverZoomsPastActualSize() {
        XCTAssertEqual(Camera.fitting(CGRect(x: 0, y: 0, width: 100, height: 100), in: viewport).zoom, 1)
    }

    func testFittingInAWindowThatIsNotOnScreenYetKeepsAUsableZoom() {
        let camera = Camera.fitting(CGRect(x: 0, y: 0, width: 100, height: 100), in: .zero)
        XCTAssertEqual(camera.zoom, 0.15)
    }

    func testCardsAppearBelowSeventyPercent() {
        XCTAssertTrue(Camera(origin: .zero, zoom: 0.69).showsCards)
        XCTAssertFalse(Camera(origin: .zero, zoom: 0.7).showsCards)
    }

    func testRevealingLeavesAVisibleRectAlone() {
        let camera = Camera(origin: .zero, zoom: 1)
        XCTAssertEqual(camera.revealing(CGRect(x: 100, y: 100, width: 300, height: 300), in: viewport), camera)
    }

    func testRevealingMovesOnlyAsMuchAsNeeded() {
        let rect = CGRect(x: 1190, y: 100, width: 300, height: 300)
        XCTAssertEqual(Camera(origin: .zero, zoom: 1).revealing(rect, in: viewport).origin, CGPoint(x: 80, y: 0))
    }

    func testRevealingSomethingLargerThanTheWindowShowsItsTopLeft() {
        let rect = CGRect(x: 500, y: 400, width: 3000, height: 2000)
        XCTAssertEqual(Camera(origin: .zero, zoom: 1).revealing(rect, in: viewport).origin, CGPoint(x: 470, y: 370))
    }

    func testGoingToAHugePaneKeepsItReadable() {
        let huge = CGRect(x: 500, y: 400, width: 3000, height: 2000)
        let camera = Camera.focusing(on: huge, in: CGSize(width: 900, height: 600))
        XCTAssertFalse(camera.showsCards)
        let corner = camera.toScreen(huge.origin)
        XCTAssertTrue((0...60).contains(corner.x) && (0...60).contains(corner.y), "\(corner)")
    }

    func testGoingToAPaneThatFitsShowsItAtFullSize() {
        let pane = CGRect(x: 500, y: 400, width: 600, height: 400)
        let viewport = CGSize(width: 900, height: 600)
        XCTAssertEqual(Camera.focusing(on: pane, in: viewport), .fitting(pane, in: viewport))
    }

    func testChromeKeepsItsSizeOnScreen() {
        XCTAssertEqual(Camera(zoom: 0.5).chromeScale, 2)
        XCTAssertEqual(Camera(zoom: 1.6).chromeScale, 0.625)
        XCTAssertEqual(Camera(zoom: 0.15).chromeScale, 4)
    }

    func testGlidingStartsAndEndsExactly() {
        let start = Camera(origin: CGPoint(x: 10, y: 20), zoom: 0.4), end = Camera(origin: CGPoint(x: 300, y: -50), zoom: 1)
        XCTAssertEqual(start.gliding(to: end, progress: 0), start)
        XCTAssertEqual(start.gliding(to: end, progress: 1), end)
        let middle = start.gliding(to: end, progress: 0.5)
        XCTAssertEqual(middle.origin, CGPoint(x: 155, y: -15))
        XCTAssertTrue(middle.zoom > 0.4 && middle.zoom < 1)
    }

    func testShowingKeepsTheZoomWhenEverythingFits() {
        let viewport = CGSize(width: 1000, height: 800)
        let near = Camera(zoom: 1).showing(CGRect(x: 1200, y: 100, width: 400, height: 300), in: viewport)
        XCTAssertEqual(near.zoom, 1)
        XCTAssertTrue(CGRect(origin: near.origin, size: viewport).contains(CGRect(x: 1200, y: 100, width: 400, height: 300)))
        let wide = CGRect(x: 0, y: 0, width: 1500, height: 300)
        XCTAssertEqual(Camera(zoom: 1).showing(wide, in: viewport), .fitting(wide, in: viewport))
    }
}
