import Foundation
import SwiftTerm

/// Keeps programs from reading the clipboard, which the library allows. Everything else goes on to the terminal.
final class ClipboardGuard: TerminalViewDelegate {
    private weak var terminal: LocalProcessTerminalView?

    init(_ terminal: LocalProcessTerminalView) {
        self.terminal = terminal
    }

    func clipboardRead(source: TerminalView) -> Data? {
        nil
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        terminal?.clipboardCopy(source: source, content: content)
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        terminal?.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        terminal?.setTerminalTitle(source: source, title: title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        terminal?.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        terminal?.send(source: source, data: data)
    }

    func scrolled(source: TerminalView, position: Double) {
        terminal?.scrolled(source: source, position: position)
    }

    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        terminal?.requestOpenLink(source: source, request: request)
    }

    func bell(source: TerminalView, style: BellStyle) {
        terminal?.bell(source: source, style: style)
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        terminal?.rangeChanged(source: source, startY: startY, endY: endY)
    }

    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        terminal?.programStatusChanged(source: source, records: records)
    }
}
