import Testing
import SwiftUI
import UIKit
@testable import Unlit

/// The warm palette must stay readable in light and dark (WCAG AA).
struct ThemeContrastTests {
    static let modes: [UIUserInterfaceStyle] = [.light, .dark]

    /// WCAG 2.x contrast ratio of two colors resolved for `style`.
    static func contrast(_ a: Color, _ b: Color, _ style: UIUserInterfaceStyle) -> Double {
        let la = luminance(a, style), lb = luminance(b, style)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    static func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        resolved.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        func channel(_ c: CGFloat) -> Double {
            let c = Double(c)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    static func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> String {
        let resolved = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        resolved.getRed(&r, green: &g, blue: &b, alpha: &alpha)
        return String(format: "%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    @Test(arguments: modes)
    func textPairs_meetAA_inLightAndDark(_ style: UIUserInterfaceStyle) {
        let c = Theme.Colors.self
        for surface in [("background", c.background), ("card", c.card), ("miniCard", c.miniCard)] {
            for text in [("textPrimary", c.textPrimary), ("textSecondary", c.textSecondary), ("primary", c.primary)] {
                let ratio = Self.contrast(text.1, surface.1, style)
                #expect(ratio >= 4.5, "\(text.0) on \(surface.0) (\(style.rawValue)): \(ratio)")
            }
        }
        #expect(Self.contrast(c.onPrimary, c.primary, style) >= 4.5, "onPrimary on primary (\(style.rawValue))")
        // The paywall's "Best value" badge: small bold text on terracotta.
        #expect(Self.contrast(c.onPrimary, c.accentWarm, style) >= 4.5, "onPrimary on accentWarm (\(style.rawValue))")
        // The emergency call button.
        #expect(Self.contrast(c.onUrgent, c.urgent, style) >= 4.5, "onUrgent on urgent (\(style.rawValue))")
        for surface in [c.background, c.card] {
            // Section labels are small text (caption), so AA for normal text: 4.5:1.
            #expect(Self.contrast(c.label, surface, style) >= 4.5, "label (\(style.rawValue))")
        }
    }

    @Test(arguments: modes)
    func accents_visibleOnCards(_ style: UIUserInterfaceStyle) {
        let c = Theme.Colors.self
        #expect(Self.contrast(c.accentWarm, c.track, style) >= 3.0, "accentWarm on track (\(style.rawValue))")
        #expect(Self.contrast(c.accentWarm, c.card, style) >= 3.0, "accentWarm on card (\(style.rawValue))")
        #expect(Self.contrast(c.urgent, c.card, style) >= 3.0, "urgent on card (\(style.rawValue))")
    }

    @Test func lightAndDark_differ() {
        for token in Theme.Colors.all where token.name != "accentWarm" {
            #expect(Self.hex(token.color, .light) != Self.hex(token.color, .dark), "\(token.name)")
        }
    }
}
