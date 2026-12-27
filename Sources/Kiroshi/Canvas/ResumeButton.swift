import AppKit

/// Offers to run again what was running in a terminal.
final class ResumeButton: NSButton {
    private static let margin: CGFloat = 14
    private static let height: CGFloat = 32
    private static let padding: CGFloat = 16

    private let run: () -> Void
    private var palette = Palette.light

    init(run: @escaping () -> Void) {
        self.run = run
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = Self.height / 2
        cell?.lineBreakMode = .byTruncatingTail
        target = self
        action = #selector(choose)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// - Parameters:
    ///   - text: nil hides the button.
    ///   - detail: shown when the pointer rests on the button. Nil shows the text, which may not fit.
    func show(_ text: String?, detail: String?, in area: CGRect) {
        isHidden = text == nil
        toolTip = detail ?? text
        guard let text, text != title else { return }
        title = text
        updateTitle()
        place(in: area)
    }

    func apply(_ palette: Palette) {
        self.palette = palette
        layer?.backgroundColor = palette.ink.cgColor
        updateTitle()
    }

    /// Centered at the bottom, where a terminal that has just opened is still empty.
    func place(in area: CGRect) {
        let width = min((attributedTitle.size().width + Self.padding * 2).rounded(.up), area.width - Self.margin * 2)
        frame = CGRect(
            x: ((area.width - width) / 2).rounded(), y: area.height - Self.height - Self.margin,
            width: max(0, width), height: Self.height
        )
    }

    private func updateTitle() {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        style.alignment = .center
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: palette.panel, .paragraphStyle: style,
        ])
    }

    @objc private func choose() {
        run()
    }
}
