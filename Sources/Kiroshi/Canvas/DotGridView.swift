import AppKit
import KiroshiCore

/// Dotted background. Panning only shifts it, so it is redrawn just when the zoom changes.
final class DotGridView: NSView {
    private static let spacing: CGFloat = 24
    private static let dotSize: CGFloat = 1.5

    private var step = DotGridView.spacing
    var color = NSColor.clear {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func show(_ camera: Camera, in size: CGSize) {
        let newStep = Self.spacing * camera.zoom * (camera.zoom < 0.5 ? 2 : 1)
        if newStep != step {
            step = newStep
            needsDisplay = true
        }
        let start = camera.toScreen(.zero)
        frame = CGRect(
            x: start.x.truncatingRemainder(dividingBy: step) - step,
            y: start.y.truncatingRemainder(dividingBy: step) - step,
            width: size.width + step * 2,
            height: size.height + step * 2
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        color.setFill()
        let columns = Int(bounds.width / step) + 1, rows = Int(bounds.height / step) + 1
        let dots = (0..<rows).flatMap { row in
            (0..<columns).map { column in
                NSRect(x: CGFloat(column) * step, y: CGFloat(row) * step, width: Self.dotSize, height: Self.dotSize)
            }
        }
        NSGraphicsContext.current?.cgContext.fill(dots)
    }
}
