import KiroshiCore
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class GroupCommandTests: XCTestCase {
    private var controller: DeskController!
    private var ids: [UUID] = []

    override func setUp() async throws {
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: [:], hasIntegration: true)
        controller = DeskController(desk: Desk(lastFolder: "/p"), launch: { _ in launch }, makeSurface: { FakeSurface() })
        for _ in 0..<3 { controller.openPane() }
        ids = controller.desk.panes.map(\.id)
    }

    func testANewTerminalJoinsTheGroupInUse() {
        controller.createGroup(with: [ids[0]], name: "Feature")
        let group = controller.desk.groups[0].id
        controller.activate(ids[0])
        XCTAssertEqual(controller.currentGroupID, group)
        controller.openPane(in: controller.currentGroupID)
        XCTAssertEqual(controller.desk.panes(in: group).count, 2)
        controller.clearFocus()
        XCTAssertNil(controller.currentGroupID)
    }

    func testCreatingAGroupClearsTheSelectionAndShowsTheGroup() throws {
        controller.toggleSelection(ids[0])
        controller.toggleSelection(ids[2])
        controller.toggleSelection(ids[1])
        controller.toggleSelection(ids[1])
        XCTAssertEqual(controller.selection, [ids[0], ids[2]])
        controller.createGroup(with: Array(controller.selection), name: "  Feature ")
        XCTAssertEqual(controller.selection, [])
        XCTAssertEqual(controller.desk.groups.map(\.name), ["Feature"])
        let outline = try XCTUnwrap(controller.desk.outline(of: controller.desk.groups[0].id))
        let camera = controller.desk.camera
        let visible = CGRect(origin: camera.origin, size: CGSize(
            width: controller.viewport.width / camera.zoom, height: controller.viewport.height / camera.zoom
        ))
        XCTAssertTrue(visible.contains(outline))
    }

    func testEachCommandIsOneStepToUndo() {
        let original = controller.desk
        controller.createGroup(with: [ids[0], ids[1]], name: "A")
        let group = controller.desk.groups[0].id
        controller.renameGroup(group, to: "B")
        controller.renamePane(ids[0], to: "Front")
        controller.removeFromGroup(ids[1])
        controller.movePane(ids[2], to: group)
        controller.ungroup(group)
        XCTAssertEqual(controller.desk.groups, [])
        for _ in 0..<6 { controller.undo() }
        XCTAssertEqual(controller.desk.panes.map(\.frame), original.panes.map(\.frame))
        XCTAssertEqual(controller.desk.panes.map(\.title), original.panes.map(\.title))
        XCTAssertEqual(controller.desk.groups, [])
        XCTAssertFalse(controller.canUndo)
    }

    func testAWholeDragIsOneStepToUndo() {
        let start = controller.desk
        controller.beginGesture()
        for step in 1...5 { controller.move([ids[0]], by: CGSize(width: -100 * step, height: 0)) }
        controller.endGesture()
        controller.beginGesture()
        controller.resize(ids[0], edges: .left, by: CGSize(width: -50, height: 0))
        controller.endGesture()
        controller.undo()
        XCTAssertEqual(controller.desk.pane(ids[0])?.frame.origin.x, -500)
        controller.undo()
        XCTAssertEqual(controller.desk.panes.map(\.frame), start.panes.map(\.frame))
    }

    func testAClickThatMovesNothingIsNotAStep() {
        controller.beginGesture()
        controller.endGesture()
        XCTAssertFalse(controller.canUndo)
        XCTAssertNil(controller.notice)
    }

    func testDroppingOnAGroupSaysWhereItWent() throws {
        controller.createGroup(with: [ids[0]], name: "Feature")
        let start = controller.desk
        let target = try XCTUnwrap(start.pane(ids[0])?.frame), moved = try XCTUnwrap(start.pane(ids[1])?.frame)
        let delta = CGSize(width: target.maxX + 10 - moved.minX, height: target.minY - moved.minY)
        controller.beginGesture()
        controller.move([ids[1]], by: delta)
        XCTAssertEqual(controller.visibleMembers(of: start.groups[0].id).map(\.id), [ids[0], ids[1]])
        controller.endGesture()
        XCTAssertEqual(controller.notice?.text, "Entrou em Feature")

        controller.beginGesture()
        controller.move([ids[1]], by: CGSize(width: 900, height: 0))
        XCTAssertEqual(controller.visibleMembers(of: start.groups[0].id).map(\.id), [ids[0]])
        controller.endGesture()
        XCTAssertEqual(controller.notice?.text, "Saiu do grupo")
        XCTAssertNil(controller.desk.pane(ids[1])?.groupID)
    }

    func testMovingAWholeGroupNeverChangesIt() {
        controller.createGroup(with: [ids[0], ids[1]], name: "Feature")
        let group = controller.desk.groups[0].id
        controller.beginGesture()
        controller.move([ids[0], ids[1]], by: CGSize(width: 5000, height: 0))
        controller.endGesture()
        XCTAssertEqual(controller.desk.panes(in: group).map(\.id), [ids[0], ids[1]])
        XCTAssertNil(controller.notice)
    }

    func testDroppingOnAMateIsOneStepToUndo() throws {
        controller.createGroup(with: [ids[0], ids[1]], name: "Feature")
        let start = controller.desk, glides = controller.glideCount
        let mate = try XCTUnwrap(start.pane(ids[0])?.frame), moved = try XCTUnwrap(start.pane(ids[1])?.frame)
        controller.beginGesture()
        controller.move([ids[1]], by: CGSize(width: mate.minX + 100 - moved.minX, height: mate.minY + 50 - moved.minY))
        XCTAssertEqual(controller.desk.pane(ids[0])?.frame, mate, "Só abre espaço quando solta")
        controller.endGesture()
        let frames = [ids[0], ids[1]].compactMap { controller.desk.pane($0)?.frame }
        XCTAssertTrue(frames[0].intersection(frames[1]).isEmpty, "\(frames)")
        XCTAssertGreaterThan(controller.glideCount, glides)
        controller.undo()
        XCTAssertEqual(controller.desk.panes.map(\.frame), start.panes.map(\.frame))
    }

    func testAGroupIsRaisedAsAWhole() {
        controller.createGroup(with: [ids[0], ids[1]], name: "Feature")
        controller.activate(ids[2])
        controller.beginGesture()
        controller.move([ids[0], ids[1]], by: CGSize(width: 50, height: 0))
        controller.endGesture()
        XCTAssertEqual(controller.desk.panesFromBackToFront.map(\.id), [ids[2], ids[0], ids[1]])
    }

    // MARK: Closing

    func testClosingTheTerminalInUseGoesToTheLastUsedOfItsGroup() throws {
        controller.openPane()
        let fourth = try XCTUnwrap(controller.desk.panes.last?.id)
        controller.createGroup(with: [ids[0], ids[1], ids[2]], name: "Feature")
        for id in [ids[1], ids[0], fourth, ids[2]] { controller.activate(id) }
        controller.pan(by: CGSize(width: 20_000, height: 0))
        controller.closePane(ids[2])
        XCTAssertEqual(controller.focusedPaneID, ids[0])
        let camera = controller.desk.camera, next = try XCTUnwrap(controller.desk.pane(ids[0])?.frame)
        let visible = CGRect(origin: camera.origin, size: CGSize(
            width: controller.viewport.width / camera.zoom, height: controller.viewport.height / camera.zoom
        ))
        XCTAssertTrue(visible.contains(next))
        controller.closePane(ids[0])
        controller.closePane(ids[1])
        XCTAssertNil(controller.focusedPaneID, "Não pula para outro grupo")
    }

    func testClosingAnotherTerminalKeepsFocusAndCamera() {
        let camera = controller.desk.camera
        controller.closePane(ids[0])
        XCTAssertEqual(controller.focusedPaneID, ids[2])
        XCTAssertEqual(controller.desk.camera, camera)
    }

    func testDuplicatingOpensAnotherShellInTheSameFolder() throws {
        controller.renamePane(ids[0], to: "Front")
        controller.duplicatePane(ids[0])
        let copy = try XCTUnwrap(controller.desk.panes.last)
        XCTAssertEqual(copy.title, "Front")
        XCTAssertEqual((controller.sessions[copy.id]?.surface as? FakeSurface)?.folders, ["/p"])
        XCTAssertEqual(controller.focusedPaneID, copy.id)
    }

    func testBlankNamesAreIgnored() {
        controller.renamePane(ids[0], to: "  ")
        XCTAssertEqual(controller.desk.panes[0].title, "Terminal")
        controller.createGroup(with: [ids[0]], name: " ")
        XCTAssertEqual(controller.desk.groups.map(\.name), ["Grupo"])
    }

    func testClosingASelectedTerminalForgetsIt() {
        controller.toggleSelection(ids[0])
        controller.closePane(ids[0])
        XCTAssertEqual(controller.selection, [])
    }
}
