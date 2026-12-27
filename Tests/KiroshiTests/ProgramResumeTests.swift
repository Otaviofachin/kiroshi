import KiroshiCore
import KiroshiSystem
import SwiftTerm
import XCTest
@testable import Kiroshi

@MainActor
final class ProgramResumeTests: XCTestCase {
    private let codex = ResumableProgram(arguments: ["codex", "resume", "it's"], folder: "/p/web")
    private let nvim = ResumableProgram(arguments: ["nvim"], folder: "/p")
    private var surfaces: [FakeSurface] = []
    private var controller: DeskController!
    private var file: URL!

    private var pane: Pane { controller.desk.panes[0] }
    private var written: String? { try? String(contentsOf: file, encoding: .utf8) }

    private func open(
        program: ResumableProgram?, resume: ResumeAction? = .command("codex"), hasIntegration: Bool = true,
        existingFolder: @escaping (String) -> String = { $0 }
    ) {
        file = FileManager.default.temporaryDirectory.appending(path: "kiroshi-programa-\(UUID().uuidString)")
        addTeardownBlock { [file] in try? FileManager.default.removeItem(at: file!) }
        var desk = Desk(lastFolder: "/p")
        desk.panes = [Pane(title: "Agente", folder: "/p", frame: CGRect(x: 0, y: 0, width: 600, height: 400), resume: resume, program: program)]
        let environment = hasIntegration ? ["KIROSHI_PROGRAM_FILE": file.path] : [:]
        let launch = ShellLaunch(executable: "/bin/zsh", execName: "-zsh", environment: environment, hasIntegration: hasIntegration)
        controller = DeskController(desk: desk, launch: { _ in launch }, existingFolder: existingFolder) { [unowned self] in
            surfaces.append(FakeSurface())
            return surfaces[surfaces.count - 1]
        }
    }

