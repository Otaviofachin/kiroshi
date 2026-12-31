import AppKit
import KiroshiCore

/// Runs a closure when its menu item is chosen. The item keeps it alive.
private final class MenuAction: NSObject, NSMenuItemValidation {
    private let isAvailable: Bool
    private let run: () -> Void

    init(isAvailable: Bool, run: @escaping () -> Void) {
        self.isAvailable = isAvailable
        self.run = run
    }

    @objc func choose(_ sender: NSMenuItem) {
        run()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        isAvailable
    }
}

private func item(_ title: String, isAvailable: Bool = true, _ run: @escaping () -> Void) -> NSMenuItem {
    let action = MenuAction(isAvailable: isAvailable, run: run)
    let item = NSMenuItem(title, #selector(MenuAction.choose(_:)))
    item.target = action
    item.representedObject = action
    return item
}

private func item(_ title: String, submenu items: [NSMenuItem]) -> NSMenuItem {
    let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
    item.submenu = NSMenu()
    item.submenu?.items = items
    return item
}

/// Fills a menu again each time it opens, because shortcuts and groups change.
final class MenuFiller: NSObject, NSMenuDelegate {
    private let makeItems: () -> [NSMenuItem]

    init(_ makeItems: @escaping () -> [NSMenuItem]) {
        self.makeItems = makeItems
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items = makeItems()
    }
}

/// What the + button offers, also used to open a terminal inside a group or at a point of the desk.
func newTerminalItems(_ controller: DeskController, in groupID: UUID?, near point: CGPoint? = nil) -> [NSMenuItem] {
    let shortcuts = controller.desk.shortcuts
    var items: [NSMenuItem] = [item("Terminal") { controller.openPane(in: groupID, near: point) }]
    items += shortcuts.map { shortcut in
        let opening = item(shortcut.name) { controller.openPane(running: shortcut, in: groupID, near: point) }
        opening.attributedTitle = titleWithCommand(shortcut)
        return opening
    }
    items += [.separator(), item("Criar atalho…") { controller.askForNewShortcut(in: groupID, near: point) }]
    if !shortcuts.isEmpty {
        items.append(item("Editar atalho", submenu: shortcuts.map { shortcut in
            item(shortcut.name + "…") { controller.askToEditShortcut(shortcut) }
        }))
    }
    return items + [
        .separator(),
        item("Reabrir o último fechado", isAvailable: !controller.desk.closedPanes.isEmpty) { controller.reopenLastClosed() },
    ]
}

private func titleWithCommand(_ shortcut: Shortcut) -> NSAttributedString {
    let title = NSMutableAttributedString(string: shortcut.name, attributes: [.font: NSFont.menuFont(ofSize: 0)])
    guard shortcut.command != shortcut.name else { return title }
    let command = shortcut.command.count > 40 ? shortcut.command.prefix(39) + "…" : shortcut.command
    title.append(NSAttributedString(string: "   " + command, attributes: [
        .font: NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular),
        .foregroundColor: NSColor.secondaryLabelColor,
    ]))
    return title
}

func paneMenu(_ id: UUID, _ controller: DeskController) -> NSMenu {
    let menu = NSMenu()
    let selection = controller.selection
    if selection.contains(id), selection.count > 1 {
        menu.items = [
            item("Criar grupo com \(selection.count) terminais…") { controller.askForNewGroup(with: Array(selection)) },
            item("Limpar seleção") { controller.clearSelection() },
        ]
        return menu
    }
    let isEnlarged = controller.enlargedPaneID == id
    menu.items = [item(isEnlarged ? "Voltar ao tamanho normal" : "Ampliar") { controller.toggleEnlarged(id) }, .separator()]
        + processItems(id, controller)
        + [.separator()]
        + groupingItems(id, controller)
        + stackingItems(id, controller)
        + [
            .separator(),
            item("Renomear…") { controller.askToRenamePane(id) },
            item("Duplicar") { controller.duplicatePane(id) },
            item("Fechar") { controller.requestClose(id) },
        ]
    return menu
}

private func processItems(_ id: UUID, _ controller: DeskController) -> [NSMenuItem] {
    let own = controller.resumeTitle(id) == nil
        ? item("Pausar") { controller.pause(id) }
        : item("Retomar") { controller.resume(id) }
    guard let groupID = controller.desk.pane(id)?.groupID, controller.desk.panes(in: groupID).count > 1 else { return [own] }
    return [own] + groupProcessItems(groupID, controller, pause: "Pausar todos do grupo", resume: "Retomar todos do grupo")
}

/// Both are offered while only some of the terminals are paused.
private func groupProcessItems(_ id: UUID, _ controller: DeskController, pause: String, resume: String) -> [NSMenuItem] {
    var items: [NSMenuItem] = []
    if controller.canPause(groupID: id) { items.append(item(pause) { controller.pause(groupID: id) }) }
    if controller.canResume(groupID: id) { items.append(item(resume) { controller.resumeAll(groupID: id) }) }
    return items
}

private func groupingItems(_ id: UUID, _ controller: DeskController) -> [NSMenuItem] {
    let current = controller.desk.pane(id)?.groupID
    let others = controller.desk.groups.filter { $0.id != current }.map { group in
        item("Mover para \(group.name)") { controller.movePane(id, to: group.id) }
    }
    return current == nil
        ? [item("Criar grupo…") { controller.askForNewGroup(with: [id]) }] + others
        : others + [item("Tirar do grupo") { controller.removeFromGroup(id) }]
}

/// Nothing to choose while no other terminal is over or under this one.
private func stackingItems(_ id: UUID, _ controller: DeskController) -> [NSMenuItem] {
    guard controller.enlargedPaneID == nil else { return [] }
    var items: [NSMenuItem] = []
    if controller.desk.isCovered(id) { items.append(item("Trazer para a frente") { controller.bringToFront(id) }) }
    if controller.desk.isCovering(id) { items.append(item("Enviar para trás") { controller.sendToBack(id) }) }
    return items.isEmpty ? [] : [.separator()] + items
}

func groupMenu(_ id: UUID, _ controller: DeskController) -> NSMenu {
    let menu = NSMenu()
    menu.items = [item("Novo terminal no grupo", submenu: newTerminalItems(controller, in: id))]
        + groupProcessItems(id, controller, pause: "Pausar tudo", resume: "Retomar tudo")
        + [
            .separator(),
            item("Renomear…") { controller.askToRenameGroup(id) },
            item("Desagrupar") { controller.ungroup(id) },
        ]
    return menu
}
