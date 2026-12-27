import AppKit
import KiroshiCore

/// Summary of a terminal, shown when it is too far away to be read.
final class PaneCardView: NSView {
    private let title = NSTextField(labelWithString: "")
    private let status = StatusLabel()
    private let folder = NSTextField(labelWithString: "")
    private let output = NSTextField(labelWithString: "")

    /// Keeps the text the same size on screen whatever the zoom.
    var scale: CGFloat = 1 {
        didSet {
            guard scale != oldValue else { return }
            updateFonts()
            needsLayout = true
        }
    }

    var lastLine: String {
        get { output.stringValue }
        set { output.stringValue = newValue }
    }

    init() {
        super.init(frame: .zero)
        isHidden = true
        [title, folder, output].forEach { $0.lineBreakMode = .byTruncatingTail }
        lines.forEach(addSubview)
        updateFonts()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    private var lines: [NSView] { [title, status, folder, output] }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func show(title: String, folder: String, status: PaneStatus) {
        if self.status.show(status) { needsLayout = true }
        self.title.stringValue = title
        self.folder.stringValue = folder
    }

    func apply(_ palette: Palette) {
        title.textColor = palette.ink
        status.apply(palette)
        folder.textColor = palette.secondary
        output.textColor = palette.secondary
    }

    private func updateFonts() {
        title.font = .systemFont(ofSize: 14 * scale, weight: .semibold)
        status.scale = scale
        folder.font = .systemFont(ofSize: 13 * scale)
        output.font = .monospacedSystemFont(ofSize: 13 * scale, weight: .regular)
    }

    override func layout() {
        super.layout()
        var top = 10 * scale
        for line in lines {
            let height = line.intrinsicContentSize.height
            line.frame = CGRect(x: 12 * scale, y: top, width: max(0, bounds.width - 24 * scale), height: height)
            line.isHidden = top + height > bounds.height
            top += height + 3 * scale
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }
}
