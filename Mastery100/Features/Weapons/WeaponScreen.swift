import SwiftUI

/// One weapon: its ladder, its attachments, its numbers. The part that was shown last comes back.
struct WeaponScreen: View {
    enum Part: String, CaseIterable { case camos = "Camos", attachments = "Attachments", stats = "Stats" }
    static let partKey = "weaponPart"

    let data: GameData
    let weapon: Weapon
    @AppStorage(partKey) private var part = Part.camos
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private var parts: [Part] { weapon.slots.isEmpty ? [.camos, .stats] : Part.allCases }

    var body: some View {
        let career = Career(data: data, profile: progress.active), shown = parts.contains(part) ? part : .camos
        DetailPage(title: weapon.name, report: weapon.id) {
            VStack(alignment: .leading, spacing: 12) {
                WeaponPicture(picture: weapon.picture)
                VStack(alignment: .leading, spacing: 4) {
                    Text(weapon.name).titleFont(34).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                    Text(accessText(career)).font(.subheadline).foregroundStyle(.inkSecondary)
                }
                .padding(.horizontal, Space.margin)
                LevelRow(weapon: weapon)
                Picker("Part", selection: Binding(get: { shown }, set: { part = $0 })) { ForEach(parts, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).padding(.horizontal, Space.margin)
            }
        } content: {
            switch shown {
            case .camos: CamoLadder(data: data, weapon: weapon, career: career)
            case .attachments: AttachmentsPart(data: data, weapon: weapon, career: career)
            case .stats: StatsPart(data: data, weapon: weapon)
            }
        }
    }

    private func accessText(_ career: Career) -> String {
        let one = data.weaponClass(of: weapon).one, group = one.prefix(1).uppercased() + one.dropFirst()
        let way = weapon.unlockText ?? weapon.unlockLevel.map { "Opens at player level \($0)" }
        switch career.access(weapon) {
        case .open: return "\(group). Open"
        case .locked(let level): return "\(group). Locked" + (level > 0 && progress.active.weapons[weapon.id]?.access == nil ? " until player level \(level)" : "")
        case .unknown: return [group, way].compactMap { $0 }.joined(separator: ". ")
        }
    }
}

/// From Harmonic Break down to Military 1: the next step is in the middle of what is done and what is to come.
private struct CamoLadder: View {
    let data: GameData
    let weapon: Weapon
    let career: Career
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @State private var isAskingPrestige = false

