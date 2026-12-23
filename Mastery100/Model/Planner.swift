import Foundation

/// Finds what to play next. No interface, no clock of its own: the same input always gives the same answer.
///
/// 1. What is locked is never suggested. If a fact is missing, the answer is a question.
/// 2. An event comes first only with a countable task of its own, less than 72 hours left and an end that is known.
/// 3. Then the goal of the player decides, without one the weapon that is closest to Gold.
/// 4. Within that the least work wins, counted in kills. Within 10 kills it is the task with the most that counts along.
/// 5. Tasks that the game is known to count wrongly come last.
struct Planner: Sendable {
    let career: Career
    let now: Date
    /// What is on right now. Looked up once: that takes longer than everything else here.
    private let running: [(event: Event, time: EventTime)]

    init(career: Career, now: Date) {
        self.career = career
        self.now = now
        running = career.openEvents(at: now)
    }

    struct Suggestion: Sendable {
        let weapon: Weapon
        let step: Step
        var reason: Reason
        /// What moves along in the same match, at most three.
        let also: [Along]
        /// How many there are in all; decides between tasks of about the same length.
        let alongCount: Int
    }

    enum Step: Sendable, Equatable {
        /// `id` is that of a step of the ladder, of a mastery camo or of an event.
        case task(id: String, name: String, challenge: Challenge, count: Int, left: Int)
        /// Nothing countable is open: levels are needed.
        case levels(to: Int, name: String)

        var kind: String? { if case .task(_, _, let challenge, _, _) = self { return challenge.kind } else { return nil } }
        var killsLeft: Int? { if case .task(_, _, let challenge, let count, _) = self { return challenge.killsLeft(after: count) } else { return nil } }
        var hasBug: Bool { if case .task(_, _, let challenge, _, _) = self { return challenge.bug != nil } else { return false } }
    }

    enum Reason: Sendable, Equatable {
        case event(name: String, hours: Int)
        case closestToGold
        /// The same after "Other gun" or "Not today".
        case closestOfOthers
        case goal(String)
        /// In words, when it is only the way to the goal: "8 gold assault rifles open Platinum".
        case because(String)
        case dailies
        case mostAtOnce
        case leastWork
    }

    struct Along: Sendable, Hashable {
        enum Sort: Int, Sendable, Hashable { case daily, step, person, event, level }
        let sort: Sort
        let text: String
    }

    enum Answer: Sendable {
        case play(Suggestion)
        case ask(Question)
    }

    enum Question: Sendable, Equatable {
        case level
        case weapon
        /// The goal is about this one, and it has not been entered yet.
        case goal(weapon: String)
        /// The goal is Platinum for a class, and none of its entered weapons is left to turn gold. Says how many are missing.
        case goalClass(String)
        /// This one is still locked, and so is every other that was entered.
        case locked(weapon: String)
        /// Every weapon that is left was passed over or put off for today.
        case later
        /// Nothing is open on the entered weapons, but more of them would open something.
        case more(String)
        case allDone
    }

    // MARK: - The answer

    var answer: Answer {
        let entered = career.data.weapons.filter(career.isEntered)
        guard !entered.isEmpty else { return .ask(.weapon) }
        // Whether a weapon is locked depends on the level: ask instead of guessing.
        if entered.contains(where: { career.access($0) == .unknown }) { return .ask(.level) }
        let open = entered.filter { career.access($0) == .open }, usable = open.filter { !isAway($0) }
        if !usable.isEmpty, let event = urgentEvent(usable) { return .play(event) }
        if let question { return .ask(question) }
        guard !open.isEmpty else { return .ask(.locked(weapon: entered.min { $0.unlockLevel ?? 99 < $1.unlockLevel ?? 99 }!.id)) }
        return candidates(usable).map(Answer.play) ?? .ask(usable.count < open.count ? .later : missing(open))
    }

    var today: String { Self.day(now) }

    /// "Other gun" and "Not today".
    private func isAway(_ weapon: Weapon) -> Bool { career.profile.passed[weapon.id] == today || career.profile.later[weapon.id] == today }

