import SwiftUI

/// The colours of the agreed screens.
enum Theme {
    static let accent = dynamic(light: 0xB3202C, dark: 0xD63A46)
    /// The card of the active game has the same red in both modes.
    static let deepRed = Color(uiColor: UIColor(rgb: 0xB3202C))
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let line = dynamic(light: 0xE3E3E8, dark: 0x38383A)
    /// The row of the player whose number is being entered.
    static let tint = dynamic(light: 0xFBE9EA, dark: 0x3A1A1D)
    static let key = dynamic(light: 0xF2F2F7, dark: 0x2C2C2E)

    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(uiColor: UIColor { UIColor(rgb: $0.userInterfaceStyle == .dark ? dark : light) })
    }
}

private extension UIColor {
    convenience init(rgb: Int) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
