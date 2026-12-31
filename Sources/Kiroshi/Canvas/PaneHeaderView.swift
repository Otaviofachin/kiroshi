import AppKit
import KiroshiCore

final class PaneHeaderView: NSView {
    private static let padding: CGFloat = 14
    private static let gap: CGFloat = 8
    private static let buttonWidth: CGFloat = 28
    /// Keeps the buttons clear of the corner that resizes.
    private static let buttonMargin: CGFloat = 8

    private let title = NSTextField(labelWithString: "")
    private let folder = NSTextField(labelWithString: "")
    private let status = StatusLabel()
    private let menuButton = NSButton()
    let closeButton = NSButton()
    private let showMenu: (NSView) -> Void
    private let close: () -> Void

    /// - Parameter showMenu: receives the button the menu opens from.
    init(showMenu: @escaping (NSView) -> Void, close: @escaping () -> Void) {
        self.showMenu = showMenu
        self.close = close
        super.init(frame: .zero)
        prepare(menuButton, symbol: "ellipsis", label: "Opções do terminal", action: #selector(openMenu))
        prepare(closeButton, symbol: "xmark", label: "Fechar terminal", action: #selector(closeTerminal))
        closeButton.toolTip = "Fechar terminal (⌘W)"
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        folder.font = .systemFont(ofSize: 14)
        folder.lineBreakMode = .byTruncatingMiddle
        [title, folder, status, menuButton, closeButton].forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private func prepare(_ button: NSButton, symbol: String, label: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        button.isBordered = false
        button.toolTip = label
        button.target = self
        button.action = action
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func show(title: String, folder: String, path: String, status: PaneStatus) {
        if self.status.show(status) { needsLayout = true }
        guard self.title.stringValue != title || self.folder.stringValue != folder || toolTip != path else { return }
        self.title.stringValue = title
        self.folder.stringValue = folder
        toolTip = path
        needsLayout = true
    }

    func apply(_ palette: Palette) {
        title.textColor = palette.ink
        folder.textColor = palette.secondary
        status.apply(palette)
        [menuButton, closeButton].forEach { $0.contentTintColor = palette.secondary }
    }

    @objc private func openMenu() {
        showMenu(menuButton)
    }

    @objc private func closeTerminal() {
        close()
    }

    override func layout() {
        super.layout()
        let button = CGSize(width: Self.buttonWidth, height: bounds.height)
        closeButton.frame = CGRect(origin: CGPoint(x: bounds.width - Self.buttonMargin - button.width, y: 0), size: button)
        menuButton.frame = CGRect(origin: CGPoint(x: closeButton.frame.minX - button.width, y: 0), size: button)
        let statusSize = status.intrinsicContentSize
        status.frame = CGRect(
            x: menuButton.frame.minX - statusSize.width, y: ((bounds.height - statusSize.height) / 2).rounded(),
            width: statusSize.width, height: statusSize.height
        )
        let room = max(0, status.frame.minX - Self.gap - Self.padding)
        let titleWidth = min(room, title.intrinsicContentSize.width)
        let folderWidth = min(max(0, room - titleWidth - Self.gap), folder.intrinsicContentSize.width)
        place(title, x: Self.padding, width: titleWidth)
        place(folder, x: Self.padding + titleWidth + Self.gap, width: folderWidth)
    }

    private func place(_ label: NSTextField, x: CGFloat, width: CGFloat) {
        let height = label.intrinsicContentSize.height
        let text = CGRect(x: x, y: ((bounds.height - height) / 2).rounded(), width: width, height: height)
        label.frame = label.frame(forAlignmentRect: text)
    }

    /// Labels are only text: clicks on them belong to the title bar.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return [menuButton, closeButton].first(where: hit.isDescendant) ?? self
    }
}
