import AppKit
import KiroshiCore
import KiroshiSystem

enum SurfaceEvent: Equatable {
    case signal(TerminalSignal)
    /// Nil when the program stopped reporting its status.
    case agent(AgentState?)
    case resume(ResumeReport)
    case bell
    case interruptSent
    case exited(Int32?)
}

/// A terminal that can be drawn and typed into. Hides which library does it.
protocol TerminalSurface: AnyObject {
    var view: NSView { get }
    /// Where the keyboard focus goes.
    var focusTarget: NSView { get }
    var onEvent: ((SurfaceEvent) -> Void)? { get set }
    /// Nil until the shell starts.
    var process: ShellProcess? { get }
    /// Last line with something written, for the summary card.
    var lastLine: String { get }
    /// Desk zoom, so text is drawn sharp at the size it is shown.
    var zoom: CGFloat { get set }

    func start(_ launch: ShellLaunch, folder: String)
    func send(_ text: String)
    func apply(_ palette: Palette)
    static func size(columns: Int, rows: Int) -> CGSize
}