    static func day(_ date: Date, zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The day of the daily challenges. The one source there is says that they change at midnight in Los Angeles.
    static func gameDay(_ date: Date) -> String { day(date, zone: Moment.zone) }

    // MARK: - What is missing

    /// The goal needs something that was not entered yet: it is asked for instead of quietly suggesting something else.
    private var question: Question? {
        switch career.profile.goal {
        case .gold(let id):
            guard let weapon = career.data.weapon(id), !career.isEntered(weapon) else { return nil }
            switch career.access(weapon) {
            case .locked: return nil
            case .unknown where weapon.unlockLevel != nil: return .level
            default: return .goal(weapon: id)
            }
        case .platinum(let id):
            guard let group = career.data.weaponClass(id), career.goldCount(in: group) < group.goldNeeded, unfinished(in: group).isEmpty else { return nil }
            return .goalClass(goldMissing(group))
        default: return nil
        }
    }

    /// Entered weapons of a class that are not gold yet, open or not.
    private func unfinished(in group: WeaponClass) -> [Weapon] { career.data.weapons(in: group).filter { career.isEntered($0) && !career.isDone(Career.gold, on: $0) } }

    /// "The Axion opens at level 52. Until then the closest to Gold", if the goal waits for a weapon that is locked.
    private func waiting(for weapon: Weapon) -> Reason? {
        guard case .locked(let level) = career.access(weapon) else { return nil }
        return .because("The \(weapon.name) \(level > 0 ? "opens at level \(level)" : "is locked"). Until then the closest to Gold")
    }

    private func goldMissing(_ group: WeaponClass) -> String {
        let left = group.goldNeeded - career.goldCount(in: group)
        return "Platinum for \(group.inSentence) opens with \(left) more gold \(left == 1 ? "one" : "ones")."
    }

    /// Nothing is open on these weapons. Says what would open with more of them.
    private func missing(_ weapons: [Weapon]) -> Question {
        // The class that needs the fewest gold weapons until Platinum opens.
        let groups = career.data.classes.filter { group in
            career.goldCount(in: group) < group.goldNeeded && weapons.contains { career.data.weaponClass(of: $0).id == group.id && career.isDone(Career.gold, on: $0) && !career.isDone(Career.platinum, on: $0) }
        }
        if let group = groups.min(by: { $0.goldNeeded - career.goldCount(in: $0) < $1.goldNeeded - career.goldCount(in: $1) }) { return .more(goldMissing(group)) }
        let platinum = GameData.needed - career.platinumCount, harmonic = GameData.needed - career.harmonicCount
        if platinum > 0, weapons.contains(where: { career.isDone(Career.platinum, on: $0) }) { return .more("Harmonic Break opens with \(platinum) more Platinum \(platinum == 1 ? "weapon" : "weapons").") }
        if !career.hasDivergence, weapons.contains(where: { career.isDone(Career.harmonic, on: $0) }) { return .more("Divergence comes with \(harmonic) more \(harmonic == 1 ? "weapon" : "weapons") up to Harmonic Break.") }
        return .allDone
    }

    // MARK: - Events

    private func urgentEvent(_ usable: [Weapon]) -> Suggestion? {
        let urgent = running.compactMap { event, time -> (Event, Date, Challenge, Int)? in
            guard let task = event.task, task.amount != nil, case .endsAt(let end) = time, end.timeIntervalSince(now) <= 72 * 3600 else { return nil }
            return (event, end, task, career.profile.counts["event-\(event.id)"] ?? 0)
        }
        guard let (event, end, task, count) = urgent.min(by: { $0.1 < $1.1 }) else { return nil }
        let step = Step.task(id: "event-\(event.id)", name: event.name, challenge: task, count: count, left: task.amount! - count)
        return usable.map { suggestion($0, step, .event(name: event.name, hours: Int(end.timeIntervalSince(now) / 3600))) }.max { ($0.alongCount, career.shareToGold($0.weapon)) < ($1.alongCount, career.shareToGold($1.weapon)) }
    }

    // MARK: - The goal

    private func candidates(_ usable: [Weapon]) -> Suggestion? {
        let notGold = usable.filter { !career.isDone(Career.gold, on: $0) }, nearest = career.data.weapons.contains(where: isAway) ? Reason.closestOfOthers : .closestToGold
        /// The next step of the one weapon that is closest to Gold.
        func closest(_ weapons: [Weapon], _ reason: Reason) -> Suggestion? {
            // Weapons later in the list lose a tie, so the order stays the same from match to match.
            weapons.enumerated().max { (career.shareToGold($0.element), -$0.offset) < (career.shareToGold($1.element), -$1.offset) }
                .flatMap { pick([$0.element], until: Career.gold, reason) }
        }
        let chosen: Suggestion?
        switch career.profile.goal {
        case .closest:
            chosen = closest(notGold, nearest)
        case .gold(let id):
            if let reason = career.data.weapon(id).flatMap(waiting) {
                chosen = closest(notGold, reason)
            } else {
                chosen = pick(notGold.filter { $0.id == id }, until: Career.gold, .goal("Gold"))
            }
        case .platinum(let id):
            guard let group = career.data.weaponClass(id) else { chosen = nil; break }
            let members = usable.filter { career.data.weaponClass(of: $0).id == id }
            if career.goldCount(in: group) < group.goldNeeded {
                chosen = closest(members.filter { !career.isDone(Career.gold, on: $0) }, .because(group.goldNeeded == 1 ? "One gold \(group.one) opens Platinum" : "\(group.goldNeeded) gold \(group.inSentence) open Platinum"))
                    ?? unfinished(in: group).min { $0.unlockLevel ?? 99 < $1.unlockLevel ?? 99 }.flatMap(waiting).flatMap { closest(notGold, $0) }
            } else {
                chosen = pick(members.filter { !career.isDone(Career.platinum, on: $0) }, until: Career.platinum, .goal("Platinum"))
            }
        case .divergence:
            // Once it is there the others are no longer needed for it.
            chosen = career.hasDivergence ? nil : pick(usable.filter { !career.isDone(Career.harmonic, on: $0) }, until: Career.harmonic, .goal("Divergence"))
        case .mastery:
            chosen = career.hasDivergence ? mastery(usable) : pick(usable.filter { !career.isDone(Career.harmonic, on: $0) }, until: Career.harmonic, .because("Divergence opens the mastery camos"))
        case .level:
            // Nobody has published how much XP a kill gives. Dailies are a fixed amount, so they come first.
            let all = sound(usable.flatMap { weapon in steps(weapon, until: Career.harmonic).map { suggestion(weapon, $0, .mostAtOnce) } })
            let daily = all.filter { $0.also.contains { $0.sort == .daily } }
            // First what every kill moves, then what it moves only if it is that kind of kill as well.
            let sure = daily.filter { one in dailies.contains(.group(career.data.weaponClass(of: one.weapon).id)) || one.step.kind.map { dailies.contains(.kind($0)) } ?? false }
            if var one = best(sure.isEmpty ? daily : sure) {
                one.reason = .dailies
                chosen = one
            } else {
                chosen = all.max { ($0.alongCount, -($0.step.killsLeft ?? .max)) < ($1.alongCount, -($1.step.killsLeft ?? .max)) }
            }
        }
        // The goal is reached, or its weapon is put off for today: go on with whatever is least work.
        return chosen ?? closest(notGold, nearest) ?? pick(usable, until: Career.harmonic, .leastWork) ?? mastery(usable)
    }

    private func mastery(_ usable: [Weapon]) -> Suggestion? {
        guard let stage = career.mastery, let task = stage.task, let amount = task.amount else { return nil }
        let count = career.profile.counts[stage.id] ?? 0, step = Step.task(id: stage.id, name: stage.name, challenge: task, count: count, left: amount - count)
        return best(usable.map { suggestion($0, step, .goal(stage.name)) })
    }

    private func pick(_ weapons: [Weapon], until last: String, _ reason: Reason) -> Suggestion? {
        let countable = weapons.flatMap { weapon in steps(weapon, until: last).map { suggestion(weapon, $0, reason) } }
        if let task = best(countable) { return task }
        // Collecting levels is a suggestion only if there is nothing to count: the weapon with the fewest missing goes first.
        let levels = weapons.compactMap { weapon in nextLevel(weapon).map { suggestion(weapon, $0, reason) } }
        return levels.enumerated().min { (missing($0.element), $0.offset) < (missing($1.element), $1.offset) }?.element
    }

    /// Least work first; within 10 kills of it the one with the most that counts along.
    private func best(_ all: [Suggestion]) -> Suggestion? {
        let list = sound(all)
        guard let least = list.compactMap(\.step.killsLeft).min() else { return nil }
        let close = list.filter { ($0.step.killsLeft ?? .max) <= least + 10 }
        return close.enumerated().max { ($0.element.alongCount, -($0.element.step.killsLeft ?? 0), -$0.offset) < ($1.element.alongCount, -($1.element.step.killsLeft ?? 0), -$1.offset) }?.element
    }

    /// Without the tasks that the game counts wrongly, as long as there are others.
    private func sound(_ all: [Suggestion]) -> [Suggestion] {
        let sound = all.filter { !$0.step.hasBug }
        return sound.isEmpty ? all : sound
    }

    /// Open, countable and confirmed tasks of a weapon up to a step of its ladder.
    func steps(_ weapon: Weapon, until last: String) -> [Step] {
        let ladder = career.ladder(weapon), end = ladder.firstIndex { $0.id == last } ?? ladder.count - 1
        return ladder[...end].compactMap { rung in
            guard case .open(let count) = rung.state, let task = rung.challenge, let amount = task.amount else { return nil }
            return .task(id: rung.id, name: rung.name, challenge: task, count: count, left: amount - count)
        }
    }

    private func nextLevel(_ weapon: Weapon) -> Step? {
        let level = career.state(weapon).level ?? 0
        return career.ladder(weapon).filter { !$0.isDone && ($0.level ?? 0) > level }.min { $0.level! < $1.level! }.map { .levels(to: $0.level!, name: $0.name) }
    }

    private func missing(_ suggestion: Suggestion) -> Int {
        if case .levels(let to, _) = suggestion.step { return to - (career.state(suggestion.weapon).level ?? 0) }
        return .max
    }

    // MARK: - What counts along

    private func suggestion(_ weapon: Weapon, _ step: Step, _ reason: Reason) -> Suggestion {
        let all = along(weapon, step)
        return Suggestion(weapon: weapon, step: step, reason: reason, also: Array(all.prefix(3)), alongCount: all.count)
    }

    private var dailies: [Daily] { career.profile.dailiesDay == Self.gameDay(now) ? career.profile.dailies : [] }

    private func along(_ weapon: Weapon, _ step: Step) -> [Along] {
        var list: [Along] = []
        let kind = step.kind, group = career.data.weaponClass(of: weapon)
        for daily in dailies {
            switch daily {
            case .kind(let id) where fits(id, with: kind) && career.canDo(id, with: weapon): list.append(Along(sort: .daily, text: "Daily: \(career.data.kind(id)?.name ?? id)"))
            case .group(let id) where id == group.id: list.append(Along(sort: .daily, text: "Daily: \(group.name)"))
            case .kills: list.append(Along(sort: .daily, text: "Daily: kills"))
            case .wins: list.append(Along(sort: .daily, text: "Daily: a win"))
            default: break
            }
        }
        if case .task(let id, _, _, _, _) = step {
            // The task and not the name of the camo: only a kill that is both counts for both.
            for case .task(let other, _, let task, let count, _) in steps(weapon, until: Career.gold) where other != id && other != Career.gold && fits(task.kind, with: kind) {
                list.append(Along(sort: .step, text: task.rest(after: count)))
            }
        }
        for person in career.data.operators?.operators ?? [] {
            // Only those that the player has begun to count: how far the others are, nobody knows.
            guard let task = person.task, let amount = task.amount, task.kind != nil, task.kind == kind, let count = career.profile.counts["operator-\(person.id)"], !career.isDone("operator-\(person.id)", task) else { continue }
            list.append(Along(sort: .person, text: "Operator \(person.name): \(amount - count) left"))
        }
        for (event, _) in running where (event.counts == "xp" || event.counts == "kills") && event.every == nil { list.append(Along(sort: .event, text: event.name)) }
        if case .task = step, case .levels(let to, let name)? = nextLevel(weapon) { list.append(Along(sort: .level, text: "Weapon level: \(name) at \(to)")) }
        return list
    }

    /// Two tasks move together if one kill can be both: suppressed and mounted, but not jumping and prone.
    private func fits(_ a: String?, with b: String?) -> Bool {
        guard let a, let b, a != b else { return a != nil && a == b }
        // Kills of the rifle itself do not count for the grenade launcher under it, and a UAV is no kill.
        guard Self.alone.isDisjoint(with: [a, b]) else { return false }
        let stances: Set = ["prone", "crouched", "jumping", "sliding", "moving", "stationary", "mounted", "ledge"], ranges: Set = ["longshot", "point-blank"], aims: Set = ["hipfire", "ads", "focused", "quickscope", "akimbo"]
        return ![stances, ranges, aims].contains { $0.contains(a) && $0.contains(b) } && !Self.apart.contains([a, b])
    }

    private static let alone: Set = ["grenade-launcher", "destroy"]
    /// Hardly anybody does these in one go.
    private static let apart: Set<Set<String>> = [["longshot", "hipfire"], ["longshot", "akimbo"], ["heavy-finisher", "longshot"]]
}
