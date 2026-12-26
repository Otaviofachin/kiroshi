#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class DeskTests: XCTestCase {
    func testUsingAPaneRemembersItsFolder() {
        var desk = sampleDesk
        desk.markUsed(b1)
        XCTAssertEqual(desk.lastFolder, "/u/p/painel")
        XCTAssertGreaterThan(desk[b1].lastUsed, desk[a1].lastUsed)
    }

    func testBoundsCoverEveryRequestedPane() {
        XCTAssertEqual(sampleDesk.bounds(of: [a1, a3]), CGRect(x: 0, y: 0, width: 860, height: 360))
        XCTAssertNil(sampleDesk.bounds(of: []))
    }

    func testDeskSurvivesBeingSavedAndRead() throws {
        var desk = sampleDesk
        desk[a1].resume = .conversation(id: nil)
        desk[a2].resume = .command("npm run dev")
        XCTAssertEqual(try JSONDecoder().decode(Desk.self, from: JSONEncoder().encode(desk)), desk)
    }
}
