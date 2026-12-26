import XCTest
@testable import KiroshiCore

final class FolderRulesTests: XCTestCase {
    func testNewPaneOpensInTheLastFolderOfTheGroup() {
        var desk = sampleDesk
        desk.markUsed(a2)
        desk.markUsed(b1)
        XCTAssertEqual(desk.folderForNewPane(in: groupA), "/u/p/loja-web")
    }

    func testNewLoosePaneOpensInTheLastFolderOfTheDesk() {
        var desk = sampleDesk
        desk.markUsed(a2)
        desk.markUsed(b1)
        XCTAssertEqual(desk.folderForNewPane(in: nil), "/u/p/painel")
    }

    func testGroupThatWasNeverUsedOpensInItsFirstFolder() {
        XCTAssertEqual(sampleDesk.folderForNewPane(in: groupB), "/u/p/painel")
    }

    func testEmptyDeskOpensInTheLastFolder() {
        XCTAssertEqual(Desk(lastFolder: "/u").folderForNewPane(in: nil), "/u")
    }

    func testFolderInsideARepositoryStartsAtItsName() {
        XCTAssertEqual(folderLabel(path: "/u/p/painel/src", home: "/u", repositoryRoot: "/u/p/painel"), "painel/src")
        XCTAssertEqual(folderLabel(path: "/u/p/painel", home: "/u", repositoryRoot: "/u/p/painel"), "painel")
    }

    func testFolderOutsideARepositoryIsShortenedFromHome() {
        XCTAssertEqual(folderLabel(path: "/u/p", home: "/u", repositoryRoot: nil), "~/p")
        XCTAssertEqual(folderLabel(path: "/u", home: "/u", repositoryRoot: nil), "~")
        XCTAssertEqual(folderLabel(path: "/ux/p", home: "/u", repositoryRoot: nil), "/ux/p")
    }
}
