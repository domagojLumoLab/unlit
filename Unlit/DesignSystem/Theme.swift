import SwiftUI
import UIKit

/// The warm look ("calm and warm", docs/specs/2026-12-08-warm-redesign-design.md): every color, spacing
/// and radius the screens use. Colors follow the phone's light or dark mode.
enum Theme {
    enum Colors {
        static let background = Color(light: 0xF6F1E9, dark: 0x1E1B17)
        static let card = Color(light: 0xFFFDF8, dark: 0x2A2621)
        static let miniCard = Color(light: 0xE7EFE9, dark: 0x23302B)
        static let primary = Color(light: 0x2F5D50, dark: 0x9CCBB6)
        static let onPrimary = Color(light: 0xFFFFFF, dark: 0x14231D)
        static let textPrimary = Color(light: 0x2B2A26, dark: 0xEFE8DC)
        static let textSecondary = Color(light: 0x5C574D, dark: 0xBDB4A4)
        /// Small capitalized section labels, so AA for normal text (4.5:1) on the background and cards.
        /// Both modes are darker/lighter than the mockup's #9A9284 / #8C8475, which fell short of that.
        static let label = Color(light: 0x6F685C, dark: 0x9A9283)
        /// Achievements and progress only. Light is darker than the mockup's #C98A5B, which reached
        /// only 2.8:1 on cards and the track.
        static let accentWarm = Color(light: 0xA8653A, dark: 0xC98A5B)
        static let track = Color(light: 0xE3DDD2, dark: 0x3A352E)
        /// The emergency-service card only: a warm red, apart from sage and terracotta.
        static let urgent = Color(light: 0xB3412E, dark: 0xE07A62)
        /// Text and icons on `urgent`.
        static let onUrgent = Color(light: 0xFFFFFF, dark: 0x2A0E08)

        static let all: [(name: String, color: Color)] = [
            ("background", background), ("card", card), ("miniCard", miniCard), ("primary", primary),
            ("onPrimary", onPrimary), ("textPrimary", textPrimary), ("textSecondary", textSecondary),
            ("label", label), ("accentWarm", accentWarm), ("track", track), ("urgent", urgent),
            ("onUrgent", onUrgent),
        ]
    }

    enum Spacing {
        static let xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0, xxl = 32.0
        /// Side padding of a screen.
        static let screen = 20.0
    }

    enum Radius {
        static let card = 22.0, mini = 20.0, button = 20.0
    }
}

extension Color {
    /// A color that follows light and dark mode.
    init(light: UIColor, dark: UIColor) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }

    /// `0xRRGGBB` for each mode.
    init(light: UInt32, dark: UInt32) {
        self.init(light: UIColor(rgb: light), dark: UIColor(rgb: dark))
    }
}

private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
