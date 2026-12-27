import AppKit

/// Says what just happened, with a way back, and leaves by itself.
final class NoticeView: NSView {
    private static let maximumTextWidth: CGFloat = 560
    private static let margin: CGFloat = 20

    private let controller: DeskController
    private let message = NSTextField(wrappingLabelWithString: "")
    private let undoButton = NSButton(title: "Desfazer", target: nil, action: nil)
    private let content: NSStackView
    private var shownID: UUID?
    private var dismissal: Timer?

    init(controller: DeskController) {
        self.controller = controller
        content = NSStackView(views: [message, undoButton])
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.borderWidth = 1
        message.font = .systemFont(ofSize: 13)
        message.isSelectable = false
        undoButton.isBordered = false
        undoButton.target = self
        undoButton.action = #selector(undo)
        content.spacing = 12
        content.edgeInsets = NSEdgeInsets(top: 9, left: 14, bottom: 9, right: 14)
        addSubview(content)
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        dismissal?.invalidate()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func show(_ notice: Notice?) {
        guard shownID != notice?.id else { return }
        shownID = notice?.id
        dismissal?.invalidate()
        isHidden = notice == nil
        guard let notice else { return }
        message.stringValue = notice.text
        undoButton.isHidden = !notice.canUndo
        superview?.needsLayout = true
        announce(notice.text)
        dismissal = .scheduledTimer(withTimeInterval: Self.readingTime(of: notice.text), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.controller.dismissNotice() }
        }
    }

    func apply(_ palette: Palette) {
        layer?.backgroundColor = palette.panel.cgColor
        layer?.borderColor = palette.line.cgColor
        message.textColor = palette.ink
        undoButton.attributedTitle = NSAttributedString(string: undoButton.title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: palette.ink,
        ])
    }

    /// Centered at the bottom of the desk.
    func place(in area: CGRect) {
        let undoWidth = undoButton.isHidden ? 0 : undoButton.fittingSize.width + content.spacing
        let room = area.width - Self.margin * 2 - content.edgeInsets.left - content.edgeInsets.right - undoWidth
        message.preferredMaxLayoutWidth = max(0, min(Self.maximumTextWidth, room))
        let size = content.fittingSize
        let corner = CGPoint(x: ((area.width - size.width) / 2).rounded(), y: area.height - size.height - Self.margin)
        frame = CGRect(origin: corner, size: size)
        content.frame = bounds
    }

    private static func readingTime(of text: String) -> TimeInterval {
        max(5, Double(text.count) / 10)
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [
            .announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue,
        ])
    }

    @objc private func undo() {
        controller.undo()
    }
}
