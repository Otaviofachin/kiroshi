import AppKit
import KiroshiCore

/// The desk: draws what the controller holds and turns gestures into requests.
final class DeskView: NSView {
    private static let glideDuration: CFTimeInterval = 0.2

    private let controller: DeskController
    private let grid = DotGridView()
    private let world = WorldView()
    private let emptyMessage = NSTextField(labelWithString: "Nenhum terminal aberto. Dê dois cliques aqui ou use ⌘T.")
    private let notice: NoticeView
    private var paneViews: [UUID: PaneView] = [:]
    private var groupViews: [UUID: GroupView] = [:]
    /// Terminals inside each group outline.
    private var groupMembers: [UUID: [UUID]] = [:]

    private var shown = Layout()
    private var glide: Glide?
    private var lastGlideCount = 0
    private var displayLink: CADisplayLink?

    private var eventMonitor: Any?
    private weak var wantedResponder: NSResponder?
    private var scrollBelongsToTerminal = false
    private var lastDragLocation: NSPoint?
    private var firstClickWasOnDesk = false
    private var opensTerminalOnRelease = false
    private var cardRefresh: Timer?
    private var sharpening: DispatchWorkItem?

    init(controller: DeskController) {
        self.controller = controller
        notice = NoticeView(controller: controller)
        super.init(frame: NSRect(x: 0, y: 0, width: 1200, height: 800))
        wantsLayer = true
        clipsToBounds = true
        emptyMessage.font = .systemFont(ofSize: 15, weight: .medium)
        [grid, world, emptyMessage, notice].forEach(addSubview)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
        keepUpdated { [weak self] in self?.showDesk() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    isolated deinit {
        eventMonitor.map(NSEvent.removeMonitor)
        cardRefresh?.invalidate()
        displayLink?.invalidate()
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    /// With the app in the background, a click already goes to what was clicked. Otherwise the first keys typed
    /// afterwards would land in another terminal.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    // MARK: Drawing

    private func showDesk() {
        updatePaneViews()
        updateGroupViews()
        notice.show(controller.notice)
        emptyMessage.isHidden = !controller.desk.panes.isEmpty
        let target = currentLayout()
        let hasJumped = controller.glideCount != lastGlideCount
        // The keyboard may be in the side list, even when the terminal in use is still the same.
        if hasJumped { wantedResponder = nil }
        let shouldGlide = hasJumped
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && window != nil
        lastGlideCount = controller.glideCount
        if shouldGlide {
            glide = Glide(start: shown.adding(target), end: target, startedAt: CACurrentMediaTime())
            startDisplayLink()
        } else if let running = glide, running.end == target {
            return
        } else {
            glide = nil
            show(target)
        }
        updateFocus()
    }

    private func currentLayout() -> Layout {
        let origins = controller.desk.panes.map { ($0.id, controller.visibleFrame(of: $0).origin) }
        return Layout(camera: controller.visibleCamera, origins: Dictionary(uniqueKeysWithValues: origins))
    }

    private func show(_ layout: Layout) {
        let zoomChanged = layout.camera.zoom != shown.camera.zoom
        shown = layout
        world.frame = bounds
        world.bounds = CGRect(origin: layout.camera.origin, size: CGSize(
            width: bounds.width / layout.camera.zoom,
            height: bounds.height / layout.camera.zoom
        ))
        grid.show(layout.camera, in: bounds.size)
        for (id, view) in paneViews {
            view.setFrameOrigin(layout.origins[id] ?? view.frame.origin)
            view.show(zoom: layout.camera.zoom, asCard: layout.camera.showsCards)
        }
        showGroups()
        if zoomChanged { sharpenTerminalsSoon() }
        updateCardRefresh()
    }

    private func updatePaneViews() {
        let panes = controller.desk.panes
        for id in paneViews.keys where controller.desk.pane(id) == nil {
            paneViews.removeValue(forKey: id)?.removeFromSuperview()
        }
        for pane in panes {
            guard let session = controller.sessions[pane.id] else { continue }
            let view = paneViews[pane.id].flatMap { $0.session === session ? $0 : nil } ?? addPaneView(for: session)
            let isEnlarged = controller.enlargedPaneID == pane.id
            view.setFrameSize(controller.visibleFrame(of: pane).size)
            view.isHidden = controller.enlargedPaneID != nil && !isEnlarged
            view.show(pane, isFocused: controller.focusedPaneID == pane.id,
                      isSelected: controller.selection.contains(pane.id), isEnlarged: isEnlarged)
        }
    }

    private func updateGroupViews() {
        let groups = controller.desk.groups
        for id in groupViews.keys where controller.desk.group(id) == nil {
            groupViews.removeValue(forKey: id)?.removeFromSuperview()
        }
        for group in groups {
            let view = groupViews[group.id] ?? GroupView(groupID: group.id, controller: controller)
            view.show(name: group.name)
            view.isHidden = controller.enlargedPaneID != nil
            if groupViews.updateValue(view, forKey: group.id) == nil { view.apply(palette) }
        }
        groupMembers = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, controller.visibleMembers(of: $0.id).map(\.id)) })
        let paneOrder = controller.desk.panesFromBackToFront.compactMap { paneViews[$0.id] }
        let order: [NSView] = groups.compactMap { groupViews[$0.id] } + paneOrder
        if world.subviews != order { world.subviews = order }
    }

