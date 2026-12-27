import XCTest
@testable import KiroshiSystem

final class FolderInspectorTests: XCTestCase {
    func testFindsTheRepositoryAroundAFolder() throws {
        let home = try TestHome(files: ["painel/.git/HEAD": "", "painel/src/a/nada": "", "worktree/.git": "gitdir: x", "solta/nada": ""])
        let root = home.url.path
        XCTAssertEqual(repositoryRoot(containing: root + "/painel/src/a"), root + "/painel")
        XCTAssertEqual(repositoryRoot(containing: root + "/painel"), root + "/painel")
        XCTAssertEqual(repositoryRoot(containing: root + "/worktree"), root + "/worktree")
        XCTAssertNil(repositoryRoot(containing: root + "/solta"))
    }

    func testMissingFolderFallsBackToTheClosestParent() throws {
        let home = try TestHome(files: ["a/arquivo": ""])
        let root = home.url.path
        XCTAssertEqual(nearestExistingFolder(to: root + "/a/b/c", home: root), root + "/a")
        XCTAssertEqual(nearestExistingFolder(to: root + "/a", home: root), root + "/a")
        XCTAssertEqual(nearestExistingFolder(to: root + "/a/arquivo", home: root), root + "/a")
    }

    func testAFolderWithNothingLeftFallsBackToHome() {
        XCTAssertEqual(nearestExistingFolder(to: "/sumiu/tudo", home: "/Users/eu"), "/Users/eu")
        XCTAssertEqual(nearestExistingFolder(to: "/Volumes/externo/projeto", home: "/Users/eu"), "/Users/eu")
        XCTAssertEqual(nearestExistingFolder(to: "", home: "/Users/eu"), "/Users/eu")
        XCTAssertEqual(nearestExistingFolder(to: "/", home: "/Users/eu"), "/")
    }
}
