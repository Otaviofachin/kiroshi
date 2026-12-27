import AppKit

func makeMainMenu() -> NSMenu {
    let menu = NSMenu()
    menu.addSubmenu("Kiroshi", [
        NSMenuItem("Sobre o Kiroshi", #selector(NSApplication.orderFrontStandardAboutPanel(_:))),
        .separator(),
        NSMenuItem("Ocultar Kiroshi", #selector(NSApplication.hide(_:)), "h"),
        NSMenuItem("Ocultar Outros", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
        .separator(),
        NSMenuItem("Encerrar Kiroshi", #selector(NSApplication.terminate(_:)), "q"),
    ])
    menu.addSubmenu("Terminal", [
        NSMenuItem("Novo Terminal", #selector(DeskWindowController.newTerminal(_:)), "t"),
        NSMenuItem("Reabrir o Último Fechado", #selector(DeskWindowController.reopenLastClosed(_:)), "t", [.command, .shift]),
        .separator(),
        NSMenuItem("Ampliar ou Voltar", #selector(DeskWindowController.toggleEnlarged(_:)), "\r"),
        NSMenuItem("Fechar Terminal", #selector(DeskWindowController.closeTerminal(_:)), "w"),
    ])
    menu.addSubmenu("Editar", [
        NSMenuItem("Desfazer", Selector(("undo:")), "z"),
        .separator(),
        NSMenuItem("Copiar", #selector(NSText.copy(_:)), "c"),
        NSMenuItem("Colar", #selector(NSText.paste(_:)), "v"),
        NSMenuItem("Selecionar Tudo", #selector(NSText.selectAll(_:)), "a"),
    ])
    menu.addSubmenu("Visualizar", [
        NSMenuItem("Ir ao Próximo Esperando", #selector(DeskWindowController.goToNextWaiting(_:)), "a", [.command, .shift]),
        NSMenuItem("Ver Tudo", #selector(DeskWindowController.showAll(_:)), "0"),
        NSMenuItem("Aumentar Zoom", #selector(DeskWindowController.zoomIn(_:)), "+"),
        NSMenuItem("Diminuir Zoom", #selector(DeskWindowController.zoomOut(_:)), "-"),
        .separator(),
        NSMenuItem("Mostrar ou Ocultar a Lista", #selector(NSSplitViewController.toggleSidebar(_:)), "s", [.command, .control]),
        NSMenuItem("Tema escuro", #selector(DeskWindowController.toggleTheme(_:))),
        NSMenuItem("Seguir o Tema do Sistema", #selector(DeskWindowController.followSystemTheme(_:))),
        .separator(),
        NSMenuItem("Tela Cheia", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
    ])
    menu.addSubmenu("Janela", [
        NSMenuItem("Minimizar", #selector(NSWindow.performMiniaturize(_:)), "m"),
        NSMenuItem("Zoom", #selector(NSWindow.performZoom(_:))),
    ])
    return menu
}

extension NSMenuItem {
    convenience init(
        _ title: String,
        _ action: Selector,
        _ key: String = "",
        _ modifiers: NSEvent.ModifierFlags = .command
    ) {
        self.init(title: title, action: action, keyEquivalent: key)
        keyEquivalentModifierMask = modifiers
    }
}

extension NSMenu {
    func addSubmenu(_ title: String, _ items: [NSMenuItem]) {
        let submenu = NSMenu(title: title)
        items.forEach(submenu.addItem)
        let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        holder.submenu = submenu
        addItem(holder)
    }
}
