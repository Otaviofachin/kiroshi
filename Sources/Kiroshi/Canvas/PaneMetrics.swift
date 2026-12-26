import Foundation

enum PaneMetrics {
    static let headerHeight: CGFloat = 38
    static let cornerRadius: CGFloat = 10

    /// Room for 80 columns by 24 lines.
    static let defaultSize: CGSize = {
        let terminal = SwiftTermSurface.size(columns: 80, rows: 24)
        return CGSize(width: terminal.width, height: terminal.height + headerHeight)
    }()
}