    var body: some View {
        VStack(spacing: 0) { ForEach(career.ladder(weapon).reversed()) { RungRow(data: data, weapon: weapon, rung: $0, career: career) } }.padding(.top, 16)
        VStack(alignment: .leading, spacing: 12) {
            if career.isEntered(weapon) {
                Button("Enter a match") { router.sheet = .match(PlayedMatch(weapon, career: career)) }.buttonStyle(.primary)
                Button("Tick what is done") { router.sheet = .enter(weapon: weapon.id) }.buttonStyle(.secondary)
            } else {
                Button("Enter where it is") { router.sheet = .enter(weapon: weapon.id) }.buttonStyle(.primary)
            }
            access
            if career.state(weapon).level == weapon.maxLevel, career.state(weapon).prestige == 0 {
                Button("Weapon Prestige") { isAskingPrestige = true }.buttonStyle(.secondary)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 24)
        .alert("Prestige the \(weapon.name)?", isPresented: $isAskingPrestige) {
            Button("Prestige") { progress.prestige(weapon) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(prestigeWarning)
        }
        SourceSection(weapon, exceptions: weapon.special.map { NamedEvidence(name: $0.name, evidence: Evidence(standing: $0.standing, note: $0.note, sources: $0.sources ?? [], checked: weapon.checked)) } + data.weaponClass(of: weapon).exceptions, patch: data.patch(after: weapon.checked, for: weapon))
    }

    /// A token, a blueprint or an event opens a weapon early.
    private var access: some View {
        let isOpen = career.access(weapon) == .open
        return Button(isOpen ? "Mark as locked" : "I have it already") {
            progress.edit(weapon, isOpen ? "\(weapon.name) locked" : "\(weapon.name) open") { $0.access = isOpen ? .locked : .open }
        }
        .buttonStyle(.secondary)
    }

    /// Prestige locks every attachment again. Open tasks that need one are harder afterwards.
    private var prestigeWarning: String {
        let open = career.ladder(weapon).filter { if case .open = $0.state { return data.equipment(for: $0.challenge) != nil } else { return false } }
        let base = "It starts again at level 1, and its attachments are locked until you earn them again. Finished camos stay."
        return open.isEmpty ? base : base + " Still open and in need of an attachment: \(open.map(\.name).joined(separator: ", "))."
    }
}

private struct RungRow: View {
    let data: GameData
    let weapon: Weapon
    let rung: Rung
    let career: Career
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    private var state: String {
        switch rung.state {
        case .done: return "Done"
        case .open(let count): return rung.challenge?.amount.map { $0 > 1 ? "\(count) of \($0)" : "Open" } ?? "Open"
        case .locked(.level(let level)): return "Level \(level)"
        case .locked(.steps(let done, let all)): return "\(done) of \(all) steps"
        case .locked(.gold(let have, let need)): return "\(have) of \(need) gold"
        case .locked(.platinum(let have, let need)): return "\(have) of \(need) Platinum"
        case .locked(.unconfirmed): return "Not confirmed yet"
        }
    }

    /// Gold needs everything below it. Opening one of those again would change nothing.
    private var isImplied: Bool { rung.isDone && !career.state(weapon).done.contains(rung.id) && career.state(weapon).counts[rung.id] ?? 0 < rung.challenge?.amount ?? 1 }

    var body: some View {
        let isOpen = if case .open = rung.state { true } else { false }
        Menu {
            if let task = rung.challenge {
                if let kind = task.kind, data.kind(kind) != nil { Button { router.open(.kind(kind)) } label: { Label("What counts", systemImage: "questionmark.circle") } }
                if isImplied { Text("Done, because a later camo is done") } else {
                    Button { progress.setDone(!rung.isDone, rung.id, task: task, on: weapon, name: rung.name) } label: { Label(rung.isDone ? "Open again" : "Done", systemImage: rung.isDone ? "arrow.uturn.backward" : "checkmark") }
                }
            } else if let level = rung.level {
                if rung.isDone { Text("Came at level \(level)") } else { Button { progress.setLevel(level, of: weapon) } label: { Label("Set the weapon to level \(level)", systemImage: "arrow.up") } }
            }
        } label: {
            HStack(spacing: 14) {
                PictureView(picture: rung.picture, width: 72).frame(width: 72, height: 44).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(rung.name).font(.body.weight(isOpen ? .heavy : .semibold)).foregroundStyle(rung.isDone ? Color.inkTertiary : .ink)
                    if let task = rung.challenge, !rung.isDone { Text(task.text).font(.subheadline).foregroundStyle(.inkSecondary) }
                    if case .open(let count) = rung.state, let amount = rung.challenge?.amount, amount > 1 { ProgressLine(share: Double(count) / Double(amount)).padding(.top, 4) }
                    if typeSize.isAccessibilitySize { stateText(isOpen) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize { stateText(isOpen).multilineTextAlignment(.trailing) }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .contentShape(Rectangle())
            // On the label, not on the menu: that has to stay a button for VoiceOver.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([rung.name, rung.challenge?.text].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue(state)
        }
        .buttonStyle(.row)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
    }

    private func stateText(_ isOpen: Bool) -> some View { Text(state).font(.subheadline.weight(isOpen ? .bold : .regular)).foregroundStyle(rung.isDone ? Color.good : isOpen ? .ink : .inkSecondary).monospacedDigit() }
}
