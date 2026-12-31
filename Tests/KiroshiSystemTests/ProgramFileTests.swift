import KiroshiCore
import XCTest
@testable import KiroshiSystem

final class ProgramFileTests: XCTestCase {
    private static let showArguments = "#!/bin/sh\nprintf 'ARGS:' > \"$HOME/saida\"; for item in \"$@\"; do printf '[%s]' \"$item\" >> \"$HOME/saida\"; done; printf ' em %s' \"$PWD\" >> \"$HOME/saida\"\n"

    private let paneID = UUID()

    private func open(_ home: TestHome) -> (shell: TestShell, file: ProgramFile) {
        let shell = TestShell(home.launch(paneID: paneID), folder: home.url.path)
        XCTAssertTrue(shell.waitUntilReady(), shell.screen)
        return (shell, ProgramFile(file: home.support.programFile(for: paneID)))
    }

    private func output(in home: TestHome) -> String? {
        try? String(contentsOf: home.url.appending(path: "saida"), encoding: .utf8)
    }

    /// Whatever they look like, they are data. The user may also have something else under the same name.
    func testTheShellDoesNotInterpretTheArguments() throws {
        let configuration = "agente() { echo funcao }; alias agente='echo alias'; setopt sh_word_split glob_subst ksh_arrays"
        let home = try TestHome(files: [".zshrc": configuration, "minha pasta/nada": ""])
        try home.write(Self.showArguments, to: "bin/agente", executable: true)
        let (shell, file) = open(home), folder = home.url.path + "/minha pasta"
        try file.write(["agente", "a b", "$(touch invadiu)", "`id`", "*", "", "it's", "x; y", "\\n", "ç", ""], folder: folder)
        XCTAssertEqual(shell.run(resumeProgramCommand), 0, shell.screen)
        XCTAssertEqual(output(in: home), "ARGS:[a b][$(touch invadiu)][`id`][*][][it's][x; y][\\n][ç][] em \(folder)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder + "/invadiu"))
    }

    /// Folders may have any name, and one that came with a cloned repository could choose what runs.
    func testAFolderNameCannotChangeWhatRuns() throws {
        let home = try TestHome(files: ["x/nada": "", "x\necho/nada": ""])
        try home.write(Self.showArguments, to: "bin/agente", executable: true)
        let (shell, file) = open(home), folder = home.url.path + "/x\necho"
        try file.write(["agente", "a"], folder: folder)
        XCTAssertEqual(shell.run(resumeProgramCommand), 0, shell.screen)
        XCTAssertEqual(output(in: home), "ARGS:[a] em \(folder)")
    }

    /// `command` in front of a builtin that reads text as code would undo the point above.
    func testNamesTheShellKnowsAreProgramsToo() throws {
        let home = try TestHome()
        for name in ["eval", "exec", "builtin", "noglob"] {
            try home.write(Self.showArguments, to: "bin/\(name)", executable: true)
            let (shell, file) = open(home)
            try file.write([name, "touch invadiu"], folder: home.url.path)
            XCTAssertEqual(shell.run(resumeProgramCommand), 0, name)
            XCTAssertEqual(output(in: home), "ARGS:[touch invadiu] em \(home.url.path)", name)
            XCTAssertFalse(FileManager.default.fileExists(atPath: home.url.path + "/invadiu"), name)
        }
    }

    func testTheTerminalStaysInItsFolder() throws {
        let home = try TestHome(files: ["web/nada": ""])
        try home.write(Self.showArguments, to: "bin/agente", executable: true)
        let (shell, file) = open(home)
        try file.write(["agente"], folder: home.url.path + "/web")
        XCTAssertEqual(shell.run(resumeProgramCommand), 0)
        XCTAssertEqual(output(in: home), "ARGS: em \(home.url.path)/web")
        XCTAssertFalse(shell.signals.contains(.folder(home.url.path + "/web")), "\(shell.signals)")
    }

    func testRunsOnce() throws {
        let home = try TestHome()
        try home.write(Self.showArguments, to: "bin/agente", executable: true)
        let (shell, file) = open(home)
        XCTAssertEqual(shell.run(resumeProgramCommand), 1, "ainda não há o que retomar")
        try file.write(["agente"], folder: home.url.path)
        XCTAssertEqual(shell.run(resumeProgramCommand), 0)
        XCTAssertEqual(shell.run(resumeProgramCommand), 1)
        try file.write(["nao-existe"], folder: home.url.path)
        XCTAssertEqual(shell.run(resumeProgramCommand), 127)
        try file.write(["agente"], folder: home.url.path)
        file.remove()
        XCTAssertEqual(shell.run(resumeProgramCommand), 1)
    }

    /// Arguments may carry secrets.
    func testOnlyTheUserCanReadIt() throws {
        let home = try TestHome(), file = ProgramFile(file: home.support.programFile(for: paneID))
        try file.write(["agente", "--chave", "segredo"], folder: "/")
        let attributes = try FileManager.default.attributesOfItem(atPath: home.support.programFile(for: paneID).path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
    }
}
