import SwiftUI

/// One set of calling cards. For most only their number is known, so it is a counter until the single cards are confirmed.
struct CardsScreen: View {
    let data: GameData
    let set: CardSet
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let id = "cards-\(set.id)"
        DetailPage(title: set.name, report: id) {
            PageTitle(title: set.name, text: "\(set.group), \(set.count) calling cards")
        } content: {
            CounterRow(name: "Finished", value: progress.active.counts[id] ?? 0, range: 0...set.count, total: set.count) { progress.setCount($0, of: id, total: set.count, name: "\(set.name) cards") }.padding(.top, 16)
            if !set.cards.isEmpty {
                PageSection("Cards we know") {
                    VStack(spacing: 0) {
                        ForEach(set.cards) { card in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(card.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                                    if card.standing == .conflict { ConflictSign() }
                                }
                                if let text = card.text { Text(text).font(.subheadline).foregroundStyle(.inkSecondary) }
                                if let tiers = card.tiers, !tiers.isEmpty { Text("Steps: \(tiers.map(String.init).joined(separator: ", "))").font(.subheadline).foregroundStyle(.inkSecondary) }
                                if let note = card.note { Text(note).font(.footnote).foregroundStyle(.inkTertiary) }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, Space.margin)
                            .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            if set.cards.count < set.count {
                Text("The game shows what each card asks for. \(set.cards.isEmpty ? "None" : "Only \(set.cards.count)") of the \(set.count) could be confirmed here so far.").font(.subheadline).foregroundStyle(.inkSecondary)
                    .padding(.horizontal, Space.margin).padding(.top, 20)
            }
            SourceSection(set)
        }
    }
}

/// All sets of calling cards by where they belong.
struct CardSetsScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private var groups: [String] { data.cardSets.map(\.group).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    var body: some View {
        DetailPage(title: "Calling cards", report: "cards") {
            PageTitle(title: "Calling cards", text: "\(data.cardSets.map(\.count).reduce(0, +)) cards in \(data.cardSets.count) sets. The game shows what each card asks for; here you keep count.")
        } content: {
            ForEach(groups, id: \.self) { group in
                PageSection(group) {
                    VStack(spacing: 0) {
                        ForEach(data.cardSets.filter { $0.group == group }) { set in
                            let count = min(set.count, progress.active.counts["cards-\(set.id)"] ?? 0)
                            LinkRow(title: set.name, value: "\(count) of \(set.count)", isDone: count == set.count) { router.open(.cards(set.id)) }
                        }
                    }
                }
            }
        }
    }
}

struct OperatorsScreen: View {
    let data: GameData
    let file: OperatorsFile
    @Environment(ProgressStore.self) private var progress

    private static let ways = [("multiplayer", "Multiplayer challenges"), ("level", "By level"), ("free", "From the start"), ("campaign", "Campaign"), ("dmz", "DMZ"), ("paid", "Paid")]

    var body: some View {
        DetailPage(title: "Operators", report: "operators") {
            PageTitle(title: "Operators", text: "Only those you can earn in Multiplayer count for the 100 percent.")
        } content: {
            ForEach(Self.ways, id: \.0) { way, name in
                let people = file.operators.filter { $0.way == way }
                if !people.isEmpty {
                    PageSection(name, detail: "\(people.count)") {
                        VStack(spacing: 0) { ForEach(people) { row($0) } }
                    }
                }
            }
            SourceSection(file)
        }
    }

    @ViewBuilder private func row(_ person: Operator) -> some View {
        let id = "operator-\(person.id)", profile = progress.active
        if let task = person.task, let amount = task.amount {
            CounterRow(name: person.name, detail: task.text, value: profile.done.contains(id) ? amount : profile.counts[id] ?? 0, range: 0...amount, total: amount) { progress.setCount($0, of: id, total: amount, name: person.name) }
        } else if person.way == "free" {
            ValueRow(name: person.name, value: "Yours")
        } else {
            DoneRow(name: person.name, detail: person.how, isDone: profile.done.contains(id)) { progress.setDone(!profile.done.contains(id), id, name: person.name) }
        }
    }
}

struct ReticlesScreen: View {
    let data: GameData
    let file: ReticlesFile
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        DetailPage(title: "Reticles", report: "reticles") {
            PageTitle(title: "Reticles", text: "Every \(file.perStep) kills while aiming with an optic open its next reticle. They stay for all weapons.")
        } content: {
            VStack(spacing: 0) {
                ForEach(file.groups) { group in
                    let id = "reticles-\(group.id)", total = group.optics * group.each
                    CounterRow(name: group.name, detail: "\(group.optics) optics", value: progress.active.counts[id] ?? 0, range: 0...total, total: total) { progress.setCount($0, of: id, total: total, name: group.name) }
                }
            }
            .padding(.top, 16)
            SourceSection(file)
        }
    }
}

/// Level, prestige and what every level unlocks.
struct LevelsScreen: View {
    let data: GameData
    let file: LevelsFile

    var body: some View {
        DetailPage(title: "Level and prestige", report: "levels") {
            PageTitle(title: "Level and prestige", text: "Levels 1 to \(file.levels), \(file.prestiges) prestiges, then Prestige Master up to level \(file.masterMax.formatted(.number.locale(Locale(identifier: "en_US")))).")
        } content: {
            LevelFields(data: data).padding(.top, 16)
            PageSection("Daily challenges") { Text(file.dailies).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin) }
            PageSection("What a level unlocks") {
                VStack(spacing: 0) { ForEach(Array(file.unlocks.enumerated()), id: \.offset) { _, unlock in ValueRow(name: "Level \(unlock.level)", value: unlock.name) } }
            }
            SourceSection(file)
        }
    }
}

/// Level, prestige and which sort the last prestige was: together they say what is locked.
struct LevelFields: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let profile = progress.active, top = data.levels?.masterMax ?? 1_000, normal = data.levels?.levels ?? 55, prestiges = data.levels?.prestiges ?? 10
        // Past level 55 it is Prestige Master. What was entered as prestige stays, in case the level was a slip.
        let prestige = Career(data: data, profile: profile).prestige, isMaster = profile.level ?? 0 > normal
        VStack(spacing: 0) {
            CounterRow(name: "Player level", detail: isMaster ? "Prestige Master" : nil, value: profile.level, range: 1...top, reach: prestige < prestiges ? normal : nil) { level in
                progress.change("Player level \(level)", mark: .counter("level")) { $0.level = level }
            }
            CounterRow(name: "Prestige", value: prestige, range: (isMaster ? prestiges : 0)...prestiges, total: prestiges) { value in
                progress.change("Prestige \(value)", mark: .counter("prestige")) {
                    $0.prestige = value
                    if value == 0 { $0.classic = false }
                }
            }
            if prestige > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your last prestige").font(.body.weight(.semibold)).foregroundStyle(.ink)
                    FlowRow(spacing: 8) {
                        Chip(text: "Regular", isOn: !profile.classic) { progress.change("Regular prestige") { $0.classic = false } }
                        Chip(text: "Classic", isOn: profile.classic) { progress.change("Classic prestige") { $0.classic = true } }
                    }
                    Text("Only Classic locks weapons again.").font(.subheadline).foregroundStyle(.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .padding(.horizontal, Space.margin)
            }
        }
    }
}
