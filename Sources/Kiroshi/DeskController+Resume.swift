import Foundation
import KiroshiCore
import KiroshiSystem

/// Running again what was running, pausing and quitting.
extension DeskController {
    /// Title of the button over a terminal. Nil when there is nothing to offer.
    func resumeTitle(_ id: UUID) -> String? {
        guard let session = sessions[id], !session.activity.isRunning, session.programs.owners.isEmpty else { return nil }
        return programToResume(id)?.buttonTitle ?? desk.pane(id)?.resume?.buttonTitle ?? (session.isPaused ? "Abrir terminal" : nil)
    }

    /// The whole command behind the button, when its title does not say it.
    func resumeDetail(_ id: UUID) -> String? {
        programToResume(id)?.commandText
    }

    /// Gives the keyboard back to the last terminal used, if it is in view and not behind another.
    func focusLastUsed() {
        let used = desk.panes.filter { $0.lastUsed > 0 }
        guard let last = used.max(by: { $0.lastUsed < $1.lastUsed }), !desk.isCovered(last.id) else { return }
        let zoom = desk.camera.zoom
        let visibleSize = CGSize(width: viewport.width / zoom, height: viewport.height / zoom)
        if CGRect(origin: desk.camera.origin, size: visibleSize).intersects(last.frame) { activate(last.id) }
    }

    func resume(_ id: UUID) {
        runAgain(id)
        activate(id)
    }

    func canResume(groupID: UUID) -> Bool {
        desk.panes(in: groupID).contains { resumeTitle($0.id) != nil }
    }

    func canPause(groupID: UUID) -> Bool {
        desk.panes(in: groupID).contains { sessions[$0.id]?.isPaused == false }
    }

    func resumeAll(groupID: UUID) {
        desk.panes(in: groupID).map(\.id).filter { resumeTitle($0) != nil }.forEach(runAgain)
    }

    func pause(_ id: UUID) {
        pause([id])
    }

    func pause(groupID: UUID) {
        pause(desk.panes(in: groupID).map(\.id))
    }

    /// Ends the shells and keeps the terminals, each with a button to come back.
    private func pause(_ ids: [UUID]) {
        let shells = ids.compactMap { sessions[$0] }.compactMap(stop)
        Task { await endShells(shells) }
    }

    /// What would be lost by quitting, as shown to the user.
    var runningCommands: [String] {
        desk.panes.compactMap { pane in
            guard let session = sessions[pane.id] else { return nil }
            if let command = session.runningCommand {
                let text = command == resumeProgramCommand ? pane.program?.commandText : command
                return "\(pane.title): \(singleLine(text ?? command))"
            }
            return session.isBusy ? pane.title : nil
        }
    }

    func endAll() async {
        await endShells(sessions.values.compactMap(stop))
    }

    private func runAgain(_ id: UUID) {
        guard let pane = desk.pane(id), let session = sessions[id], resumeTitle(id) != nil else { return }
        let program = programToResume(id)
        if let program, !handOver(program, to: session) { return }
        let command = program == nil ? commandLine(toResume: pane) : resumeProgramCommand
        if session.isPaused {
            startSession(pane, running: command)
        } else if let command {
            run(command, in: session)
        }
    }

    private func commandLine(toResume pane: Pane) -> String? {
        guard case .conversation(let known) = pane.resume else { return pane.resume?.commandLine }
        return ResumeAction.conversation(id: conversation(pane.id)?.sessionID ?? known).commandLine
    }
}

/// All at the same time, so many terminals take no longer than one.
func endShells(_ shells: [EndingShell]) async {
    await withTaskGroup { group in
        for shell in shells { group.addTask { await shell.end(gracePeriod: .seconds(3)) } }
    }
}
