import SwiftUI

/// "+3", "−4" or "0": the sign is part of the number.
func signed(_ value: Int) -> String { value > 0 ? "+\(value)" : value < 0 ? "\u{2212}\(-value)" : "0" }

/// What an attachment changes, in one line: "Range +6, Handling −3". A name and its number stay together. nil if nobody knows it yet.
func changeText(_ change: Stats?) -> String? {
    guard let change else { return nil }
    let parts = zip(Stats.names, change.list).compactMap { name, value in value.flatMap { $0 == 0 ? nil : "\(name)\u{A0}\(signed($0))" } }
    return parts.isEmpty ? "Changes none of the five bars" : parts.joined(separator: ", ")
}

/// The same with a colour for better and for worse.
func changeWords(_ change: Stats) -> Text {
    var all = Text(""), isFirst = true
    for (name, value) in zip(Stats.names, change.list) {
        guard let value, value != 0 else { continue }
        let word = Text("\(name)\u{A0}\(signed(value))").foregroundStyle(value > 0 ? Color.good : .bad)
        all = isFirst ? word : Text("\(all)   \(word)")
        isFirst = false
    }
    return isFirst ? Text("Changes none of the five bars").foregroundStyle(Color.inkSecondary) : all
}

/// One attachment and every weapon it fits on.
struct AttachmentScreen: View {
    let data: GameData
    let part: Attachment
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private var kind: AttachmentType? { data.types?.types.first { $0.name == part.type } }

    var body: some View {
        let career = Career(data: data, profile: progress.active)
        let fits = data.weapons.compactMap { weapon in data.fits(weapon)?.attachments.first { $0.id == part.id }.map { (weapon: weapon, fit: $0) } }
        DetailPage(title: part.name, report: part.id) {
            PageTitle(title: part.name, text: [part.type ?? SearchIndex.slotName(part.slot), part.text ?? kind?.text].compactMap { $0 }.joined(separator: ". "))
        } content: {
            if !part.pros.isEmpty || !part.cons.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    PointList(points: part.pros, symbol: "plus", tint: .good)
                    PointList(points: part.cons, symbol: "minus", tint: .bad)
                }
                .padding(.top, 20)
            }
            if let blocks = part.blocks, !blocks.isEmpty { note("Does not go with: \(blocks.map(SearchIndex.slotName).joined(separator: ", "))") }
            if let needs = part.needs, !needs.isEmpty { note("Only fits together with \(needs.compactMap(data.partName).joined(separator: " or "))") }
            let isYours = fits.contains { career.isUnlocked(part.id, on: $0.weapon) }
            if let how = part.how {
                note(how)
                DoneRow(name: "I have it", isDone: isYours) { progress.setDone(!isYours, "attachment-\(part.id)", name: part.name) }
            } else if isYours {
                note("You have it. One weapon unlocks it for all.")
            }
            PageSection("Fits on", detail: "\(fits.count)") {
                VStack(spacing: 0) {
                    ForEach(fits, id: \.weapon.id) { weapon, fit in
                        LinkRow(title: weapon.name, detail: changeText(fit.change) ?? "Values not known yet", value: fit.level.map { "Level \($0)" }) { router.open(.weapon(weapon.id)) }
                    }
                }
            }
            SourceSection(part, exceptions: values(fits.map(\.weapon)))
        }
    }

    /// The numbers come from the weapons' own files. If any of them were calculated, that is what has to be said.
    private func values(_ weapons: [Weapon]) -> [NamedEvidence] {
        let files = weapons.compactMap { data.fits($0) }
        guard let file = files.first(where: { $0.standing == .estimated }) ?? files.first else { return [] }
        return [NamedEvidence(name: "Changes of the bars", evidence: Evidence(standing: file.standing, note: file.note, sources: file.sources, checked: file.asOf))]
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin).padding(.top, 12)
    }
}
