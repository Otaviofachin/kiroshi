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

    func testAnAliasOfClaudeIsAConversation() {
        let id = "1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed"
        XCTAssertEqual(resumeAction(for: "cc", expanded: "claude --model opus"), .conversation(id: nil))
        XCTAssertEqual(resumeAction(for: "cc -r \(id)", expanded: "claude --model opus -r \(id)"), .conversation(id: id))
        XCTAssertEqual(resumeAction(for: "cd web; cc", expanded: "cd web\nclaude"), .conversation(id: nil), "o zsh troca ; por linha")
        XCTAssertEqual(resumeAction(for: "work", expanded: "cd ~/p && claude"), .conversation(id: nil))
    }

    func testAnythingElseBehindAnAliasIsRunAsTyped() {
        for (typed, expanded) in [
            ("dev", "npm run dev"), ("cc mcp list", "claude mcp list"), ("cc -p oi", "claude --model opus -p oi"),
            ("cc mcp serve", "claude --model opus mcp serve"),
            ("claude mcp list", "claude --model opus mcp list"), ("(cd web && cc)", "(\n\tcd web && claude\n)"),
        ] {
            XCTAssertEqual(resumeAction(for: typed, expanded: expanded), .command(typed))
        }
    }

    /// What was cut could be a `-p`.
    func testACutExpansionTellsNothing() {
        let typed = "cc \"" + String(repeating: "a", count: 1980) + "\" -p"
        let reported = "claude --model opus \"" + String(repeating: "a", count: 1979)
        XCTAssertEqual(reported.count, 2000)
        XCTAssertEqual(resumeAction(for: typed, expanded: reported), .command(typed))
    }

    func testAnAliasStartingWithSpaceIsNotSaved() {
        XCTAssertNil(resumeAction(for: " cc", expanded: "claude"))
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
        XCTAssertEqual(resumeAction(for: "cd ..; make"), .command("make"))
        XCTAssertEqual(resumeAction(for: "cd ..;cd api && npm start"), .command("npm start"))
        XCTAssertEqual(resumeAction(for: "cd ~/p; claude"), .conversation(id: nil))
        XCTAssertNil(resumeAction(for: "cd web;"))
    }

    /// What happens inside does not change the folder of the terminal.
    func testCommandInParenthesesStaysWhole() {
        for command in ["(cd web && npm run dev)", "(cd api; make) && ls"] {
            XCTAssertEqual(resumeAction(for: command), .command(command))
        }
        XCTAssertEqual(resumeAction(for: "cd web; (npm run dev)"), .command("(npm run dev)"))
        XCTAssertNil(resumeAction(for: " (cd web && npm run dev)"))
    }

    func testOtherFolderChangesStay() {
        for command in ["cd web || make && ls", "cdk deploy && ls", "make && cd web", "cd web &"] {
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
        for command in ["fg", "fg %2", "%1", "%vim"] { XCTAssertNil(resumeAction(for: command), "um shell novo não tem o que estava suspenso") }
        XCTAssertEqual(resumeAction(for: "fgrep -r x ."), .command("fgrep -r x ."))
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
