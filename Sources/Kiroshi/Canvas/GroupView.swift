import AppKit
import KiroshiCore

/// The area behind the terminals of a group, with its name on top. Only the name reacts to the mouse.
final class GroupView: NSView {
    private static let titleHeight: CGFloat = 30
    private static let cornerRadius: CGFloat = 16

    let groupID: UUID
    private let controller: DeskController
    private let area = CALayer()
    private let title = NSTextField(labelWithString: "")
    private var scale: CGFloat = 1
    private var dragStart: NSPoint?

    init(groupID: UUID, controller: DeskController) {
        self.groupID = groupID
        self.controller = controller
        super.init(frame: .zero)
        wantsLayer = true
        area.cornerRadius = Self.cornerRadius
        area.actions = ["position": NSNull(), "bounds": NSNull(), "borderWidth": NSNull()]
        layer?.addSublayer(area)
        title.lineBreakMode = .byTruncatingTail
        addSubview(title)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    // MARK: Drawing

    func show(name: String) {
        guard title.stringValue != name else { return }
        title.stringValue = name
        needsLayout = true
    }

    /// - Parameter outline: in desk coordinates, without the name.
    func show(_ outline: CGRect, scale: CGFloat) {
        self.scale = scale
        title.font = .systemFont(ofSize: 15 * scale, weight: .semibold)
        area.borderWidth = scale
        let titleHeight = Self.titleHeight * scale
        frame = CGRect(x: outline.minX, y: outline.minY - titleHeight, width: outline.width, height: outline.height + titleHeight)
        needsLayout = true
    }

    func apply(_ palette: Palette) {
        area.backgroundColor = palette.group.cgColor
        area.borderColor = palette.line.cgColor
        title.textColor = palette.ink
    }

    override func layout() {
        super.layout()
        let titleHeight = Self.titleHeight * scale
        area.frame = CGRect(x: 0, y: titleHeight, width: bounds.width, height: bounds.height - titleHeight)
        let size = title.intrinsicContentSize
        title.frame = title.frame(forAlignmentRect: CGRect(
            x: 2 * scale, y: titleHeight - size.height - 5 * scale,
            width: min(size.width, bounds.width - 4 * scale), height: size.height
        ))
    }

    // MARK: Moving the whole group

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = superview.map { convert(point, from: $0) } ?? point
        return title.frame.insetBy(dx: -6 * scale, dy: -5 * scale).contains(local) ? self : nil
    }

    override func cursorUpdate(with event: NSEvent) {
        let isOnTitle = title.frame.contains(convert(event.locationInWindow, from: nil))
        (isOnTitle ? NSCursor.arrow : .openHand).set()
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = event.locationInWindow
        controller.beginGesture()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        let zoom = controller.desk.camera.zoom
        controller.move(controller.desk.panes(in: groupID).map(\.id), by: CGSize(
            width: (event.locationInWindow.x - dragStart.x) / zoom,
            height: (dragStart.y - event.locationInWindow.y) / zoom
        ))
    }

    override func mouseUp(with event: NSEvent) {
        dragStart = nil
        controller.endGesture()
    }
}
