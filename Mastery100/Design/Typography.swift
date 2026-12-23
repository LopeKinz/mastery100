import SwiftUI

/// The narrow letters of the names and numbers. They follow Dynamic Type but stop growing before they break the layout.
private struct DisplayFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1
    let size: CGFloat

    func body(content: Content) -> some View {
        content.font(.system(size: size * min(scale, 1.5), weight: .semibold).width(.compressed)).tracking(size < 30 ? 0.4 : 0)
    }
}

extension View {
    /// Names of weapons and camos, big numbers, headings. `size` applies at the standard text size.
    func titleFont(_ size: CGFloat) -> some View { modifier(DisplayFont(size: size)) }

    /// Section headings.
    func headingFont() -> some View { titleFont(28) }

    /// Names in lists.
    func nameFont() -> some View { titleFont(23) }

    /// Light around what matters most on a screen.
    func glow() -> some View { modifier(Glow()) }
}

/// The name of a weapon as large as it goes: long ones are set smaller, or on two lines.
struct DisplayName: View {
    let name: String
    let size: CGFloat

    var body: some View {
        let size = name.count < 9 ? size : name.count < 14 ? size * 0.76 : size * 0.6
        Text(name).titleFont(size).foregroundStyle(.ink).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
            // Letters this large bring more room above and below than they need.
            .padding(.vertical, -size * 0.11)
    }
}

/// The one number that matters most on a screen.
struct BigNumber: View {
    let number: Int
    let size: CGFloat

    var body: some View {
        Text("\(number)").titleFont(size).foregroundStyle(.accent).glow().contentTransition(.numericText(value: Double(number)))
            .padding(.vertical, -size * 0.14)
    }
}

private struct Glow: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View { content.shadow(color: Color.accent.opacity(contrast == .increased ? 0 : 0.5), radius: 17) }
}
