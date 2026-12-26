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

    init(paneID: UUID, surface: TerminalSurface) {
        self.paneID = paneID
        self.surface = surface
    }

    var isBusy: Bool { surface.process?.isBusy ?? false }

    func start(_ launch: ShellLaunch, folder: String, at date: Date) {
        startedAt = date
        isPaused = false
        showFolder(folder)
        surface.start(launch, folder: folder)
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
