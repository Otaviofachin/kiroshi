import AppKit
import KiroshiCore
import KiroshiSystem
import os
import SwiftTerm

private let logger = Logger(subsystem: "io.github.otaviofachin.kiroshi", category: "terminal")

final class SwiftTermSurface: TerminalSurface {
    /// Lines kept above the screen, against the 500 the library keeps.
    private static let scrollback = 10_000
    private static let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    private static let padding: CGFloat = 10
    private static let cellSize = measureCell()

    let terminal = ReportingTerminalView(
        frame: NSRect(x: 0, y: 0, width: 640, height: 400), font: font, options: TerminalOptions(scrollback: scrollback)
    )
    private let clipboardGuard: ClipboardGuard
    private let container = PaddedView()
    private var observation: TerminalOscObservation?
    private var keyMonitor: Any?
    private weak var watchedLayer: CAMetalLayer?
    private var layerScaleObservation: NSKeyValueObservation?
    var onEvent: ((SurfaceEvent) -> Void)?

    init() {
        clipboardGuard = ClipboardGuard(terminal)
        terminal.terminalDelegate = clipboardGuard
        terminal.optionAsMetaKey = false
        container.embed(terminal, padding: Self.padding)
        do {
            try terminal.setUseMetal(true)
        } catch {
            logger.notice("Sem Metal, desenhando com CoreGraphics: \(error.localizedDescription, privacy: .public)")
        }
        terminal.report = { [weak self] in self?.onEvent?($0) }
        terminal.scaleChanged = { [weak self] in self?.matchTextScale() }
        observeInterruptions()
    }

    isolated deinit {
        keyMonitor.map(NSEvent.removeMonitor)
    }

    var view: NSView { container }
    var focusTarget: NSView { terminal }

    var process: ShellProcess? {
        guard let process = terminal.process, process.shellPid > 0 else { return nil }
        return ShellProcess(shellPID: process.shellPid, descriptor: process.childfd)
    }

    var lastLine: String {
        let rows = terminal.terminalContentSnapshot(region: .history(maximumScrollbackRows: -1))?.rows ?? []
        return rows.lazy.reversed().map { $0.text.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty } ?? ""
    }

    var zoom: CGFloat = 1 {
        didSet { matchTextScale() }
    }

    /// Draws text with the pixels it takes on screen. Whenever AppKit reports a new scale, the library resizes its
    /// drawing layer for the screen but keeps the text at our scale, so both have to be set again.
    private func matchTextScale() {
        guard let layer = terminal.subviews.lazy.compactMap({ $0.layer as? CAMetalLayer }).first else { return }
        watchScale(of: layer)
        let wanted = max(1, (terminal.window?.backingScaleFactor ?? 2) * zoom)
        guard layer.contentsScale != wanted || terminal.metalScaleFactorOverride != wanted else { return }
        terminal.metalScaleFactorOverride = nil
        terminal.metalScaleFactorOverride = wanted
    }

    private func watchScale(of layer: CAMetalLayer) {
        guard watchedLayer !== layer else { return }
        watchedLayer = layer
        layerScaleObservation = layer.observe(\.contentsScale) { [weak self] _, _ in
            DispatchQueue.main.async { self?.matchTextScale() }
        }
    }

    func start(_ launch: ShellLaunch, folder: String) {
        observeSignals(token: launch.token, programToken: launch.programToken)
        terminal.startProcess(
            executable: launch.executable,
            args: [],
            environment: launch.environment.map { "\($0.key)=\($0.value)" },
            execName: launch.execName,
            currentDirectory: folder
        )
    }

    func send(_ text: String) {
        terminal.send(txt: text)
    }

    func apply(_ palette: Palette) {
        container.fill = palette.panel
        terminal.nativeBackgroundColor = palette.panel
        terminal.nativeForegroundColor = palette.ink
        terminal.caretColor = palette.ink
        terminal.selectedTextBackgroundColor = palette.ink.withAlphaComponent(0.2)
        terminal.installColors(palette.terminalColors.map(terminalColor))
        terminal.updateColorScheme(palette.isDark ? .dark : .light)
    }

