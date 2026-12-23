import SwiftUI

/// Minus, number, plus. The number itself opens a field, because nobody taps "plus" ninety times.
struct CounterRow: View {
    let name: String
    var detail: String?
    let value: Int?
    let range: ClosedRange<Int>
    /// Written behind the number: "of 72".
    var total: Int?
    /// As far as plus goes. Anything above has to be typed, so nobody gets there by holding the button too long.
    var reach: Int?
    let set: (Int) -> Void
    @State private var isTyping = false
    @State private var draft = ""
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 10) {
            line {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).nameFont().foregroundStyle(.ink)
                    if let detail { Text(detail).font(.subheadline).foregroundStyle(.inkSecondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                HStack(spacing: 0) {
                    step("minus", -1)
                    Button {
                        draft = value.map(String.init) ?? ""
                        isTyping = true
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(value.map(String.init) ?? "Enter").titleFont(28).foregroundStyle(value == nil ? Color.accent : .ink)
                            if value != nil, let total { Text("of \(total)").font(.footnote).foregroundStyle(.inkSecondary) }
                        }
                        .monospacedDigit()
                        .fixedSize()
                        .frame(minWidth: 56, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    step("plus", 1)
                }
                .background(Color.surface, in: .button)
            }
            if let total, total > 1 { Lamps(value ?? 0, of: total, height: 6).animation(.snappy(duration: 0.3), value: value) }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .alert(name, isPresented: $isTyping) {
            TextField("\(range.lowerBound) to \(range.upperBound)", text: $draft).keyboardType(.numberPad)
            Button("Save") { if let number = Int(draft.trimmingCharacters(in: .whitespaces)) { set(min(max(number, range.lowerBound), range.upperBound)) } }
            Button("Cancel", role: .cancel) {}
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(value.map { "\($0)\(total.map { " of \($0)" } ?? "")" } ?? "Not entered")
        .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
        .accessibilityAction(named: "Type a number") { draft = value.map(String.init) ?? ""; isTyping = true }
    }

    private func change(_ by: Int) {
        let new = min(max((value ?? range.lowerBound - max(by, 0)) + by, range.lowerBound), range.upperBound)
        if new != value, canStep(by) { set(new) }
    }

    private func canStep(_ by: Int) -> Bool { by < 0 ? value != range.lowerBound : (value ?? range.lowerBound - 1) < min(range.upperBound, reach ?? .max) }

    private func step(_ symbol: String, _ by: Int) -> some View {
        Button { change(by) } label: {
            Image(systemName: symbol).font(.body.weight(.bold)).foregroundStyle(.ink).frame(width: 48, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(!canStep(by))
        .opacity(canStep(by) ? 1 : 0.35)
    }
}

/// Finished or not, for one thing in a list.
struct DoneRow: View {
    let name: String
    var detail: String?
    let isDone: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 14) {
                CheckBox(isOn: isDone, tint: .good)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).nameFont().foregroundStyle(isDone ? Color.inkTertiary : .ink)
                    if let detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(.inkSecondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 56)
        }
        .buttonStyle(.row)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin + 42) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([name, detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityValue(isDone ? "Done" : "Not done")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { toggle() }
    }
}
