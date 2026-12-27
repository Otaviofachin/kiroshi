import AppKit
import KiroshiSystem
import XCTest
@testable import Kiroshi

@MainActor
final class OpenCopyTests: XCTestCase {
    /// Someone testing a new build must know that the one on screen is not it.
    func testTheWarningSaysWhichCopyIsOpen() {
        XCTAssertEqual(
            openCopyWarning(at: URL(filePath: "/Applications/Kiroshi.app")),
            "A cópia aberta está em /Applications/Kiroshi.app. Para usar esta, feche a outra antes."
        )
        XCTAssertEqual(
            openCopyWarning(at: URL(filePath: NSHomeDirectory() + "/kiroshi/build/Kiroshi.app")),
            "A cópia aberta está em ~/kiroshi/build/Kiroshi.app. Para usar esta, feche a outra antes."
        )
    }

    func testTheWarningWithoutAKnownCopy() {
        XCTAssertEqual(openCopyWarning(at: nil), "Para usar esta cópia, feche a outra antes.")
    }

    func testAFreeDeskIsTakenWithoutAWarning() throws {
        var warnings = 0
        XCTAssertNotNil(try claimDesk(makeFile()) { warnings += 1 })
        XCTAssertEqual(warnings, 0)
    }

    func testADeskInUseIsLeftAloneAfterOneWarning() throws {
        let file = makeFile(), other = try DeskLock.take(file)
        var warnings = 0
        XCTAssertNil(try claimDesk(file) { warnings += 1 })
        XCTAssertEqual(warnings, 1)
        withExtendedLifetime(other) {}
    }

    /// The warning asks for it, so the user would be left with no copy open.
    func testClosingTheOtherCopyDuringTheWarningOpensThisOne() throws {
        let file = makeFile()
        var other = try DeskLock.take(file)
        XCTAssertNotNil(other)
        XCTAssertNotNil(try claimDesk(file) { other = nil })
    }

    private func makeFile() -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "kiroshi-copia-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder.appending(path: "desk.lock")
    }

    /// The warning is the only window of a copy that gives way, which still has to show the other one.
    func testClosingTheWarningDoesNotQuit() {
        XCTAssertFalse(AppDelegate().applicationShouldTerminateAfterLastWindowClosed(.shared))
    }
}