    /// A shell that opened two programs, one of them with another one inside. All of them are in front.
    private func startProcesses() throws -> (outer: pid_t, inner: pid_t, other: pid_t) {
        let shell = HeadlessTerminal { _ in }, pids = file.appendingPathExtension("pids")
        let script = "sh -c 'echo $$; sleep 30 & echo $!; wait' > '\(pids.path)' & sleep 0.1; sleep 30 & echo $! >> '\(pids.path)'; wait"
        shell.process.startProcess(executable: "/bin/sh", args: ["-c", script])
        var started: [pid_t] = []
        let deadline = Date().addingTimeInterval(5)
        while started.count < 3, Date() < deadline {
            usleep(5000)
            started = ((try? String(contentsOf: pids, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { pid_t($0) }
        }
        addTeardownBlock { [started] in
            (started + [shell.process.shellPid]).filter { $0 > 1 }.forEach { kill($0, SIGKILL) }
            try? FileManager.default.removeItem(at: pids)
        }
        surfaces[surfaces.count - 1].process = ShellProcess(shellPID: shell.process.shellPid, descriptor: shell.process.childfd)
        return try (XCTUnwrap(started.first), XCTUnwrap(started.dropFirst().first), XCTUnwrap(started.dropFirst(2).first))
    }

    private func start(_ command: String) {
        surfaces[0].onEvent?(.signal(.commandStarted(command)))
    }

    private func finish(exitCode: Int = 0) {
        surfaces[0].onEvent?(.signal(.commandFinished(exitCode: exitCode)))
    }

    private func report(_ owner: pid_t, time: Int = 1, _ program: ResumableProgram?) {
        surfaces[0].onEvent?(.resume(ResumeReport(owner: owner, time: time, program: program)))
    }

    // MARK: Resuming

    func testAProgramSavedWithTheDeskIsOffered() {
        open(program: codex)
        surfaces[0].onEvent?(.signal(.ready))
        XCTAssertEqual(controller.resumeTitle(pane.id), "Retomar codex")
        XCTAssertEqual(controller.resumeDetail(pane.id), "codex resume 'it'\\''s'")
        XCTAssertNil(written, "nada é escrito antes do clique")
        controller.resume(pane.id)
        XCTAssertEqual(written, "/p/web\0codex\0resume\0it's\0")
        XCTAssertEqual(surfaces[0].sent, ["\u{15}_kiroshi_resume\r"], "os argumentos nunca são digitados")
    }

    /// The shell in use may have changed since then.
    func testWithoutTheIntegrationTheCommandIsTypedAgain() {
        open(program: codex, hasIntegration: false)
        XCTAssertEqual(controller.resumeTitle(pane.id), "Rodar codex")
        XCTAssertNil(controller.resumeDetail(pane.id))
        controller.resume(pane.id)
        XCTAssertEqual(surfaces[0].sent, ["\u{15}codex\r"])
    }

    /// The program said that its folder matters.
    func testAProgramWhoseFolderIsGoneIsNotResumed() {
        open(program: codex) { $0 == "/p/web" ? "/p" : $0 }
        surfaces[0].onEvent?(.signal(.ready))
        controller.resume(pane.id)
        XCTAssertEqual(surfaces[0].sent, [])
        XCTAssertNil(written)
        XCTAssertEqual(controller.notice?.text, "A pasta web não existe mais, então não dá para retomar codex.")
        XCTAssertEqual(controller.resumeTitle(pane.id), "Rodar codex")
    }

    func testAFileThatCannotBeWrittenIsSaid() throws {
        open(program: codex)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        surfaces[0].onEvent?(.signal(.ready))
        controller.resume(pane.id)
        XCTAssertEqual(surfaces[0].sent, [])
        XCTAssertEqual(controller.notice?.text, "Não consegui retomar codex.")
    }

    /// Until it speaks for itself, what was saved is still how to bring it back.
    func testAProgramBroughtBackStaysSaved() {
        open(program: codex)
        surfaces[0].onEvent?(.signal(.ready))
        controller.resume(pane.id)
        surfaces[0].onEvent?(.signal(.commandStarted("_kiroshi_resume")))
        XCTAssertEqual(pane.program, codex)
        XCTAssertEqual(pane.resume, .command("codex"))
        XCTAssertEqual(controller.runningCommands, ["Agente: codex resume 'it'\\''s'"])
        surfaces[0].onEvent?(.signal(.commandFinished(exitCode: 127)))
        XCTAssertNil(controller.resumeTitle(pane.id), "não insiste no que falhou")
        XCTAssertNil(pane.program)
    }

    func testAnotherCommandReplacesTheProgram() {
        open(program: codex)
        surfaces[0].onEvent?(.signal(.commandStarted("make")))
        XCTAssertNil(pane.program)
        XCTAssertEqual(pane.resume, .command("make"))
    }

    /// It holds the arguments, and nobody will read it any more.
    func testWhatWasNotReadIsErasedWithTheTerminal() {
        open(program: codex)
        controller.resume(pane.id)
        XCTAssertNotNil(written)
        controller.closePane(pane.id)
        XCTAssertNil(written)
    }

    /// The folder was only where it happened to be running.
    func testAProgramThatDidNotAskForAFolderComesBackWithoutIt() throws {
        open(program: nil)
        let programs = try startProcesses()
        start("nvim")
        report(programs.outer, ResumableProgram(arguments: ["nvim", "-S", "/s.vim"], folder: nil))
        let saved = try XCTUnwrap(pane.program), folder = FileManager.default.currentDirectoryPath
        surfaces = []
        open(program: saved) { $0 == folder ? "/p" : $0 }
        surfaces[0].onEvent?(.signal(.ready))
        controller.resume(pane.id)
        XCTAssertEqual(written, "/p\0nvim\0-S\0/s.vim\0")
        surfaces = []
        open(program: saved)
        surfaces[0].onEvent?(.signal(.ready))
        controller.resume(pane.id)
        XCTAssertEqual(written, "\(folder)\0nvim\0-S\0/s.vim\0")
    }

    // MARK: What programs say

    func testOnlyProgramsOfTheTerminalCount() throws {
        open(program: nil)
        let programs = try startProcesses()
        report(programs.outer, codex)
        XCTAssertNil(pane.program, "nenhum comando está rodando")
        start("codex")
        for stranger in [getpid(), 1, pid_t.max] { report(stranger, codex) }
        XCTAssertNil(pane.program)
        report(programs.outer, codex)
        XCTAssertEqual(pane.program, codex)
    }

    /// The button of a desk that was just opened has nothing to do with it.
    func testAReportThatDoesNotCountLeavesTheSavedProgram() throws {
        open(program: codex)
        let programs = try startProcesses()
        report(programs.outer, nil)
        report(pid_t.max, nvim)
        XCTAssertEqual(pane.program, codex)
    }

    func testAnEarlierReportDoesNotReplaceALaterOne() throws {
        open(program: nil)
        let programs = try startProcesses()
        start("codex")
        report(programs.outer, time: 10, codex)
        report(programs.outer, time: 9, nvim)
        report(programs.outer, time: 9, nil)
        XCTAssertEqual(pane.program, codex)
        report(programs.outer, time: 10, nvim)
        XCTAssertEqual(pane.program, nvim)
    }

    func testOnlyTheOwnerTakesItsRequestBack() throws {
        open(program: nil)
        let programs = try startProcesses()
        start("codex")
        report(programs.outer, codex)
        report(programs.other, nil)
        XCTAssertEqual(pane.program, codex)
        report(programs.outer, nil)
        XCTAssertNil(pane.program)
    }

    // MARK: Programs inside others

    func testAProgramInsideAnotherOneDoesNotTakeItsPlace() throws {
        open(program: nil)
        let programs = try startProcesses()
        start("codex")
        report(programs.inner, nvim)
        XCTAssertEqual(pane.program, nvim, "o de fora ainda não disse nada")
        report(programs.outer, codex)
        report(programs.inner, time: 2, nvim)
        XCTAssertEqual(pane.program, codex)
        report(programs.inner, time: 3, nil)
        XCTAssertEqual(pane.program, codex)
    }

    /// Claude Code does not ask to be brought back, but the app knows how.
    func testAProgramInsideClaudeDoesNotReplaceTheConversation() throws {
        open(program: nil)
        let programs = try startProcesses()
        start("claude")
        report(programs.inner, nvim)
        XCTAssertNil(pane.program)
        XCTAssertEqual(pane.resume, .conversation(id: nil))
        report(programs.outer, codex)
        XCTAssertEqual(pane.program, codex, "este foi aberto pelo próprio shell")
    }

    func testAProgramInsideClaudeDoesNotCountAfterASuspension() throws {
        open(program: nil)
        let programs = try startProcesses()
        start("claude")
        finish(exitCode: 146)
        start("fg")
        report(programs.inner, nvim)
        XCTAssertNil(pane.program)
        report(programs.outer, codex)
        XCTAssertEqual(pane.program, codex)
    }

    // MARK: Right after coming back

    func testOthersCannotForgetAProgramThatJustCameBack() throws {
        open(program: codex)
        let programs = try startProcesses()
        start(resumeProgramCommand)
        report(pid_t.max, nvim)
        report(programs.inner, nil)
        report(programs.inner, time: 2, nvim)
        XCTAssertEqual(pane.program, codex)
        report(programs.outer, nil)
        XCTAssertNotEqual(pane.program, codex, "ele mesmo pode desistir")
    }

    /// Some programs are opened by a small script, so they are not right below the shell.
    func testAProgramOpenedByAScriptSpeaksForItselfAfterComingBack() throws {
        open(program: codex)
        let programs = try startProcesses(), newer = ResumableProgram(arguments: ["/bin/codex", "resume", "outra"], folder: "/p")
        start(resumeProgramCommand)
        report(programs.inner, newer)
        XCTAssertEqual(pane.program, newer)
    }

    /// Without arguments to look at, the name of the process tells it.
    func testAProgramOpenedByAScriptTakesItsRequestBackAfterComingBack() throws {
        open(program: ResumableProgram(arguments: ["/bin/sleep", "30"], folder: "/p"))
        let programs = try startProcesses()
        start(resumeProgramCommand)
        report(programs.inner, nil)
        XCTAssertNil(pane.program)
    }

    func testAProgramThatCameBackAndEndedIsForgotten() throws {
        open(program: codex)
        _ = try startProcesses()
        start(resumeProgramCommand)
        finish()
        XCTAssertNil(pane.program)
    }

    func testAPrivateProgramStaysPrivateAfterBeingSuspended() throws {
        open(program: nil, resume: nil)
        let programs = try startProcesses()
        start(" codex --chave segredo")
        finish(exitCode: 146)
        start("fg")
        report(programs.outer, codex)
        report(programs.inner, nvim)
        XCTAssertNil(pane.program)
        finish()
        start("make")
        report(programs.outer, time: 2, codex)
        XCTAssertNil(pane.program, "continua aberto em segundo plano")
    }
}
