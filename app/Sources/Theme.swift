import AppKit
import BoardCore
import SwiftUI

/// The approved look: warm paper or studio obsidian, one signature colour, SF Pro.
enum Theme {
    static let accent = Color.accentColor
    static let wall = dynamic(light: 0xF6F5F1, dark: 0x161618)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x242428)
    static let pillActive = dynamic(light: 0xFFFFFF, dark: 0x34343A)
    /// Slightly deeper on light and warmer/brighter on dark so small accent labels read cleanly.
    static let accentText = dynamic(light: 0xC9351F, dark: 0xFF7B61)

    static func noteFill(_ tint: NoteTint) -> Color {
        switch tint {
        case .warm: card
        case .amber: dynamic(light: 0xFFF4E4, dark: 0x30271E)
        case .sage: dynamic(light: 0xEDF7F0, dark: 0x1E2C23)
        case .slate: dynamic(light: 0xECF5F7, dark: 0x1D2A2F)
        case .coral: dynamic(light: 0xFDEFF2, dark: 0x312127)
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let v = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
        })
    }

    static let section = Font.system(size: 19, weight: .bold)
    static let label = Font.system(size: 13.5, weight: .semibold)
    static let fact = Font.system(size: 11).monospacedDigit()
}

/// "2026-11-29" → "29 Nov"
func shortDay(_ iso: String?) -> String? {
    guard let iso, iso.count >= 10 else { return nil }
    let parser = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    guard let date = try? parser.parse(String(iso.prefix(10))) else { return nil }
    var style = Date.FormatStyle(timeZone: .gmt).day().month(.abbreviated)
    style.locale = Locale(identifier: "en_GB")
    return date.formatted(style)
}
