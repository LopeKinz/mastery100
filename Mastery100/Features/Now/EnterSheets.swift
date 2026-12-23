import SwiftUI

/// The first start: level, prestige and one weapon are enough for a suggestion.
struct StartSheet: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @State private var picked: String?

    private var weapon: Weapon? { (picked ?? data.weapons.first { progress.active.weapons[$0.id]?.level != nil }?.id).flatMap(data.weapon) }

    var body: some View {
        SheetPage(title: "Where are you?") {
            Text("Three things are enough. Everything else can wait until you play it.").foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.margin).padding(.top, 8)
            PageSection("You") { LevelFields(data: data) }
            PageSection("A weapon you play") {
                Menu {
                    ForEach(data.classes) { group in
                        Menu(group.name) { ForEach(data.weapons(in: group)) { weapon in Button(weapon.name) { picked = weapon.id } } }
                    }
                } label: {
                    HStack {
                        Text(weapon?.name ?? "Choose a weapon").font(.body.weight(.semibold))
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.inkSecondary)
                    }
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .background(Color.surface, in: Capsule())
                }
                .padding(.horizontal, Space.margin)
                if let weapon { WeaponFields(data: data, weapon: weapon) }
            }
        }
    }
}

/// Level and finished camos of one weapon.
struct EnterSheet: View {
    let data: GameData
    let weapon: Weapon

    var body: some View {
        SheetPage(title: weapon.name) { WeaponFields(data: data, weapon: weapon).padding(.top, 8) }
    }
}

/// The Military camos follow from the level. Gold fills in everything below it.
struct WeaponFields: View {
    let data: GameData
    let weapon: Weapon
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let career = Career(data: data, profile: progress.active), state = career.state(weapon)
        VStack(alignment: .leading, spacing: 0) {
            CounterRow(name: "Weapon level", value: state.level, range: 1...max(1, weapon.maxLevel), total: weapon.maxLevel) { progress.setLevel($0, of: weapon) }
            ForEach(career.ladder(weapon).filter { $0.isSpecial || [Career.gold, Career.platinum, Career.harmonic].contains($0.id) }) { rung in
                DoneRow(name: rung.name, detail: rung.challenge?.text, isDone: rung.isDone) { progress.setDone(!rung.isDone, rung.id, task: rung.challenge, on: weapon, name: rung.name) }
                    .disabled(rung.isDone && !state.done.contains(rung.id))
            }
            Text("Tick what is finished. How far an open one is, you enter after a match.").font(.subheadline).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.margin).padding(.top, 12)
        }
    }
}
