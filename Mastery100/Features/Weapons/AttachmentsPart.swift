import SwiftUI

/// What is on the weapon, what that does, and everything that fits, slot by slot.
struct AttachmentsPart: View {
    let data: GameData
    let weapon: Weapon
    let career: Career
    static let slotKey = "attachmentSlot"
    @AppStorage(slotKey) private var chosen = ""
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    /// Why a tap changed nothing.
    @State private var refusal: String?

    private var slots: [String] { (weapon.apex.isEmpty ? [] : ["apex"]) + weapon.slots }

    var body: some View {
        if let maker = BuildMaker(weapon: weapon, career: career) {
            let mine = career.state(weapon).build ?? [], build = maker.own(mine), slot = slots.contains(chosen) ? chosen : slots[0]
            VStack(alignment: .leading, spacing: 16) {
                if let build { BarsView(bars: maker.knowsBars ? build.bars : [nil, nil, nil, nil, nil], change: build.change) }
                VStack(spacing: 8) {
                    chosenParts(mine)
                    slotBar(slot)
                }
            }
            .padding(.top, 24)
            .alert(refusal ?? "", isPresented: Binding(get: { refusal != nil }, set: { if !$0 { refusal = nil } })) {}
            list(slot, maker, mine)
            BasisSection(data: data, weapon: weapon, maker: maker)
        } else {
            Text("Its attachments have not been confirmed yet.").foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, 24)
        }
    }

    /// The way to the build maker, and what is on the weapon now.
    private func chosenParts(_ mine: [String]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button("Put one together") { router.open(.builder(weapon: weapon.id)) }.buttonStyle(.narrowPrimary)
                ForEach(mine, id: \.self) { id in Chip(text: name(id), isOn: false, symbol: "xmark") { tap(id) }.accessibilityHint("Takes it off") }
                if !mine.isEmpty { Button("Take all off") { progress.setBuild([], of: weapon, "all attachments off") }.buttonStyle(.row).font(.subheadline.weight(.semibold)).foregroundStyle(.inkSecondary).frame(minHeight: 44).padding(.horizontal, 6) }
            }
            .padding(.horizontal, Space.margin)
        }
        .scrollIndicators(.hidden)
    }

    private func slotBar(_ slot: String) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) { ForEach(slots, id: \.self) { id in Chip(text: id == "apex" ? "Apex" : SearchIndex.slotName(id), isOn: id == slot) { chosen = id } } }.padding(.horizontal, Space.margin)
        }
        .scrollIndicators(.hidden)
        .sensoryFeedback(.selection, trigger: slot)
    }

    @ViewBuilder private func list(_ slot: String, _ maker: BuildMaker, _ mine: [String]) -> some View {
        VStack(spacing: 8) {
            if slot == "apex" {
                ForEach(weapon.apex) { apex in PartRow(name: apex.name, kind: apex.text, change: apex.change, level: apex.how ?? "Level \(weapon.maxLevel)", isOn: mine.contains(apex.id), isUnlocked: career.has(apex, on: weapon), open: nil) { tap(apex.id) } }
                // No level opens these, so only the player knows.
                ForEach(weapon.apex.filter { $0.how != nil }) { apex in
                    let id = "attachment-\(weapon.id).\(apex.id)", isMine = progress.active.done.contains(id)
                    DoneRow(name: "I have the \(apex.name)", isDone: isMine) { progress.setDone(!isMine, id, name: apex.name) }.padding(.horizontal, -Space.margin)
                }
            } else {
                let fits = (data.fits(weapon)?.attachments ?? []).filter { data.attachment($0.id)?.slot == slot }.enumerated().sorted { ($0.element.level ?? 999, $0.offset) < ($1.element.level ?? 999, $1.offset) }.map(\.element)
                ForEach(fits) { fit in
                    if let part = data.attachment(fit.id) {
                        PartRow(name: part.name, kind: [part.type, part.text].compactMap { $0 }.joined(separator: ". "), change: fit.change, level: part.how != nil ? "Event" : fit.level.map { "Level \($0)" }, isOn: mine.contains(part.id), isUnlocked: career.isUnlocked(part.id, on: weapon), open: { router.open(.attachment(part.id)) }) { tap(part.id) }
                    }
                }
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 14)
    }

    private func name(_ id: String) -> String { weapon.apex.first { $0.id == id }?.name ?? data.partName(id) ?? id }

    private func tap(_ id: String) {
        guard let maker = BuildMaker(weapon: weapon, career: career) else { return }
        let mine = career.state(weapon).build ?? [], tap = maker.tap(id, in: mine)
        if tap.isFull {
            refusal = tap.needs.map { "The \(name(id)) only fits together with the \(name($0)), and there is no place for both. Take one off first." } ?? "Five attachments are the most. Take one off first."
            return
        }
        // What else changes with it is said in the notice at the bottom.
        let others = [tap.gone.isEmpty ? nil : "\(tap.gone.map(name).joined(separator: ", ")) came off", tap.came.isEmpty ? nil : "\(tap.came.map(name).joined(separator: ", ")) came along"].compactMap { $0 }
        withAnimation(.snappy(duration: 0.25)) { progress.setBuild(tap.ids, of: weapon, (["\(name(id)) \(tap.ids.contains(id) ? "on" : "off")"] + others).joined(separator: ". ")) }
    }
}

