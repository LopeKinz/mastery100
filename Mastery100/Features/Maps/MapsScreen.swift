import SwiftUI

/// Maps by size and the modes with their limits.
struct MapsScreen: View {
    let data: GameData
    @Environment(Router.self) private var router

    private static let kinds = [("6v6", "6 against 6"), ("small", "Small maps"), ("gunfight", "Gunfight"), ("ground-war", "Ground War"), ("kill-block", "Kill Block")]

    var body: some View {
        RootPage(tab: .maps) {
            PageTitle(title: "Maps")
            ForEach(Self.kinds, id: \.0) { id, name in
                let maps = data.maps.filter { $0.kind == id }
                if !maps.isEmpty {
                    PageSection(name, detail: "\(maps.count)") {
                        VStack(spacing: 0) {
                            ForEach(maps) { map in LinkRow(title: map.name, detail: map.hardpoint.isEmpty ? nil : "\(map.hardpoint.count) hills, first \(map.hardpoint[0])", hasConflict: map.exceptions.contains { $0.evidence.standing == .conflict }) { router.open(.map(map.id)) } }
                        }
                    }
                }
            }
            PageSection("Modes", detail: "\(data.modes.count)") { VStack(spacing: 0) { ForEach(data.modes) { ModeRow(mode: $0) } } }
        }
    }
}

private struct ModeRow: View {
    let mode: Mode

    private var limits: String? {
        let score = mode.score.map { mode.rounds == true ? "first to \($0) rounds" : "to \($0)" }
        let time = mode.minutes.map { minutes in minutes < 1 ? "\(Int((minutes * 60).rounded())) seconds" : "\(minutes.formatted(.number.locale(Locale(identifier: "en_US")))) minutes" }
        let list = [score, time.map { mode.rounds == true ? "\($0) a round" : $0 }].compactMap { $0 }
        return list.isEmpty ? nil : list.joined(separator: ", ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(mode.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
            if let limits { Text(limits.prefix(1).uppercased() + limits.dropFirst()).font(.subheadline).foregroundStyle(.ink) }
            Text(mode.text).font(.subheadline).foregroundStyle(.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.margin)
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .accessibilityElement(children: .combine)
    }
}
