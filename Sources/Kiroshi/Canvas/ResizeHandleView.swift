import AppKit
import KiroshiCore

/// Invisible strip over an edge or corner of a pane, inside and just outside of it.
final class ResizeHandleView: NSView {
    static let allEdges: [ResizeEdges] = [
        .top, .bottom, .left, .right, [.top, .left], [.top, .right], [.bottom, .left], [.bottom, .right],
    ]
    private static let edgeThickness: CGFloat = 7
    private static let cornerSize: CGFloat = 18
    private static let outerReach: CGFloat = 6
    /// From afar, the strips of two neighbors still do not meet in the gap between them.
    private static let largestOuterReach: CGFloat = 8
    /// How far down the corner beside the close button goes, however much it grows from afar.
    private static let spaceAboveTitleButtons: CGFloat = 11

    private let edges: ResizeEdges
    private let paneID: UUID
    private let controller: DeskController
    private let mark = CAShapeLayer()
    private var dragStart: NSPoint?

    init(edges: ResizeEdges, paneID: UUID, controller: DeskController) {
        self.edges = edges
        self.paneID = paneID
        self.controller = controller
        super.init(frame: .zero)
        wantsLayer = true
        if growsInPlace {
            mark.fillColor = nil
            mark.lineCap = .round
            mark.opacity = 0
            layer?.addSublayer(mark)
            toolTip = "Arraste para redimensionar. Duplo clique aumenta ou volta"
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// The bottom right corner also enlarges with a double click.
    private var growsInPlace: Bool { edges == [.bottom, .right] }

    var isMarkVisible = false {
        didSet { mark.opacity = isMarkVisible ? 1 : 0 }
    }

    func apply(_ palette: Palette) {
        mark.strokeColor = palette.secondary.cgColor
    }

    func place(in pane: CGRect, scale: CGFloat, hasTitle: Bool) {
        let outerReach = min(Self.largestOuterReach, Self.outerReach * scale)
        let area = pane.insetBy(dx: -outerReach, dy: -outerReach)
        let isCorner = edges.isDisjoint(with: [.left, .right]) == edges.isDisjoint(with: [.top, .bottom])
        let thickness = (isCorner ? Self.cornerSize : Self.edgeThickness) * scale + outerReach
        let width = edges.isDisjoint(with: [.left, .right]) ? area.width : min(thickness, area.width / 3)
        var height = edges.isDisjoint(with: [.top, .bottom]) ? area.height : min(thickness, area.height / 3)
        if hasTitle, edges == [.top, .right] { height = min(height, outerReach + Self.spaceAboveTitleButtons) }
        frame = CGRect(
            x: edges.contains(.right) ? area.maxX - width : area.minX,
            y: edges.contains(.bottom) ? area.maxY - height : area.minY,
            width: width,
            height: height
        )
        if growsInPlace { drawMark(scale: scale, inset: outerReach + 6 * scale) }
    }

    private func drawMark(scale: CGFloat, inset: CGFloat) {
        let length = 7 * scale
        let path = CGMutablePath()
        path.move(to: CGPoint(x: bounds.maxX - inset, y: bounds.maxY - inset - length))
        path.addLine(to: CGPoint(x: bounds.maxX - inset, y: bounds.maxY - inset))
        path.addLine(to: CGPoint(x: bounds.maxX - inset - length, y: bounds.maxY - inset))
        mark.path = path
        mark.lineWidth = 2 * scale
    }

    // MARK: Mouse

    override func cursorUpdate(with event: NSEvent) {
        cursor.set()
    }

    private var cursor: NSCursor {
        guard #available(macOS 15, *) else {
            return edges.isDisjoint(with: [.left, .right]) ? .resizeUpDown : .resizeLeftRight
        }
        let position: NSCursor.FrameResizePosition = switch edges {
        case .top: .top
        case .bottom: .bottom
        case .left: .left
        case .right: .right
        case [.top, .left]: .topLeft
        case [.top, .right]: .topRight
        case [.bottom, .left]: .bottomLeft
        default: .bottomRight
        }
        return .frameResize(position: position, directions: .all)
    }

    override func mouseDown(with event: NSEvent) {
        if growsInPlace, event.clickCount == 2 {
            controller.toggleExpansion(paneID)
        } else {
            dragStart = event.locationInWindow
            controller.beginGesture()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        let zoom = controller.desk.camera.zoom
        controller.resize(paneID, edges: edges, by: CGSize(
            width: (event.locationInWindow.x - dragStart.x) / zoom,
            height: (dragStart.y - event.locationInWindow.y) / zoom
        ))
    }

    override func mouseUp(with event: NSEvent) {
        guard dragStart != nil else { return }
        dragStart = nil
        controller.endGesture()
    }
}
