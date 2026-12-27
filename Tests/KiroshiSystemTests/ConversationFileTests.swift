import XCTest
@testable import KiroshiSystem

final class ConversationFileTests: XCTestCase {
    private let sessionID = "1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed"

    func testReadsTheConversationOfThePane() throws {
        let home = try TestHome(), paneID = UUID()
        let file = ConversationFile(support: home.support, paneID: paneID)
        XCTAssertNil(file.sessionID)
        try save("{\"session_id\":\"\(sessionID)\",\"source\":\"startup\"}", for: paneID, in: home)
        XCTAssertEqual(file.sessionID, sessionID)
        XCTAssertNil(ConversationFile(support: home.support, paneID: UUID()).sessionID)
        file.remove()
        XCTAssertNil(file.sessionID)
    }

    func testConversationIDMustBeAUUID() throws {
        let home = try TestHome(), paneID = UUID()
        for contents in ["{\"session_id\":\"x; rm -rf ~\"}", "{\"session_id\":\"\"}", "{\"session_id\":3}", "", "{\"session"] {
            try save(contents, for: paneID, in: home)
            XCTAssertNil(ConversationFile(support: home.support, paneID: paneID).sessionID, contents)
        }
    }

    func testOpeningClaudeForgetsThePreviousConversation() throws {
        let home = try TestHome(), paneID = UUID()
        try home.write("#!/bin/sh\necho abriu\n", to: "bin/claude", executable: true)
        let file = ConversationFile(support: home.support, paneID: paneID)
        let shell = TestShell(home.launch(paneID: paneID), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        for command in ["claude", "claude --settings meu.json"] {
            try save("{\"session_id\":\"\(sessionID)\"}", for: paneID, in: home)
            XCTAssertEqual(shell.run(command), 0)
            XCTAssertNil(file.sessionID, command)
        }
    }

    /// Claude copies the user's functions into the shells it opens for itself.
    func testAClaudeOpenedByClaudeLeavesTheConversationAlone() throws {
        let home = try TestHome(), paneID = UUID()
        try home.write("#!/bin/sh\nprintf 'ARGS:'; printf '[%s]' \"$@\"; echo\n", to: "bin/claude", executable: true)
        let shell = TestShell(home.launch(paneID: paneID), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        try save("{\"session_id\":\"\(sessionID)\"}", for: paneID, in: home)
        XCTAssertEqual(shell.run("CLAUDECODE=1 claude -p oi"), 0)
        XCTAssertTrue(shell.wait { shell.screen.contains("ARGS:[-p][oi]") }, shell.screen)
        XCTAssertEqual(ConversationFile(support: home.support, paneID: paneID).sessionID, sessionID)
    }

    private func save(_ contents: String, for paneID: UUID, in home: TestHome) throws {
        let file = home.support.conversations.appending(path: "\(paneID.uuidString).json")
        try contents.write(to: file, atomically: true, encoding: .utf8)
    }
}
