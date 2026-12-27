import AppKit
import KiroshiCore
import KiroshiSystem
import os

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "app")

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: DeskController?
    private var windowController: DeskWindowController?
    private var autosave: DeskAutosave?
    private var notifications: SystemNotifications?
    private var deskLock: DeskLock?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let support = SupportDirectory.standard, store = StateStore(file: support.state)
        // Before anything else, because even reading the desk may change its file.
        guard takeDesk(support.lock) else { return giveWay(toCopyAt: openCopy(holding: support.lock)?.bundleURL) }
        let opening = Opening(store.load(now: .now), home: NSHomeDirectory())
        let controller = makeController(opening.desk, support: support)
        self.controller = controller
        opening.notice.map { controller.notify($0) }
        autosave = DeskAutosave(controller: controller) { try store.save($0) }
        NSApp.mainMenu = makeMainMenu()
        windowController = DeskWindowController(controller: controller)
        windowController?.window?.makeKeyAndOrderFront(nil)
        controller.focusLastUsed()
        NSApp.activate()
        controller.isAppActive = NSApp.isActive
        startNotifying(about: controller)
        if opening.isFirst { addShortcutsForInstalledTools(to: controller) }
    }

    /// False only when another copy has it. Failing to find out is no reason not to open.
    private func takeDesk(_ file: URL) -> Bool {
        do {
            deskLock = try claimDesk(file) { warnAboutOpenCopy(at: openCopy(holding: file)?.bundleURL) }
            return deskLock != nil
        } catch {
            logger.error("Não consegui reservar a mesa: \(error.localizedDescription, privacy: .public)")
            return true
        }
    }

    private func makeController(_ desk: Desk, support: SupportDirectory) -> DeskController {
        let integration = isShellIntegrationEnabled(in: .standard) && installIntegration(in: support) ? support : nil
        return DeskController(
            desk: desk,
            launch: { shellLaunch(paneID: $0, environment: ProcessInfo.processInfo.environment, integration: integration) },
            existingFolder: { nearestExistingFolder(to: $0, home: NSHomeDirectory()) },
            conversation: { ConversationFile(support: support, paneID: $0) },
            makeSurface: { SwiftTermSurface() }
        )
    }

    private func startNotifying(about controller: DeskController) {
        notifications = SystemNotifications { [weak self] in self?.open($0) }
        guard let notifications else { return }
        connectNotifier(to: controller, post: notifications.post, withdraw: notifications.withdraw)
    }

    private func open(_ id: UUID) {
        NSApp.activate()
        windowController?.window?.makeKeyAndOrderFront(nil)
        controller?.focus(id)
    }

    private func addShortcutsForInstalledTools(to controller: DeskController) {
        let shell = shellLaunch(paneID: UUID(), environment: ProcessInfo.processInfo.environment, integration: nil)
        Task {
            controller.addShortcuts(forTools: await installedTools(["claude", "codex"], launch: shell))
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller?.isAppActive = true
    }

    func applicationDidResignActive(_ notification: Notification) {
        controller?.isAppActive = false
    }

    /// A copy without the desk quits by itself, after showing the one that has it.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        controller != nil
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let controller else { return .terminateNow }
        let running = controller.runningCommands
        guard running.isEmpty || confirmQuitting(running: running) else { return .terminateCancel }
        controller.checkPrograms()
        autosave?.finish()
        // Nothing is saved from here on, so another copy may open while the terminals end.
        deskLock = nil
        Task {
            await controller.endAll()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Terminals still work without it, but nothing is reported.
    private func installIntegration(in support: SupportDirectory) -> Bool {
        do {
            try installShellIntegration(in: support)
            return true
        } catch {
            logger.error("Não consegui instalar a integração do shell: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}

/// On unless turned off by hand, for a zsh setup that does not get along with it.
func isShellIntegrationEnabled(in defaults: UserDefaults) -> Bool {
    defaults.object(forKey: "shellIntegration") == nil || defaults.bool(forKey: "shellIntegration")
}
