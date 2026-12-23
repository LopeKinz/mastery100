import SwiftUI

/// After the match: at most three rows of numbers, one tap each, saved at once.
struct MatchSheet: View {
    let data: GameData
    let match: PlayedMatch
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let counters = progress.counters(of: match, in: data), hasChanged = counters.contains { $0.current != $0.before }
        let career = Career(data: data, profile: progress.active), others = data.weapons.filter { $0.id != match.weapon && career.isEntered($0) }
        SheetPage(title: "After the match") {
            VStack(alignment: .leading, spacing: 4) {
                DisplayName(name: data.weapon(match.weapon)?.name ?? "", size: 54).accessibilityAddTraits(.isHeader)
                Text(counters.isEmpty ? "Nothing is open on this weapon." : "Tap the new total.").foregroundStyle(.inkSecondary)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 8)
            ForEach(counters) { counter in NumberRow(counter: counter) { progress.enter($0, for: counter, of: match, in: data) }.padding(.top, 28) }
            Button { progress.takeBack(match, in: data) } label: { Label("Undo this match", systemImage: "arrow.uturn.backward") }
                .buttonStyle(.secondary)
                .disabled(!hasChanged)
                .opacity(hasChanged ? 1 : 0.4)
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.section)
            Menu {
                ForEach(others) { weapon in Button(weapon.name) { router.sheet = .match(PlayedMatch(weapon, career: career)) } }
                Button { router.sheet = .start(weapon: nil) } label: { Label("One I have not entered yet", systemImage: "plus") }
            } label: {
                Label("I played another weapon", systemImage: "arrow.left.arrow.right").font(.body.weight(.semibold)).foregroundStyle(.ink).frame(maxWidth: .infinity, minHeight: 48)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 8)
        }
        // Another weapon is another match: its rows start anew.
        .id(match.mark)
    }
}

/// From the number before the match upwards. It stays where it is, so a second tap corrects the first.
private struct NumberRow: View {
    let counter: MatchCounter
    let set: (Int) -> Void
    @State private var isTyping = false
    @State private var draft = ""

    private var gained: Int { counter.current - counter.before }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(counter.name).headingFont().foregroundStyle(.ink)
                    Spacer(minLength: 12)
                    if gained > 0 { Text("+\(gained)").font(.body.weight(.semibold)).foregroundStyle(.good).monospacedDigit() }
                    Text(counter.current >= counter.total ? "Done" : "\(counter.current) of \(counter.total)").font(.body.weight(.semibold)).foregroundStyle(counter.current >= counter.total ? Color.good : .inkSecondary).monospacedDigit()
                }
                if let task = counter.task { Text(task.text).font(.subheadline).foregroundStyle(.inkSecondary) }
                if counter.total > 1 { Lamps(counter.current, of: counter.total, before: counter.before).padding(.top, 8).animation(.snappy(duration: 0.4), value: counter.current) }
            }
            .padding(.horizontal, Space.margin)
            .accessibilityElement(children: .combine)
            if counter.total == 1 {
                HStack(spacing: 8) {
                    Chip(text: "Not yet", isOn: counter.current == 0) { set(0) }
                    Chip(text: "Done", isOn: counter.current == 1) { set(1) }
                }
                .padding(.horizontal, Space.margin)
            } else {
                row
            }
        }
        .alert(counter.name, isPresented: $isTyping) {
            TextField("Up to \(counter.total)", text: $draft).keyboardType(.numberPad)
            Button("Save") { if let number = Int(draft.trimmingCharacters(in: .whitespaces)) { set(min(max(number, 0), counter.total)) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var row: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(counter.choices, id: \.self) { value in
                        Chip(text: "\(value)", isOn: value == counter.current, minWidth: 52) { set(value) }
                            .accessibilityLabel("\(counter.name) \(value)\(value == counter.before ? ", as before" : "")")
                            .id(value)
                    }
                    // Also for a number that was too high after an earlier match.
                    Chip(text: "Other", isOn: !counter.choices.contains(counter.current)) {
                        draft = "\(counter.current)"
                        isTyping = true
                    }
                }
                .padding(.horizontal, Space.margin)
            }
            .scrollIndicators(.hidden)
            .onAppear { if gained > 0 { proxy.scrollTo(counter.current, anchor: .center) } }
        }
        .sensoryFeedback(.selection, trigger: counter.current)
    }
}
