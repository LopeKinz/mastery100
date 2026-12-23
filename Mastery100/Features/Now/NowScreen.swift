import SwiftUI

/// What to play next, what ends soon and what the suggestion goes by.
struct NowScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            // On a small iPhone and with large text the next match needs the room for itself.
            let isRoomy = proxy.size.height > 640 && !typeSize.isAccessibilitySize
            // Every minute is enough for "Ends in 3 h", and for a new day.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                RootPage(tab: .now) {
                    HStack {
                        Text("Next match").titleFont(40).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 12)
                        Button { router.sheet = .settings } label: { Label("Settings and profiles", systemImage: "person.fill").labelStyle(.iconOnly).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(Color.surface, in: Circle()).contentShape(Circle()) }
                            .buttonStyle(.row)
                            .foregroundStyle(.ink)
                    }
                    .padding(.horizontal, Space.margin)
                    if progress.hasProblem { ProblemLine() }
                    NextMatch(data: data, now: context.date, isRoomy: isRoomy)
                    EndsSoon(data: data, now: context.date)
                    Basis(data: data, now: context.date)
                }
            }
        }
    }
}

/// Whatever is entered now could be lost: that belongs on the first screen, not only into the settings.
private struct ProblemLine: View {
    @Environment(Router.self) private var router

    var body: some View {
        Button { router.sheet = .settings } label: {
            Label("There is a problem with your saved progress. Tap to see it.", systemImage: "exclamationmark.triangle.fill").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
        .buttonStyle(.row)
        .foregroundStyle(.caution)
        .padding(.horizontal, Space.margin)
    }
}

private struct NextMatch: View {
    let data: GameData
    let now: Date
    let isRoomy: Bool
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let career = Career(data: data, profile: progress.active), answer = Planner(career: career, now: now).answer
        VStack(alignment: .leading, spacing: 0) {
            // A question leaves room for it on every iPhone.
            if isRoomy || weapon(answer) == nil && !typeSize.isAccessibilitySize {
                Button { router.home(.weapons) } label: { Board(career: career, current: weapon(answer)) }
                    .buttonStyle(.row)
                    .accessibilityHint("Opens the weapons")
                    .padding(.horizontal, Space.margin)
                    .padding(.top, 10)
                if career.profile.weapons.isEmpty { Text("Each column is a weapon, each lamp a camo.").font(.footnote).foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, 8) }
            }
            switch answer {
            case .play(let suggestion): NextMatchCard(data: data, career: career, suggestion: suggestion, now: now, isRoomy: isRoomy)
            case .ask(let question): QuestionCard(data: data, career: career, question: question)
            }
        }
    }

    private func weapon(_ answer: Planner.Answer) -> String? { if case .play(let suggestion) = answer { return suggestion.weapon.id } else { return nil } }
}

/// Exactly one suggestion, readable without scrolling.
private struct NextMatchCard: View {
    let data: GameData
    let career: Career
    let suggestion: Planner.Suggestion
    let now: Date
    let isRoomy: Bool
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    /// What is counted: the task, or the weapon levels up to the next step.
    private struct Count {
        let what: String
        /// The whole in words, for VoiceOver.
        let spoken: String
        let done: Int
        let total: Int
        let unit: String
        let name: String
        var note: String?
        var kind: String?
        var left: Int { max(0, total - done) }
        var spokenWhole: String { "\(spoken). \(name)" + (total > 1 ? ", \(done) of \(total)" : "") }
    }

    private var weapon: Weapon { suggestion.weapon }
    private var task: (id: String, name: String, challenge: Challenge, count: Int)? { if case .task(let id, let name, let challenge, let count, _) = suggestion.step { return (id, name, challenge, count) } else { return nil } }

