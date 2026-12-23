import SwiftUI

/// The 100 percent and what they are made of, then everything that is counted apart from them.
struct ProgressScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let career = Career(data: data, profile: progress.active)
        RootPage(tab: .progress) {
            VStack(alignment: .leading, spacing: 8) {
                Text(career.overall.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "en_US")))).titleFont(96).foregroundStyle(.accent).glow().padding(.vertical, -10).accessibilityAddTraits(.isHeader)
                Text("of everything in Multiplayer that is lasting, countable and free").foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true)
                Board(career: career, lamp: 8).padding(.top, 14)
                Legend()
            }
            .padding(.horizontal, Space.margin)
            // Room for the light around the number.
            .padding(.top, 14)
            PageSection("Core Multiplayer") { VStack(spacing: 0) { ForEach(career.parts) { PartLine(part: $0) } } }
            PageSection("The last camos") {
                VStack(spacing: 0) {
                    ValueRow(name: "Gold weapons", value: "\(data.weapons.filter { career.isDone(Career.gold, on: $0) }.count)")
                    // Not below what is ticked: whoever has fewer has ticked too many.
                    CounterRow(name: "Platinum", detail: "Opens Harmonic Break at \(GameData.needed)", value: career.platinumCount, range: career.count(Career.platinum)...data.weapons.count) { count in progress.change("Platinum weapons \(count)", mark: .counter("platinum-all")) { $0.counts["platinum-all"] = count } }
                    CounterRow(name: "Harmonic Break", detail: "Gives Divergence at \(GameData.needed)", value: career.harmonicCount, range: career.count(Career.harmonic)...data.weapons.count) { count in progress.change("Harmonic Break \(count)", mark: .counter("harmonic-all")) { $0.counts["harmonic-all"] = count } }
                    ForEach(data.stages.filter { $0.group == "mastery" }) { stage in
                        if let amount = stage.task?.amount { CounterRow(name: stage.name, detail: stage.task?.text, value: career.isDone(stage.id, stage.task) ? amount : progress.active.counts[stage.id] ?? 0, range: 0...amount, total: amount) { progress.setCount($0, of: stage.id, total: amount, name: stage.name) } }
                    }
                }
                Toggle("Weapons added since the release count", isOn: Binding(get: { progress.active.countsSeasons }, set: { isOn in progress.change(isOn ? "Later weapons count" : "Later weapons do not count") { $0.countsSeasons = isOn } })).tint(.good).frame(minHeight: 48).padding(.horizontal, Space.margin)
                note("What you tick on the weapons is counted by itself; if you have more than you entered, set the number. Nobody has confirmed whether weapons that came after the release count. If the game shows fewer, switch them off.")
            }
            PageSection("Weapon Prestige") {
                VStack(spacing: 0) {
                    ValueRow(name: "Prestiged weapons", value: "\(data.weapons.filter { career.state($0).isPrestiged($0) }.count) of \(data.weapons.count)")
                    ForEach(data.stages.filter { $0.id == "deepfield" }, content: hidden)
                }
                note("A long-term goal of its own. It is not part of the 100 percent.")
            }
            PageSection("Other modes") {
                VStack(spacing: 0) {
                    ForEach(data.stages.filter { $0.group == "hidden" }, content: hidden)
                    people("Operators from the campaign", "campaign")
                    people("Operators from DMZ", "dmz")
                }
                note("What needs more than Multiplayer. It never changes the 100 percent.")
            }
            PageSection("Limited or paid") {
                VStack(spacing: 0) {
                    let season = data.weapons.filter { $0.season > 0 }
                    LinkRow(title: "Weapons added since the release", detail: season.map(\.name).joined(separator: ", "), value: "\(season.filter { career.access($0) == .open }.count) of \(season.count)") { router.home(.weapons) }
                    ForEach(data.events) { event in
                        let id = "event-\(event.id)", profile = progress.active
                        LinkRow(title: event.name, value: profile.done.contains(id) ? nil : profile.missed.contains(id) ? "Missed" : event.time(at: Date()).text(now: Date()), isDone: profile.done.contains(id)) { router.open(.event(event.id)) }
                    }
                    people("Paid operators", "paid")
                }
                note("What ends or costs money. It never changes the 100 percent.")
            }
        }
    }

    private func note(_ text: String) -> some View { Text(text).font(.footnote).foregroundStyle(.inkTertiary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin) }

    private func hidden(_ stage: Stage) -> some View {
        let isDone = progress.active.done.contains(stage.id)
        return DoneRow(name: stage.name, detail: stage.text, isDone: isDone) { progress.setDone(!isDone, stage.id, name: stage.name) }
    }

    @ViewBuilder private func people(_ title: String, _ way: String) -> some View {
        let all = (data.operators?.operators ?? []).filter { $0.way == way }
        if !all.isEmpty { LinkRow(title: title, value: "\(all.filter { progress.active.done.contains("operator-\($0.id)") }.count) of \(all.count)") { router.open(.operators) } }
    }
}

