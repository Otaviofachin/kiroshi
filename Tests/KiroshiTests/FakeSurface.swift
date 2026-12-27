import AppKit
import KiroshiCore
import KiroshiSystem
@testable import Kiroshi

/// A terminal that only records what it was asked to do.
@MainActor
final class FakeSurface: TerminalSurface {
    private let focusable = FocusableView()
    var view: NSView { focusable }
    var focusTarget: NSView { focusable }
    var keys: [String] { focusable.keys }
    var onEvent: ((SurfaceEvent) -> Void)?
    var process: ShellProcess?
    var lastLine = ""
    var zoom: CGFloat = 1
    private(set) var launches: [ShellLaunch] = []
    private(set) var folders: [String] = []
    private(set) var sent: [String] = []
    private(set) var palettes: [Palette] = []

    func start(_ launch: ShellLaunch, folder: String) {
        launches.append(launch)
        folders.append(folder)
    }

    func send(_ text: String) {
        sent.append(text)
    }

    func apply(_ palette: Palette) {
        palettes.append(palette)
    }

    static func size(columns: Int, rows: Int) -> CGSize {
        CGSize(width: columns * 8, height: rows * 16)
    }
}

private final class FocusableView: NSView {
    private(set) var keys: [String] = []
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
    override func keyDown(with event: NSEvent) { keys.append(event.charactersIgnoringModifiers ?? "") }
}
