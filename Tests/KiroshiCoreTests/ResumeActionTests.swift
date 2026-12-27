import XCTest
@testable import KiroshiCore

final class ResumeActionTests: XCTestCase {
    func testCommandButton() {
        XCTAssertEqual(ResumeAction.command("npm run dev").commandLine, "npm run dev")
        XCTAssertEqual(ResumeAction.command("npm run dev").buttonTitle, "Rodar npm run dev")
    }

    func testConversationButton() {
        XCTAssertEqual(ResumeAction.conversation(id: "abc").commandLine, "claude --resume abc")
        XCTAssertEqual(ResumeAction.conversation(id: nil).commandLine, "claude --continue")
        XCTAssertEqual(ResumeAction.conversation(id: nil).buttonTitle, "Retomar conversa")
    }

    func testClaudeWithoutASubcommandIsAConversation() {
        for command in ["claude", "claude --model opus", "claude \"arruma o login\"", "claude -c", "claude 'explica o -p'"] {
            XCTAssertEqual(resumeAction(for: command), .conversation(id: nil), command)
        }
    }

    func testClaudeSubcommandsAreNotConversations() {
        for command in ["claude mcp list", "claude update", "claude -p \"resume isso\"", "claude --print oi", "claudete"] {
            XCTAssertEqual(resumeAction(for: command), .command(command))
        }
    }

    func testResumingAKnownConversationKeepsItsID() {
        let id = "1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed"
        XCTAssertEqual(resumeAction(for: "claude --resume \(id)"), .conversation(id: id))
        XCTAssertEqual(resumeAction(for: "claude -r \(id)"), .conversation(id: id))
        XCTAssertEqual(resumeAction(for: "claude --resume=\(id)"), .conversation(id: id))
        XCTAssertEqual(resumeAction(for: "claude --resume login"), .conversation(id: nil))
    }

    func testLeadingFolderChangeIsDropped() {
        XCTAssertEqual(resumeAction(for: "cd web && npm run dev"), .command("npm run dev"))
        XCTAssertEqual(resumeAction(for: "cd ~/p && claude"), .conversation(id: nil))
        XCTAssertEqual(resumeAction(for: "cd 'a && b' && cd c && ls -la  "), .command("ls -la"))
        XCTAssertEqual(resumeAction(for: "cd a\\ b && make"), .command("make"))
    }

    func testOtherFolderChangesStay() {
        for command in ["cd web || make && ls", "cd web; make", "cdk deploy && ls", "make && cd web", "cd web &"] {
            XCTAssertEqual(resumeAction(for: command), .command(command))
        }
    }

    func testCommandStartingWithSpaceIsNotSaved() {
        XCTAssertNil(resumeAction(for: " TOKEN=x deploy"))
        XCTAssertNil(resumeAction(for: ""))
    }

    func testCommandsThatCannotBeTypedAgainAreNotSaved() {
        XCTAssertNil(resumeAction(for: "for a in 1 2\ndo echo $a; done"))
        XCTAssertNil(resumeAction(for: "echo " + String(repeating: "a", count: 1995)), "o shell avisa so o comeco")
    }

    func testLeavingTheShellIsNotSomethingToRunAgain() {
        for command in ["exit", "exit 1", "logout", "exec zsh"] { XCTAssertNil(resumeAction(for: command), command) }
    }

    func testOnlyTheGivenPaneRemembersWhatToRun() {
        var desk = Desk(lastFolder: "/p")
        desk.panes = ["A", "B"].map { Pane(title: $0, folder: "/p", frame: .zero) }
        desk.setResume(.command("ls"), of: desk.panes[1].id)
        XCTAssertEqual(desk.panes.map(\.resume), [nil, .command("ls")])
        desk.setResume(nil, of: desk.panes[1].id)
        XCTAssertEqual(desk.panes.map(\.resume), [nil, nil])
    }
}
