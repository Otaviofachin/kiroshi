import Foundation
import KiroshiCore
import KiroshiSystem
import Observation

/// Owns the desk and its live terminals. Views show what is here and ask for changes.
@Observable
final class DeskController {
    private static let enlargedMargin: CGFloat = 14

    private(set) var desk: Desk
    private(set) var focusedPaneID: UUID?
    /// Fills the whole window without changing the desk.
    private(set) var enlargedPaneID: UUID?
    private(set) var sessions: [UUID: PaneSession] = [:]
    /// Grows with every change that should glide on screen instead of jumping.
    private(set) var glideCount = 0
    var viewport = CGSize(width: 1200, height: 800)

    @ObservationIgnored private let launch: (UUID) -> ShellLaunch
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let makeSurface: () -> TerminalSurface
    /// Asked before closing a terminal with something running.
    @ObservationIgnored var confirmClosing: (Pane) async -> Bool = { _ in true }

    init(
        desk: Desk,
        launch: @escaping (UUID) -> ShellLaunch,
        now: @escaping () -> Date = Date.init,
        makeSurface: @escaping () -> TerminalSurface
    ) {
        self.desk = desk
        self.launch = launch
        self.now = now
        self.makeSurface = makeSurface
        desk.panes.forEach(startSession)
    }

    // MARK: What the window shows

    var visibleCamera: Camera {
        guard let enlargedPaneID, let pane = desk.pane(enlargedPaneID) else { return desk.camera }
        return Camera(origin: CGPoint(
            x: pane.frame.minX - Self.enlargedMargin,
            y: pane.frame.minY - Self.enlargedMargin
        ))
    }

    func visibleFrame(of pane: Pane) -> CGRect {
        guard pane.id == enlargedPaneID else { return pane.frame }
        return CGRect(origin: pane.frame.origin, size: CGSize(
            width: max(DeskMetrics.minimumPaneSize.width, viewport.width - Self.enlargedMargin * 2),
            height: max(DeskMetrics.minimumPaneSize.height, viewport.height - Self.enlargedMargin * 2)
        ))
    }

    // MARK: Opening and closing

    func openPane(in groupID: UUID? = nil, near point: CGPoint? = nil) {
        let pane = Pane(
            title: "Terminal",
            folder: desk.folderForNewPane(in: groupID),
            groupID: groupID,
            frame: desk.frameForNewPane(size: PaneMetrics.defaultSize, in: groupID, near: point)
        )
        desk.panes.append(pane)
        startSession(pane)
        focus(pane.id)
    }

    func requestClose(_ id: UUID) {
        guard let pane = desk.pane(id) else { return }
        guard sessions[id]?.isBusy == true else { return closePane(id) }
        Task {
            if await confirmClosing(pane) { closePane(id) }
        }
    }

    func closePane(_ id: UUID) {
        desk.closePane(id)
        if focusedPaneID == id { focusedPaneID = nil }
        if enlargedPaneID == id { enlargedPaneID = nil }
        guard let session = sessions.removeValue(forKey: id) else { return }
        session.surface.onEvent = nil
        Task { await session.end() }
    }

    func reopenLastClosed() {
        guard let id = desk.reopenLastClosed(), let pane = desk.pane(id) else { return }
        startSession(pane)
        focus(id)
    }

    // MARK: Focus

    /// Focuses a terminal where it is.
    func activate(_ id: UUID) {
        guard focusedPaneID != id else { return }
        focusedPaneID = id
        desk.markUsed(id)
    }

    /// Focuses a terminal and brings it into view.
    func focus(_ id: UUID) {
        guard let pane = desk.pane(id) else { return }
        if enlargedPaneID != id { enlargedPaneID = nil }
        activate(id)
        glideCount += 1
        desk.camera = .focusing(on: pane.frame, in: viewport)
    }

    func clearFocus() {
        focusedPaneID = nil
    }

    // MARK: Size and position

    func toggleEnlarged(_ id: UUID) {
        glideCount += 1
        enlargedPaneID = enlargedPaneID == id ? nil : id
        activate(id)
    }

    /// Grows a terminal where it is, making room around it, or puts everything back.
    func toggleExpansion(_ id: UUID) {
        glideCount += 1
        desk.toggleExpansion(id)
        guard let pane = desk.pane(id), !desk.camera.showsCards else { return }
        desk.camera = desk.camera.revealing(pane.frame, in: viewport)
    }

    func resize(_ id: UUID, edges: ResizeEdges, from start: Desk, by delta: CGSize) {
        adoptFrames(from: start.resizing(id, edges: edges, by: delta))
    }

    func move(_ ids: [UUID], from start: Desk, by delta: CGSize) {
        adoptFrames(from: start.moving(ids, by: delta))
    }

    /// Only the geometry: a terminal may change folder or close in the middle of a drag.
    private func adoptFrames(from layout: Desk) {
        for index in desk.panes.indices {
            guard let source = layout.pane(desk.panes[index].id) else { continue }
            desk.panes[index].frame = source.frame
            desk.panes[index].expansion = source.expansion
        }
    }

    // MARK: Camera

    func pan(by delta: CGSize) {
        guard enlargedPaneID == nil else { return }
        desk.camera.origin.x -= delta.width / desk.camera.zoom
        desk.camera.origin.y -= delta.height / desk.camera.zoom
    }

    func zoom(by factor: CGFloat, around point: CGPoint) {
        guard enlargedPaneID == nil else { return }
        desk.camera = desk.camera.zoomed(by: factor, around: point)
    }

    func showAll() {
        glideCount += 1
        enlargedPaneID = nil
        guard let everything = desk.bounds(of: desk.panes.map(\.id)) else { return }
        desk.camera = .fitting(everything, in: viewport)
    }

    // MARK: Theme

    func setTheme(_ choice: ThemeChoice) {
        desk.theme = choice
    }

    // MARK: Sessions

    private func startSession(_ pane: Pane) {
        let session = PaneSession(paneID: pane.id, surface: makeSurface())
        sessions[pane.id] = session
        session.surface.onEvent = { [weak self] in self?.handle($0, from: pane.id) }
        session.start(launch(pane.id), folder: pane.folder, at: now())
    }

    private func handle(_ event: SurfaceEvent, from id: UUID) {
        switch event {
        case .signal(.folder(let folder)):
            desk.changeFolder(of: id, to: folder)
            sessions[id]?.showFolder(folder)
        case .exited:
            handleExit(of: id)
        case .signal, .agent, .bell, .interruptSent:
            break
        }
    }

    private func handleExit(of id: UUID) {
        guard let session = sessions[id] else { return }
        switch shellExit(runningFor: now().timeIntervalSince(session.startedAt)) {
        case .closePane: closePane(id)
        case .keepPaused: session.pause()
        }
    }
}
