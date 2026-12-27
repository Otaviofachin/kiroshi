import AppKit
import KiroshiCore
import SwiftUI

/// The window and every command that comes from the menus or the bar.
final class DeskWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    private static let zoomStep: CGFloat = 1.25

    private let controller: DeskController
    private let toolbar: DeskToolbar
    private let deskUndo: DeskUndoManager
    private let quit: () -> Void
    private var appearanceObservation: NSKeyValueObservation?

    init(controller: DeskController, quit: @escaping () -> Void = { NSApp.terminate(nil) }) {
        self.controller = controller
        self.quit = quit
        toolbar = DeskToolbar(controller: controller)
        deskUndo = DeskUndoManager(controller: controller)
        super.init(window: Self.makeWindow())
        // Before the content, which asks for the undo manager as soon as it arrives. The window never asks twice.
        window?.delegate = self
        fillWindow()
        window?.toolbar = toolbar.toolbar
        controller.confirmClosing = { [weak self] in await self?.confirmClosing($0) ?? false }
        controller.askName = { [weak self] question in
            await self?.window?.ask { NameForm(question: question, finish: $0) }
        }
        controller.askShortcut = { [weak self] shortcut in
            await self?.window?.ask { ShortcutForm(shortcut: shortcut, finish: $0) }
        }
        keepUpdated { [weak self] in
            guard let self else { return }
            window?.appearance = self.controller.desk.theme.appearance
        }
        appearanceObservation = window?.observe(\.effectiveAppearance, options: .initial) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.showTheme() }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    /// The list of terminals beside the desk.
    private static func makeContent(_ controller: DeskController) -> NSViewController {
        let sidebar = NSSplitViewItem(sidebarWithViewController: NSHostingController(rootView: SidebarView(controller: controller)))
        sidebar.minimumThickness = 220
        sidebar.maximumThickness = 360
        let deskController = NSViewController()
        deskController.view = DeskView(controller: controller)
        let desk = NSSplitViewItem(viewController: deskController)
        desk.minimumThickness = 420
        let content = NSSplitViewController()
        content.splitViewItems = [sidebar, desk]
        content.splitView.autosaveName = "Lista"
        return content
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 800),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Kiroshi"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 640, height: 420)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .line
        window.toolbarStyle = .unified
        window.tabbingMode = .disallowed
        return window
    }

    private func fillWindow() {
        window?.contentViewController = Self.makeContent(controller)
        window?.setContentSize(NSSize(width: 1280, height: 800))
        window?.center()
        window?.setFrameAutosaveName("Mesa")
    }

    private var palette: Palette { .current(for: window?.effectiveAppearance ?? NSApp.effectiveAppearance) }

    private func showTheme() {
        window?.backgroundColor = palette.panel
        toolbar.show(palette)
    }

    private func confirmClosing(_ pane: Pane) async -> Bool {
        guard let window else { return false }
        let alert = NSAlert()
        alert.messageText = "Fechar \"\(pane.title)\"?"
        alert.informativeText = "O comando em execução será encerrado."
        alert.addButton(withTitle: "Fechar terminal")
        alert.addButton(withTitle: "Cancelar")
        return await alert.beginSheetModal(for: window) == .alertFirstButtonReturn
    }

    /// Quitting may still be given up on, so the window stays until then.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        quit()
        return false
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        deskUndo
    }

    // MARK: Commands

    @objc func newTerminal(_ sender: NSObject?) {
        controller.openPane(in: controller.currentGroupID)
    }

    @objc func reopenLastClosed(_ sender: NSObject?) {
        controller.reopenLastClosed()
    }

    @objc func closeTerminal(_ sender: NSObject?) {
        controller.focusedPaneID.map(controller.requestClose)
    }

    @objc func toggleEnlarged(_ sender: NSObject?) {
        controller.focusedPaneID.map(controller.toggleEnlarged)
    }

    @objc func showAll(_ sender: NSObject?) {
        controller.showAll()
    }

    @objc func goToNextWaiting(_ sender: NSObject?) {
        controller.goToNextWaiting()
    }

    @objc func zoomIn(_ sender: NSObject?) {
        controller.zoom(by: Self.zoomStep, around: viewCenter)
    }

    @objc func zoomOut(_ sender: NSObject?) {
        controller.zoom(by: 1 / Self.zoomStep, around: viewCenter)
    }

    @objc func toggleTheme(_ sender: NSObject?) {
        controller.setTheme(palette.isDark ? .light : .dark)
    }

    @objc func followSystemTheme(_ sender: NSObject?) {
        controller.setTheme(.system)
    }

    private var viewCenter: CGPoint {
        CGPoint(x: controller.viewport.width / 2, y: controller.viewport.height / 2)
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(closeTerminal(_:)), #selector(toggleEnlarged(_:)):
            return controller.focusedPaneID != nil
        case #selector(reopenLastClosed(_:)):
            return !controller.desk.closedPanes.isEmpty
        case #selector(showAll(_:)):
            return !controller.desk.panes.isEmpty
        case #selector(goToNextWaiting(_:)):
            return waitingCount(controller.statuses) > 0
        case #selector(toggleTheme(_:)):
            item.title = palette.isDark ? "Tema claro" : "Tema escuro"
            return true
        case #selector(followSystemTheme(_:)):
            item.state = controller.desk.theme == .system ? .on : .off
            return true
        default:
            return true
        }
    }
}

func confirmQuitting(running commands: [String]) -> Bool {
    let alert = NSAlert()
    alert.messageText = "Sair do Kiroshi?"
    alert.informativeText = quitQuestion(running: commands)
    alert.addButton(withTitle: "Encerrar e sair")
    alert.addButton(withTitle: "Cancelar")
    return alert.runModal() == .alertFirstButtonReturn
}

func quitQuestion(running commands: [String]) -> String {
    let listed = commands.prefix(8).map { $0.count > 60 ? $0.prefix(59) + "…" : $0 }
    let others = commands.count > listed.count ? ["e mais \(commands.count - listed.count)"] : []
    return (["Estes comandos serão encerrados:", ""] + listed + others).joined(separator: "\n")
}
