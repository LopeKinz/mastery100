import SwiftUI

/// A row that leads somewhere.
struct LinkRow<Leading: View>: View {
    let title: String
    var detail: String?
    var value: String?
    var isDone = false
    var hasConflict = false
    let action: () -> Void
    @ViewBuilder let leading: Leading
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                leading
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title).nameFont().foregroundStyle(isDone ? Color.inkTertiary : .ink)
                        if hasConflict { ConflictSign() }
                    }
                    if let detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(.inkSecondary) }
                    if typeSize.isAccessibilitySize, let value { Text(value).font(.subheadline).foregroundStyle(.inkSecondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize, let value { Text(value).font(.subheadline).foregroundStyle(.inkSecondary).monospacedDigit().multilineTextAlignment(.trailing) }
                if isDone { Image(systemName: "checkmark").font(.footnote.weight(.heavy)).foregroundStyle(.good) }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.track)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
        }
        .buttonStyle(.row)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, detail, hasConflict ? "Sources disagree" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue([value, isDone ? "Done" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

extension LinkRow where Leading == EmptyView {
    init(title: String, detail: String? = nil, value: String? = nil, isDone: Bool = false, hasConflict: Bool = false, action: @escaping () -> Void) {
        self.init(title: title, detail: detail, value: value, isDone: isDone, hasConflict: hasConflict, action: action) { EmptyView() }
    }
}

/// "Fire rate   750 rounds per minute". Under each other when the text is large.
struct ValueRow: View {
    let name: String
    let value: String
    /// A short key in a column of this width, with its value right beside it: "1  Murder Box".
    var keyWidth: CGFloat?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        line {
            if let keyWidth {
                Text(name).titleFont(22).foregroundStyle(.ink).frame(minWidth: keyWidth, alignment: .leading)
                Text(value).foregroundStyle(.ink).multilineTextAlignment(.leading)
            } else {
                Text(name).foregroundStyle(.inkSecondary)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Text(value).foregroundStyle(.ink).fontWeight(.semibold).monospacedDigit().multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            }
        }
        .font(.body)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .accessibilityElement(children: .combine)
    }
}

/// Short statements under each other, each with a sign in front.
struct PointList: View {
    let points: [String]
    let symbol: String
    var tint = Color.inkSecondary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(points, id: \.self) { point in
                Label { Text(point).foregroundStyle(.ink) } icon: { Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(tint) }
                    .accessibilityElement(children: .combine)
            }
        }
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.margin)
    }
}