    /// The outline follows the terminals, even while they glide.
    private func showGroups() {
        for (id, view) in groupViews {
            let frames = (groupMembers[id] ?? []).compactMap { paneViews[$0]?.frame }
            guard let first = frames.first else { continue }
            let outline = frames.dropFirst().reduce(first) { $0.union($1) }
                .insetBy(dx: -DeskMetrics.groupPadding, dy: -DeskMetrics.groupPadding)
            view.show(outline, scale: shown.camera.chromeScale)
        }
    }

    private func addPaneView(for session: PaneSession) -> PaneView {
        paneViews[session.paneID]?.removeFromSuperview()
        let view = PaneView(session: session, controller: controller)
        view.apply(palette)
        paneViews[session.paneID] = view
        world.addSubview(view)
        session.surface.zoom = shown.camera.zoom
        return view
    }

    /// Redrawing every letter at each step of a pinch is slow, so sharpness comes when the zoom settles.
    private func sharpenTerminalsSoon() {
        if sharpening == nil { setTextZoom(1) }
        sharpening?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            sharpening = nil
            setTextZoom(shown.camera.zoom)
        }
        sharpening = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func setTextZoom(_ zoom: CGFloat) {
        paneViews.values.forEach { $0.session.surface.zoom = zoom }
    }

