import AppKit
import DocCore
import SwiftUI

nonisolated enum Palette {
    static let accent = NSColor(light: Accent.light, dark: Accent.dark)
    static let text = NSColor(light: 0x1D1D1F, dark: 0xF2F2F4)

    static let secondaryText = NSColor(light: 0x707073, dark: 0x98989D)
    static let destructive = NSColor(light: 0xD93B30, dark: 0xFF6359)

    static let sidebarBackground = NSColor(light: 0xF5F5F7, dark: 0x262628)
    static let sidebarBorder = NSColor(light: 0xE1E1E3, dark: 0x3A3A3C)
    static let sidebarSelection = NSColor(light: 0xD3E1F0, dark: 0x2B4261)
    static let sidebarHover = NSColor(light: 0xEAEAEC, dark: 0x313133)
    static let sidebarIcon = NSColor(light: 0x6E6E73, dark: 0xA1A1A6)
    static let searchField = NSColor(light: 0xE9E9E9, dark: 0x353537)
    static let searchPlaceholder = NSColor(light: 0x737375, dark: 0x8E8E93)

    static let trafficClose = NSColor(hex: 0xFF5F57)
    static let trafficMinimize = NSColor(hex: 0xFEBC2E)
    static let trafficZoom = NSColor(hex: 0x28C840)
    static let trafficInactive = NSColor(light: 0xDADADC, dark: 0x4A4A4D)
    static let trafficStroke = NSColor(light: NSColor(black: 0.12), dark: NSColor(black: 0.3))

    static let toolbarBackground = NSColor(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let toolbarLine = NSColor(light: 0xE2E2E2, dark: 0x343436)
    static let buttonActiveBackground = NSColor(light: 0xE3EFFA, dark: 0x243B59)
    static let buttonInactive = NSColor(light: 0x5F5F5F, dark: 0xB4B4B9)
    static let buttonHover = NSColor(light: 0xF0F0F1, dark: 0x2C2C2E)
    static let swatchBorder = NSColor(light: NSColor(black: 0.1), dark: NSColor(white: 1, alpha: 0.16))
    static let emptyHighlightBar = NSColor(light: 0xE4E4E6, dark: 0x3C3C3F)

    static let menuBackground = NSColor(light: 0xFFFFFF, dark: 0x2A2A2C)
    static let menuBorder = NSColor(light: 0xE2E2E4, dark: 0x3E3E41)
    static let menuHover = NSColor(light: 0xEEF3FA, dark: 0x2C405B)
    static let menuSeparator = NSColor(light: 0xEBEBED, dark: 0x3A3A3D)
    static let menuShadow = NSColor(light: NSColor(black: 0.12), dark: NSColor(black: 0.45))

    static let windowBackground = NSColor(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let deskBackground = NSColor(light: 0xF0F0F2, dark: 0x161617)
    static let pageBackground = NSColor(light: 0xFFFFFF, dark: 0x2A2A2C)
    static let pageBorder = NSColor(light: 0xE1E1E3, dark: 0x3A3A3C)
    static let pageShadow = NSColor(light: NSColor(black: 0.06), dark: NSColor(black: 0.35))
    static let pageNumber = NSColor(light: 0x707073, dark: 0x98989D)
    static let quoteBar = NSColor(light: 0xD2D2D7, dark: 0x4C4C50)
    static let rule = NSColor(light: 0xC7C7CC, dark: 0x55555A)
    static let tableBorder = NSColor(light: 0xC7C7CC, dark: 0x4C4C50)
    static let tableHeader = NSColor(light: 0xF5F5F7, dark: 0x343437)
    static let marker = NSColor(light: 0x5F5F5F, dark: 0xB4B4B9)
    static let selectionTint = accent.dynamicAlpha(light: 0.18, dark: 0.38)
    static let matchTint = NSColor(light: 0xFDE9A9, dark: 0x5E4F1C)
    static let placeholderText = accent
    static let placeholderFill = accent.dynamicAlpha(light: 0.09, dark: 0.2)

    static let settingsCard = NSColor(light: 0xF5F5F7, dark: 0x262628)
    static let settingsSeparator = NSColor(light: 0xE5E5E7, dark: 0x343436)
    static let segmentTrack = NSColor(light: 0xE6E6E8, dark: 0x343437)
    static let segmentSelected = NSColor(light: 0xFFFFFF, dark: 0x5A5A5E)
    static let neutralButton = NSColor(light: 0xE6E6E8, dark: 0x3A3A3D)
    static let backdrop = NSColor(light: NSColor(black: 0.06), dark: NSColor(black: 0.3))
    static let onAccent = NSColor.white
}

nonisolated enum Swatches {
    static let highlights = TextColor.highlights
    static let texts = TextColor.inks

    static let highlightNames = [String(localized: "Gris"), String(localized: "Vert"), String(localized: "Jaune"), String(localized: "Bleu"), String(localized: "Rose"), String(localized: "Violet"), String(localized: "Orange")]
    static let textNames = [String(localized: "Gris"), String(localized: "Rouge"), String(localized: "Orange"), String(localized: "Vert"), String(localized: "Bleu"), String(localized: "Violet"), String(localized: "Rose")]

    static let darkHighlights: [UInt32: UInt32] = [
        0xF1F1F3: 0x3A3A3D,
        0xE1F4E1: 0x25402A,
        0xFDF4CB: 0x4A4122,
        0xE1EDFD: 0x22354F,
        0xFCE4EC: 0x4A2633,
        0xEDE4FA: 0x35294B,
        0xFDE9D6: 0x4A3222,
    ]

    static let darkInks: [UInt32: UInt32] = [
        0x8E8E93: 0xAEAEB2,
        0xD93B30: 0xFF6B61,
        0xD9730D: 0xFFA24A,
        0x3E8E47: 0x63C56D,
        0x2F6FD6: 0x6AA2FF,
        0x8A4FD0: 0xB48AF5,
        0xC2357A: 0xF070AC,
    ]

    static func highlight(_ color: TextColor) -> NSColor {
        NSColor(light: color.rgb, dark: darkHighlights[color.rgb] ?? darkened(color.rgb))
    }

    static func ink(_ color: TextColor?) -> NSColor {
        guard let color else {
            return Palette.text
        }
        return NSColor(light: color.rgb, dark: darkInks[color.rgb] ?? lightened(color.rgb))
    }

    static func bar(forHighlight color: TextColor?) -> NSColor {
        guard let color else {
            return Palette.emptyHighlightBar
        }
        let dark = darkHighlights[color.rgb] ?? darkened(color.rgb)
        return NSColor(light: NSColor(hex: color.rgb).scaled(0.9), dark: NSColor(hex: dark).scaled(1.35))
    }

    static func name(of color: TextColor, among colors: [TextColor], names: [String]) -> String {
        colors.firstIndex(of: color).map { names[$0] } ?? String(localized: "Personnalisée")
    }

    static func darkened(_ rgb: UInt32) -> UInt32 {
        let color = NSColor(hex: rgb)
        let tinted = NSColor(hue: color.hueComponent, saturation: min(1, color.saturationComponent * 3), brightness: 0.28, alpha: 1)
        return tinted.rgb
    }

    static func lightened(_ rgb: UInt32) -> UInt32 {
        let color = NSColor(hex: rgb)
        guard color.brightnessComponent < 0.75 else {
            return rgb
        }
        return (color.blended(withFraction: 0.4, of: .white) ?? color).rgb
    }
}

extension NSAppearance {
    nonisolated var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}

extension NSColor {
    nonisolated convenience init(black alpha: CGFloat) {
        self.init(srgbRed: 0, green: 0, blue: 0, alpha: alpha)
    }

    nonisolated convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    nonisolated convenience init(light: UInt32, dark: UInt32) {
        self.init(light: NSColor(hex: light), dark: NSColor(hex: dark))
    }

    nonisolated convenience init(light: NSColor, dark: NSColor) {
        self.init(name: nil) { appearance in
            appearance.isDark ? dark : light
        }
    }

    nonisolated func dynamicAlpha(light: CGFloat, dark: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            var resolved = self
            appearance.performAsCurrentDrawingAppearance {
                resolved = self.usingColorSpace(.sRGB) ?? self
            }
            return resolved.withAlphaComponent(appearance.isDark ? dark : light)
        }
    }

    nonisolated var rgb: UInt32 {
        let color = usingColorSpace(.sRGB) ?? self
        let channel = { (value: CGFloat) in UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return channel(color.redComponent) << 16 | channel(color.greenComponent) << 8 | channel(color.blueComponent)
    }

    nonisolated func scaled(_ factor: CGFloat) -> NSColor {
        let color = usingColorSpace(.sRGB) ?? self
        return NSColor(srgbRed: min(color.redComponent * factor, 1), green: min(color.greenComponent * factor, 1), blue: min(color.blueComponent * factor, 1), alpha: 1)
    }
}

extension Color {
    init(_ color: NSColor) {
        self.init(nsColor: color)
    }
}
