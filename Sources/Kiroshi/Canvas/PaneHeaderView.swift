import AppKit
import KiroshiCore

final class PaneHeaderView: NSView {
    private static let padding: CGFloat = 14
    private static let gap: CGFloat = 8

    private let title = NSTextField(labelWithString: "")
    private let folder = NSTextField(labelWithString: "")
    private let status = StatusLabel()
    private let menuButton = NSButton()
    private let showMenu: (NSView) -> Void

    /// - Parameter showMenu: receives the button the menu opens from.
    init(showMenu: @escaping (NSView) -> Void) {
        self.showMenu = showMenu
        super.init(frame: .zero)
        menuButton.image = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "Opções do terminal")
        menuButton.isBordered = false
        menuButton.toolTip = "Opções do terminal"
        menuButton.target = self
        menuButton.action = #selector(openMenu)
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        folder.font = .systemFont(ofSize: 14)
        folder.lineBreakMode = .byTruncatingMiddle
        [title, folder, status, menuButton].forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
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
        menuButton.contentTintColor = palette.secondary
    }

    @objc private func openMenu() {
        showMenu(menuButton)
    }

    override func layout() {
        super.layout()
        menuButton.frame = CGRect(x: bounds.width - bounds.height, y: 0, width: bounds.height, height: bounds.height)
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
        return hit.isDescendant(of: menuButton) ? menuButton : self
    }
}
