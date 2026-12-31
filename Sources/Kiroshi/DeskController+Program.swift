import Foundation
import KiroshiCore
import KiroshiSystem
import os

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "desk")

/// Programs that say by themselves how to bring them back.
extension DeskController {
    func programToResume(_ id: UUID) -> ResumableProgram? {
        sessions[id]?.programFile == nil ? nil : desk.pane(id)?.program
    }

    func follow(_ report: ResumeReport, in session: PaneSession) {
        guard let process = session.surface.process, let owner = process.owner(report.owner) else { return }
        let line = process.owners(downTo: owner), speaksForReturning = speaksForReturning(report, from: owner, line: line, in: session)
        guard speaksForReturning || accepts(owner, line: line, in: session), session.takesTurn(report) else { return }
        if speaksForReturning { session.programs.returning = nil }
        let program = report.program.map { program in
            let lastFolder = program.folder == nil ? process.folder(of: owner.process) : nil
            return ResumableProgram(arguments: program.arguments, folder: program.folder, lastFolder: lastFolder)
        }
        session.programs.save(program, of: owner)
        showProgram(of: session)
    }

    /// A program that was brought back may be opened by a script, and then only the name tells it from what runs inside it.
    private func speaksForReturning(
        _ report: ResumeReport, from owner: ProgramOwner, line: [ProgramOwner], in session: PaneSession
    ) -> Bool {
        guard let returning = session.programs.returning, isInFront(owner, in: session),
              returning.owner.map(line.contains) ?? true
        else { return false }
        let name = report.program?.name ?? session.surface.process?.name(of: owner.process)
        return isOpenedByShell(owner, in: session) || returning.program.name == name
    }

    private func accepts(_ owner: ProgramOwner, line: [ProgramOwner], in session: PaneSession) -> Bool {
        if session.programs.owners.contains(owner) { return true }
        guard let command = session.runningCommand, !isPrivate(command), isInFront(owner, in: session),
              !line.contains(where: { session.programs.command(of: $0) == .hidden })
        else { return false }
        return !isInsideKnownProgram(owner, line: line, in: session)
    }

    /// The app already knows how to bring back what the shell opened, and this is something else that runs inside it.
    private func isInsideKnownProgram(_ owner: ProgramOwner, line: [ProgramOwner], in session: PaneSession) -> Bool {
        if let returning = session.programs.returning { return returning.owner.map(line.contains) ?? true }
        let isConversation = isConversation(desk.pane(session.paneID)?.resume)
            || line.contains { session.programs.command(of: $0) == .conversation }
        return isConversation && !isOpenedByShell(owner, in: session)
    }

    private func isConversation(_ action: ResumeAction?) -> Bool {
        if case .conversation = action { true } else { false }
    }

    private func isOpenedByShell(_ owner: ProgramOwner, in session: PaneSession) -> Bool {
        session.surface.process?.isOpenedByShell(owner.process) == true
    }

    func followCommandStart(_ typed: String, in session: PaneSession) {
        if typed == resumeProgramCommand {
            session.programs.returning = desk.pane(session.paneID)?.program.map { .init(program: $0) }
        }
        showProgram(of: session)
    }

    /// What the command left open is not over: it may be suspended or in the background.
    /// - Parameters:
    ///   - command: nil when it is not known.
    ///   - action: how the app would bring the command back.
    func followCommandEnd(_ command: String?, action: ResumeAction?, in session: PaneSession) {
        let process = session.surface.process
        let open = (process?.programs ?? []).compactMap { process?.owner($0) }
        let isHidden = command.map(isPrivate) ?? false
        let new = session.programs.noteLeftOpen(open, by: isHidden ? .hidden : isConversation(action) ? .conversation : .ordinary)
        if let returning = session.programs.returning, returning.owner == nil {
            // To suspend a function the shell opens a copy of itself, which is suspended too but started later.
            let owner = new.filter { process?.isSuspended($0.process) == true }.min { $0.start < $1.start }
            session.programs.returning = owner.map { .init(program: returning.program, owner: $0) }
        }
        updatePrograms(in: session)
    }

    /// To be asked before the desk is saved for the last time.
    func checkPrograms() {
        sessions.values.forEach(checkPrograms)
    }

    /// Nobody says that a program was killed, nor which one came to the front.
    func checkPrograms(in session: PaneSession) {
        if !session.programs.owners.isEmpty { updatePrograms(in: session) }
    }

    private func updatePrograms(in session: PaneSession) {
        let process = session.surface.process
        session.programs.forgetEnded { process?.start(of: $0.process) == $0.start }
        showProgram(of: session)
    }

    private func showProgram(of session: PaneSession) {
        let program = session.programs.inFront { isInFront($0, in: session) } line: { owner in
            session.surface.process?.owners(downTo: owner) ?? []
        }
        setProgram(program, of: session)
    }

    /// With no command running, any program left open may be the next one to be used.
    private func isInFront(_ owner: ProgramOwner, in session: PaneSession) -> Bool {
        session.runningCommand == nil || session.surface.process?.isInFront(owner.process) == true
    }

    /// Leaves the program where the shell will look for it. False when it cannot be resumed.
    func handOver(_ program: ResumableProgram, to session: PaneSession) -> Bool {
        guard let folder = folder(toResume: program, in: session) else {
            setProgram(nil, of: session)
            return false
        }
        do {
            try session.programFile?.write(program.arguments, folder: folder)
            return true
        } catch {
            logger.error("Não consegui entregar o programa ao shell: \(error.localizedDescription, privacy: .public)")
            notify("Não consegui retomar \(program.name).")
            return false
        }
    }

    /// Only a folder that the program asked for has to be there.
    private func folder(toResume program: ResumableProgram, in session: PaneSession) -> String? {
        guard let folder = program.folder else {
            return (program.lastFolder ?? desk.pane(session.paneID)?.folder).map(existingFolder)
        }
        guard existingFolder(folder) == folder else {
            notify("A pasta \((folder as NSString).lastPathComponent) não existe mais, então não dá para retomar \(program.name).")
            return nil
        }
        return folder
    }
}

private extension ShellProcess {
    /// Nil when it does not run in this terminal.
    func owner(_ process: pid_t) -> ProgramOwner? {
        start(of: process).map { ProgramOwner(process: process, start: $0) }
    }

    func owners(downTo owner: ProgramOwner) -> [ProgramOwner] {
        line(to: owner.process).compactMap(self.owner)
    }
}
