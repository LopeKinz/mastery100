import SwiftUI

/// What counts as a longshot, a point blank kill and so on, and what to do if the game does not count one.
struct KindScreen: View {
    let data: GameData
    let kind: TaskKind
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private struct Use: Identifiable {
        let weapon: Weapon
        let rung: Rung
        var id: String { "\(weapon.id) \(rung.id)" }
    }

    /// Every camo that asks for this.
    private var uses: [Use] {
        let career = Career(data: data, profile: progress.active)
        return data.weapons.flatMap { weapon in career.ladder(weapon).filter { $0.challenge?.kind == kind.id && $0.id != Career.gold }.map { Use(weapon: weapon, rung: $0) } }
    }

    private var bugs: [NewsItem] { Array(data.issues.filter { $0.title.localizedCaseInsensitiveContains("camo") || $0.title.localizedCaseInsensitiveContains("challenge") }.prefix(3)) }

    var body: some View {
        DetailPage(title: kind.name, report: kind.id) {
            PageTitle(title: kind.name, text: kind.equip.map { "You need: \($0)" })
        } content: {
            let open = kind.evidence("counts").note
            if !kind.counts.isEmpty || open != nil {
                PageSection("What counts") {
                    PointList(points: kind.counts, symbol: "checkmark", tint: .good)
                    if let open { Text(open).font(.subheadline).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin) }
                }
            }
            let unsure = kind.values?["not"]?.note
            if !kind.not.isEmpty || unsure != nil {
                PageSection("What does not") {
                    PointList(points: kind.not, symbol: "xmark", tint: .bad)
                    if let unsure { Text(unsure).font(.subheadline).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin) }
                }
            }
            if !kind.modes.isEmpty {
                PageSection("Where it is easy") {
                    PointList(points: kind.modes.map { hint in [data.modes.first { $0.id == hint.mode }?.name, hint.text].compactMap { $0 }.joined(separator: ": ") }, symbol: "flag.fill")
                }
            }
            if !kind.tips.isEmpty { PageSection("Tips from players") { PointList(points: kind.tips, symbol: "lightbulb.fill", tint: .caution) } }
            if let every = data.kind("any"), every.id != kind.id {
                PageSection("It did not count?") {
                    PointList(points: ["Was the weapon at the level that opens the camo? Kills from before are lost.", "Was it this kind of kill, with this weapon, against a player?", bugs.isEmpty ? "It is no known bug: Infinity Ward lists none about camo tasks right now." : "Is it one of the known bugs below?"], symbol: "questionmark")
                    ForEach(bugs) { issue in
                        if let url = webURL(issue.url) { Link(destination: url) { Label(issue.title, systemImage: "ladybug.fill").font(.subheadline).multilineTextAlignment(.leading).frame(minHeight: 44) }.foregroundStyle(.ink).padding(.horizontal, Space.margin) }
                    }
                    LinkRow(title: "What holds for every task") { router.open(.kind(every.id)) }
                }
            }
            let uses = uses
            if !uses.isEmpty {
                PageSection("Camos that ask for it", detail: "\(uses.count)") {
                    ForEach(uses) { use in LinkRow(title: "\(use.weapon.name): \(use.rung.name)", detail: use.rung.challenge?.text, isDone: use.rung.isDone) { router.open(weapon: use.weapon.id, part: .camos) } }
                }
            }
            // The open questions stand above, right where they matter.
            SourceSection(evidence: kind.evidence(), exceptions: kind.exceptions.map(\.withoutNote), patch: data.patch(after: kind.checked, affecting: ["kind-\(kind.id)"]))
        }
    }
}
