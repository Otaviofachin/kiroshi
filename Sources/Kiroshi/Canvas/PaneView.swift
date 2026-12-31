import AppKit
import KiroshiCore

/// One terminal on the desk: title, content, borders to resize and the card shown from afar.
final class PaneView: NSView {
    let session: PaneSession
    private let controller: DeskController
    private let content = ClippedView()
    private let header: PaneHeaderView
    private let card = PaneCardView()
    private let resumeButton: ResumeButton
    private let handles: [ResizeHandleView]

    private var palette = Palette.light
    private var chromeScale: CGFloat = 1
    private var isFocused = false
    private var isSelected = false
    private var showsCard = false
    private var resumeTitle: String?
    private var resumeDetail: String?
    private var drag: (location: NSPoint, hasMoved: Bool)?

    init(session: PaneSession, controller: DeskController) {
        self.session = session
        self.controller = controller
        header = PaneHeaderView(
            showMenu: { [paneID = session.paneID] button in
                paneMenu(paneID, controller).popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
            },
            close: { [paneID = session.paneID] in controller.requestClose(paneID) }
        )
        resumeButton = ResumeButton { [paneID = session.paneID] in controller.resume(paneID) }
        handles = ResizeHandleView.allEdges.map { ResizeHandleView(edges: $0, paneID: session.paneID, controller: controller) }
        super.init(frame: CGRect(origin: .zero, size: PaneMetrics.defaultSize))
        wantsLayer = true
        layer?.shadowOffset = CGSize(width: 0, height: 5)
        layer?.shadowRadius = 9
        addSubview(content)
        [session.surface.view, header, resumeButton, card].forEach(content.addSubview)
        handles.forEach(addSubview)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self
        ))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }

    // MARK: Drawing

    func show(_ pane: Pane, isFocused: Bool, isSelected: Bool, isEnlarged: Bool) {
        self.isFocused = isFocused
        self.isSelected = isSelected
        header.show(title: pane.title, folder: session.folderLabel, path: pane.folder, status: session.status)
        card.show(title: pane.title, folder: session.folderLabel, status: session.status)
        resumeTitle = controller.resumeTitle(pane.id)
        resumeDetail = controller.resumeDetail(pane.id)
        updateResumeButton()
        handles.forEach { $0.isHidden = isEnlarged }
        updateBorder()
    }

    func show(zoom: CGFloat, asCard: Bool) {
        let scale = Camera(zoom: zoom).chromeScale
        guard scale != chromeScale || asCard != showsCard else { return }
        chromeScale = scale
        showsCard = asCard
        card.scale = scale
        card.isHidden = !asCard
        header.isHidden = asCard
        session.surface.view.isHidden = asCard
        updateResumeButton()
        updateBorder()
        needsLayout = true
    }

    private func updateResumeButton() {
        resumeButton.show(showsCard ? nil : resumeTitle, detail: resumeDetail, in: bounds)
    }

    /// Whether a click here goes to the program inside instead of to the window.
    func isContent(_ hit: NSView) -> Bool {
        hit.isDescendant(of: session.surface.view) || hit === resumeButton
    }

    /// Closing a terminal is not using it.
    func isCloseButton(_ hit: NSView) -> Bool {
        hit === header.closeButton
    }

    func refreshLastLine() {
        card.lastLine = session.surface.lastLine
    }

    func apply(_ palette: Palette) {
        self.palette = palette
        content.layer?.backgroundColor = palette.panel.cgColor
        layer?.shadowOpacity = palette.isDark ? 0.35 : 0.08
        header.apply(palette)
        card.apply(palette)
        resumeButton.apply(palette)
        handles.forEach { $0.apply(palette) }
        session.surface.apply(palette)
        updateBorder()
    }

    private func updateBorder() {
        let (width, color): (CGFloat, NSColor) = if isSelected {
            (2.5, palette.ink)
        } else if session.status.needsYou {
            (2, palette.accent)
        } else if isFocused {
            (1.5, palette.secondary)
        } else {
            (1, palette.line)
        }
        content.layer?.borderWidth = chromeScale * width
        content.layer?.borderColor = color.cgColor
    }

    override func setFrameSize(_ newSize: NSSize) {
        guard newSize != frame.size else { return }
        super.setFrameSize(newSize)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        content.frame = bounds
        header.frame = CGRect(x: 0, y: 0, width: bounds.width, height: PaneMetrics.headerHeight)
        session.surface.view.frame = CGRect(
            x: 0, y: PaneMetrics.headerHeight,
            width: bounds.width, height: bounds.height - PaneMetrics.headerHeight
        )
        card.frame = bounds
        resumeButton.place(in: bounds)
        handles.forEach { $0.place(in: bounds, scale: chromeScale, hasTitle: !showsCard) }
        layer?.shadowPath = CGPath(
            roundedRect: bounds, cornerWidth: PaneMetrics.cornerRadius, cornerHeight: PaneMetrics.cornerRadius, transform: nil
        )
    }

    /// The handles reach a little past the borders, where the mouse would otherwise miss this view.
    override func hitTest(_ point: NSPoint) -> NSView? {
        if let hit = super.hitTest(point) { return hit }
        guard !isHidden, let superview else { return nil }
        let local = convert(point, from: superview)
        return handles.last { !$0.isHidden && $0.frame.contains(local) }
    }

    // MARK: Mouse on the title or on the card

    override func cursorUpdate(with event: NSEvent) {
        (showsCard ? NSCursor.pointingHand : .arrow).set()
    }

    override func mouseEntered(with event: NSEvent) {
        handles.forEach { $0.isMarkVisible = true }
    }

    override func mouseExited(with event: NSEvent) {
        handles.forEach { $0.isMarkVisible = false }
    }

    override func mouseDown(with event: NSEvent) {
        let isOnTitle = convert(event.locationInWindow, from: nil).y < PaneMetrics.headerHeight
        guard showsCard || isOnTitle else { return }
        if event.clickCount == 2, !showsCard {
            controller.toggleEnlarged(session.paneID)
        } else if controller.enlargedPaneID == nil {
            drag = (event.locationInWindow, false)
            controller.beginGesture()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let delta = dragDistance(to: event) else { return }
        controller.move([session.paneID], by: delta)
    }

    override func mouseUp(with event: NSEvent) {
        guard let drag else { return }
        self.drag = nil
        controller.endGesture()
        if showsCard, !drag.hasMoved { controller.focus(session.paneID) }
    }

    /// Nil while the mouse has barely moved, so a click with a shaky hand is still a click.
    private func dragDistance(to event: NSEvent) -> CGSize? {
        guard let drag else { return nil }
        let distance = CGSize(width: event.locationInWindow.x - drag.location.x, height: drag.location.y - event.locationInWindow.y)
        guard drag.hasMoved || hypot(distance.width, distance.height) >= 4 else { return nil }
        self.drag?.hasMoved = true
        let zoom = controller.desk.camera.zoom
        return CGSize(width: distance.width / zoom, height: distance.height / zoom)
    }
}

/// Rounds the corners of everything inside a pane.
private final class ClippedView: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = PaneMetrics.cornerRadius
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }
}
