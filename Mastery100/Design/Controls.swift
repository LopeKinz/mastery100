import SwiftUI

/// Up to two lines; words that do not fit then shrink a little.
private struct ButtonText: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .font(.callout.weight(.bold))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(typeSize.isAccessibilitySize ? 0.6 : 0.8)
    }
}

/// Main action of a screen, one per screen.
struct PrimaryButtonStyle: ButtonStyle {
    /// In a row that scrolls it takes only the room of its words.
    var isNarrow = false

    func makeBody(configuration: Configuration) -> some View { Face(configuration: configuration, isNarrow: isNarrow) }

    private struct Face: View {
        let configuration: Configuration
        let isNarrow: Bool
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .modifier(ButtonText())
                .foregroundStyle(isEnabled ? Color.inkOnAccent : .inkSecondary)
                .padding(.horizontal, isNarrow ? 16 : 12)
                .frame(maxWidth: isNarrow ? nil : .infinity, minHeight: isNarrow ? 44 : 50)
                .background(isEnabled ? Color.accent : .surface, in: .button)
                .opacity(configuration.isPressed ? 0.75 : 1)
                .contentShape(.button)
        }
    }
}

/// Everything next to the main action.
struct SecondaryButtonStyle: ButtonStyle {
    /// Beside another button it takes only the room of its words.
    var isNarrow = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .modifier(ButtonText())
            .foregroundStyle(.ink)
            .padding(.horizontal, isNarrow ? 11 : 14)
            .frame(maxWidth: isNarrow ? nil : .infinity, minHeight: 50)
            .background(Color.surface, in: .button)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.button)
    }
}

@MainActor extension Shape where Self == RoundedRectangle {
    static var button: RoundedRectangle { RoundedRectangle(cornerRadius: 13, style: .continuous) }
    static var card: RoundedRectangle { RoundedRectangle(cornerRadius: 12, style: .continuous) }
    static var chip: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static var narrowPrimary: PrimaryButtonStyle { PrimaryButtonStyle(isNarrow: true) }
}
extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
    static var narrow: SecondaryButtonStyle { SecondaryButtonStyle(isNarrow: true) }
}

/// Rows that lead somewhere: dim while pressed instead of the list grey.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.contentShape(Rectangle()).opacity(configuration.isPressed ? 0.55 : 1)
    }
}

extension ButtonStyle where Self == RowButtonStyle { static var row: RowButtonStyle { RowButtonStyle() } }

/// One of several values in a row. Selected ones are filled.
struct Chip: View {
    let text: String
    let isOn: Bool
    /// A sign behind the words, for what else a tap does.
    var symbol: String?
    var minWidth: CGFloat = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(text)
                if let symbol { Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(.inkSecondary).accessibilityHidden(true) }
            }
            .font(.body.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(isOn ? Color.inkOnAccent : .ink)
            .padding(.horizontal, 14)
            .frame(minWidth: max(44, minWidth), minHeight: 44)
            .background(isOn ? Color.accent : .surface, in: .chip)
            .contentShape(.chip)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct FloatingGlass<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var isOpaque

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { content.glassEffect(.regular.interactive(), in: shape) } else { fallback(content) }
        #else
        fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background(isOpaque ? AnyShapeStyle(Color.surface) : AnyShapeStyle(.ultraThinMaterial), in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

extension View {
    /// Liquid Glass on iOS 26, material before. Only for what floats over a page.
    func floatingGlass<S: Shape>(in shape: S) -> some View { modifier(FloatingGlass(shape: shape)) }

    func pageBackground() -> some View { scrollContentBackground(.hidden).background(Color.page.ignoresSafeArea()) }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(.hairline).frame(height: 1).accessibilityHidden(true) }
}

struct EmptyHint: View {
    let title: String
    let text: String
    let symbol: String

    var body: some View {
        ContentUnavailableView { Label(title, systemImage: symbol).foregroundStyle(.ink) } description: { Text(text).foregroundStyle(.inkSecondary) }
    }
}
