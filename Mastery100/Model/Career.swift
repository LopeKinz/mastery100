import Foundation

/// One step of a weapon's ladder, from Military 1 to Harmonic Break.
struct Rung: Identifiable, Sendable {
    enum State: Equatable, Sendable {
        case done
        /// The task can be worked on: `count` of its amount are there.
        case open(count: Int)
        case locked(Gate)
    }

    /// What has to happen before a step opens.
    enum Gate: Equatable, Sendable {
        case level(Int)
        /// All Military and Special camos of the weapon.
        case steps(done: Int, of: Int)
        /// Gold weapons of the class, or Platinum weapons in all.
        case gold(have: Int, need: Int)
        case platinum(have: Int, need: Int)
        /// Nobody has confirmed the task or its level.
        case unconfirmed
    }

    /// "military-3", the id of a special camo, "gold", "platinum" or "harmonic-break".
    let id: String
    let name: String
    let tint: String?
    let picture: Picture?
    /// nil for the Military camos, which come with the weapon level.
    let challenge: Challenge?
    /// Weapon level at which it comes or opens.
    let level: Int?
    let isSpecial: Bool
    let state: State

    var isDone: Bool { state == .done }
    /// How far this step is, 0 to 1.
    func share(level current: Int) -> Double {
        switch state {
        case .done: return 1
        case .open(let count): return challenge?.amount.map { min(1, Double(count) / Double(max(1, $0))) } ?? 0
        case .locked: return challenge == nil ? level.map { min(1, Double(current) / Double(max(1, $0))) } ?? 0 : 0
        }
    }
}

/// The rules of the game applied to what a player has entered. Pure and cheap: made anew whenever it is needed.
struct Career: Sendable {
    let data: GameData
    let profile: Profile

    static let gold = "gold", platinum = "platinum", harmonic = "harmonic-break", divergence = "divergence"

    func state(_ weapon: Weapon) -> WeaponState { profile.weapons[weapon.id] ?? WeaponState() }
    func isEntered(_ weapon: Weapon) -> Bool { state(weapon).level != nil }

    // MARK: - Locked or not

    enum Access: Equatable { case open, locked(level: Int), unknown }

    /// Only a Classic prestige locks weapons again; until the first prestige the player level decides. What the player says by hand wins.
    func access(_ weapon: Weapon) -> Access {
        switch state(weapon).access {
        case .open?: return .open
        case .locked?: return .locked(level: weapon.unlockLevel ?? 0)
        case nil: break
        }
        // From a battle pass or an event: whoever has entered its level owns it, and no prestige takes it away.
        guard let needed = weapon.unlockLevel else { return isEntered(weapon) ? .open : .unknown }
        if profile.prestige > 0 && !profile.classic { return .open }
        guard let level = profile.level else { return .unknown }
        return level >= needed ? .open : .locked(level: needed)
    }

    // MARK: - The ladder of a weapon

    func isDone(_ id: String, on weapon: Weapon) -> Bool {
        let state = state(weapon)
        // Gold needs everything below it, so whoever has it has that as well.
        if state.done.contains(id) || !state.done.isDisjoint(with: Self.above(id)) { return true }
        // They come with the weapon level. Where nobody knows which, all of them are there at the highest one.
        if let n = Self.militaryIndex(id) { return state.best >= (weapon.military.indices.contains(n) ? weapon.military[n] : weapon.maxLevel) }
        return false
    }

    private static func above(_ id: String) -> Set<String> {
        switch id {
        case harmonic: return []
        case platinum: return [harmonic]
        case gold: return [platinum, harmonic]
        default: return [gold, platinum, harmonic]
        }
    }

    private static func militaryIndex(_ id: String) -> Int? {
        guard id.hasPrefix("military-"), let n = Int(id.dropFirst(9)) else { return nil }
        return n - 1
    }

