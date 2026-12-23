import SwiftUI

/// There is no public list of daily challenges, so the player says what sort the three of today are.
struct DailiesSheet: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress

    private var today: String { Planner.gameDay(Date()) }

    var body: some View {
        let chosen = progress.active.dailiesDay == today ? progress.active.dailies : []
        SheetPage(title: "Daily challenges") {
            Text("What are your three about? The next match then moves them along if it can. Tap one again when it is done.").foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.margin).padding(.top, 8)
            section("In general", [(.kills, "Kills"), (.wins, "A win")], chosen)
            section("Kinds of kills", data.kinds.filter { $0.id != "any" }.map { (.kind($0.id), $0.name) }, chosen)
            section("Weapon class", data.classes.map { (.group($0.id), $0.name) }, chosen)
            Text("Challenges about objectives, equipment or killstreaks are not in the list, because no suggestion moves them. What you choose is kept until midnight in Los Angeles: that is when they change, says the only site that names an hour.").font(.footnote).foregroundStyle(.inkTertiary).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Space.margin).padding(.top, 20)
        }
    }

    private func section(_ title: String, _ options: [(Daily, String)], _ chosen: [Daily]) -> some View {
        PageSection(title) {
            FlowRow(spacing: 8) {
                ForEach(options, id: \.0) { daily, name in
                    let isOn = chosen.contains(daily)
                    Chip(text: name, isOn: isOn) {
                        progress.change("Dailies") {
                            $0.dailies = isOn ? chosen.filter { $0 != daily } : Array((chosen + [daily]).suffix(3))
                            $0.dailiesDay = today
                        }
                    }
                }
            }
            .padding(.horizontal, Space.margin)
        }
    }
}

/// Next to each other, and onto the next line when there is no more room.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity, rows = place(subviews, in: width)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, origin) in zip(subviews, place(subviews, in: bounds.width).origins) {
            view.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: ProposedViewSize(width: min(bounds.width, view.sizeThatFits(.unspecified).width), height: nil))
        }
    }

    private func place(_ subviews: Subviews, in width: CGFloat) -> (origins: [CGPoint], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let natural = view.sizeThatFits(.unspecified), size = natural.width > width ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)) : natural
            if x > 0, x + size.width > width { (x, y, line) = (0, y + line + spacing, 0) }
            origins.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (origins, widest, y + line)
    }
}
