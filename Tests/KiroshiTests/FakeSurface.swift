import AppKit
import KiroshiCore
import KiroshiSystem
@testable import Kiroshi

/// A terminal that only records what it was asked to do.
final class FakeSurface: TerminalSurface {
    let view: NSView = FocusableView()
    var focusTarget: NSView { view }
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
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {}
}