    /// The task behind a step; Platinum and Harmonic Break depend on the class.
    func challenge(_ id: String, on weapon: Weapon) -> Challenge? {
        switch id {
        case Self.platinum: return data.weaponClass(of: weapon).platinum
        case Self.harmonic: return data.weaponClass(of: weapon).harmonic
        case Self.gold: return data.stage(Self.gold)?.task
        default: return weapon.special.first { $0.id == id }?.task
        }
    }

    /// The first eleven steps, which Gold waits for.
    private func basics(_ weapon: Weapon) -> [String] { (1...8).map { "military-\($0)" } + weapon.special.map(\.id) }

    /// All 14 steps in their order.
    func ladder(_ weapon: Weapon) -> [Rung] {
        let state = state(weapon), current = state.level ?? 0, group = data.weaponClass(of: weapon)
        func rung(_ id: String, name: String, tint: String?, picture: Picture?, level: Int? = nil, isSpecial: Bool = false, gate: Rung.Gate?) -> Rung {
            let task = challenge(id, on: weapon)
            let now: Rung.State = isDone(id, on: weapon) ? .done : gate.map { .locked($0) } ?? (task?.amount == nil ? .locked(.unconfirmed) : .open(count: state.counts[id] ?? 0))
            return Rung(id: id, name: name, tint: tint, picture: picture, challenge: task, level: level, isSpecial: isSpecial, state: now)
        }
        var steps: [Rung] = []
        for stage in data.stages where stage.group == "military" {
            let n = Self.militaryIndex(stage.id) ?? 0, level = weapon.military.indices.contains(n) ? weapon.military[n] : nil
            steps.append(rung(stage.id, name: stage.name, tint: stage.tint, picture: stage.picture, level: level, gate: level.map { .level($0) } ?? .unconfirmed))
        }
        for camo in weapon.special {
            // Where sources disagree about the kind of task, nobody is sent to do the wrong one.
            let gate: Rung.Gate? = camo.level == nil || camo.standing == .conflict ? .unconfirmed : current < camo.level! ? .level(camo.level!) : nil
            steps.append(rung(camo.id, name: camo.name, tint: camo.tint, picture: camo.picture, level: camo.level, isSpecial: true, gate: gate))
        }
        let ready = basics(weapon).filter { isDone($0, on: weapon) }.count, all = basics(weapon).count
        let gates: [(String, Rung.Gate?)] = [
            (Self.gold, ready < all ? .steps(done: ready, of: all) : nil),
            (Self.platinum, !isDone(Self.gold, on: weapon) ? .steps(done: ready, of: all + 1) : goldCount(in: group) < group.goldNeeded ? .gold(have: goldCount(in: group), need: group.goldNeeded) : nil),
            (Self.harmonic, platinumCount < GameData.needed ? .platinum(have: platinumCount, need: GameData.needed) : !isDone(Self.platinum, on: weapon) ? .steps(done: ready, of: all + 2) : nil)
        ]
        for (id, gate) in gates {
            guard let stage = data.stage(id) else { continue }
            steps.append(rung(id, name: stage.name, tint: stage.tint, picture: stage.picture, gate: gate))
        }
        return steps
    }

    func stepsDone(_ weapon: Weapon) -> Int { data.stages.filter { $0.group == "military" || $0.group == "completionist" }.filter { isDone($0.id, on: weapon) }.count + weapon.special.filter { isDone($0.id, on: weapon) }.count }

    /// How close a weapon is to Gold, 0 to 1: the share of the eleven steps before it.
    func shareToGold(_ weapon: Weapon) -> Double {
        let level = max(state(weapon).level ?? 0, state(weapon).best), steps = ladder(weapon).prefix(basics(weapon).count)
        return steps.isEmpty ? 0 : steps.reduce(0) { $0 + $1.share(level: level) } / Double(steps.count)
    }

    // MARK: - Counting over weapons

