import AppKit

final class PaneHeaderView: NSView {
    private static let padding: CGFloat = 14
    private static let gap: CGFloat = 8

    private let title = NSTextField(labelWithString: "")
    private let folder = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        folder.font = .systemFont(ofSize: 14)
        folder.lineBreakMode = .byTruncatingMiddle
        [title, folder].forEach(addSubview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func show(title: String, folder: String, path: String) {
        guard self.title.stringValue != title || self.folder.stringValue != folder || toolTip != path else { return }
        self.title.stringValue = title
        self.folder.stringValue = folder
        toolTip = path
        needsLayout = true
    }

    func apply(_ palette: Palette) {
        title.textColor = palette.ink
        folder.textColor = palette.secondary
    }

    override func layout() {
        super.layout()
        let room = max(0, bounds.width - Self.padding * 2)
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
        super.hitTest(point) == nil ? nil : self
    }
}
