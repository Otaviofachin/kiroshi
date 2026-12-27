import Foundation
import KiroshiCore
import KiroshiSystem

/// Running again what was running, pausing and quitting.
extension DeskController {
    /// Title of the button over a terminal. Nil when there is nothing to offer.
    func resumeTitle(_ id: UUID) -> String? {
        guard let session = sessions[id], session.runningCommand == nil else { return nil }
        return desk.pane(id)?.resume?.buttonTitle ?? (session.isPaused ? "Abrir terminal" : nil)
    }

    /// Gives the keyboard back to the last terminal used, if it is in view.
    func focusLastUsed() {
        let used = desk.panes.filter { $0.lastUsed > 0 }
        guard let last = used.max(by: { $0.lastUsed < $1.lastUsed }) else { return }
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

    /// Ends the shells and keeps the terminals, each with a button to come back.
    func pause(groupID: UUID) {
        let shells = desk.panes(in: groupID).compactMap { sessions[$0.id] }.compactMap(stop)
        Task { await endShells(shells) }
    }

    /// What would be lost by quitting, as shown to the user.
    var runningCommands: [String] {
        desk.panes.compactMap { pane in
            guard let session = sessions[pane.id] else { return nil }
            if let command = session.runningCommand { return "\(pane.title): \(singleLine(command))" }
            return session.isBusy ? pane.title : nil
        }
    }

    func endAll() async {
        await endShells(sessions.values.compactMap { $0.stop() })
    }

    private func runAgain(_ id: UUID) {
        guard let pane = desk.pane(id), let session = sessions[id], resumeTitle(id) != nil else { return }
        let command = commandLine(toResume: pane)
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
func endShells(_ shells: [ShellProcess]) async {
    await withTaskGroup { group in
        for shell in shells { group.addTask { await shell.end(gracePeriod: .seconds(3)) } }
    }
}
