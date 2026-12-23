import SwiftUI

/// Every weapon by class, with how far its ladder is.
struct WeaponsScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let career = Career(data: data, profile: progress.active)
        RootPage(tab: .weapons) {
            PageTitle(title: "Weapons")
            LinkRow(title: "Camos all weapons share", detail: "From Military 1 to Orion Reforged") { router.open(.camos) }.padding(.top, 12)
            ForEach(data.classes) { group in
                PageSection(group.name, detail: career.goldText(group)) {
                    VStack(spacing: 0) { ForEach(data.weapons(in: group)) { WeaponRow(weapon: $0, career: career) } }
                }
            }
        }
    }
}

private struct WeaponRow: View {
    let weapon: Weapon
    let career: Career
    @Environment(Router.self) private var router

    /// Why it is dark; nil once something has been entered.
    private var missing: String? {
        if case .locked(let level) = career.access(weapon) { return level > 0 ? "Locked until level \(level)" : "Locked" }
        return career.isEntered(weapon) ? nil : "Not entered yet"
    }

    private var hasConflict: Bool { weapon.exceptions.contains { $0.evidence.standing == .conflict } || weapon.special.contains { $0.standing == .conflict } }

    var body: some View {
        let steps = [career.state(weapon).level.map { "Level \($0)" }, "\(career.stepsDone(weapon)) of 14 camos"].compactMap { $0 }
        Button { router.open(.weapon(weapon.id)) } label: { face }
            .buttonStyle(.row)
            .padding(.horizontal, Space.margin)
            .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(hasConflict ? "\(weapon.name), sources disagree" : weapon.name)
            .accessibilityValue(missing ?? steps.joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { router.open(.weapon(weapon.id)) }
    }

    private var face: some View {
        HStack(spacing: 14) {
            PictureView(picture: weapon.picture, width: 80).frame(width: 80, height: 44).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous)).opacity(missing == nil ? 1 : 0.6)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(weapon.name).nameFont().foregroundStyle(.ink).multilineTextAlignment(.leading)
                    if hasConflict { ConflictSign() }
                    Spacer(minLength: 8)
                    if missing == nil { Text("\(career.stepsDone(weapon)) of 14").font(.subheadline).foregroundStyle(.inkSecondary).monospacedDigit() }
                }
                if case .locked = career.access(weapon), let missing { Text(missing).font(.subheadline).foregroundStyle(.inkSecondary) } else { LadderLamps(shares: career.lamps(weapon)) }
            }
        }
        .padding(.vertical, 9)
        .frame(minHeight: 60)
    }
}