/// What the colours of the board stand for.
private struct Legend: View {
    private static let kinds: [(name: String, tint: Color)] = [("Military", .military), ("Special", .accent), ("Gold", .gold), ("Platinum", .platinum), ("Harmonic Break", .harmonic)]

    var body: some View {
        FlowRow(spacing: 14) {
            ForEach(Self.kinds, id: \.name) { kind in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(kind.tint).frame(width: 11, height: 11)
                    Text(kind.name).font(.footnote).foregroundStyle(.inkSecondary)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PartLine: View {
    let part: Career.Part
    @Environment(Router.self) private var router

    private var route: Route? {
        switch part.id {
        case "camos": return .camos
        case "level": return .levels
        case "cards": return .cardSets
        case "reticles": return .reticles
        case "operators": return .operators
        default: return nil
        }
    }

    var body: some View {
        if let route { Button { router.open(route) } label: { face }.buttonStyle(.row) } else { face }
    }

    private var face: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(part.name).nameFont().foregroundStyle(.ink)
                Spacer(minLength: 12)
                Text(part.count ?? part.share.formatted(.percent.precision(.fractionLength(0)).locale(Locale(identifier: "en_US")))).font(.subheadline).foregroundStyle(.inkSecondary).monospacedDigit()
                if route != nil { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.track) }
            }
            Lamps(share: part.share).padding(.vertical, 2)
            Text("Counts for \(part.weight) percent of the total").font(.footnote).foregroundStyle(.inkTertiary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, Space.margin)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
        .accessibilityElement(children: .combine)
    }
}

/// The camos that all weapons share, up to Orion Reforged.
struct CamosScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress

    private static let groups = [("military", "Military, by weapon level"), ("completionist", "On every weapon"), ("account", "For the account"), ("mastery", "Mastery, one after the other"), ("prestige", "Weapon Prestige"), ("hidden", "Hidden")]

    private func text(_ stage: Stage) -> String? {
        switch stage.id {
        case Career.platinum: return "Opens with the gold weapons of a class. Every class has its own task:"
        case Career.harmonic: return "Opens with \(GameData.needed) times Platinum. Every class has its own task:"
        default: return stage.task?.text ?? stage.text
        }
    }

    var body: some View {
        DetailPage(title: "Camos", report: "camos") {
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
                                        Text(stage.name).nameFont().foregroundStyle(.ink)
                                        if let text = text(stage) { Text(text).font(.subheadline).foregroundStyle(.inkSecondary) }
                                        if [Career.platinum, Career.harmonic].contains(stage.id) {
                                            ForEach(data.classes) { group in FactLine(name: group.name, value: (stage.id == Career.platinum ? group.platinum : group.harmonic).whole) }.padding(.top, 4)
                                        }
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
            if let first = data.stages.first { SourceSection(first, exceptions: exceptions(first)) }
        }
    }

    /// The numbers of Platinum and Harmonic Break come from other sites, and the hidden camos as well.
    private func exceptions(_ first: Stage) -> [NamedEvidence] {
        data.classes.flatMap { group in group.exceptions.map { NamedEvidence(name: "\(group.name): \($0.name)", evidence: $0.evidence) } }
            + data.stages.filter { $0.standing != first.standing }.map { NamedEvidence(name: $0.name, evidence: $0.evidence()) }
    }
}
