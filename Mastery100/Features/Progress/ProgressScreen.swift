import SwiftUI

/// The 100 percent and what they are made of, then everything that is counted apart from them.
struct ProgressScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let career = Career(data: data, profile: progress.active)
        RootPage(tab: .progress) {
            PageTitle(title: career.overall.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "en_US"))), text: "of everything in Multiplayer that is lasting, countable and free")
            ProgressLine(share: career.overall, height: 10).padding(.horizontal, Space.margin).padding(.top, 14)
            PageSection("Core Multiplayer") { VStack(spacing: 0) { ForEach(career.parts) { PartLine(part: $0) } } }
            PageSection("The last camos") {
                VStack(spacing: 0) {
                    ValueRow(name: "Gold weapons", value: "\(data.weapons.filter { career.isDone(Career.gold, on: $0) }.count)")
                    CounterRow(name: "Platinum", detail: "\(GameData.needed) open Harmonic Break", value: career.platinumCount, range: 0...data.weapons.count) { count in progress.change("Platinum weapons \(count)") { $0.counts["platinum-all"] = count } }
                    CounterRow(name: "Harmonic Break", detail: "\(GameData.needed) bring Divergence", value: career.harmonicCount, range: 0...data.weapons.count) { count in progress.change("Harmonic Break \(count)") { $0.counts["harmonic-all"] = count } }
                    ForEach(data.stages.filter { $0.group == "mastery" }) { stage in
                        if let amount = stage.task?.amount { CounterRow(name: stage.name, detail: stage.task?.text, value: progress.active.done.contains(stage.id) ? amount : progress.active.counts[stage.id] ?? 0, range: 0...amount, total: amount) { progress.setCount($0, of: stage.id, total: amount, name: stage.name) } }
                    }
                }
                Text("Whether the four weapons of Season 1 count here is not confirmed. If the game shows another number, set it.").font(.footnote).foregroundStyle(.inkTertiary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin)
            }
            PageSection("Calling cards", detail: "\(data.cardSets.map(\.count).reduce(0, +))") {
                VStack(spacing: 0) {
                    ForEach(data.cardSets) { set in
                        let count = min(set.count, progress.active.counts["cards-\(set.id)"] ?? 0)
                        LinkRow(title: set.name, detail: set.group, value: "\(count) of \(set.count)", isDone: count == set.count) { router.open(.cards(set.id)) }
                    }
                }
            }
            PageSection("Counted apart") {
                VStack(spacing: 0) {
                    ValueRow(name: "Weapon Prestige", value: "\(progress.active.weapons.values.filter { $0.prestige > 0 }.count) of \(data.weapons.count) weapons")
                    ForEach(data.stages.filter { $0.group == "prestige" || $0.group == "hidden" }) { stage in
                        DoneRow(name: stage.name, detail: stage.text ?? stage.task?.text, isDone: progress.active.done.contains(stage.id)) { progress.setDone(!progress.active.done.contains(stage.id), stage.id, name: stage.name) }
                    }
                }
                Text("Long-term goals, other modes and everything limited or paid never change the 100 percent.").font(.footnote).foregroundStyle(.inkTertiary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin)
            }
        }
    }
}

private struct PartLine: View {
    let part: Career.Part
    @Environment(Router.self) private var router

    private var route: Route? {
        switch part.id {
        case "camos": return .camos
        case "level": return .levels
        case "reticles": return .reticles
        case "operators": return .operators
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(part.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                Spacer(minLength: 12)
                Text("\(part.done) of \(part.total)").font(.subheadline).foregroundStyle(.inkSecondary).monospacedDigit()
                if route != nil { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.track) }
            }
            ProgressLine(share: part.share)
            Text("\(part.weight) percent of the whole").font(.footnote).foregroundStyle(.inkTertiary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, Space.margin)
        .contentShape(Rectangle())
        .onTapGesture { if let route { router.open(route) } }
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(route == nil ? [] : .isButton)
    }
}

/// The camos that all weapons share, up to Orion Reforged.
struct CamosScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress

    private static let groups = [("military", "Military, by weapon level"), ("completionist", "On every weapon"), ("account", "For the account"), ("mastery", "Mastery, one after the other"), ("prestige", "Weapon Prestige"), ("hidden", "Hidden")]

    private func text(_ stage: Stage) -> String? {
        switch stage.id {
        case Career.platinum: return "Opens with the gold weapons of a class. " + data.classes.map { "\($0.short): \($0.platinum.text)" }.joined(separator: ". ") + "."
        case Career.harmonic: return "Opens with \(GameData.needed) times Platinum. " + data.classes.map { "\($0.short): \($0.harmonic.text)" }.joined(separator: ". ") + "."
        default: return stage.task?.text ?? stage.text
        }
    }

    var body: some View {
        DetailPage(title: "Camos") {
            PageTitle(title: "Camos", text: "Every weapon climbs from Military 1 to Harmonic Break. After Divergence all of them go on together.")
        } content: {
            ForEach(Self.groups, id: \.0) { id, name in
                let stages = data.stages.filter { $0.group == id }
                if !stages.isEmpty {
                    PageSection(name) {
                        VStack(spacing: 0) {
                            ForEach(stages) { stage in
                                HStack(alignment: .top, spacing: 14) {
                                    PictureView(picture: stage.picture, width: 72).frame(width: 72, height: 44).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(stage.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                                        if let text = text(stage) { Text(text).font(.subheadline).foregroundStyle(.inkSecondary) }
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                                .padding(.vertical, 10)
                                .padding(.horizontal, Space.margin)
                                .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
            if let first = data.stages.first { SourceSection(first) }
        }
    }
}
