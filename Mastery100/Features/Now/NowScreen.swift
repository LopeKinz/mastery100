import SwiftUI

/// What to play next, what ends soon and what the suggestion goes by.
struct NowScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        // Every minute is enough for "Ends in 3 h", and for a new day.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            RootPage(tab: .now) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Next match").titleFont(30).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 12)
                    Button { router.sheet = .settings } label: { Label("Settings and profiles", systemImage: "person.crop.circle").labelStyle(.iconOnly).font(.title2).frame(width: 44, height: 44).contentShape(Rectangle()) }
                        .foregroundStyle(.ink)
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, 8)
                NextMatch(data: data, now: context.date)
                EndsSoon(data: data, now: context.date)
                Basis(data: data, now: context.date)
            }
        }
    }
}

private struct NextMatch: View {
    let data: GameData
    let now: Date
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let career = Career(data: data, profile: progress.active)
        switch Planner(career: career, now: now).answer {
        case .play(let suggestion): NextMatchCard(data: data, career: career, suggestion: suggestion, now: now)
        case .ask(let question): QuestionCard(question: question)
        }
    }
}

/// Exactly one suggestion, readable without scrolling.
private struct NextMatchCard: View {
    let data: GameData
    let career: Career
    let suggestion: Planner.Suggestion
    let now: Date
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private var weapon: Weapon { suggestion.weapon }
    private var task: (id: String, name: String, challenge: Challenge, count: Int)? { if case .task(let id, let name, let challenge, let count, _) = suggestion.step { return (id, name, challenge, count) } else { return nil } }

    private var facts: [(name: String, value: String)] {
        [("Equip", equipment), ("Play", data.place(for: task?.challenge.kind, now: now)), ("Also counts", suggestion.also.isEmpty ? nil : suggestion.also.map(\.text).joined(separator: "\n")), ("Why", suggestion.reasonText)].compactMap { name, value in value.map { (name, $0) } }
    }

