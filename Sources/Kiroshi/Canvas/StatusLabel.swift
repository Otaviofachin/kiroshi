import AppKit
import KiroshiCore

/// What a terminal is doing, in words. Stands out when it needs the user and pulses while an agent works.
final class StatusLabel: NSView {
    private static let dotSize: CGFloat = 7
    private static let gap: CGFloat = 6

    private let label = NSTextField(labelWithString: "")
    private let dot = NSView()
    private var status = PaneStatus.idle
    private var palette = Palette.light

    var scale: CGFloat = 1 {
        didSet { if scale != oldValue { update() } }
    }

    var text: String { label.stringValue }

    init() {
        super.init(frame: .zero)
        dot.wantsLayer = true
        label.lineBreakMode = .byTruncatingTail
        [label, dot].forEach(addSubview)
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override var intrinsicContentSize: NSSize {
        NSSize(width: dotRoom + label.intrinsicContentSize.width, height: label.intrinsicContentSize.height)
    }

    /// Whether the size may have changed.
    func show(_ status: PaneStatus) -> Bool {
        guard status != self.status || label.stringValue.isEmpty else { return false }
        self.status = status
        update()
        return true
    }

    func apply(_ palette: Palette) {
        self.palette = palette
        update()
    }

    private var dotRoom: CGFloat { status == .working ? (Self.dotSize + Self.gap) * scale : 0 }

    private func update() {
        label.stringValue = status.label
        label.font = .systemFont(ofSize: 13 * scale, weight: status.needsYou ? .semibold : .regular)
        label.textColor = status.needsYou ? palette.accent : palette.secondary
        dot.isHidden = status != .working
        dot.layer?.backgroundColor = palette.secondary.cgColor
        dot.layer?.cornerRadius = Self.dotSize * scale / 2
        updatePulse()
        needsLayout = true
    }

    private func updatePulse() {
        let shouldPulse = status == .working && window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard shouldPulse != (dot.layer?.animation(forKey: "pulse") != nil) else { return }
        guard shouldPulse else { dot.layer?.removeAnimation(forKey: "pulse"); return }
        let pulse = CABasicAnimation(keyPath: "opacity")
        pulse.fromValue = 1
        pulse.toValue = 0.25
        pulse.duration = 0.7
        pulse.autoreverses = true
        pulse.repeatCount = .infinity
        dot.layer?.add(pulse, forKey: "pulse")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updatePulse()
    }

    override func layout() {
        super.layout()
        let size = Self.dotSize * scale
        dot.frame = CGRect(x: 0, y: ((bounds.height - size) / 2).rounded(), width: size, height: size)
        let text = CGRect(x: dotRoom, y: 0, width: max(0, bounds.width - dotRoom), height: bounds.height)
        label.frame = label.frame(forAlignmentRect: text)
    }
}
