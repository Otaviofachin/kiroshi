import Foundation
import KiroshiCore
import KiroshiSystem

/// What each terminal is doing and which one the user is looking at.
extension DeskController {
    var statuses: [UUID: PaneStatus] { sessions.mapValues(\.status) }

    func goToNextWaiting() {
        nextWaiting(in: desk, statuses: statuses, after: focusedPaneID).map(focus)
    }

    /// Ends what the terminal reports and returns the shell that still has to end.
    func stop(_ session: PaneSession) -> EndingShell? {
        checkPrograms(in: session)
        return reportingChange(of: session) { session.stop() }
    }

    func run(_ command: String, in session: PaneSession) {
        reportingChange(of: session) { session.run(command, at: now()) }
    }

    func note(_ event: PaneEvent, in session: PaneSession) {
        reportingChange(of: session) { session.note(event, at: now()) }
    }

    private func reportingChange<Result>(of session: PaneSession, _ change: () -> Result) -> Result {
        let earlier = session.status
        let result = change()
        if session.needsChecking { startCheckingProcesses() }
        if session.status != earlier { onStatusChange?(session.paneID, earlier, session.status) }
        return result
    }

    /// In focus, close enough to be read and with the app in front.
    func updateOpenPane() {
        let isReadable = enlargedPaneID != nil || !desk.camera.showsCards
        let open = isAppActive && isReadable ? focusedPaneID : nil
        guard open != openPaneID else { return }
        let earlier = openPaneID
        openPaneID = open
        if let session = earlier.flatMap({ sessions[$0] }) { note(.openChanged(false), in: session) }
        guard let session = open.flatMap({ sessions[$0] }) else { return }
        note(.openChanged(true), in: session)
        onOpen?(session.paneID)
    }

    /// The system knows whether something runs and in which folder, for shells that report nothing or stop doing it.
    func startCheckingProcesses() {
        guard processCheck == nil else { return }
        processCheck = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkProcesses() }
        }
    }

    private func checkProcesses() {
        for session in sessions.values where session.needsChecking {
            if session.noticeSilence() { forgetCommand(of: session) }
            checkPrograms(in: session)
            if !session.hasIntegration { askSystem(about: session) }
        }
        guard !sessions.values.contains(where: \.needsChecking) else { return }
        processCheck?.invalidate()
        processCheck = nil
    }

    private func askSystem(about session: PaneSession) {
        note(.busy(session.isBusy), in: session)
        if let folder = session.surface.process?.folder { changeFolder(of: session, to: folder) }
    }
}
