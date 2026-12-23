import Foundation

/// A match that was just played, with the numbers from before it. It belongs to the open sheet, so even hours later the
/// rows still start where they started, and the whole match can be taken back.
struct PlayedMatch: Hashable, Codable, Sendable {
    struct Entry: Hashable, Codable, Sendable {
        /// A step of the ladder, a mastery camo, "event-…", "operator-…" or "level".
        let id: String
        let before: Int
    }

    let weapon: String
    let entries: [Entry]
    /// Everything entered for one match is one step to take back.
    var mark = UUID().uuidString

    static let limit = 3, level = "level"

    /// The numbers that can have gone up: `first` is what was suggested, then whatever is closest to its end.
    init(_ weapon: Weapon, career: Career, first: String? = nil, now: Date = Date()) {
        var open = career.ladder(weapon).compactMap { rung -> (id: String, before: Int, left: Int)? in
            guard case .open(let count) = rung.state, let amount = rung.challenge?.amount, count < amount else { return nil }
            return (rung.id, count, amount - count)
        }
        func account(_ id: String, _ task: Challenge?) {
            guard let amount = task?.amount else { return }
            let count = career.profile.counts[id] ?? 0
            if count < amount { open.append((id, count, amount - count)) }
        }
        if let stage = career.mastery { account(stage.id, stage.task) }
        for (event, _) in career.openEvents(at: now) { account("event-\(event.id)", event.task) }
        // Operators only once the player has begun to count.
        for person in career.data.operators?.operators ?? [] where career.profile.counts["operator-\(person.id)"] != nil && !career.profile.done.contains("operator-\(person.id)") { account("operator-\(person.id)", person.task) }
        let sorted = open.enumerated().sorted { a, b in
            if (a.element.id == first) != (b.element.id == first) { return a.element.id == first }
            return (a.element.left, a.offset) < (b.element.left, b.offset)
        }.map(\.element)
        // The level goes up in nearly every match, so it keeps its place until it is at its end.
        let levels = career.state(weapon).level.map { $0 < weapon.maxLevel ? [Entry(id: Self.level, before: $0)] : [] } ?? []
        self.weapon = weapon.id
        entries = sorted.prefix(Self.limit - levels.count).map { Entry(id: $0.id, before: $0.before) } + levels
    }
}

/// One row to tap: from the number before the match up to what a match can bring.
struct MatchCounter: Identifiable, Sendable {
    let id: String
    let name: String
    /// "Get 2 kills without reloading, 10 times"
    let task: Challenge?
    let before: Int
    let current: Int
    let total: Int
    let choices: [Int]
    /// A counter of the account, not of the weapon.
    let isShared: Bool

    init?(_ entry: PlayedMatch.Entry, weapon: Weapon, career: Career) {
        id = entry.id
        before = entry.before
        let reach: Int
        if id == PlayedMatch.level {
            (name, task, isShared, total, reach) = ("Weapon level", nil, false, weapon.maxLevel, 20)
            current = career.state(weapon).level ?? 1
        } else {
            let shared = career.data.stages.first { $0.id == entry.id && $0.group == "mastery" }.map { ($0.name, $0.task) }
                ?? career.data.events.first { "event-\($0.id)" == entry.id }.map { ($0.name, $0.task) }
                ?? career.data.operators?.operators.first { "operator-\($0.id)" == entry.id }.map { ("Operator \($0.name)", $0.task) }
            guard let found = shared ?? career.ladder(weapon).first(where: { $0.id == entry.id }).map({ ($0.name, $0.challenge) }), let task = found.1, let amount = task.amount else { return nil }
            // Nobody gets "3 kills without dying" forty times in one match, and "15 in one match" only once.
            (name, self.task, isShared, total, reach) = (found.0, task, shared != nil, amount, task.kind == "in-one-match" ? 1 : (task.each ?? 1) > 1 ? 15 : 40)
            let isDone = shared != nil ? career.isDone(entry.id, task) : career.isDone(entry.id, on: weapon)
            current = isDone ? amount : (shared != nil ? career.profile.counts[entry.id] : career.state(weapon).counts[entry.id]) ?? 0
        }
        choices = Array(before...max(before, min(total, before + reach)))
    }
}

extension ProgressStore {
    func counters(of match: PlayedMatch, in data: GameData) -> [MatchCounter] {
        guard let weapon = data.weapon(match.weapon) else { return [] }
        let career = Career(data: data, profile: active)
        return match.entries.compactMap { MatchCounter($0, weapon: weapon, career: career) }
    }

    /// One tap: saved at once. Tapping another number corrects it.
    func enter(_ value: Int, for counter: MatchCounter, of match: PlayedMatch, in data: GameData) {
        guard let weapon = data.weapon(match.weapon) else { return }
        if counter.id == PlayedMatch.level {
            setLevel(value, of: weapon, mark: .match(match.mark))
        } else if let task = counter.task {
            if counter.isShared { setCount(value, of: counter.id, total: task.amount, name: counter.name, mark: .match(match.mark)) } else { setCount(value, of: counter.id, task: task, on: weapon, name: counter.name, mark: .match(match.mark)) }
        }
        // A match was played, so "Other gun" starts over.
        if !active.passed.isEmpty { note { $0.passed = [:] } }
    }

    /// Every number of the match as it was before, also after a restart, when there are no steps to take back any more.
    func takeBack(_ match: PlayedMatch, in data: GameData) {
        if history.last?.isPart(of: .match(match.mark)) == true { undo() }
        // What was entered before the app was closed in between is not in the history any more.
        for counter in counters(of: match, in: data) where counter.current != counter.before { enter(counter.before, for: counter, of: match, in: data) }
    }
}
