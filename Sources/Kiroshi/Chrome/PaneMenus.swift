import AppKit

/// What the + button offers.
func makeNewTerminalMenu() -> NSMenu {
    let menu = NSMenu()
    menu.addItem(NSMenuItem("Terminal", #selector(DeskWindowController.newTerminal(_:))))
    menu.addItem(.separator())
    menu.addItem(NSMenuItem("Reabrir o último fechado", #selector(DeskWindowController.reopenLastClosed(_:))))
    return menu
}