    private var counted: Count? {
        if let task {
            return Count(what: task.challenge.what, spoken: task.challenge.rest(after: task.count), done: task.count, total: task.challenge.amount ?? 1, unit: task.challenge.unit(after: task.count), name: task.name, kind: task.challenge.kind)
        }
        guard case .levels(let to, let name) = suggestion.step else { return nil }
        let level = career.state(weapon).level ?? 1, left = to - level
        // The next task after that, so nobody wonders how long the levelling goes on.
        let task = career.ladder(weapon).filter { $0.isSpecial && !$0.isDone && $0.level ?? 0 > level }.min { $0.level! < $1.level! }
        let note = task == nil ? "No task opens before that." : task!.level == to ? nil : "The next task, \(task!.name), opens at \(task!.level!)."
        return Count(what: "Weapon levels until \(task?.level == to ? task!.name : name)", spoken: "\(left) more weapon \(left == 1 ? "level" : "levels") until \(task?.level == to ? task!.name : name)", done: level, total: to, unit: "to go", name: "Weapon level", note: note)
    }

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
        VStack(alignment: .leading, spacing: 0) {
            // Large letters need its room, and the name opens the weapon as well.
            if !typeSize.isAccessibilitySize { Button(action: openWeapon) { WeaponPicture(picture: weapon.picture, maxHeight: isRoomy ? 112 : 96) }.buttonStyle(.row).accessibilityHidden(true) }
            if let counted {
                headline(counted)
                if counted.total > 1 { Lamps(counted.done, of: counted.total).padding(.top, 12) }
                HStack(alignment: .firstTextBaseline) {
                    Text(counted.name)
                    Spacer(minLength: 12)
                    if counted.total > 1 { Text("\(counted.done) of \(counted.total)").monospacedDigit() }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.inkSecondary)
                .padding(.top, 8)
                .accessibilityHidden(true)
                if let note = counted.note { Text(note).font(.subheadline).foregroundStyle(.inkSecondary).padding(.top, 2) }
            }
            VStack(alignment: .leading, spacing: 6) { ForEach(facts, id: \.name) { FactLine(name: $0.name, value: $0.value) } }.padding(.top, 12)
            if let bug = task?.challenge.bug {
                Label("\(bug.text) Known since \(dayName(bug.since)).", systemImage: "ladybug.fill").font(.subheadline).foregroundStyle(.caution).padding(.top, 10)
            }
            buttons.padding(.top, 14)
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 4)
        .animation(.snappy(duration: 0.5), value: counted?.done)
        .sensoryFeedback(.selection, trigger: weapon.id)
    }

    /// The weapon and what is left to do with it, the largest number on the screen.
    private func headline(_ counted: Count) -> some View {
        let line = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
        return line {
            VStack(alignment: .leading, spacing: 4) {
                Button(action: openWeapon) { DisplayName(name: weapon.name, size: isRoomy ? 66 : 54) }.buttonStyle(.row).accessibilityHint("Opens the weapon")
                if let kind = counted.kind {
                    Button { router.open(.kind(kind)) } label: { what(counted) }.buttonStyle(.row).accessibilityLabel(counted.spokenWhole).accessibilityHint("Shows what counts")
                } else {
                    what(counted).accessibilityElement(children: .ignore).accessibilityLabel(counted.spokenWhole)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if counted.total > 1 {
                let pair = typeSize.isAccessibilitySize ? AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 10)) : AnyLayout(VStackLayout(alignment: .trailing, spacing: 2))
                pair {
                    BigNumber(number: counted.left, size: isRoomy ? 104 : 84)
                    Text(counted.unit).font(.subheadline.weight(.semibold)).foregroundStyle(.inkSecondary)
                }
                .fixedSize()
                .accessibilityHidden(true)
            }
        }
    }

    private func what(_ counted: Count) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(counted.what).multilineTextAlignment(.leading)
            if counted.kind != nil { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.track) }
        }
        .font(.headline)
        .foregroundStyle(.ink)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var buttons: some View {
        let enter = Button("Enter result") { router.sheet = .match(PlayedMatch(weapon, career: career, first: task?.id, now: now)) }
        let other = Button("Other gun") { progress.change("\(weapon.name) comes back after your next match") { $0.passed[weapon.id] = Planner.day(now) } }
        let later = Button("Not today") { progress.change("\(weapon.name) comes back tomorrow") { $0.later[weapon.id] = Planner.day(now) } }
        if typeSize.isAccessibilitySize {
            VStack(spacing: 10) { enter.buttonStyle(.primary); other.buttonStyle(.secondary); later.buttonStyle(.secondary) }
        } else {
            HStack(spacing: 8) { enter.buttonStyle(.primary); other.buttonStyle(.narrow); later.buttonStyle(.narrow) }
        }
    }

    private func openWeapon() { router.open(.weapon(weapon.id), in: .weapons) }
}

