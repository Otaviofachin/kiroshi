import AppKit
import KiroshiSystem
import os

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "app")

/// Nil when another copy has the desk, even after a warning that asks the user to close it.
func claimDesk(_ file: URL, warn: () -> Void) throws -> DeskLock? {
    if let lock = try DeskLock.take(file) { return lock }
    warn()
    return try DeskLock.take(file)
}

func openCopy(holding file: URL) -> NSRunningApplication? {
    DeskLock.holder(of: file).flatMap { NSRunningApplication(processIdentifier: $0) }
}

func warnAboutOpenCopy(at bundle: URL?) {
    NSApp.activate()
    let alert = NSAlert()
    alert.messageText = "O Kiroshi já está aberto"
    alert.informativeText = openCopyWarning(at: bundle)
    alert.runModal()
}

func openCopyWarning(at bundle: URL?) -> String {
    guard let bundle else { return "Para usar esta cópia, feche a outra antes." }
    let place = (bundle.path as NSString).abbreviatingWithTildeInPath
    return "A cópia aberta está em \(place). Para usar esta, feche a outra antes."
}

/// Brings the other copy to the front and quits.
func giveWay(toCopyAt bundle: URL?) {
    guard let bundle else { return NSApp.terminate(nil) }
    Task {
        do {
            // Like a click on the Dock, so a hidden or minimized window comes back too.
            _ = try await NSWorkspace.shared.openApplication(at: bundle, configuration: NSWorkspace.OpenConfiguration())
        } catch {
            logger.error("Não consegui mostrar a outra cópia: \(error.localizedDescription, privacy: .public)")
        }
        NSApp.terminate(nil)
    }
}
