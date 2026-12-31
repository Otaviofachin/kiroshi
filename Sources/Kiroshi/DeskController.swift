import Foundation
import KiroshiCore
import KiroshiSystem
import Observation

/// Owns the desk and its live terminals. Views show what is here and ask for changes.
@Observable
final class DeskController {
    private static let enlargedMargin: CGFloat = 14

    private(set) var desk: Desk {
        didSet { updateOpenPane() }
    }
    private(set) var focusedPaneID: UUID? {
        didSet { updateOpenPane() }
    }
    /// Fills the whole window without changing the desk.
    private(set) var enlargedPaneID: UUID? {
        didSet { updateOpenPane() }
    }
    var isAppActive = true {
        didSet { updateOpenPane() }
    }
    private(set) var sessions: [UUID: PaneSession] = [:]
    /// Terminals picked with shift to be grouped together.
    private(set) var selection: Set<UUID> = []
    private(set) var notice: Notice?
    private(set) var draggedPaneID: UUID?
    /// Grows with every change that should glide on screen instead of jumping.
    private(set) var glideCount = 0
    var viewport = CGSize(width: 1200, height: 800)

    /// The one the user is looking at.
    @ObservationIgnored var openPaneID: UUID?
    @ObservationIgnored var processCheck: Timer?
    @ObservationIgnored private var history = LayoutHistory()
    @ObservationIgnored private var hasTypedSinceLastStep = false
    @ObservationIgnored private var gestureStart: Desk?
    @ObservationIgnored private let launch: (UUID) -> ShellLaunch
    @ObservationIgnored let now: () -> Date
    /// Folder to open instead of one that is gone.
    @ObservationIgnored let existingFolder: (String) -> String
    @ObservationIgnored let conversation: (UUID) -> ConversationFile?
    @ObservationIgnored private let makeSurface: () -> TerminalSurface
    /// The terminal, its earlier status and the new one.
    @ObservationIgnored var onStatusChange: ((UUID, PaneStatus, PaneStatus) -> Void)?
    /// The user is now looking at this terminal.
    @ObservationIgnored var onOpen: ((UUID) -> Void)?
    /// Asked before closing a terminal with something running.
    @ObservationIgnored var confirmClosing: (Pane) async -> Bool = { _ in true }
    /// Asks the user for a name. Nil when they give up.
    @ObservationIgnored var askName: (NameQuestion) async -> String? = { _ in nil }
    /// Creates a shortcut, or changes the given one.
    @ObservationIgnored var askShortcut: (Shortcut?) async -> ShortcutAnswer? = { _ in nil }

    init(
        desk: Desk,
        launch: @escaping (UUID) -> ShellLaunch,
        now: @escaping () -> Date = Date.init,
        existingFolder: @escaping (String) -> String = { $0 },
        conversation: @escaping (UUID) -> ConversationFile? = { _ in nil },
        makeSurface: @escaping () -> TerminalSurface
    ) {
        self.desk = desk
        self.launch = launch
        self.now = now
        self.existingFolder = existingFolder
        self.conversation = conversation
        self.makeSurface = makeSurface
        desk.panes.forEach { startSession($0) }
        let missing = zip(desk.panes, self.desk.panes).filter { $0.folder != $1.folder }.count
        if missing > 1 { notify("\(missing) pastas não existem mais. Abri as mais próximas.") }
    }