/// "Equip   Any suppressor", under each other when the text is large.
struct FactLine: View {
    let name: String
    let value: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var column: CGFloat = 88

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
    let data: GameData
    let career: Career
    let question: Planner.Question
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).titleFont(36).foregroundStyle(.ink)
            Text(text).foregroundStyle(.inkSecondary)
            switch question {
            case .level, .weapon:
                // One that was begun but still has no level comes back.
                Button("Enter where you are") { router.sheet = .start(weapon: data.weapons.first { career.profile.weapons[$0.id] != nil && !career.isEntered($0) }?.id) }.buttonStyle(.primary)
            case .goalClass:
                another(.primary)
                Button("Choose another goal") { router.sheet = .goal }.buttonStyle(.secondary)
            case .goal(let id):
                Button("Enter where it is") { router.sheet = .enter(weapon: id) }.buttonStyle(.primary)
                Button("Choose another goal") { router.sheet = .goal }.buttonStyle(.secondary)
            case .locked(let id):
                if let weapon = data.weapon(id) { Button("I have it already") { progress.setAccess(.open, of: weapon, in: data) }.buttonStyle(.primary) }
                another(.secondary)
            case .later:
                Button("Start over") { progress.change("All weapons back") { $0.passed = [:]; $0.later = [:] } }.buttonStyle(.primary)
                another(.secondary)
            case .more, .allDone: another(.primary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.margin)
        .padding(.top, 20)
    }

    private func another(_ style: some ButtonStyle) -> some View { Button("Enter another weapon") { router.sheet = .start(weapon: nil) }.buttonStyle(style) }

    private var title: String {
        switch question {
        case .weapon: return "Which weapon do you play?"
        case .level: return "What level are you?"
        case .goal(let id): return "How far is your \(data.weapon(id)?.name ?? "weapon")?"
        case .locked(let id): return "The \(data.weapon(id)?.name ?? "weapon") is locked"
        case .later: return "No weapon left for now"
        case .more, .goalClass: return "Time for the next weapon"
        case .allDone: return "Nothing is open here"
        }
    }

    private var text: String {
        switch question {
        case .weapon: return "Your level, one weapon and its level are enough. Then you see what to play in the next match."
        case .level: return "It decides which weapons are still locked, and those are never suggested."
        case .goal: return "It is your goal, but it has not been entered yet. Its level is enough to begin."
        case .locked(let id):
            guard let weapon = data.weapon(id), case .locked(let level) = career.access(weapon), level > 0 else { return "You said so yourself. A token or a blueprint can open it early." }
            return "It opens at player level \(level). A token, a blueprint or an event can open it early."
        case .later: return "The ones you entered are passed over or put off for today."
        case .goalClass(let missing): return "\(missing) None that you entered is left for that."
        case .more(let missing): return "Nothing is left to do on the ones you entered. \(missing)"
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
            PageSection("Events") {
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
        let profile = progress.active, dailies = profile.dailiesDay == Planner.gameDay(now) ? profile.dailies : []
        PageSection("How this is picked") {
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
        case .platinum(let id): return "Platinum for \(data.weaponClass(id)?.inSentence ?? "a class")"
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
        }
    }
}
