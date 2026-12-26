#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// What part of the desk the window shows. World and screen both grow downwards.
public struct Camera: Codable, Equatable, Sendable {
    public static let zoomRange: ClosedRange<CGFloat> = 0.15...1.6
    private static let cardThreshold: CGFloat = 0.7
    private static let fittingMargin: CGFloat = 48
    private static let fittingTopMargin: CGFloat = 66
    private static let revealMargin: CGFloat = 30

    /// World point drawn at the top left corner of the window.
    public var origin: CGPoint
    public var zoom: CGFloat

    public init(origin: CGPoint = .zero, zoom: CGFloat = 1) {
        self.origin = origin
        self.zoom = zoom
    }

    /// Far away, a terminal is unreadable and a summary card takes its place.
    public var showsCards: Bool { zoom < Self.cardThreshold }

    /// Multiplies borders and card text so they keep their size on screen.
    public var chromeScale: CGFloat { min(4, 1 / zoom) }

    public func toWorld(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + point.x / zoom, y: origin.y + point.y / zoom)
    }

    public func toScreen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) * zoom, y: (point.y - origin.y) * zoom)
    }

    public func zoomed(by factor: CGFloat, around screenPoint: CGPoint) -> Camera {
        let anchor = toWorld(screenPoint)
        let newZoom = Self.clamped(zoom * factor)
        return Camera(
            origin: CGPoint(x: anchor.x - screenPoint.x / newZoom, y: anchor.y - screenPoint.y / newZoom),
            zoom: newZoom
        )
    }

    /// Centers `rect` in the window without enlarging it past its actual size.
    public static func fitting(_ rect: CGRect, in viewport: CGSize) -> Camera {
        let available = CGSize(
            width: viewport.width - fittingMargin * 2,
            height: viewport.height - fittingTopMargin - fittingMargin
        )
        let zoom = clamped(min(1, available.width / max(rect.width, 1), available.height / max(rect.height, 1)))
        let centerX = viewport.width / 2
        let centerY = fittingTopMargin + available.height / 2
        return Camera(origin: CGPoint(x: rect.midX - centerX / zoom, y: rect.midY - centerY / zoom), zoom: zoom)
    }

    /// Like `fitting`, but never so far that the terminal turns into a card.
    public static func focusing(on rect: CGRect, in viewport: CGSize) -> Camera {
        let whole = fitting(rect, in: viewport)
        guard whole.showsCards else { return whole }
        return Camera(origin: rect.origin, zoom: cardThreshold).revealing(rect, in: viewport)
    }

    /// Moves just enough for `rect` to be visible, keeping the zoom.
    public func revealing(_ rect: CGRect, in viewport: CGSize) -> Camera {
        Camera(
            origin: CGPoint(
                x: revealedOrigin(origin.x, start: rect.minX, length: rect.width, room: viewport.width),
                y: revealedOrigin(origin.y, start: rect.minY, length: rect.height, room: viewport.height)
            ),
            zoom: zoom
        )
    }

    /// Like `revealing`, but steps back when `rect` is larger than the window.
    public func showing(_ rect: CGRect, in viewport: CGSize) -> Camera {
        let margins = Self.revealMargin * 2
        let fits = rect.width * zoom + margins <= viewport.width && rect.height * zoom + margins <= viewport.height
        return fits ? revealing(rect, in: viewport) : .fitting(rect, in: viewport)
    }

    /// A step between two cameras. The visible area changes at a constant pace, so nothing swerves.
    public func gliding(to end: Camera, progress: CGFloat) -> Camera {
        guard progress > 0 else { return self }
        guard progress < 1 else { return end }
        func between(_ start: CGFloat, _ end: CGFloat) -> CGFloat { start + (end - start) * progress }
        return Camera(
            origin: CGPoint(x: between(origin.x, end.origin.x), y: between(origin.y, end.origin.y)),
            zoom: 1 / between(1 / zoom, 1 / end.zoom)
        )
    }

    private func revealedOrigin(_ origin: CGFloat, start: CGFloat, length: CGFloat, room: CGFloat) -> CGFloat {
        let margin = Self.revealMargin / zoom
        let furthest = start - margin
        let nearest = start + length + margin - room / zoom
        return min(furthest, max(origin, nearest))
    }

    private static func clamped(_ zoom: CGFloat) -> CGFloat {
        min(zoomRange.upperBound, max(zoomRange.lowerBound, zoom))
    }
}
