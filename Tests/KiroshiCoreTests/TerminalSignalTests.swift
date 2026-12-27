import XCTest
@testable import KiroshiCore

final class TerminalSignalTests: XCTestCase {
    private func signal(_ code: Int, _ payload: String) -> TerminalSignal? {
        terminalSignal(code: code, payload: Array(payload.utf8), localHosts: ["mac"])
    }

    func testFolderWithSpacesAndAccents() {
        XCTAssertEqual(signal(7, "file://mac/tmp/pasta%20com%20%C3%A7"), .folder("/tmp/pasta com ç"))
        XCTAssertEqual(signal(7, "file:///tmp/a"), .folder("/tmp/a"))
        XCTAssertEqual(signal(7, "file://localhost/tmp/a"), .folder("/tmp/a"))
        XCTAssertEqual(signal(7, "file://MAC/tmp/a"), .folder("/tmp/a"))
    }

    func testFolderFromAnotherMachineIsIgnored() {
        XCTAssertNil(signal(7, "file://servidor/home/x"))
    }

    func testCommandLifecycle() {
        XCTAssertEqual(signal(133, "B"), .ready)
        XCTAssertEqual(signal(133, "C;cmdline_url=npm%20run%20dev"), .commandStarted("npm run dev"))
        XCTAssertEqual(signal(133, "D;130"), .commandFinished(exitCode: 130))
    }

    func testShellsThatSendLessDetailStillReportTheLifecycle() {
        XCTAssertEqual(signal(133, "C"), .commandStarted(""))
        XCTAssertEqual(signal(133, "D"), .commandFinished(exitCode: 0))
        XCTAssertEqual(signal(133, "D;1;aid=7"), .commandFinished(exitCode: 1))
    }

    func testMalformedPayloadIsIgnored() {
        XCTAssertNil(signal(133, "D;abc"))
        XCTAssertNil(signal(133, "C;cmdline_url=%ZZ"))
        XCTAssertNil(signal(133, ""))
        XCTAssertNil(signal(7, "http://mac/tmp"))
        XCTAssertNil(signal(7, "file://mac"))
        XCTAssertNil(terminalSignal(code: 7, payload: [0xFF, 0xFE], localHosts: []))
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