    /// If the part is still missing, it says where the first one comes from.
    private var equipment: String? {
        guard let needed = data.equipment(for: task?.challenge) else { return nil }
        guard let trait = WishReader.wish(for: task?.challenge.kind).must.first, let parts = data.fits(weapon)?.attachments, !parts.contains(where: { data.attachment($0.id)?.traits?.contains(trait) == true && career.isUnlocked($0.id, on: weapon) }),
              let way = career.quickest(trait, for: weapon) else { return needed }
        return "\(needed). The first one: \(way.part.name), \(way.on.name) level \(way.level)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { router.open(.weapon(weapon.id), in: .weapons) } label: {
                VStack(alignment: .leading, spacing: 6) {
                    PictureView(picture: weapon.picture).frame(height: 150)
                    Text(weapon.name).titleFont(34).foregroundStyle(.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.row)
            .accessibilityHint("Opens the weapon")
            goal
            VStack(alignment: .leading, spacing: 8) { ForEach(facts, id: \.name) { FactLine(name: $0.name, value: $0.value) } }
            if let bug = task?.challenge.bug {
                Label("\(bug.text) Known since \(dayName(bug.since)).", systemImage: "ladybug.fill").font(.subheadline).foregroundStyle(.caution)
            }
            Button("Enter result") { router.sheet = .match(PlayedMatch(weapon, career: career, first: task?.id, now: now)) }.buttonStyle(.primary)
            HStack(spacing: 12) {
                Button("Other gun") { progress.note { $0.passed.insert(weapon.id) } }.buttonStyle(.secondary)
                Button("Not today") { progress.note { $0.later[weapon.id] = Planner.day(now) } }.buttonStyle(.secondary)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 12)
        .sensoryFeedback(.selection, trigger: weapon.id)
    }

    @ViewBuilder private var goal: some View {
        if let task {
            let words = task.challenge.rest(after: task.count), amount = task.challenge.amount ?? 1
            Button { if let kind = task.challenge.kind { router.open(.kind(kind)) } } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(words.prefix(1).uppercased() + words.dropFirst()).font(.title3.weight(.bold)).foregroundStyle(.ink).multilineTextAlignment(.leading)
                    ProgressLine(share: Double(task.count) / Double(max(1, amount)))
                    HStack {
                        Text(task.name)
                        Spacer(minLength: 12)
                        if amount > 1 { Text("\(task.count) of \(amount)").monospacedDigit() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.inkSecondary)
                }
            }
            .buttonStyle(.row)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows what counts")
        } else if case .levels(let to, let name) = suggestion.step {
            let level = career.state(weapon).level ?? 1
            VStack(alignment: .leading, spacing: 8) {
                Text("\(to - level) more weapon levels").font(.title3.weight(.bold)).foregroundStyle(.ink)
                ProgressLine(share: Double(level) / Double(max(1, to)))
                Text("Level \(level). \(name) opens at \(to), and no task is open until then.").font(.subheadline).foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// "Equip   Any suppressor", under each other when the text is large.
struct FactLine: View {
    let name: String
    let value: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var column: CGFloat = 92

    var body: some View {
        let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        line {
            Text(name).foregroundStyle(.inkSecondary).frame(width: typeSize.isAccessibilitySize ? nil : column, alignment: .leading)
            Text(value).foregroundStyle(.ink).fontWeight(.semibold)
        }
        .font(.subheadline)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Something is missing for an honest suggestion: it asks instead of guessing.
private struct QuestionCard: View {
    let question: Planner.Question
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.weight(.bold)).foregroundStyle(.ink)
            Text(text).foregroundStyle(.inkSecondary)
            switch question {
            case .level, .weapon: Button("Enter where you are") { router.sheet = .start }.buttonStyle(.primary)
            case .otherWeapon:
                Button("Start over") { progress.note { $0.passed = []; $0.later = [:] } }.buttonStyle(.primary)
                Button("Enter another weapon") { router.select(.weapons) }.buttonStyle(.secondary)
            case .allDone: Button("Enter another weapon") { router.select(.weapons) }.buttonStyle(.primary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.margin)
        .padding(.top, 20)
    }

    private var title: String {
        switch question {
        case .weapon: return "Which weapon do you play?"
        case .level: return "What level are you?"
        case .otherWeapon: return "No weapon left for now"
        case .allDone: return "Nothing is open here"
        }
    }

    private var text: String {
        switch question {
        case .weapon: return "Your level and one weapon are enough. Then you see what to play in the next match."
        case .level: return "It decides which weapons are still locked, and those are never suggested."
        case .otherWeapon: return "The ones you entered are locked, passed over or put off for today."
        case .allDone: return "Every weapon you entered is finished as far as anybody knows."
        }
    }
}

private struct EndsSoon: View {
    let data: GameData
    let now: Date
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let profile = progress.active, list = data.current(at: now).filter { !profile.done.contains("event-\($0.event.id)") && !profile.missed.contains("event-\($0.event.id)") }
        if !list.isEmpty {
            PageSection("Ends soon") {
                VStack(spacing: 0) { ForEach(list, id: \.event.id) { event, time in LinkRow(title: event.name, value: time.text(now: now)) { router.open(.event(event.id)) } } }
            }
        }
    }
}

/// What the suggestion goes by: the goal and today's dailies.
private struct Basis: View {
    let data: GameData
    let now: Date
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        let profile = progress.active, dailies = profile.dailiesDay == Planner.day(now) ? profile.dailies : []
        PageSection("What it goes by") {
            VStack(spacing: 0) {
                LinkRow(title: "Your goal", detail: profile.goal.name(in: data)) { router.sheet = .goal }
                LinkRow(title: "Daily challenges", detail: dailies.isEmpty ? "Say what they are about, and the suggestion takes them along" : dailies.map { $0.name(in: data) }.joined(separator: ", ")) { router.sheet = .dailies }
            }
        }
    }
}

extension Goal {
    func name(in data: GameData) -> String {
        switch self {
        case .closest: return "Whatever is closest to Gold"
        case .gold(let id): return "Gold on the \(data.weapon(id)?.name ?? "weapon")"
        case .platinum(let id): return "Platinum for \(data.weaponClass(id)?.name.lowercased() ?? "a class")"
        case .divergence: return "Divergence"
        case .mastery: return "Mastery camos"
        case .level: return "Level and prestige"
        }
    }
}

extension Daily {
    func name(in data: GameData) -> String {
        switch self {
        case .kind(let id): return data.kind(id)?.name ?? id
        case .group(let id): return data.weaponClass(id)?.name ?? id
        case .kills: return "Kills"
        case .wins: return "A win"
        case .objective: return "Objective"
        case .equipment: return "Equipment or killstreaks"
        }
    }
}
