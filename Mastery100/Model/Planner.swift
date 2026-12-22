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
    /// "Other gun": weapons that were passed over just now.
    var passed: Set<String> = []

    struct Suggestion: Sendable {
        let weapon: Weapon
        let step: Step
        let reason: Reason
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
        case goal(String)
        /// It opens something else: "8 gold assault rifles open Platinum".
        case opens(String)
        case dailies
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
        /// Every entered weapon is locked, put off or passed over.
        case otherWeapon
        case allDone
    }

    // MARK: - The answer

    var answer: Answer {
        let entered = career.data.weapons.filter(career.isEntered)
        guard !entered.isEmpty else { return .ask(.weapon) }
        // Whether a weapon is locked depends on the level: ask instead of guessing.
        if entered.contains(where: { career.access($0) == .unknown }) { return .ask(.level) }
        let usable = entered.filter { career.access($0) == .open && !passed.contains($0.id) && career.profile.later[$0.id] != today }
        guard !usable.isEmpty else { return .ask(.otherWeapon) }
        if let event = urgentEvent(usable) { return .play(event) }
        return candidates(usable).map(Answer.play) ?? .ask(.allDone)
    }

    var today: String { Self.day(now) }

    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: - Events

    private func urgentEvent(_ usable: [Weapon]) -> Suggestion? {
        let urgent = career.data.events.compactMap { event -> (Event, Date, Challenge, Int)? in
            guard let task = event.task, let amount = task.amount, let end = event.end.exact, end > now, end.timeIntervalSince(now) <= 72 * 3600,
                  event.start?.latest.map({ $0 <= now }) ?? true, !career.profile.done.contains("event-\(event.id)") else { return nil }
            let count = career.profile.counts["event-\(event.id)"] ?? 0
            return count < amount ? (event, end, task, count) : nil
        }
        guard let (event, end, task, count) = urgent.min(by: { $0.1 < $1.1 }) else { return nil }
        let step = Step.task(id: "event-\(event.id)", name: event.name, challenge: task, count: count, left: task.amount! - count)
        return usable.map { suggestion($0, step, .event(name: event.name, hours: Int(end.timeIntervalSince(now) / 3600))) }.max { ($0.alongCount, career.shareToGold($0.weapon)) < ($1.alongCount, career.shareToGold($1.weapon)) }
    }

    // MARK: - The goal

    private func candidates(_ usable: [Weapon]) -> Suggestion? {
        let notGold = usable.filter { !career.isDone(Career.gold, on: $0) }
        /// The next step of the one weapon that is closest to Gold.
        func closest(_ weapons: [Weapon], _ reason: Reason) -> Suggestion? {
            // Weapons later in the list lose a tie, so the order stays the same from match to match.
            weapons.enumerated().max { (career.shareToGold($0.element), -$0.offset) < (career.shareToGold($1.element), -$1.offset) }
                .flatMap { pick([$0.element], until: Career.gold, reason) }
        }
        let chosen: Suggestion?
        switch career.profile.goal {
        case .closest:
            chosen = closest(notGold, .closestToGold)
        case .gold(let id):
            chosen = pick(notGold.filter { $0.id == id }, until: Career.gold, .goal("Gold"))
        case .platinum(let id):
            guard let group = career.data.weaponClass(id) else { chosen = nil; break }
            let members = usable.filter { career.data.weaponClass(of: $0).id == id }
            if career.goldCount(in: group) < group.goldNeeded {
                chosen = closest(members.filter { !career.isDone(Career.gold, on: $0) }, .opens("\(group.goldNeeded) gold \(group.name.prefix(1).lowercased() + group.name.dropFirst()) open Platinum"))
            } else {
                chosen = pick(members.filter { !career.isDone(Career.platinum, on: $0) }, until: Career.platinum, .goal("Platinum"))
            }
        case .divergence:
            chosen = pick(usable.filter { !career.isDone(Career.harmonic, on: $0) }, until: Career.harmonic, .goal("Divergence"))
        case .mastery:
            if let stage = career.mastery, let task = stage.task, let amount = task.amount {
                let count = min(career.profile.counts[stage.id] ?? 0, amount), step = Step.task(id: stage.id, name: stage.name, challenge: task, count: count, left: amount - count)
                chosen = best(usable.map { suggestion($0, step, .goal(stage.name)) })
            } else {
                chosen = pick(usable.filter { !career.isDone(Career.harmonic, on: $0) }, until: Career.harmonic, .opens("Divergence opens the mastery camos"))
            }
        case .level:
            // Nobody has published how much XP a kill gives. Dailies are a fixed amount, so they come first.
            let all = usable.flatMap { weapon in steps(weapon, until: Career.harmonic).map { suggestion(weapon, $0, .leastWork) } }
            let daily = all.filter { $0.also.contains { $0.sort == .daily } }
            chosen = best(daily).map { Suggestion(weapon: $0.weapon, step: $0.step, reason: .dailies, also: $0.also, alongCount: $0.alongCount) }
                ?? all.max { ($0.alongCount, -($0.step.killsLeft ?? .max)) < ($1.alongCount, -($1.step.killsLeft ?? .max)) }
        }
        // The goal is reached, or its weapon is put off for today: go on with whatever is least work.
        return chosen ?? closest(notGold, .closestToGold) ?? pick(usable, until: Career.harmonic, .leastWork)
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
        let sound = all.filter { !$0.step.hasBug }, list = sound.isEmpty ? all : sound
        guard let least = list.compactMap(\.step.killsLeft).min() else { return nil }
        let close = list.filter { ($0.step.killsLeft ?? .max) <= least + 10 }
        return close.enumerated().max { ($0.element.alongCount, -($0.element.step.killsLeft ?? 0), -$0.offset) < ($1.element.alongCount, -($1.element.step.killsLeft ?? 0), -$1.offset) }?.element
    }

    /// Open, countable and confirmed tasks of a weapon up to a step of its ladder.
    func steps(_ weapon: Weapon, until last: String) -> [Step] {
        let ladder = career.ladder(weapon), end = ladder.firstIndex { $0.id == last } ?? ladder.count - 1
        return ladder[...end].compactMap { rung in
            guard case .open(let count) = rung.state, let task = rung.challenge, let amount = task.amount else { return nil }
            return .task(id: rung.id, name: rung.name, challenge: task, count: min(count, amount), left: max(0, amount - count))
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

    private func along(_ weapon: Weapon, _ step: Step) -> [Along] {
        var list: [Along] = []
        let kind = step.kind, group = career.data.weaponClass(of: weapon)
        for daily in career.profile.dailiesDay == today ? career.profile.dailies : [] {
            switch daily {
            case .kind(let id) where id == kind: list.append(Along(sort: .daily, text: "Daily: \(career.data.kind(id)?.name ?? id)"))
            case .group(let id) where id == group.id: list.append(Along(sort: .daily, text: "Daily: \(group.name)"))
            case .kills: list.append(Along(sort: .daily, text: "Daily: kills"))
            case .wins: list.append(Along(sort: .daily, text: "Daily: a win"))
            default: break
            }
        }
        if case .task(let id, _, _, _, _) = step {
            for case .task(let other, let name, let task, _, let left) in steps(weapon, until: Career.gold) where other != id && other != Career.gold && fits(task.kind, with: kind) {
                list.append(Along(sort: .step, text: "\(name): \(left) left"))
            }
        }
        for person in career.data.operators?.operators ?? [] {
            guard let task = person.task, let amount = task.amount, task.kind != nil, task.kind == kind, !career.profile.done.contains("operator-\(person.id)") else { continue }
            list.append(Along(sort: .person, text: "Operator \(person.name): \(max(0, amount - (career.profile.counts["operator-\(person.id)"] ?? 0))) left"))
        }
        for event in career.data.events where event.counts == "xp" || event.counts == "kills" {
            guard event.start?.latest.map({ $0 <= now }) ?? true, event.end.latest.map({ $0 > now }) ?? true, event.repeats == nil else { continue }
            list.append(Along(sort: .event, text: event.name))
        }
        if case .task = step, case .levels(let to, let name)? = nextLevel(weapon) { list.append(Along(sort: .level, text: "Weapon level: \(name) at \(to)")) }
        return list
    }

    /// Two tasks move together if one kill can be both: suppressed and mounted, but not jumping and prone.
    private func fits(_ a: String?, with b: String?) -> Bool {
        guard let a, let b, a != b else { return a != nil && a == b }
        let stances: Set = ["prone", "crouched", "jumping", "sliding", "moving", "stationary", "mounted", "ledge"], ranges: Set = ["longshot", "point-blank"], aims: Set = ["hipfire", "ads", "focused", "quickscope", "akimbo"]
        return ![stances, ranges, aims].contains { $0.contains(a) && $0.contains(b) } && !Self.apart.contains([a, b])
    }

    /// Hardly anybody does these in one go.
    private static let apart: Set<Set<String>> = [["longshot", "hipfire"], ["longshot", "akimbo"], ["direct-hit", "destroy"], ["heavy-finisher", "longshot"]]
}
