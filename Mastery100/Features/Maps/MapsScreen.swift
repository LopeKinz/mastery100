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
            PageSection("Modes", detail: "\(data.modes.count)") { VStack(spacing: 0) { ForEach(data.modes) { mode in LinkRow(title: mode.name, detail: mode.limits) { router.open(.mode(mode.id)) } } } }
        }
    }
}

extension Mode {
    /// "To 100, 10 minutes"
    var limits: String? {
        let mode = self
        let score = mode.score.map { mode.rounds == true ? "first to \($0) rounds" : "to \($0)" }
        let time = mode.minutes.map { minutes in minutes < 1 ? "\(Int((minutes * 60).rounded())) seconds" : "\(minutes.formatted(.number.locale(Locale(identifier: "en_US")))) minutes" }
        let list = [score, time.map { mode.rounds == true ? "\($0) a round" : $0 }].compactMap { $0 }
        let text = list.joined(separator: ", ")
        return text.isEmpty ? nil : text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// One mode: how it ends, and which tasks go well in it.
struct ModeScreen: View {
    let data: GameData
    let mode: Mode
    @Environment(Router.self) private var router

    var body: some View {
        DetailPage(title: mode.name, report: "mode-\(mode.id)") {
            PageTitle(title: mode.name, text: mode.text)
        } content: {
            if let limits = mode.limits { Text(limits).font(.body.weight(.semibold)).foregroundStyle(.ink).padding(.horizontal, Space.margin).padding(.top, 16) }
            let kinds = data.kinds.compactMap { kind in kind.modes.first { $0.mode == mode.id }.map { (kind: kind, text: $0.text) } }
            if !kinds.isEmpty {
                PageSection("Good for") { VStack(spacing: 0) { ForEach(kinds, id: \.kind.id) { kind, text in LinkRow(title: kind.name, detail: text) { router.open(.kind(kind.id)) } } } }
            }
            SourceSection(mode)
        }
    }
}
