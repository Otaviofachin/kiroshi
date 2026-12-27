import XCTest
@testable import KiroshiSystem

final class DeskLockTests: XCTestCase {
    func testOnlyOneCopyHoldsTheDesk() throws {
        let file = makeFile()
        let first = try DeskLock.take(file)
        XCTAssertNotNil(first)
        XCTAssertNil(try DeskLock.take(file))
        withExtendedLifetime(first) {}
    }

    func testTheNextCopyTakesTheDeskOnceItIsFree() throws {
        let file = makeFile()
        var first = try DeskLock.take(file)
        XCTAssertNotNil(first)
        first = nil
        XCTAssertNotNil(try DeskLock.take(file))
    }

    /// A shell that outlives the app would keep the desk closed to everyone.
    func testShellsDoNotHoldTheDesk() throws {
        let file = makeFile(), home = try TestHome()
        var first = try DeskLock.take(file)
        XCTAssertNotNil(first)
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        first = nil
        XCTAssertNotNil(try DeskLock.take(file))
        withExtendedLifetime(shell) {}
    }

    /// Not the same as being taken: the app should still open.
    func testAFolderThatCannotBeWrittenIsAFailure() throws {
        let file = makeFile(), folder = file.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o500])
        XCTAssertThrowsError(try DeskLock.take(file))
    }

    /// More than one copy may be open, and only the one with the desk is worth showing.
    func testSaysWhichProcessHoldsTheDesk() throws {
        let file = makeFile()
        XCTAssertNil(DeskLock.holder(of: file))
        let lock = try DeskLock.take(file)
        XCTAssertEqual(DeskLock.holder(of: file), getpid())
        withExtendedLifetime(lock) {}
    }

    func testTheHolderReplacesTheOneBefore() throws {
        let file = makeFile()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try "1234567890".write(to: file, atomically: true, encoding: .utf8)
        let lock = try DeskLock.take(file)
        XCTAssertEqual(DeskLock.holder(of: file), getpid())
        withExtendedLifetime(lock) {}
    }

    private func makeFile() -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kiroshi-trava-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder.appending(path: "Kiroshi/desk.lock")
    }
}
