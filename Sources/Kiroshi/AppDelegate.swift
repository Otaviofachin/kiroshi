import AppKit
import KiroshiCore
import KiroshiSystem
import os

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "app")

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: DeskWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let integration = prepareShellIntegration()
        let controller = DeskController(
            desk: Desk(lastFolder: NSHomeDirectory()),
            launch: { shellLaunch(paneID: $0, environment: ProcessInfo.processInfo.environment, integration: integration) },
            makeSurface: { SwiftTermSurface() }
        )
        NSApp.mainMenu = makeMainMenu()
        windowController = DeskWindowController(controller: controller)
        windowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        addShortcutsForInstalledTools(to: controller)
    }

    private func addShortcutsForInstalledTools(to controller: DeskController) {
        let shell = shellLaunch(paneID: UUID(), environment: ProcessInfo.processInfo.environment, integration: nil)
        Task {
            controller.addShortcuts(forTools: await installedTools(["claude", "codex"], launch: shell))
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    /// Terminals still work without it, but nothing is reported.
    private func prepareShellIntegration() -> SupportDirectory? {
        let support = SupportDirectory.standard
        do {
            try installShellIntegration(in: support)
            return support
        } catch {
            logger.error("Não consegui instalar a integração do shell: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
