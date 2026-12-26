import AppKit
import KiroshiCore

struct Palette: Equatable {
    let isDark: Bool
    let background: NSColor
    let panel: NSColor
    let group: NSColor
    let ink: NSColor
    let secondary: NSColor
    let line: NSColor
    /// Means "needs you" and nothing else.
    let accent: NSColor
    let accentInk: NSColor
    let dots: NSColor
    /// The sixteen colors programs refer to by number.
    let terminalColors: [NSColor]

    static let light = Palette(
        isDark: false,
        background: NSColor(hex: 0xEFEFED),
        panel: NSColor(hex: 0xFFFFFF),
        group: NSColor(hex: 0xE2E2DF),
        ink: NSColor(hex: 0x171717),
        secondary: NSColor(hex: 0x565656),
        line: NSColor(hex: 0xC8C8C4),
        accent: NSColor(hex: 0xB93A08),
        accentInk: NSColor(hex: 0xFFFFFF),
        dots: NSColor(hex: 0xCFCFCB),
        terminalColors: [
            0x24292F, 0xCF222E, 0x116329, 0x7D4E00, 0x0969DA, 0x8250DF, 0x1B7C83, 0x6E7781,
            0x57606A, 0xA40E26, 0x1A7F37, 0x633C01, 0x0550AE, 0x6639BA, 0x3192AA, 0x8C959F,
        ].map { NSColor(hex: $0) }
    )

    static let dark = Palette(
        isDark: true,
        background: NSColor(hex: 0x141414),
        panel: NSColor(hex: 0x1C1C1C),
        group: NSColor(hex: 0x1A1A1A),
        ink: NSColor(hex: 0xEDEDED),
        secondary: NSColor(hex: 0xA0A0A0),
        line: NSColor(hex: 0x303030),
        accent: NSColor(hex: 0xFF9152),
        accentInk: NSColor(hex: 0x1D0D04),
        dots: NSColor(hex: 0x2A2A2A),
        terminalColors: [
            0x484F58, 0xFF7B72, 0x3FB950, 0xD29922, 0x58A6FF, 0xBC8CFF, 0x39C5CF, 0xB1BAC4,
            0x6E7681, 0xFFA198, 0x56D364, 0xE3B341, 0x79C0FF, 0xD2A8FF, 0x56D4DD, 0xFFFFFF,
        ].map { NSColor(hex: $0) }
    )

    static func current(for appearance: NSAppearance) -> Palette {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
    }
}

extension NSColor {
    convenience init(hex: Int) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension ThemeChoice {
    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}
