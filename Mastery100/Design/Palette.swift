import SwiftUI
import UIKit

/// Colours by what they are for; no screen names a colour itself. The app looks like a mixing desk at night: everything that is
/// done is a lamp that is on.
extension Color {
    static let page = Color(hex: 0x1A0F29)
    /// Raised surfaces and quiet buttons.
    static let surface = Color(hex: 0x291A3C)
    /// A lamp that is off, the empty part of a gauge.
    static let off = Color(hex: 0x4D3A6B, increased: 0x7A66A0)
    /// Open boxes, arrows, lines that connect.
    static let track = Color(hex: 0x8571AC, increased: 0xB9ABCB)

    static let ink = Color(hex: 0xF6F1FB)
    static let inkSecondary = Color(hex: 0xB9ABCB, increased: 0xDDD3E8)
    static let inkTertiary = Color(hex: 0xA394BB, increased: 0xC9BCD9)
    /// Text and symbols on `accent`.
    static let inkOnAccent = Color(hex: 0x10143A)
    static let hairline = Color(hex: 0xC8B4F0).opacity(0.14)

    static let accent = Color(hex: 0x8DA8FF)
    static let good = Color(hex: 0x6FE0A0)
    static let bad = Color(hex: 0xFF8781)
    static let caution = Color(hex: 0xFFC46B)

    /// Lamps that measure something instead of ticking it off.
    static let lit = Color(hex: 0xCFC3E0)
    static let military = Color(hex: 0xA99BC2)
    static let gold = Color(hex: 0xF2C14A)
    static let platinum = Color(hex: 0xF3F4F6)
    static let harmonic = Color(hex: 0xF0445A)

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
    static var off: Color { .off }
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
    static let margin: CGFloat = 18
    static let section: CGFloat = 36
}
