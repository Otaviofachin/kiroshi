import KiroshiCore
import XCTest
@testable import KiroshiSystem

final class ShellIntegrationTests: XCTestCase {
    private static let fakeClaude = "#!/bin/sh\nprintf 'ARGS:'; printf '[%s]' \"$@\"; echo\n"

    func testUserConfigurationStillLoads() throws {
        let home = try TestHome(files: [
            ".zshenv": "export FROM_ENV=1", ".zprofile": "export FROM_PROFILE=2", ".zshrc": "FROM_RC=3; PROMPT='meu> '",
        ])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("echo \"r=$FROM_ENV$FROM_PROFILE$FROM_RC h=${HISTFILE:h} z=[$ZDOTDIR]\""), 0)
        XCTAssertTrue(shell.wait { shell.screen.contains("r=123 h=\(home.url.path) z=[]") }, shell.screen)
        XCTAssertTrue(shell.screen.contains("meu>"))
    }

    func testCustomConfigurationFolderIsRespected() throws {
        let home = try TestHome(files: [".zshenv": "export ZDOTDIR=$HOME/config", "config/.zshrc": "FROM_CONFIG=1"])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("[[ $FROM_CONFIG == 1 ]]"), 0)
    }

    func testReportsFolderDuringACommandLine() throws {
        let home = try TestHome(files: ["pasta com ç/nada": ""])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertTrue(shell.signals.contains(.folder(home.url.path)))
        shell.type("cd 'pasta com ç' && sleep 30")
        XCTAssertTrue(shell.wait { shell.signals.last == .folder(home.url.path + "/pasta com ç") }, "\(shell.signals)")
    }

    /// The terminal stays where it is, and that is where the whole command has to run again.
    func testAFolderChangeInParenthesesIsNotReported() throws {
        let home = try TestHome(files: ["web/nada": ""])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("(cd web && true)"), 0)
        XCTAssertFalse(shell.signals.contains(.folder(home.url.path + "/web")), "\(shell.signals)")
    }

    /// The report would carry the token along with it.
    func testCapturedOutputHasNoReports() throws {
        let home = try TestHome(files: ["web/nada": ""])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("[[ $(cd web && pwd) == $PWD/web ]]"), 0)
    }

    /// The folder does change here, so the report still has to arrive.
    func testRedirectedOutputHasNoReports() throws {
        let home = try TestHome(files: ["web/nada": ""])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("{ cd web; echo fim } > ~/saida.log"), 0)
        XCTAssertEqual(try String(contentsOf: home.url.appending(path: "saida.log"), encoding: .utf8), "fim\n")
        XCTAssertTrue(shell.signals.contains(.folder(home.url.path + "/web")), "\(shell.signals)")
    }

    func testReportsCommandsAndExitCodes() throws {
        let home = try TestHome()
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("sh -c 'exit 7' 'é 100%'"), 7)
        XCTAssertTrue(shell.signals.contains(.commandStarted("sh -c 'exit 7' 'é 100%'")), "\(shell.signals)")
    }

    /// The app has no other way of knowing that `cc` opens a conversation.
    func testReportsWhatAnAliasOfClaudeStandsFor() throws {
        let home = try TestHome(files: [".zshrc": "alias cc='claude --model opus' dev='true'", "web/nada": ""])
        try home.write(Self.fakeClaude, to: "bin/claude", executable: true)
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        for line in ["cc 'é 100%'", "cd web; cc", "claude", "dev"] { XCTAssertEqual(shell.run(line), 0, line) }
        let started = shell.signals.filter { if case .commandStarted = $0 { true } else { false } }
        XCTAssertEqual(started, [
            .commandStarted("cc 'é 100%'", expanded: "claude --model opus 'é 100%'"),
            .commandStarted("cd web; cc", expanded: "cd web\nclaude --model opus"),
            .commandStarted("claude"),
            .commandStarted("dev"),
        ])
    }

    /// The space is how the user asks for a command not to be saved.
    func testALeadingSpaceIsReported() throws {
        let home = try TestHome()
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run(" TOKEN=x true"), 0)
        XCTAssertTrue(shell.signals.contains(.commandStarted(" TOKEN=x true")), "\(shell.signals)")
        _ = shell.run("setopt hist_ignore_space hist_reduce_blanks")
        XCTAssertEqual(shell.run("  TOKEN=y true"), 0)
        XCTAssertTrue(shell.signals.contains { if case .commandStarted(let text, _) = $0 { text.hasPrefix(" ") && text.contains("TOKEN=y") } else { false } })
    }

    /// Whoever knew it could speak for the shell.
    func testProgramsDoNotReceiveTheToken() throws {
        let home = try TestHome(files: [".zshenv": "sh -c 'env' > \"$HOME/ambiente\""])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("env | grep KIROSHI_TOKEN"), 1)
        let environment = try String(contentsOf: home.url.appending(path: "ambiente"), encoding: .utf8)
        XCTAssertTrue(environment.contains("HOME="))
        XCTAssertFalse(environment.contains("KIROSHI_TOKEN"))
    }

    func testReadyComesOnceAndAfterTheUserConfiguration() throws {
        let home = try TestHome(files: [".zshrc": "sleep 0.3"])
        let started = Date()
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertGreaterThan(Date().timeIntervalSince(started), 0.3)
        _ = shell.run("true")
        _ = shell.run("true")
        XCTAssertEqual(shell.signals.filter { $0 == .ready }.count, 1)
    }

    func testUnusualOptionsCauseNoErrors() throws {
        for option in ["nounset", "ksh_arrays", "warn_create_global", "sh_word_split", "err_return"] {
            let home = try TestHome(files: [".zshrc": "setopt \(option)"])
            let shell = TestShell(home.launch(), folder: home.url.path)
            XCTAssertTrue(shell.waitUntilReady(), option)
            XCTAssertEqual(shell.run("echo a b"), 0, option)
            XCTAssertTrue(shell.signals.contains(.commandStarted("echo a b")), "\(option) \(shell.signals)")
            XCTAssertFalse(shell.screen.contains("_kiroshi"), "\(option)\n\(shell.screen)")
        }
    }

    /// Some configurations empty the lists of hooks, when opening or later with `source ~/.zshrc`.
    func testAConfigurationThatEmptiesTheHooksKeepsReporting() throws {
        let home = try TestHome(files: [".zshrc": "precmd_functions=(); preexec_functions=(); chpwd_functions=()", "web/nada": ""])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("sh -c 'exit 7'"), 7)
        XCTAssertNotNil(shell.run("source ~/.zshrc"), "\(shell.signals)")
        XCTAssertEqual(shell.run("cd web; sh -c 'exit 8'"), 8)
        XCTAssertTrue(shell.signals.contains(.folder(home.url.path + "/web")))
    }

    func testAHookOfTheUserDoesNotHideTheExitCode() throws {
        let home = try TestHome(files: [".zshrc": "precmd() { false }"])
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("sh -c 'exit 7'"), 7)
        XCTAssertEqual(shell.run("true"), 0)
    }

    /// The usual way to load a changed configuration.
    func testReplacingTheShellKeepsReporting() throws {
        for command in ["exec zsh", "exec -l /bin/zsh", "exec $SHELL -l", "exec \"$SHELL\"", "recarrega"] {
            let home = try TestHome(files: [".zshrc": "alias recarrega='exec zsh'; ABERTURAS=$((ABERTURAS + 1)); export ABERTURAS"])
            let shell = TestShell(home.launch(), folder: home.url.path)
            XCTAssertTrue(shell.waitUntilReady())
            shell.type(command)
            XCTAssertTrue(shell.wait { shell.signals.filter { $0 == .ready }.count == 2 }, "\(command) \(shell.signals)")
            XCTAssertEqual(shell.run("[[ $ABERTURAS == 2 && -z $ZDOTDIR ]] && ! env | grep KIROSHI_TOKEN"), 0, command)
        }
    }

    func testAnAliasForClaudeKeepsWorking() throws {
        for file in [".zshenv", ".zshrc"] {
            let home = try TestHome(files: [file: "alias claude='claude --model opus'"])
            try home.write(Self.fakeClaude, to: "bin/claude", executable: true)
            let shell = TestShell(home.launch(), folder: home.url.path)
            XCTAssertTrue(shell.waitUntilReady(), file)
            XCTAssertEqual(shell.run("claude oi"), 0, file)
            let expected = "ARGS:[--settings][\(home.support.claudeSettings.path)][--model][opus][oi]"
            let arrived = shell.wait { shell.screen.replacingOccurrences(of: "\n", with: "").contains(expected) }
            XCTAssertTrue(arrived, "\(file)\n\(shell.screen)")
        }
    }

    func testClaudeReceivesTheKiroshiSettings() throws {
        let home = try TestHome()
        try home.write(Self.fakeClaude, to: "bin/claude", executable: true)
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("claude -c 'oi tudo'"), 0)
        let expected = "ARGS:[--settings][\(home.support.claudeSettings.path)][-c][oi tudo]"
        XCTAssertTrue(shell.wait { shell.screen.replacingOccurrences(of: "\n", with: "").contains(expected) }, shell.screen)
    }

    func testTheUsersOwnSettingsWin() throws {
        let home = try TestHome()
        try home.write(Self.fakeClaude, to: "bin/claude", executable: true)
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("claude --settings meu.json"), 0)
        XCTAssertEqual(shell.run("claude --settings=outro.json"), 0)
        XCTAssertTrue(shell.wait { shell.screen.contains("ARGS:[--settings][meu.json]") }, shell.screen)
        XCTAssertTrue(shell.wait { shell.screen.contains("ARGS:[--settings=outro.json]") }, shell.screen)
    }

    func testKeepsTheUsersOwnClaudeFunction() throws {
        let home = try TestHome(files: [".zshrc": "claude() { echo minha }"])
        try home.write(Self.fakeClaude, to: "bin/claude", executable: true)
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("claude"), 0)
        XCTAssertTrue(shell.wait { shell.screen.contains("minha") }, shell.screen)
    }

    func testMissingClaudeStaysMissing() throws {
        let home = try TestHome()
        let shell = TestShell(home.launch(), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady())
        XCTAssertEqual(shell.run("claude"), 127)
    }

    func testConversationHookWritesToTheFile() throws {
        struct Settings: Decodable {
            struct Matcher: Decodable { let hooks: [Hook] }
            struct Hook: Decodable { let type: String; let command: String }
            let hooks: [String: [Matcher]]
        }
        let home = try TestHome()
        let settings = try JSONDecoder().decode(Settings.self, from: Data(contentsOf: home.support.claudeSettings))
        XCTAssertEqual(Array(settings.hooks.keys), ["SessionStart"])
        let hook = try XCTUnwrap(settings.hooks["SessionStart"]?.first?.hooks.first)
        XCTAssertEqual(hook.type, "command")

        let paneID = UUID()
        let input = Pipe(), process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", hook.command]
        process.environment = home.launch(paneID: paneID).environment
        process.standardInput = input
        try process.run()
        try input.fileHandleForWriting.write(contentsOf: Data("{\"session_id\":\"x\"}".utf8))
        try input.fileHandleForWriting.close()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        let saved = home.support.conversations.appending(path: "\(paneID.uuidString).json")
        XCTAssertEqual(try String(contentsOf: saved, encoding: .utf8), "{\"session_id\":\"x\"}")
    }
}
