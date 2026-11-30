import AppKit
import SwiftUI

/// The approved look: warm paper or graphite, one signature colour, SF Pro.
enum Theme {
    static let accent = Color.accentColor
    static let wall = dynamic(light: 0xF7F6F3, dark: 0x1E1E20)
    static let card = dynamic(light: 0xFFFFFF, dark: 0x2A2A2D)
    /// Slightly deeper than the accent, so small accent text stays readable.
    static let accentText = dynamic(light: 0xC9351F, dark: 0xFF6E52)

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
