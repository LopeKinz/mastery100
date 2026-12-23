import SwiftUI

/// One weapon: its ladder, its attachments, its numbers. The part that was shown last comes back.
struct WeaponScreen: View {
    enum Part: String, CaseIterable { case camos = "Camos", attachments = "Attachments", stats = "Stats" }
    static let partKey = "weaponPart"

    let data: GameData
    let weapon: Weapon
    @AppStorage(partKey) private var part = Part.camos
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dynamicTypeSize) private var typeSize

    private var parts: [Part] { weapon.slots.isEmpty ? [.camos, .stats] : Part.allCases }

    var body: some View {
        let career = Career(data: data, profile: progress.active), shown = parts.contains(part) ? part : .camos
        DetailPage(title: weapon.name, report: weapon.id) {
            VStack(alignment: .leading, spacing: 0) {
                WeaponPicture(picture: weapon.picture, maxHeight: 150)
                heading(career)
                // The switch of the system does not grow with the letters, and the fader needs room that large ones take.
                if typeSize.isAccessibilitySize {
                    FlowRow(spacing: 8) { ForEach(parts, id: \.self) { one in Chip(text: one.rawValue, isOn: one == shown) { part = one } } }.padding(.horizontal, Space.margin).padding(.top, 14)
                    if shown == .camos { LevelRow(weapon: weapon).padding(.top, 8) }
                } else {
                    Picker("Part", selection: Binding(get: { shown }, set: { part = $0 })) { ForEach(parts, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).padding(.horizontal, Space.margin).padding(.top, 18)
                }
            }
        } content: {
            switch shown {
            case .camos: CamoLadder(data: data, weapon: weapon, career: career)
            case .attachments: AttachmentsPart(data: data, weapon: weapon, career: career)
            case .stats: StatsPart(data: data, weapon: weapon)
            }
        }
    }

    private func heading(_ career: Career) -> some View {
        let isLarge = typeSize.isAccessibilitySize, state = career.state(weapon)
        let line = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 12))
        return line {
            VStack(alignment: .leading, spacing: 6) {
                DisplayName(name: weapon.name, size: 60).accessibilityAddTraits(.isHeader)
                Text(accessText(career)).font(.subheadline).foregroundStyle(.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
                if let level = state.level { Text(levelText(level, state)).font(.subheadline.weight(.semibold)).foregroundStyle(.ink) }
                Text("\(career.stepsDone(weapon)) of 14 camos").font(.subheadline).foregroundStyle(.inkSecondary)
            }
            .monospacedDigit()
            .fixedSize()
        }
        .padding(.horizontal, Space.margin)
    }

    private func levelText(_ level: Int, _ state: WeaponState) -> String {
        guard state.isPrestiged(weapon) else { return "Level \(level) of \(weapon.maxLevel)" }
        return level >= weapon.maxLevel ? "Prestige Master \(level)" : "Prestige, level \(level)"
    }

    private func accessText(_ career: Career) -> String {
        let one = data.weaponClass(of: weapon).one, group = one.prefix(1).uppercased() + one.dropFirst()
        let way = weapon.unlockText ?? weapon.unlockLevel.map { "Opens at player level \($0)" }
        switch career.access(weapon) {
        case .open: return "\(group). Unlocked"
        case .locked(let level): return "\(group). Locked" + (level > 0 ? " until player level \(level)" : "")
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let ladder = Array(career.ladder(weapon).reversed()), isLarge = typeSize.isAccessibilitySize
        VStack(spacing: 5) {
            // What has no level stands above the fader. With large letters all of them stand below each other.
            ForEach(ladder.filter { isLarge || $0.level == nil }) { CamoCard(data: data, weapon: weapon, rung: $0, career: career) }
            if !isLarge { LevelFader(data: data, weapon: weapon, career: career).padding(.top, 9) }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 16)
        VStack(alignment: .leading, spacing: 12) {
            if career.isEntered(weapon) {
                Button("Enter a match") { router.sheet = .match(PlayedMatch(weapon, career: career)) }.buttonStyle(.primary)
                Button("Tick what is done") { router.sheet = .enter(weapon: weapon.id) }.buttonStyle(.secondary)
            } else {
                Button("Enter where it is") { router.sheet = .enter(weapon: weapon.id) }.buttonStyle(.primary)
            }
            access
            if career.state(weapon).level == weapon.maxLevel, !career.state(weapon).isPrestiged(weapon) {
                Button("Weapon Prestige") { isAskingPrestige = true }.buttonStyle(.secondary)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 24)
        .alert("Prestige the \(weapon.name)?", isPresented: $isAskingPrestige) {
            Button("Prestige") { progress.setPrestiged(true, weapon, isTick: false) }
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
            progress.setAccess(isOpen ? .locked : .open, of: weapon, in: data)
        }
        .buttonStyle(.secondary)
    }

    /// Prestige locks every attachment again. Open tasks that need one are harder afterwards.
    private var prestigeWarning: String {
        let open = career.ladder(weapon).filter { if case .open = $0.state { return data.equipment(for: $0.challenge) != nil } else { return false } }
        let base = "It starts again at level 1, and its attachments are locked until you earn them again. Finished camos and the Apex stay."
        return open.isEmpty ? base : base + " Still open and in need of an attachment: \(open.map(\.name).joined(separator: ", "))."
    }
}
