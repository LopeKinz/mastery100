import SwiftUI

/// A display size that follows Dynamic Type but stops growing before it breaks the layout.
private struct DisplayFont: ViewModifier {
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1
    let size: CGFloat
    let weight: Font.Weight

    func body(content: Content) -> some View {
        content.font(.system(size: size * min(scale, 1.5), weight: weight).width(.expanded))
    }
}

extension View {
    /// Names of weapons and camos, big numbers. `size` applies at the standard text size.
    func titleFont(_ size: CGFloat, weight: Font.Weight = .black) -> some View { modifier(DisplayFont(size: size, weight: weight)) }

    /// Section headings.
    func headingFont(_ size: CGFloat = 20) -> some View { modifier(DisplayFont(size: size, weight: .heavy)) }
}
