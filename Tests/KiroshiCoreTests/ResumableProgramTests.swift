import XCTest
@testable import KiroshiCore

final class ResumableProgramTests: XCTestCase {
    private func program(_ arguments: String...) -> ResumableProgram {
        ResumableProgram(arguments: arguments, folder: "/p")
    }

    func testTheButtonNamesTheProgram() {
        XCTAssertEqual(program("codex", "resume", "0199").buttonTitle, "Retomar codex")
        XCTAssertEqual(program("/opt/homebrew/bin/nvim", "-S", "/tmp/a.vim").buttonTitle, "Retomar nvim")
    }

    func testTheWholeCommandCanBeRead() {
        XCTAssertEqual(program("/bin/codex", "resume", "0199").commandText, "/bin/codex resume 0199")
        XCTAssertEqual(program("nvim", "a b", "", "it's").commandText, "nvim 'a b' '' 'it'\\''s'")
    }

    /// Text that turns the direction of the writing around can make a command look like another one.
    func testCharactersThatMisleadAreShown() {
        XCTAssertEqual(program("co\u{202E}xed").buttonTitle, "Retomar co\\u{202E}xed")
        XCTAssertEqual(program("sh", "a\u{200B}b\u{2028}c").commandText, "sh 'a\\u{200B}b\\u{2028}c'")
        XCTAssertEqual(program("ação", "é").commandText, "ação é")
    }
}
