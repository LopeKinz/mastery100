import SwiftUI
import UIKit

/// Colours by what they are for; no screen names a colour itself.
extension Color {
    static let page = Color(hex: 0x000000)
    /// Raised surfaces and quiet buttons.
    static let surface = Color(hex: 0x1C1D21)
    /// Empty part of a bar, an open ring.
    static let track = Color(hex: 0x4A4C55, increased: 0x8B8E99)

    static let ink = Color(hex: 0xFFFFFF)
    static let inkSecondary = Color(hex: 0xB4B6BF, increased: 0xD6D8DE)
    static let inkTertiary = Color(hex: 0x8E919C, increased: 0xB4B6BF)
    /// Text and symbols on `accent`.
    static let inkOnAccent = Color(hex: 0x000000)
    static let hairline = Color.white.opacity(0.14)

    static let accent = Color(hex: 0xFFFFFF)
    static let good = Color(hex: 0x5FD48C)
    static let bad = Color(hex: 0xFF8078)
    static let caution = Color(hex: 0xF2C14E)

    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    /// The quiet inks step up when Increase Contrast is on.
    private init(hex: UInt32, increased: UInt32) {
        let normal = UIColor(Color(hex: hex)), strong = UIColor(Color(hex: increased))
        self.init(uiColor: UIColor { $0.accessibilityContrast == .high ? strong : normal })
    }
}

extension ShapeStyle where Self == Color {
    static var page: Color { .page }
    static var surface: Color { .surface }
    static var track: Color { .track }
    static var ink: Color { .ink }
    static var inkSecondary: Color { .inkSecondary }
    static var inkTertiary: Color { .inkTertiary }
    static var inkOnAccent: Color { .inkOnAccent }
    static var hairline: Color { .hairline }
    static var accent: Color { .accent }
    static var good: Color { .good }
    static var bad: Color { .bad }
    static var caution: Color { .caution }
}

/// Distances used everywhere; the page margin is the one vertical line everything hangs on.
enum Space {
    static let margin: CGFloat = 20
    static let section: CGFloat = 36
}
