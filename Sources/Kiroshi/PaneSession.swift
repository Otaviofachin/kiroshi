import Foundation
import KiroshiCore
import KiroshiSystem
import Observation

/// A live terminal on the desk.
@Observable
final class PaneSession {
    /// Erases whatever is typed at the prompt.
    private static let eraseLine = "\u{15}"

    let paneID: UUID
    let surface: TerminalSurface
    /// Short name of the current folder, shown beside the title.
    private(set) var folderLabel = ""
    /// The shell is gone, but the terminal stays on the desk.
    private(set) var isPaused = false
    /// As typed, from the moment it is asked for until it ends.
    private(set) var runningCommand: String?
    @ObservationIgnored private(set) var startedAt = Date.distantPast
    @ObservationIgnored private var isReady = false
    @ObservationIgnored private var pendingCommand: String?
    /// How long a command waits for a shell that never says it is ready.
    @ObservationIgnored private let patience: Duration

    init(paneID: UUID, surface: TerminalSurface, patience: Duration = .seconds(5)) {
        self.paneID = paneID
        self.surface = surface
        self.patience = patience
    }

    var isBusy: Bool { !isPaused && surface.process?.isBusy == true }

    /// - Parameter command: typed as soon as the shell is ready.
    func start(_ launch: ShellLaunch, folder: String, running command: String? = nil, at date: Date) {
        startedAt = date
        pendingCommand = command
        runningCommand = command
        showFolder(folder)
        surface.start(launch, folder: folder)
        guard launch.hasIntegration else { return becomeReady() }
        Task { [weak self, patience] in
            try? await Task.sleep(for: patience)
            self?.becomeReady()
        }
    }

    /// The shell is waiting for a command.
    func becomeReady() {
        guard !isPaused else { return }
        isReady = true
        guard let command = pendingCommand else { return }
        pendingCommand = nil
        surface.send(command + "\r")
    }

    func run(_ command: String) {
        runningCommand = command
        guard isReady else { return pendingCommand = command }
        surface.send(Self.eraseLine + command + "\r")
    }

    func commandStarted(_ command: String) {
        runningCommand = command
    }

    func commandFinished() {
        runningCommand = nil
    }

    func showFolder(_ folder: String) {
        folderLabel = KiroshiCore.folderLabel(
            path: folder,
            home: NSHomeDirectory(),
            repositoryRoot: repositoryRoot(containing: folder)
        )
    }

    /// The shell ended by itself.
    func markPaused() {
        isPaused = true
        pendingCommand = nil
        runningCommand = nil
    }

    /// Nothing that happens from here on is reported. Returns the shell that still has to end.
    func stop() -> ShellProcess? {
        guard !isPaused else { return nil }
        surface.onEvent = nil
        markPaused()
        return surface.process
    }
}
