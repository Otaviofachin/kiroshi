#if canImport(CoreGraphics)
import CoreGraphics
#endif
import XCTest
@testable import KiroshiCore

final class LayoutHistoryTests: XCTestCase {
    private var history = LayoutHistory()

    func testUndoRestoresPositionSizeGroupAndName() throws {
        history.record(sampleDesk)
        var desk = sampleDesk.resizing(a1, edges: .right, by: CGSize(width: 200, height: 0))
        desk[a2].title = "Outro"
        desk.groups[0].name = "Outra"
        desk.removeFromGroup(a3)
        desk.toggleExpansion(a2)
        let undone = try XCTUnwrap(history.undo(desk))
        XCTAssertEqual(undone.panes, sampleDesk.panes)
        XCTAssertEqual(undone.groups, sampleDesk.groups)
        XCTAssertNil(history.undo(undone))
    }

    func testUndoRevivesAGroupThatDisappeared() throws {
        history.record(sampleDesk)
        var desk = sampleDesk
        desk.ungroup(groupA)
        XCTAssertEqual(try XCTUnwrap(history.undo(desk)).groups, sampleDesk.groups)
    }

    func testUndoDoesNotBringBackAClosedPane() throws {
        history.record(sampleDesk)
        var desk = sampleDesk
        desk.closePane(b1)
        desk.ungroup(groupA)
        let undone = try XCTUnwrap(history.undo(desk))
        XCTAssertEqual(undone.panes.map(\.id), [a1, a2, a3])
        XCTAssertEqual(undone.groups.map(\.id), [groupA])
        XCTAssertEqual(undone.closedPanes.map(\.id), [b1])
    }

    func testUndoKeepsPanesOpenedAfterwards() throws {
        history.record(sampleDesk)
        var desk = sampleDesk
        let loose = Pane(title: "Novo", folder: "/", frame: CGRect(x: 0, y: 3000, width: 460, height: 360))
        desk.panes.append(loose)
        let group = desk.createGroup(with: [loose.id], name: "Depois")
        desk.ungroup(groupB)
        let undone = try XCTUnwrap(history.undo(desk))
        XCTAssertEqual(undone[loose.id], desk[loose.id])
        XCTAssertEqual(undone.groups.map(\.id), [groupA, groupB, group])
    }

    func testUndoKeepsCurrentFolders() throws {
        history.record(sampleDesk)
        var desk = sampleDesk
        desk.ungroup(groupA)
        desk.changeFolder(of: a1, to: "/u/p/outra")
        desk.camera.zoom = 2
        desk.theme = .light
        let undone = try XCTUnwrap(history.undo(desk))
        XCTAssertEqual(undone[a1].folder, "/u/p/outra")
        XCTAssertEqual(undone.camera.zoom, 2)
        XCTAssertEqual(undone.theme, .light)
    }

    func testStepsThatChangeNothingAreSkipped() throws {
        history.record(sampleDesk)
        var desk = sampleDesk
        desk[a1].title = "Primeiro"
        history.record(desk)
        history.record(desk)
        XCTAssertEqual(try XCTUnwrap(history.undo(desk))[a1].title, "Claude")
    }

    func testOnlyTheLatestStepsAreRemembered() {
        history = LayoutHistory(limit: 2)
        var desk = sampleDesk
        for name in ["1", "2", "3"] {
            history.record(desk)
            desk[a1].title = name
        }
        var titles: [String] = []
        while let undone = history.undo(desk) {
            desk = undone
            titles.append(desk[a1].title)
        }
        XCTAssertEqual(titles, ["2", "1"])
    }
}
