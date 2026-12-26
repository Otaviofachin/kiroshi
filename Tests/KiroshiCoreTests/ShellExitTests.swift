import XCTest
@testable import KiroshiCore

final class ShellExitTests: XCTestCase {
    func testTypingExitClosesThePane() {
        XCTAssertEqual(shellExit(runningFor: 60), .closePane)
        XCTAssertEqual(shellExit(runningFor: 2), .closePane)
    }

    /// A broken `.zshrc`: closing right away would hide the error message.
    func testShellThatDiesAtStartKeepsThePane() {
        XCTAssertEqual(shellExit(runningFor: 1.9), .keepPaused)
    }
}
