import XCTest
@testable import KiroshiCore

final class TerminalSignalTests: XCTestCase {
    private func signal(_ code: Int, _ payload: String, token: String? = "t") -> TerminalSignal? {
        terminalSignal(code: code, payload: Array(payload.utf8), token: token)
    }

    func testFolderWithSpacesAndAccents() {
        XCTAssertEqual(signal(7, "file://mac/tmp/pasta%20com%20%C3%A7?kiroshi=t"), .folder("/tmp/pasta com ç"))
        XCTAssertEqual(signal(7, "file:///tmp/a%3F?kiroshi=t"), .folder("/tmp/a?"))
    }

    func testCommandLifecycle() {
        XCTAssertEqual(signal(133, "B;kiroshi=t"), .ready)
        XCTAssertEqual(signal(133, "C;kiroshi=t;cmdline_url=npm%20run%20dev"), .commandStarted("npm run dev"))
        XCTAssertEqual(signal(133, "D;130;kiroshi=t"), .commandFinished(exitCode: 130))
    }

    func testCommandTypedThroughAnAlias() {
        let started = signal(133, "C;kiroshi=t;cmdline_url=cc;expanded_url=claude%20--model%20opus")
        XCTAssertEqual(started, .commandStarted("cc", expanded: "claude --model opus"))
        XCTAssertEqual(signal(133, "C;kiroshi=t;cmdline_url=cc;expanded_url=%ZZ"), .commandStarted("cc"))
    }

    /// Another machine, another tool or plain text on the screen.
    func testReportsWithoutTheTokenOfTheTerminalAreIgnored() {
        for proof in ["", ";kiroshi=", ";kiroshi=outro", ";aid=t"] {
            XCTAssertNil(signal(133, "B" + proof), proof)
            XCTAssertNil(signal(133, "C;cmdline_url=ls" + proof), proof)
            XCTAssertNil(signal(133, "D;0" + proof), proof)
        }
        for proof in ["", "?kiroshi=", "?kiroshi=outro", "?t"] { XCTAssertNil(signal(7, "file:///tmp" + proof), proof) }
    }

    func testAShellWithoutATokenReportsNothing() {
        XCTAssertNil(signal(133, "C;kiroshi=;cmdline_url=ls", token: nil))
        XCTAssertNil(signal(7, "file:///tmp?kiroshi=", token: nil))
        XCTAssertEqual(signal(9, "Pronto", token: nil), .attention)
    }

    func testMalformedPayloadIsIgnored() {
        XCTAssertNil(signal(133, "D;abc;kiroshi=t"))
        XCTAssertNil(signal(133, "C;kiroshi=t;cmdline_url=%ZZ"))
        XCTAssertNil(signal(133, ""))
        XCTAssertNil(signal(7, "http://mac/tmp?kiroshi=t"))
        XCTAssertNil(signal(7, "file://mac?kiroshi=t"))
        XCTAssertNil(terminalSignal(code: 7, payload: [0xFF, 0xFE], token: "t"))
        XCTAssertNil(signal(2, "titulo"))
    }

    func testRealNoticesAreAttention() {
        XCTAssertEqual(signal(9, "Pronto"), .attention)
        XCTAssertEqual(signal(777, "notify;Build;Pronto"), .attention)
        XCTAssertEqual(signal(9, "4 testes; 1 falhou"), .attention)
    }

    func testWarpPluginNoticeIsNotAttention() {
        XCTAssertNil(signal(777, "notify;warp://cli-agent;{\"event\":\"stop\"}"))
    }

    func testProgressBarIsNotAttention() {
        XCTAssertNil(signal(9, "4;1;50"))
        XCTAssertNil(signal(9, "4;0"))
        XCTAssertNil(signal(9, ""))
        XCTAssertNil(signal(777, "precmd"))
    }
}
