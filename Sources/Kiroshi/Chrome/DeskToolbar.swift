import AppKit
import KiroshiCore

/// The bar at the top of the window.
final class DeskToolbar: NSObject, NSToolbarDelegate {
    private static let order: [NSToolbarItem.Identifier] = [
        .toggleSidebar, .sidebarTrackingSeparator, .newTerminal, .waiting, .flexibleSpace, .showAll, .zoomOut, .zoomLevel, .zoomIn, .theme,
    ]

    let toolbar = NSToolbar(identifier: "Mesa")
    private let controller: DeskController
    private let newTerminalFiller: MenuFiller
    private let zoomLevel = NSTextField(labelWithString: "100%")
    private let waitingButton = WaitingButton(action: #selector(DeskWindowController.goToNextWaiting(_:)))
    private let themeItem = NSToolbarItem(itemIdentifier: .theme)

    init(controller: DeskController) {
        self.controller = controller
        newTerminalFiller = MenuFiller { newTerminalItems(controller, in: controller.currentGroupID) }
        super.init()
        zoomLevel.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        zoomLevel.alignment = .center
        zoomLevel.widthAnchor.constraint(equalToConstant: 46).isActive = true
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        keepUpdated { [weak self] in
            guard let self else { return }
            zoomLevel.stringValue = "\(Int((self.controller.desk.camera.zoom * 100).rounded()))%"
        }
        keepUpdated { [weak self] in
            guard let self else { return }
            waitingButton.show(count: waitingCount(self.controller.statuses))
        }
    }

    func show(_ palette: Palette) {
        // The button says what a click will do.
        themeItem.title = palette.isDark ? "Tema claro" : "Tema escuro"
        waitingButton.apply(palette)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.order
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        Self.order
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier identifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch identifier {
        case .newTerminal: newTerminalItem()
        case .waiting: item(.waiting, "Esperando você", view: waitingButton)
        case .showAll: button(.showAll, "Ver tudo", #selector(DeskWindowController.showAll(_:)), help: "Mostrar a mesa inteira (⌘0)")
        case .zoomOut: button(.zoomOut, symbol: "minus.magnifyingglass", "Diminuir zoom", #selector(DeskWindowController.zoomOut(_:)))
        case .zoomIn: button(.zoomIn, symbol: "plus.magnifyingglass", "Aumentar zoom", #selector(DeskWindowController.zoomIn(_:)))
        case .zoomLevel: item(.zoomLevel, "Zoom", view: zoomLevel)
        case .theme: configuredThemeItem()
        default: nil
        }
    }

    private func newTerminalItem() -> NSToolbarItem {
        let item = NSMenuToolbarItem(itemIdentifier: .newTerminal)
        item.image = NSImage(systemSymbolName: "plus", accessibilityDescription: "Novo terminal")
        item.label = "Novo terminal"
        item.toolTip = "Novo terminal (⌘T)"
        item.showsIndicator = false
        let menu = NSMenu()
        menu.delegate = newTerminalFiller
        item.menu = menu
        return item
    }

    private func item(_ identifier: NSToolbarItem.Identifier, _ label: String, view: NSView) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.view = view
        item.label = label
        return item
    }

    private func configuredThemeItem() -> NSToolbarItem {
        themeItem.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: nil)
        themeItem.label = "Tema"
        themeItem.toolTip = "Trocar entre claro e escuro"
        themeItem.isBordered = true
        themeItem.action = #selector(DeskWindowController.toggleTheme(_:))
        return themeItem
    }

    private func button(
        _ identifier: NSToolbarItem.Identifier,
        symbol: String? = nil,
        _ title: String,
        _ action: Selector,
        help: String? = nil
    ) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: identifier)
        if let symbol {
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        } else {
            item.title = title
        }
        item.label = title
        item.toolTip = help ?? title
        item.isBordered = true
        item.action = action
        return item
    }
}

private extension NSToolbarItem.Identifier {
    static let newTerminal = Self("newTerminal")
    static let waiting = Self("waiting")
    static let showAll = Self("showAll")
    static let zoomOut = Self("zoomOut")
    static let zoomLevel = Self("zoomLevel")
    static let zoomIn = Self("zoomIn")
    static let theme = Self("theme")
}
