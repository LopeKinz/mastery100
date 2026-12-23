import SwiftUI

/// The first start: level, prestige and one weapon are enough for a suggestion.
struct StartSheet: View {
    let data: GameData
    /// The one that was chosen here. It is part of the route, so it is still chosen after a restart.
    let weapon: Weapon?
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        SheetPage(title: "Where are you?") {
            Text("Your level, one weapon and its level are enough. Everything else can wait until you play it.").foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.margin).padding(.top, 8)
            PageSection("You") { LevelFields(data: data) }
            PageSection("A weapon you play") {
                Menu {
                    ForEach(data.classes) { group in
                        Menu(group.name) { ForEach(data.weapons(in: group)) { weapon in Button(weapon.name) { router.sheet = .start(weapon: weapon.id) } } }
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
                if let weapon {
                    if !Career(data: data, profile: progress.active).isEntered(weapon) {
                        Text("Its level is still missing. Without it this weapon cannot be suggested.").font(.subheadline.weight(.semibold)).foregroundStyle(.caution).padding(.horizontal, Space.margin)
                    }
                    WeaponFields(data: data, weapon: weapon)
                }
            }
        }
    }
}

/// Level and finished camos of one weapon.
struct EnterSheet: View {
    let data: GameData
    let weapon: Weapon

    @Environment(ProgressStore.self) private var progress

    var body: some View {
        SheetPage(title: weapon.name) {
            WeaponFields(data: data, weapon: weapon).padding(.top, 8)
            if progress.active.weapons[weapon.id] != nil {
                Button("Take this weapon out again") { progress.forget(weapon) }.buttonStyle(.secondary).padding(.horizontal, Space.margin).padding(.top, Space.section)
                Text("As if it had never been entered. You can undo it.").font(.footnote).foregroundStyle(.inkTertiary).padding(.horizontal, Space.margin).padding(.top, 8)
            }
        }
    }
}

/// The level of a weapon. After Weapon Prestige it goes on past the highest one.
struct LevelRow: View {
    let weapon: Weapon
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let state = progress.active.weapons[weapon.id] ?? WeaponState(), isPrestiged = state.isPrestiged(weapon), isMaster = isPrestiged && state.level ?? 0 >= weapon.maxLevel
        CounterRow(name: "Weapon level", detail: isMaster ? "Weapon Prestige Master" : isPrestiged ? "After Weapon Prestige" : nil, value: state.level, range: 1...max(weapon.maxLevel, GameData.masterLevel), total: isMaster ? GameData.masterLevel : weapon.maxLevel, reach: isPrestiged ? nil : weapon.maxLevel) { progress.setLevel($0, of: weapon) }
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
            LevelRow(weapon: weapon)
            DoneRow(name: "Weapon Prestige", detail: "You have started it again at level 1", isDone: state.isPrestiged(weapon)) { progress.setPrestiged(!state.isPrestiged(weapon), weapon) }
            ForEach(career.ladder(weapon).filter { $0.isSpecial || [Career.gold, Career.platinum, Career.harmonic].contains($0.id) }) { rung in
                DoneRow(name: rung.name, detail: rung.challenge?.text, isDone: rung.isDone) { progress.setDone(!rung.isDone, rung.id, task: rung.challenge, on: weapon, name: rung.name) }
                    .disabled(career.isImplied(rung.id, on: weapon))
            }
            Text("Tick what is finished. How far an open one is, you enter after a match.").font(.subheadline).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.margin).padding(.top, 12)
        }
    }
}