    static func size(columns: Int, rows: Int) -> CGSize {
        CGSize(
            width: (cellSize.width * CGFloat(columns)).rounded(.up) + padding * 2,
            height: (cellSize.height * CGFloat(rows)).rounded(.up) + padding * 2
        )
    }

    private static func measureCell() -> CGSize {
        let sample = LocalProcessTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), font: font, options: .init())
        let size = sample.getOptimalFrameSize().size, dimensions = sample.terminalDimensions
        return CGSize(width: size.width / CGFloat(dimensions.cols), height: size.height / CGFloat(dimensions.rows))
    }

    /// Reports arrive on a background queue; the main queue keeps their order, which `Task` would not.
    private func observeSignals(token: String?, programToken: String?) {
        observation = terminal.observeOscEvents(codes: [7, 9, 133, 777, 7577]) { [weak self] event in
            if event.code == 7577 {
                let report = programToken.flatMap { resumeReport(payload: event.payload, token: $0, now: .now) }
                if let report { DispatchQueue.main.async { self?.onEvent?(.resume(report)) } }
                return
            }
            guard let signal = terminalSignal(code: event.code, payload: event.payload, token: token) else { return }
            DispatchQueue.main.async {
                self?.onEvent?(.signal(signal))
                // A program that was killed leaves its last report behind.
                if case .commandFinished = signal { self?.terminal.clearProgramStatus() }
            }
        }
    }

    private func observeInterruptions() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if let self, isInterruption(event), event.window?.firstResponder === terminal { onEvent?(.interruptSent) }
            return event
        }
    }
}

func isInterruption(_ event: NSEvent) -> Bool {
    event.charactersIgnoringModifiers == "c"
        && event.modifierFlags.intersection([.control, .command, .option, .shift]) == .control
}

/// Turns the library callbacks into events.
final class ReportingTerminalView: LocalProcessTerminalView {
    var report: ((SurfaceEvent) -> Void)?
    var scaleChanged: (() -> Void)?

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        // The drawing layer hears about it after this view does.
        DispatchQueue.main.async { [weak self] in self?.scaleChanged?() }
    }

    override func bell(source: TerminalView, style: BellStyle) {
        report?(.bell)
    }

    override func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        report?(.agent(mostUrgent(records.map(agentState))))
    }

    override func processTerminated(_ source: LocalProcess, exitCode: Int32?) {
        super.processTerminated(source, exitCode: exitCode)
        report?(.exited(exitCode))
    }

    override func processFailedToStart(_ source: LocalProcess, error: LocalProcessError) {
        super.processFailedToStart(source, error: error)
        report?(.exited(nil))
    }
}

private func agentState(_ record: TerminalProgramStatus) -> AgentState {
    switch record.state {
    case .idle: .idle
    case .working: .working
    case .done: .done
    case .blocked: record.kind == .permission ? .permission : .waiting
    case .error: .error
    }
}

private func terminalColor(_ color: NSColor) -> SwiftTerm.Color {
    func component(_ value: CGFloat) -> UInt16 { UInt16(value * 65535) }
    return SwiftTerm.Color(
        red: component(color.redComponent), green: component(color.greenComponent), blue: component(color.blueComponent)
    )
}

/// Keeps text away from the edges, with the same color behind it.
private final class PaddedView: NSView {
    var fill = NSColor.textBackgroundColor {
        didSet { layer?.backgroundColor = fill.cgColor }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    func embed(_ content: NSView, padding: CGFloat) {
        frame = content.frame.insetBy(dx: -padding, dy: -padding)
        content.setFrameOrigin(NSPoint(x: padding, y: padding))
        content.autoresizingMask = [.width, .height]
        addSubview(content)
    }
}