    private func updateCardRefresh() {
        guard shown.camera.showsCards != (cardRefresh != nil) else { return }
        cardRefresh?.invalidate()
        cardRefresh = nil
        guard shown.camera.showsCards else { return }
        refreshCards()
        cardRefresh = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshCards() }
        }
    }

    private func refreshCards() {
        paneViews.values.forEach { $0.refreshLastLine() }
    }

    // MARK: Gliding

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(advanceGlide))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func advanceGlide() {
        guard let glide else {
            displayLink?.invalidate()
            displayLink = nil
            return
        }
        let progress = min(1, (CACurrentMediaTime() - glide.startedAt) / Self.glideDuration)
        show(glide.layout(at: progress))
        if progress == 1 {
            self.glide = nil
            updateFocus()
        }
    }

    // MARK: Appearance and size

    private var palette: Palette { .current(for: effectiveAppearance) }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyPalette()
    }

    private func applyPalette() {
        layer?.backgroundColor = palette.background.cgColor
        grid.color = palette.dots
        emptyMessage.textColor = palette.secondary
        paneViews.values.forEach { $0.apply(palette) }
        groupViews.values.forEach { $0.apply(palette) }
        notice.apply(palette)
    }

    override func layout() {
        super.layout()
        notice.place(in: bounds)
        let message = emptyMessage.intrinsicContentSize
        emptyMessage.frame = CGRect(
            x: (bounds.width - message.width) / 2, y: (bounds.height - message.height) / 2,
            width: message.width, height: message.height
        )
        guard controller.viewport != bounds.size else { return }
        controller.viewport = bounds.size
        showDesk()
        show(glide?.end ?? shown)
    }

    // MARK: Focus

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        eventMonitor.map(NSEvent.removeMonitor)
        eventMonitor = nil
        guard window != nil else { return }
        applyPalette()
        let watched: NSEvent.EventTypeMask = [
            .scrollWheel, .magnify, .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown,
        ]
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: watched) { [weak self] event in
            self?.takes(event) == true ? nil : event
        }
        updateFocus()
    }

    /// Sees every event on its way in, because a terminal keeps its own to itself. Returns whether it goes no further.
    private func takes(_ event: NSEvent) -> Bool {
        if event.type == .keyDown {
            if focusedTerminalHasKeyboard, !event.modifierFlags.contains(.command) { controller.noteTyping() }
            return false
        }
        let hit = viewUnderPointer(event)
        if event.type == .leftMouseDown, event.clickCount == 1 { firstClickWasOnDesk = hit === self || hit === emptyMessage }
        guard let hit else { return false }
        switch event.type {
        case .scrollWheel, .magnify:
            return moveCamera(with: event, over: hit)
        case .rightMouseDown:
            return showMenu(for: event)
        case .leftMouseDown where event.modifierFlags.contains(.control):
            return showMenu(for: event)
        case .leftMouseDown where event.modifierFlags.contains(.shift):
            return select(under: hit)
        case .leftMouseDown:
            if !hit.isDescendant(of: notice) { controller.clearSelection() }
            focusTerminal(under: hit)
            return false
        default:
            focusTerminal(under: hit)
            return false
        }
    }

    private func paneView(under hit: NSView) -> PaneView? {
        paneViews.values.first { hit.isDescendant(of: $0) }
    }

    /// Nil when the event is not over the desk.
    private func viewUnderPointer(_ event: NSEvent) -> NSView? {
        guard event.window === window else { return nil }
        let hit = window?.contentView?.superview?.hitTest(event.locationInWindow)
        return hit?.isDescendant(of: self) == true ? hit : nil
    }

    /// The terminal keeps its clicks to itself, so they are noticed on the way in.
    private func focusTerminal(under hit: NSView) {
        guard !shown.camera.showsCards, !(hit is ResizeHandleView),
              let pane = paneView(under: hit), !pane.isCloseButton(hit) else { return }
        controller.activate(pane.session.paneID)
        wantedResponder = pane.session.surface.focusTarget
        window?.makeFirstResponder(wantedResponder)
    }

    /// Inside the terminal in use, shift and click belongs to its text, unless other terminals are already selected.
    private func select(under hit: NSView) -> Bool {
        guard let pane = paneView(under: hit), !(hit is ResizeHandleView) else { return false }
        let isOverTextInUse = pane.isContent(hit) && controller.focusedPaneID == pane.session.paneID
        guard !isOverTextInUse || !controller.selection.isEmpty else { return false }
        controller.toggleSelection(pane.session.paneID)
        return true
    }

    private var focusedTerminalHasKeyboard: Bool {
        guard let focused = controller.focusedPaneID.flatMap({ paneViews[$0] }) else { return false }
        return window?.firstResponder === focused.session.surface.focusTarget
    }

    /// After typing in a terminal, ⌘Z belongs to the program inside. After changing the desk, it undoes the change.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let isUndo = event.charactersIgnoringModifiers == "z"
            && event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .command
        guard isUndo, focusedTerminalHasKeyboard else { return super.performKeyEquivalent(with: event) }
        if controller.isUndoNext { controller.undo() } else { window?.firstResponder?.keyDown(with: event) }
        return true
    }

    // MARK: Menus

    private func showMenu(for event: NSEvent) -> Bool {
        guard let menu = menu(for: event) else { return false }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
        return true
    }

    /// Of the terminal, of the group or of the empty desk, whichever is under the pointer.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let hit = viewUnderPointer(event), !hit.isDescendant(of: notice) else { return nil }
        if let pane = paneView(under: hit) { return paneMenu(pane.session.paneID, controller) }
        let point = world.convert(event.locationInWindow, from: nil)
        if let groupID = groupID(at: point) { return groupMenu(groupID, controller) }
        guard controller.enlargedPaneID == nil else { return nil }
        let menu = NSMenu()
        menu.items = newTerminalItems(controller, in: nil, near: point)
        return menu
    }

    private func groupID(at point: CGPoint) -> UUID? {
        groupViews.values.first { !$0.isHidden && $0.frame.contains(point) }?.groupID
    }

    // MARK: Keyboard focus

    private func updateFocus() {
        guard let window else { return }
        let focused = controller.focusedPaneID.flatMap { paneViews[$0] }
        let responder: NSView = if let focused, !shown.camera.showsCards { focused.session.surface.focusTarget } else { self }
        guard wantedResponder !== responder else { return }
        wantedResponder = responder
        window.makeFirstResponder(responder)
    }

    // MARK: Moving the desk

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.openHand.set()
    }

    override func mouseDown(with event: NSEvent) {
        // The double click already opened a terminal, which keeps the keyboard.
        if firstClickWasOnDesk, event.clickCount > 2 { return }
        controller.clearFocus()
        lastDragLocation = event.locationInWindow
        opensTerminalOnRelease = isDoubleClickOnDesk(event)
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let lastDragLocation else { return }
        let location = event.locationInWindow
        let distance = CGSize(width: location.x - lastDragLocation.x, height: lastDragLocation.y - location.y)
        // A double click with a shaky hand is still a double click.
        if opensTerminalOnRelease, hypot(distance.width, distance.height) < 4 { return }
        opensTerminalOnRelease = false
        controller.pan(by: distance)
        self.lastDragLocation = location
    }

    override func mouseUp(with event: NSEvent) {
        lastDragLocation = nil
        NSCursor.openHand.set()
        guard opensTerminalOnRelease else { return }
        opensTerminalOnRelease = false
        openTerminal(at: event)
    }

    /// What was clicked first may leave, and the second click then lands on the desk without being meant for it.
    private func isDoubleClickOnDesk(_ event: NSEvent) -> Bool {
        event.clickCount == 2 && firstClickWasOnDesk && controller.enlargedPaneID == nil
            && event.modifierFlags.isDisjoint(with: [.shift, .control, .option, .command])
    }

    private func openTerminal(at event: NSEvent) {
        let point = world.convert(event.locationInWindow, from: nil)
        controller.openPane(in: groupID(at: point), near: point)
    }

    /// Returns false when the event belongs to the focused terminal.
    private func moveCamera(with event: NSEvent, over hit: NSView) -> Bool {
        let point = convert(event.locationInWindow, from: nil)
        if event.type == .magnify {
            controller.zoom(by: 1 + event.magnification, around: point)
            return true
        }
        // The owner is chosen when the fingers land, so a long scroll does not change hands midway.
        if event.phase == .began || (event.phase.isEmpty && event.momentumPhase.isEmpty) {
            scrollBelongsToTerminal = isOverFocusedTerminal(hit) && !event.modifierFlags.contains(.command)
        }
        if scrollBelongsToTerminal { return false }
        let speed: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 10
        if event.modifierFlags.contains(.command) {
            controller.zoom(by: exp(event.scrollingDeltaY * speed * 0.01), around: point)
        } else {
            controller.pan(by: CGSize(width: event.scrollingDeltaX * speed, height: event.scrollingDeltaY * speed))
        }
        return true
    }

    private func isOverFocusedTerminal(_ hit: NSView) -> Bool {
        guard let focused = controller.focusedPaneID.flatMap({ paneViews[$0] }) else { return false }
        return hit.isDescendant(of: focused.session.surface.view)
    }
}

/// Holds the panes in desk coordinates. Its bounds are the camera.
private final class WorldView: NSView {
    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}