/// One attachment: a tap puts it on or takes it off, the sign in the corner opens its page.
private struct PartRow: View {
    let name: String
    let kind: String
    /// nil = not known yet.
    let change: Stats?
    let level: String?
    let isOn: Bool
    let isUnlocked: Bool
    let open: (() -> Void)?
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).nameFont().foregroundStyle(.ink)
                    Text(kind).font(.subheadline).foregroundStyle(.inkSecondary)
                    if let change { changeWords(change).font(.subheadline.weight(.semibold)).padding(.top, 2) } else { Text("Values not known yet").font(.subheadline).foregroundStyle(.inkTertiary) }
                    Label(isUnlocked ? "Unlocked" : level ?? "Another weapon opens it", systemImage: isUnlocked ? "lock.open.fill" : "lock.fill").font(.footnote).foregroundStyle(.inkTertiary).padding(.top, 2)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                CheckBox(isOn: isOn)
            }
            .padding(12)
            .background(Color.surface, in: .card)
            .overlay { if isOn { RoundedRectangle.card.strokeBorder(Color.accent, lineWidth: 1.5) } }
        }
        .buttonStyle(.row)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
        .overlay(alignment: .bottomTrailing) {
            if let open {
                Button(action: open) { Label("More about \(name)", systemImage: "info.circle").labelStyle(.iconOnly).font(.body).foregroundStyle(.inkSecondary).frame(width: 52, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
    }
}

/// A box that is ticked or open.
struct CheckBox: View {
    let isOn: Bool
    var tint = Color.accent

    var body: some View {
        let box = RoundedRectangle(cornerRadius: 8, style: .continuous)
        ZStack {
            if isOn {
                box.fill(tint)
                Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(.inkOnAccent)
            } else {
                box.strokeBorder(Color.track, lineWidth: 2)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }
}

/// Where the numbers of the attachments come from; the same words under the list and in the builder.
struct BasisSection: View {
    let data: GameData
    let weapon: Weapon
    let maker: BuildMaker

    var body: some View {
        if let fits = data.fits(weapon) {
            SourceSection(evidence: Evidence(standing: fits.standing, note: fits.note, sources: fits.sources, checked: fits.asOf), exceptions: weapon.exceptions.filter { ["Bars", "Slots"].contains($0.name) }, patch: data.patch(after: fits.asOf, affecting: ["attachments", weapon.id]))
        } else if case .typical(let other) = maker.basis {
            Text("Nobody has listed the attachments of this weapon yet. These are the values such parts have on the \(other).").font(.subheadline).foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, Space.section)
        }
    }
}
