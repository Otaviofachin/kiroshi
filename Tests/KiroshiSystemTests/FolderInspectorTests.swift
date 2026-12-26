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
}