    /// Counted from the ladders. Whether the weapons of later seasons count is open, so the player can correct the number.
    func goldCount(in group: WeaponClass) -> Int { corrected("gold-\(group.id)", data.weapons(in: group).filter { isDone(Self.gold, on: $0) }.count) }
    var platinumCount: Int { corrected("platinum-all", data.weapons.filter { isDone(Self.platinum, on: $0) }.count) }
    var harmonicCount: Int { corrected("harmonic-all", data.weapons.filter { isDone(Self.harmonic, on: $0) }.count) }
    var hasDivergence: Bool { profile.done.contains(Self.divergence) || harmonicCount >= GameData.needed }

    private func corrected(_ key: String, _ counted: Int) -> Int { max(counted, profile.counts[key] ?? 0) }

    /// The mastery camo that is being worked on: strictly one after the other, once for the whole account.
    var mastery: Stage? {
        guard hasDivergence else { return nil }
        return data.stages.first { $0.group == "mastery" && !profile.done.contains($0.id) }
    }

    // MARK: - 100 percent

    /// One part of the 100 percent, with what it counts.
    struct Part: Identifiable, Equatable {
        let id: String
        let name: String
        let done: Int
        let total: Int
        /// Share of the 100 percent.
        let weight: Int
        var share: Double { total == 0 ? 0 : min(1, Double(done) / Double(total)) }
    }

    /// The 33 weapons that are furthest along count, so a new season never lowers the number.
    private func best(_ value: (Weapon) -> Int) -> [Weapon] { Array(data.weapons.sorted { value($0) > value($1) }.prefix(GameData.needed)) }

    var parts: [Part] {
        let ladders = best(stepsDone).reduce(0) { $0 + stepsDone($1) }
        let finals = (hasDivergence ? 1 : 0) + data.stages.filter { $0.group == "mastery" && profile.done.contains($0.id) }.count
        let leveled = best { 1_000 * min(state($0).best, $0.maxLevel) / max(1, $0.maxLevel) }
        let levelsDone = leveled.reduce(0) { $0 + min(state($1).best, $1.maxLevel) }, levelsTotal = leveled.reduce(0) { $0 + $1.maxLevel }
        var list = [
            Part(id: "camos", name: "Camos", done: ladders + finals, total: GameData.needed * 14 + 1 + data.stages.filter { $0.group == "mastery" }.count, weight: 50),
            Part(id: "weapon-levels", name: "Weapon levels", done: levelsDone, total: levelsTotal, weight: 15)
        ]
        if let levels = data.levels {
            let toMaster = levels.levels * (levels.prestiges + 1), total = toMaster + levels.masterMax - levels.levels, level = profile.level ?? 0
            let reached = level > levels.levels ? toMaster + level - levels.levels : min(profile.prestige, levels.prestiges) * levels.levels + level
            list.append(Part(id: "level", name: "Level and prestige", done: min(reached, total), total: total, weight: 15))
        }
        if !data.cardSets.isEmpty {
            let done = data.cardSets.map { min($0.count, profile.counts["cards-\($0.id)"] ?? 0) }
            list.append(Part(id: "cards", name: "Calling cards", done: done.reduce(0, +), total: data.cardSets.map(\.count).reduce(0, +), weight: 10))
        }
        if let reticles = data.reticles {
            let totals = reticles.groups.map { $0.optics * $0.each }
            let done = zip(reticles.groups, totals).map { group, total in min(total, profile.counts["reticles-\(group.id)"] ?? 0) }
            list.append(Part(id: "reticles", name: "Reticles", done: done.reduce(0, +), total: totals.reduce(0, +), weight: 5))
        }
        if let operators = data.operators {
            // Those that everybody has from the start are no progress.
            let earned = operators.operators.filter { $0.way == "multiplayer" || $0.way == "level" }
            list.append(Part(id: "operators", name: "Operators", done: earned.filter { profile.done.contains("operator-\($0.id)") }.count, total: earned.count, weight: 5))
        }
        return list
    }

    /// 0 to 1. Parts that the data does not have (yet) leave the others their share.
    var overall: Double {
        let parts = parts, weights = parts.reduce(0) { $0 + $1.weight }
        return weights == 0 ? 0 : parts.reduce(0) { $0 + $1.share * Double($1.weight) } / Double(weights)
    }
}
