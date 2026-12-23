import SwiftUI

/// What the suggestions work towards.
struct GoalSheet: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let career = Career(data: data, profile: progress.active), goal = progress.active.goal
        SheetPage(title: "Your goal") {
            VStack(spacing: 0) {
                row("Whatever is closest", "The weapon that needs the least until Gold", .closest)
                row("Divergence", "Harmonic Break on \(GameData.needed) weapons, \(career.harmonicCount) so far", .divergence)
                row("Mastery camos", career.hasDivergence ? "Up to Orion Reforged" : "They open with Divergence", .mastery)
                row("Level and prestige", "Dailies first, then whatever counts for most at once", .level)
            }
            .padding(.top, 8)
            PageSection("Platinum for a class") {
                VStack(spacing: 0) {
                    ForEach(data.classes) { group in row(group.name, career.goldText(group), .platinum(group: group.id)) }
                }
            }
            PageSection("Gold for one weapon") {
                VStack(spacing: 0) {
                    ForEach(data.weapons.filter { !career.isDone(Career.gold, on: $0) }) { weapon in
                        row(weapon.name, career.isEntered(weapon) ? "\(career.stepsDone(weapon)) of 11 steps" : "Not entered yet", .gold(weapon: weapon.id))
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: goal)
    }

    private func row(_ title: String, _ text: String, _ value: Goal) -> some View {
        let isOn = progress.active.goal == value
        return Button {
            progress.change("Goal: \(title)") { $0.goal = value }
            // The goal can only be followed once the app knows how far that weapon is.
            if case .gold(let id) = value, let weapon = data.weapon(id), !Career(data: data, profile: progress.active).isEntered(weapon) { router.sheet = .enter(weapon: id) } else { dismiss() }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(.ink)
                    Text(text).font(.subheadline).foregroundStyle(.inkSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isOn { Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(.accent) }
            }
            .padding(.vertical, 10)
            .frame(minHeight: 56)
        }
        .buttonStyle(.row)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
