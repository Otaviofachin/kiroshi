import AppKit
import KiroshiCore

/// The desk: draws what the controller holds and turns gestures into requests.
final class DeskView: NSView {
    private static let glideDuration: CFTimeInterval = 0.2

    private let controller: DeskController
    private let grid = DotGridView()
    private let world = WorldView()
    private let emptyMessage = NSTextField(labelWithString: "Nenhum terminal aberto. Use ⌘T para abrir o primeiro.")
    private var paneViews: [UUID: PaneView] = [:]

    private var shown = Layout()
    private var glide: Glide?
    private var lastGlideCount = 0
    private var displayLink: CADisplayLink?

    private var eventMonitor: Any?
    private weak var wantedResponder: NSResponder?
    private var scrollBelongsToTerminal = false
    private var lastDragLocation = NSPoint.zero
    private var cardRefresh: Timer?
    private var sharpening: DispatchWorkItem?

    init(controller: DeskController) {
        self.controller = controller
        super.init(frame: NSRect(x: 0, y: 0, width: 1200, height: 800))
        wantsLayer = true
        clipsToBounds = true
        emptyMessage.font = .systemFont(ofSize: 15, weight: .medium)
        [grid, world, emptyMessage].forEach(addSubview)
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
        emptyMessage.isHidden = !controller.desk.panes.isEmpty
        let target = currentLayout()
        let shouldGlide = controller.glideCount != lastGlideCount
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
            view.show(pane, isFocused: controller.focusedPaneID == pane.id, isEnlarged: isEnlarged)
        }
        let order = panes.sorted { $0.lastUsed < $1.lastUsed }.compactMap { paneViews[$0.id] }
        if world.subviews != order { world.subviews = order }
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
    }

    override func layout() {
        super.layout()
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
        let watched: NSEvent.EventTypeMask = [.scrollWheel, .magnify, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: watched) { [weak self] event in
            guard let self, let hit = viewUnderPointer(event) else { return event }
            guard event.type == .scrollWheel || event.type == .magnify else {
                focusTerminal(under: hit)
                return event
            }
            return moveCamera(with: event, over: hit) ? nil : event
        }
        updateFocus()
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
              let pane = paneViews.values.first(where: { hit.isDescendant(of: $0) }) else { return }
        controller.activate(pane.session.paneID)
        wantedResponder = pane.session.surface.focusTarget
        window?.makeFirstResponder(wantedResponder)
    }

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
        controller.clearFocus()
        lastDragLocation = event.locationInWindow
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        let location = event.locationInWindow
        controller.pan(by: CGSize(width: location.x - lastDragLocation.x, height: lastDragLocation.y - location.y))
        lastDragLocation = location
    }

    override func mouseUp(with event: NSEvent) {
        NSCursor.openHand.set()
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

/// Everything that can glide. Sizes never do: each step would resize the program inside.
private struct Layout: Equatable {
    var camera = Camera()
    var origins: [UUID: CGPoint] = [:]

    /// Starts new panes where they will end, so they do not fly in.
    func adding(_ other: Layout) -> Layout {
        Layout(camera: camera, origins: origins.merging(other.origins) { mine, _ in mine })
    }
}

private struct Glide {
    let start: Layout
    let end: Layout
    let startedAt: CFTimeInterval

    func layout(at progress: Double) -> Layout {
        let eased = 1 - pow(1 - progress, 3)
        let origins = end.origins.map { id, target in
            let origin = start.origins[id] ?? target
            return (id, CGPoint(x: origin.x + (target.x - origin.x) * eased, y: origin.y + (target.y - origin.y) * eased))
        }
        return Layout(
            camera: start.camera.gliding(to: end.camera, progress: eased),
            origins: Dictionary(uniqueKeysWithValues: origins)
        )
    }
}
