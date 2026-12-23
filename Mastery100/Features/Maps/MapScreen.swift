import SwiftUI

/// Everything about a map that somebody has confirmed, as text. One sentence at the end names what is missing.
struct MapScreen: View {
    let data: GameData
    let map: GameMap

    private var missing: [String] {
        guard ["6v6", "small"].contains(map.kind) else { return [] }
        return [map.hardpoint.isEmpty ? "the order of the hills" : nil, map.bombs == nil ? "the bomb sites" : nil, map.flags == nil ? "the flags" : nil].compactMap { $0 }
    }

    var body: some View {
        DetailPage(title: map.name, report: map.id) {
            PageTitle(title: map.name)
        } content: {
            if let url = webURL(map.page) {
                Link(destination: url) { Label("Open the official map", systemImage: "map") }.buttonStyle(.secondary).padding(.horizontal, Space.margin).padding(.top, 20)
            }
            if !map.hardpoint.isEmpty {
                PageSection("Hardpoint") {
                    VStack(alignment: .leading, spacing: 0) {
                        // A real sequence: the hill moves in this order.
                        ForEach(Array(map.hardpoint.enumerated()), id: \.offset) { index, hill in ValueRow(name: "\(index + 1)", value: hill, keyWidth: 22) }
                    }
                }
            }
            if let flags = map.flags { spots("Domination flags", flags) }
            if let bombs = map.bombs { spots("Bomb sites", bombs) }
            if let starts = map.starts, !starts.isEmpty { PageSection("Where you start") { PointList(points: starts, symbol: "arrow.right") } }
            if !map.usable.isEmpty { PageSection("Things to use") { PointList(points: map.usable, symbol: "hand.tap.fill") } }
            if let names = map.names, !names.isEmpty { PageSection("Other names for places") { PointList(points: names, symbol: "equal") } }
            // Of the large maps and those for two against two nothing is known but the name.
            let isEmpty = map.page == nil && map.hardpoint.isEmpty && map.flags == nil && map.bombs == nil && map.starts?.isEmpty ?? true && map.usable.isEmpty && map.names?.isEmpty ?? true
            if isEmpty || !missing.isEmpty {
                Text(isEmpty ? "Nothing about this map has been confirmed yet but its name." : "Not confirmed yet: \(missing.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))).").font(.subheadline).foregroundStyle(.inkSecondary)
                    .padding(.horizontal, Space.margin).padding(.top, Space.section)
            }
            SourceSection(map, patch: data.patch(after: map.checked, affecting: [map.id, "maps"]))
        }
    }

    private func spots(_ title: String, _ spots: Spots) -> some View {
        PageSection(title) {
            VStack(spacing: 0) {
                ForEach([("A", spots.a), ("B", spots.b), ("C", spots.c)].filter { $0.1 != nil }, id: \.0) { ValueRow(name: $0.0, value: $0.1 ?? "", keyWidth: 22) }
            }
        }
    }
}
