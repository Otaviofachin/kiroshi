import AppKit

/// How many terminals need the user. A click goes to the next one.
final class WaitingButton: NSButton {
    private static let height: CGFloat = 28
    private var palette = Palette.light

    init(action: Selector) {
        super.init(frame: .zero)
        self.action = action
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        toolTip = "Ir ao próximo esperando você (⇧⌘A)"
        show(count: 0)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: attributedTitle.size().width.rounded(.up) + 24, height: Self.height)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func show(count: Int) {
        title = count == 0 ? "Nada esperando" : "\(count) esperando você"
        isEnabled = count > 0
        update()
    }

    func apply(_ palette: Palette) {
        self.palette = palette
        update()
    }

    private func update() {
        layer?.backgroundColor = isEnabled ? palette.accent.cgColor : nil
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: isEnabled ? .semibold : .regular),
            .foregroundColor: isEnabled ? palette.accentInk : palette.secondary,
        ])
        invalidateIntrinsicContentSize()
    }
}