    isolated deinit {
        processCheck?.invalidate()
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

    /// Group of the terminal in use, where new ones go.
    var currentGroupID: UUID? { focusedPaneID.flatMap(desk.pane)?.groupID }

    func openPane(running shortcut: Shortcut? = nil, in groupID: UUID? = nil, near point: CGPoint? = nil) {
        let pane = Pane(
            title: shortcut?.name ?? "Terminal",
            folder: desk.folderForNewPane(in: groupID),
            groupID: groupID,
            frame: CGRect(origin: .zero, size: PaneMetrics.defaultSize)
        )
        desk.panes.append(pane)
        desk.place(pane.id, near: point)
        startSession(pane, running: shortcut?.command)
        focus(pane.id)
    }

    func duplicatePane(_ id: UUID) {
        guard let copyID = desk.duplicatePane(id), let copy = desk.pane(copyID) else { return }
        startSession(copy)
        focus(copyID)
    }

    func requestClose(_ id: UUID) {
        guard let pane = desk.pane(id) else { return }
        guard sessions[id]?.isBusy == true else { return closePane(id) }
        Task {
            if await confirmClosing(pane) { closePane(id) }
        }
    }

    func closePane(_ id: UUID) {
        let reopenable = desk.closedPanes.map(\.id), groupID = desk.pane(id)?.groupID
        // What is closed can be reopened, and nothing about it changes from here on.
        if let session = sessions[id] { checkPrograms(in: session) }
        desk.closePane(id)
        reopenable.filter { id in !desk.closedPanes.contains { $0.id == id } }.forEach { conversation($0)?.remove() }
        selection.remove(id)
        if enlargedPaneID == id { enlargedPaneID = nil }
        if focusedPaneID == id { focusNext(in: groupID) }
        guard let shell = sessions.removeValue(forKey: id).flatMap(stop) else { return }
        Task { await endShells([shell]) }
    }

    func reopenLastClosed() {
        guard let id = desk.reopenLastClosed(), let pane = desk.pane(id) else { return }
        startSession(pane)
        focus(id)
    }

    // MARK: Focus

    /// Focuses a terminal where it is.
    func activate(_ id: UUID) {
        if focusedPaneID != id {
            focusedPaneID = id
            desk.markUsed(id)
        }
        desk.bringToFront([id])
    }

    /// After closing the one in use. Never goes to another group, which may be far away.
    private func focusNext(in groupID: UUID?) {
        focusedPaneID = nil
        guard let next = desk.panes(in: groupID).max(by: { $0.lastUsed < $1.lastUsed }) else { return }
        activate(next.id)
        glideCount += 1
        reveal(next.id)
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
        changeLayout { $0.toggleExpansion(id) }
        guard !desk.camera.showsCards else { return }
        reveal(id)
    }

    /// Every change until `endGesture` starts from the desk as it is now and becomes one step to undo.
    func beginGesture() {
        gestureStart = desk
    }

    func resize(_ id: UUID, edges: ResizeEdges, by delta: CGSize) {
        desk.bringToFront([id])
        adoptFrames(from: (gestureStart ?? desk).resizing(id, edges: edges, by: delta))
    }

    func move(_ ids: [UUID], by delta: CGSize) {
        draggedPaneID = ids.count == 1 ? ids.first : nil
        desk.bringToFront(ids)
        adoptFrames(from: (gestureStart ?? desk).moving(ids, by: delta))
    }

    /// A terminal dropped near a group joins it, and one taken far away leaves.
    func endGesture() {
        if let draggedPaneID { drop(draggedPaneID) }
        draggedPaneID = nil
        if let gestureStart, desk.restoringLayout(from: gestureStart) != desk { remember(gestureStart) }
        gestureStart = nil
    }

    private func drop(_ id: UUID) {
        announce(desk.dropPane(id))
        guard let gestureStart else { return }
        let dropped = desk
        desk.makeRoomForDropped(id, since: gestureStart)
        if desk != dropped { glideCount += 1 }
    }

    private func announce(_ change: GroupChange?) {
        switch change {
        case .joined(let groupID): notify("Entrou em \(desk.group(groupID)?.name ?? "")", canUndo: true)
        case .left: notify("Saiu do grupo", canUndo: true)
        case nil: break
        }
    }

    /// Only the geometry: a terminal may change folder or close in the middle of a drag.
    private func adoptFrames(from layout: Desk) {
        for index in desk.panes.indices {
            guard let source = layout.pane(desk.panes[index].id) else { continue }
            desk.panes[index].frame = source.frame
            desk.panes[index].expansion = source.expansion
        }
    }

    // MARK: Order

    func bringToFront(_ id: UUID) {
        desk.bringToFront([id])
        leaveCoveredTerminal()
    }

    func sendToBack(_ id: UUID) {
        desk.sendToBack(id)
        leaveCoveredTerminal()
    }

    /// Nobody types in a terminal that was just put behind another.
    private func leaveCoveredTerminal() {
        if let focusedPaneID, desk.isCovered(focusedPaneID) { clearFocus() }
    }

    // MARK: Groups

    /// As the group will be if the terminal being dragged is dropped now.
    func visibleMembers(of groupID: UUID) -> [Pane] {
        guard let draggedPaneID else { return desk.panes(in: groupID) }
        var preview = desk
        _ = preview.dropPane(draggedPaneID)
        return preview.panes(in: groupID)
    }

    func toggleSelection(_ id: UUID) {
        selection.formSymmetricDifference([id])
    }

    func clearSelection() {
        selection = []
    }

    func createGroup(with ids: [UUID], name: String) {
        let name = singleLine(name)
        var created: UUID?
        changeLayout { created = $0.createGroup(with: ids, name: name.isEmpty ? "Grupo" : name) }
        selection = []
        guard let outline = created.flatMap(desk.outline) else { return }
        desk.camera = desk.camera.showing(outline, in: viewport)
    }

    func movePane(_ id: UUID, to groupID: UUID) {
        changeLayout { $0.movePane(id, to: groupID) }
        reveal(id)
    }

    func removeFromGroup(_ id: UUID) {
        changeLayout { $0.removeFromGroup(id) }
        reveal(id)
    }

    func ungroup(_ groupID: UUID) {
        changeLayout { $0.ungroup(groupID) }
        notify("Grupo desfeito, terminais mantidos", canUndo: true)
    }

    func renamePane(_ id: UUID, to name: String) {
        let name = singleLine(name)
        guard !name.isEmpty else { return }
        changeLayout { $0.renamePane(id, to: name) }
    }

    func renameGroup(_ id: UUID, to name: String) {
        let name = singleLine(name)
        guard !name.isEmpty else { return }
        changeLayout { $0.renameGroup(id, to: name) }
    }

    // MARK: Undo

    var canUndo: Bool { !history.isEmpty }

    /// Whether the last thing the user did was changing the desk, not typing in a terminal.
    var isUndoNext: Bool { canUndo && !hasTypedSinceLastStep }

    func noteTyping() {
        hasTypedSinceLastStep = true
    }

    private func remember(_ earlier: Desk) {
        history.record(earlier)
        hasTypedSinceLastStep = false
    }

    func undo() {
        guard let restored = history.undo(desk) else { return }
        desk = restored
        notice = nil
        glideCount += 1
    }

    /// One step to undo.
    private func changeLayout(_ change: (inout Desk) -> Void) {
        let before = desk
        change(&desk)
        guard desk != before else { return }
        remember(before)
        glideCount += 1
    }

    // MARK: Notices

    func notify(_ text: String, canUndo: Bool = false) {
        notice = Notice(text: text, canUndo: canUndo)
    }

    func dismissNotice() {
        notice = nil
    }

    // MARK: Shortcuts

    @discardableResult
    func saveShortcut(_ shortcut: Shortcut) -> Shortcut? {
        guard let cleaned = shortcut.cleaned else { return nil }
        if let index = desk.shortcuts.firstIndex(where: { $0.id == cleaned.id }) {
            desk.shortcuts[index] = cleaned
        } else {
            desk.shortcuts.append(cleaned)
        }
        return cleaned
    }

    func removeShortcut(_ id: UUID) {
        desk.shortcuts.removeAll { $0.id == id }
    }

    /// Commands found on this computer, unless the user already has a shortcut for them.
    func addShortcuts(forTools tools: [String]) {
        for tool in tools where !desk.shortcuts.contains(where: { $0.command == tool }) {
            saveShortcut(Shortcut(name: tool.capitalized, command: tool))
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

    func showGroup(_ id: UUID) {
        glideCount += 1
        enlargedPaneID = nil
        guard let outline = desk.outline(of: id) else { return }
        desk.camera = .fitting(outline, in: viewport)
    }

    private func reveal(_ id: UUID) {
        guard let pane = desk.pane(id) else { return }
        desk.camera = desk.camera.showing(pane.frame, in: viewport)
    }

    // MARK: Theme

    func setTheme(_ choice: ThemeChoice) {
        desk.theme = choice
    }

    // MARK: Sessions

    func startSession(_ pane: Pane, running command: String? = nil) {
        let launch = launch(pane.id)
        let session = PaneSession(paneID: pane.id, surface: makeSurface())
        sessions[pane.id] = session
        session.surface.onEvent = { [weak self] in self?.handle($0, from: pane.id) }
        session.start(launch, folder: folderToOpen(pane), running: command, at: now())
        if openPaneID == pane.id { note(.openChanged(true), in: session) }
        if session.needsChecking { startCheckingProcesses() }
    }

    private func folderToOpen(_ pane: Pane) -> String {
        let folder = existingFolder(pane.folder)
        guard folder != pane.folder else { return folder }
        desk.changeFolder(of: pane.id, to: folder)
        let missing = (pane.folder as NSString).lastPathComponent
        notify("A pasta \(missing) não existe mais. Abri em \((folder as NSString).abbreviatingWithTildeInPath).")
        return folder
    }

    private func handle(_ event: SurfaceEvent, from id: UUID) {
        guard let session = sessions[id] else { return }
        switch event {
        case .signal(let signal):
            if signal != .attention { session.noteReport() }
            let command = session.runningCommand
            note(.signal(signal), in: session)
            follow(signal, after: command, in: session)
        case .agent(let state): note(.agent(state), in: session)
        case .resume(let report): follow(report, in: session)
        case .bell: note(.bell, in: session)
        case .interruptSent: note(.interruptSent, in: session)
        case .exited: handleExit(of: session)
        }
    }

    private func follow(_ signal: TerminalSignal, after command: String?, in session: PaneSession) {
        switch signal {
        case .folder(let folder): changeFolder(of: session, to: folder)
        case .ready: session.becomeReady()
        case .commandStarted(let typed, let expanded): followCommand(typed, expanded: expanded, in: session)
        case .commandFinished: endCommand(command, in: session)
        case .attention: break
        }
    }

    private func followCommand(_ typed: String, expanded: String?, in session: PaneSession) {
        // What was saved still says how to bring the program back, until it speaks for itself.
        if typed != resumeProgramCommand { desk.setResume(resumeAction(for: typed, expanded: expanded), of: session.paneID) }
        followCommandStart(typed, in: session)
    }

    private func endCommand(_ command: String?, in session: PaneSession) {
        let action = desk.pane(session.paneID)?.resume
        desk.setResume(nil, of: session.paneID)
        followCommandEnd(command, action: action, in: session)
    }

    func setProgram(_ program: ResumableProgram?, of session: PaneSession) {
        if desk.pane(session.paneID)?.program != program { desk.setProgram(program, of: session.paneID) }
    }

    /// Its end was never reported, so nothing is known about it.
    func forgetCommand(of session: PaneSession) {
        let command = session.runningCommand
        note(.signal(.commandFinished(exitCode: 0)), in: session)
        endCommand(command, in: session)
    }

    func changeFolder(of session: PaneSession, to folder: String) {
        guard desk.pane(session.paneID)?.folder != folder else { return session.showFolder(folder) }
        desk.changeFolder(of: session.paneID, to: folder)
        session.showFolder(folder)
    }

    private func handleExit(of session: PaneSession) {
        switch shellExit(runningFor: now().timeIntervalSince(session.startedAt)) {
        case .closePane: closePane(session.paneID)
        case .keepPaused: _ = stop(session)
        }
    }
}

/// Short message at the bottom of the desk.
struct Notice: Equatable, Identifiable {
    let id = UUID()
    let text: String
    let canUndo: Bool
}

struct NameQuestion: Equatable {
    let title: String
    let current: String
    let confirmation: String
}

enum ShortcutAnswer: Equatable, Sendable {
    case save(Shortcut)
    case remove
}
