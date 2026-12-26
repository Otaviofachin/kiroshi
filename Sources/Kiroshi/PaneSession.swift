import Foundation
import KiroshiCore
import KiroshiSystem
import Observation

/// A live terminal on the desk.
@Observable
final class PaneSession {
    let paneID: UUID
    let surface: TerminalSurface
    /// Short name of the current folder, shown beside the title.
    private(set) var folderLabel = ""
    /// The shell is gone, but the terminal stays on the desk.
    private(set) var isPaused = false
    @ObservationIgnored private(set) var startedAt = Date.distantPast
    @ObservationIgnored private var pendingCommand: String?
    /// How long a command waits for a shell that never says it is ready.
    @ObservationIgnored private let patience: Duration

    init(paneID: UUID, surface: TerminalSurface, patience: Duration = .seconds(5)) {
        self.paneID = paneID
        self.surface = surface
        self.patience = patience
    }

    var isBusy: Bool { surface.process?.isBusy ?? false }

    /// - Parameter command: typed as soon as the shell is ready.
    func start(_ launch: ShellLaunch, folder: String, running command: String? = nil, at date: Date) {
        startedAt = date
        isPaused = false
        pendingCommand = command
        showFolder(folder)
        surface.start(launch, folder: folder)
        guard command != nil else { return }
        guard launch.hasIntegration else { return sendPendingCommand() }
        Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            self?.sendPendingCommand()
        }
    }

    func sendPendingCommand() {
        guard let command = pendingCommand else { return }
        pendingCommand = nil
        surface.send(command + "\r")
    }

    func showFolder(_ folder: String) {
        folderLabel = KiroshiCore.folderLabel(
            path: folder,
            home: NSHomeDirectory(),
            repositoryRoot: repositoryRoot(containing: folder)
        )
    }

    func pause() {
        isPaused = true
    }

    func end() async {
        await surface.process?.end(gracePeriod: .seconds(3))
    }
}
