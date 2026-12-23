import Foundation

/// The five bars of the Gunsmith.
enum Bar: Int, CaseIterable, Codable, Sendable {
    case damage, range, accuracy, mobility, handling
    var name: String { Stats.names[rawValue] }
}

/// What a player wants from a weapon. A sentence, the switches, a task and "make mine better" all end up here,
/// so they all get the same arithmetic.
struct BuildWish: Codable, Equatable, Sendable {
    /// How much a bar matters. What nobody asked for still counts a little, or it would be thrown away.
    enum Weight: Int, Codable, Sendable, CaseIterable { case none = 0, some = 1, important = 4, most = 8 }

    var weights: [Bar: Weight] = [:]
    /// A bar that must not fall below this.
    var atLeast: [Bar: Int] = [:]
    /// Traits that have to be there ("suppressor") or must not be ("visible-laser").
    var must: Set<String> = []
    var never: Set<String> = []
    /// Traits that are welcome if the weapon has such a part, like a larger magazine for double kills.
    var ifPossible: Set<String> = []
    /// Slots that stay empty.
    var without: Set<String> = []
    /// Attachments that stay on.
    var keep: Set<String> = []
    /// Only what the player has unlocked.
    var onlyUnlocked = true
    var apex = true

    func weight(_ bar: Bar) -> Int { (weights[bar] ?? .some).rawValue }
}

/// A finished weapon: its attachments and what they do.
struct Build: Equatable, Sendable, Identifiable {
    let apex: String?
    /// In the order of the weapon's slots.
    let attachments: [String]
    /// The five bars with everything on.
    let bars: [Int]
    let base: [Int]
    let score: Int
    /// Parts whose values nobody knows. They count as no change.
    let unknown: [String]

    var id: String { ([apex ?? ""] + attachments).joined(separator: "+") }
    var change: [Int] { zip(bars, base).map { $0 - $1 } }
}

/// Puts a weapon together. It tries every sensible combination of up to five attachments and an Apex, so the
/// answer is the best one and not a guess; and every number comes from the data.
struct BuildMaker: Sendable {
    static let places = 5

    struct Option: Equatable, Sendable {
        let id: String
        let slot: String
        let change: [Int]
        let level: Int?
        /// Its slot is one as well, so that "with a laser" can be asked for.
        let traits: Set<String>
        let isUnlocked: Bool
        /// Slots it leaves empty, or traits it does not go with.
        var blocks: Set<String> = []
        /// From each of these lists one has to be on the weapon as well, an attachment or an Apex.
        var needs: [Set<String>] = []
        /// If not, it is only taken when the player keeps it or when nothing else has what the wish asks for.
        var isKnown = true

        func clashes(with other: Option) -> Bool {
            blocks.contains(other.slot) || other.blocks.contains(slot) || !blocks.isDisjoint(with: other.traits) || !other.blocks.isDisjoint(with: traits)
        }
    }

    struct Top: Equatable, Sendable {
        let id: String
        let change: [Int]
        let blocks: Set<String>
        let isUnlocked: Bool
        var isKnown = true
    }

    /// Where the numbers come from.
    enum Basis: Equatable, Sendable {
        /// Read off this very weapon.
        case measured(asOf: String)
        /// Its attachments are known by name, their values are calculated.
        case calculated(asOf: String)
        /// What such parts do as a rule, measured on another weapon.
        case typical(on: String)
    }

    let base: [Int]
    let slots: [String]
    let options: [Option]
    let tops: [Top]
    var basis = Basis.measured(asOf: "")
    /// The weapon's own bars are known. If not, only the changes mean something.
    var knowsBars = true

    /// nil for weapons without attachments, and if the data has no values at all.
    init?(weapon: Weapon, career: Career) {
        guard !weapon.slots.isEmpty else { return nil }
        func list(_ stats: Stats?) -> [Int] { stats.map { $0.list.map { $0 ?? 0 } } ?? [0, 0, 0, 0, 0] }
        let tops = weapon.apex.map { Top(id: $0.id, change: list($0.change), blocks: Set($0.blocks), isUnlocked: career.has($0, on: weapon), isKnown: $0.change != nil) }
        let fits = career.data.fits(weapon), types = career.data.types
        let named = (fits?.attachments ?? []).compactMap { fit -> Option? in
            guard let part = career.data.attachment(fit.id) else { return nil }
            return Option(id: fit.id, slot: part.slot, change: list(fit.change), level: fit.level, traits: Set(part.traits ?? []).union([part.slot]), isUnlocked: career.isUnlocked(fit.id, on: weapon), blocks: Set(part.blocks ?? []), needs: [part.needs, fit.needs].compactMap { $0 }.map(Set.init), isKnown: fit.change != nil)
        }
        // Slots whose attachments nobody has listed for this weapon yet offer the kinds instead.
        let open = Set(weapon.slots).subtracting((fits?.attachments ?? []).compactMap { career.data.attachment($0.id)?.slot })
        let kinds = (types?.types ?? []).filter { open.contains($0.slot) }.compactMap { kind in
            kind.change.map { Option(id: kind.id, slot: kind.slot, change: list($0), level: nil, traits: Set(kind.traits ?? []).union([kind.slot]), isUnlocked: true) }
        }
        guard (named + kinds).contains(where: \.isKnown) else { return nil }
        // Without its own bars a weapon starts in the middle, so that nothing runs into their ends.
        self.init(base: weapon.stats.map(list) ?? [50, 50, 50, 50, 50], slots: weapon.slots, options: named + kinds, tops: tops)
        knowsBars = weapon.stats != nil
        if let types, !kinds.isEmpty { basis = .typical(on: career.data.weapon(types.measuredOn)?.name ?? types.measuredOn) }
        else if let fits { basis = fits.standing == .estimated ? .calculated(asOf: fits.asOf) : .measured(asOf: fits.asOf) }
    }

    init(base: [Int], slots: [String], options: [Option], tops: [Top]) {
        self.base = base
        self.slots = slots
        self.options = options
        self.tops = tops
    }

    // MARK: - The best build

    /// nil if the wish cannot be met, for example a suppressor that is not unlocked yet.
    func best(_ wish: BuildWish) -> Build? {
        if !wish.ifPossible.isEmpty {
            var plain = wish
            plain.ifPossible = []
            var all = plain
            all.must.formUnion(wish.ifPossible)
            // Nice to have is no reason to take something with unknown values.
            if let build = best(all), wish.keep.isSuperset(of: build.unknown) { return build }
            return best(plain)
        }
        let apexes: [Top?] = [nil] + (wish.apex ? tops.filter { $0.isKnown && ($0.isUnlocked || !wish.onlyUnlocked) } : [])
        // Only if there is no other way, parts with unknown values are part of it: a scope of the .50 GS needs a kit that nobody has measured.
        return apexes.compactMap { search(wish, apex: $0) }.max(by: isWorse) ?? apexes.compactMap { search(wish, apex: $0, isBold: true) }.max(by: isWorse)
    }

    private func isWorse(_ a: Build, _ b: Build) -> Bool {
        // Of two equal builds the one with fewer parts is easier to get; after that the order of the names decides.
        a.score != b.score ? a.score < b.score : a.attachments.count != b.attachments.count ? a.attachments.count > b.attachments.count : a.id > b.id
    }

    private func search(_ wish: BuildWish, apex: Top?, isBold: Bool = false) -> Build? {
        let blocked = (apex?.blocks ?? []).union(wish.without)
        // Kept attachments are fixed, everything else in their slot is out.
        let kept = options.filter { wish.keep.contains($0.id) }
        guard kept.allSatisfy({ !blocked.contains($0.slot) }), Set(kept.map(\.slot)).count == kept.count, kept.count <= Self.places, !hasClash(kept) else { return nil }
        let open = slots.filter { slot in !blocked.contains(slot) && !kept.contains { $0.slot == slot } }
        // Values that nobody knows are only risked for something that no other part can do.
        let allowed = options.filter { isAllowed($0, wish) }, scarce = wish.must.filter { trait in !allowed.contains { $0.isKnown && $0.traits.contains(trait) } }
        // The slots that can add the most come first: a good build is found early, and most of the rest can be skipped.
        let groups = open.map { slot in
            sensible(allowed.filter { $0.slot == slot && (isBold || $0.isKnown || !$0.traits.isDisjoint(with: scarce)) }, wish).sorted { gain($0.change, wish) > gain($1.change, wish) }
        }
        .sorted { gain($0.first?.change ?? [0, 0, 0, 0, 0], wish) > gain($1.first?.change ?? [0, 0, 0, 0, 0], wish) }
        var sum = apex.map { zip(base, $0.change).map(+) } ?? base
        for option in kept { for i in sum.indices { sum[i] += option.change[i] } }

        var best: Build?
        var chosen = kept
        // A bar stops at 0. Where that can happen, a loss may cost less than it says, so it must not count against an option here.
        let sinks = sum.indices.map { i in sum[i] + groups.map { min(0, $0.map { $0.change[i] }.min() ?? 0) }.sorted().prefix(Self.places).reduce(0, +) < 0 }
        /// The most that the remaining slots can still add, to give up early.
        let most = groups.map { max(0, $0.map { option in gain(option.change.indices.map { sinks[$0] ? max(0, option.change[$0]) : option.change[$0] }, wish) }.max() ?? 0) }
        func visit(_ index: Int, _ sum: [Int]) {
            if index == groups.count || chosen.count == Self.places {
                guard isComplete(chosen, apex), wish.must.allSatisfy({ trait in chosen.contains { $0.traits.contains(trait) } }), !knowsBars || Bar.allCases.allSatisfy({ clamp(sum[$0.rawValue]) >= wish.atLeast[$0] ?? 0 }) else { return }
                let build = total(chosen, apex, wish)
                if best.map({ isWorse($0, build) }) ?? true { best = build }
                return
            }
            // Not even the best of what is left gets past the build in hand. A bar never falls below 0, so neither does it here.
            if let best, gain(zip(sum, base).map { max(0, $0) - $1 }, wish) + most[index...].sorted(by: >).prefix(Self.places - chosen.count).reduce(0, +) < best.score { return }
            for option in groups[index] where !chosen.contains(where: { $0.clashes(with: option) }) {
                chosen.append(option)
                visit(index + 1, zip(sum, option.change).map(+))
                chosen.removeLast()
            }
            visit(index + 1, sum)
        }
        visit(0, sum)
        return best
    }

    private func hasClash(_ parts: [Option]) -> Bool { parts.enumerated().contains { n, a in parts[(n + 1)...].contains { $0.clashes(with: a) } } }
    private func isComplete(_ parts: [Option], _ apex: Top?) -> Bool { parts.allSatisfy { $0.needs.allSatisfy { list in apex.map { list.contains($0.id) } ?? false || parts.contains { list.contains($0.id) } } } }
    private func isAllowed(_ option: Option, _ wish: BuildWish) -> Bool { option.traits.isDisjoint(with: wish.never) && !wish.without.contains(option.slot) && (option.isUnlocked || !wish.onlyUnlocked) }

    /// What the parts add up to. A bar ends at 0 and at 100.
    private func total(_ parts: [Option], _ apex: Top?, _ wish: BuildWish) -> Build {
        var sum = base
        for change in parts.map(\.change) + [apex?.change].compactMap({ $0 }) { for i in sum.indices { sum[i] += change[i] } }
        let bars = sum.map(clamp), place = { (option: Option) in slots.firstIndex(of: option.slot) ?? slots.count }
        return Build(apex: apex?.id, attachments: parts.sorted { place($0) < place($1) }.map(\.id), bars: bars, base: base, score: gain(zip(bars, base).map { $0 - $1 }, wish), unknown: parts.filter { !$0.isKnown }.map(\.id) + (apex.map { $0.isKnown ? [] : [$0.id] } ?? []))
    }

    /// Options that another one in the same slot beats in everything can never be part of the best build.
    private func sensible(_ all: [Option], _ wish: BuildWish) -> [Option] {
        // What others need stays, and one that goes with fewer parts beats nobody.
        let wanted = options.reduce(into: Set<String>()) { set, option in option.needs.forEach { set.formUnion($0) } }, blocked = options.reduce(into: Set<String>()) { $0.formUnion($1.blocks) }
        return all.enumerated().filter { n, a in
            wanted.contains(a.id) || !all.enumerated().contains { m, b in
                // Whatever lets a part have what it needs has to do for the other one as well.
                m != n && b.blocks.isSubset(of: a.blocks) && b.needs.allSatisfy({ list in a.needs.contains { $0.isSubset(of: list) } }) && b.traits.intersection(blocked).isSubset(of: a.traits) && a.traits.intersection(wish.must).isSubset(of: b.traits) && Bar.allCases.allSatisfy { worth(b.change, $0, wish) >= worth(a.change, $0, wish) }
                    && (Bar.allCases.contains { worth(b.change, $0, wish) > worth(a.change, $0, wish) } || m < n)
            }
        }.map(\.element)
    }

    /// A bar with a limit counts as it is, even if nobody asked for more of it.
    private func worth(_ change: [Int], _ bar: Bar, _ wish: BuildWish) -> Int { change[bar.rawValue] * max(wish.weight(bar), wish.atLeast[bar] == nil ? 0 : 1) }
    private func gain(_ change: [Int], _ wish: BuildWish) -> Int { Bar.allCases.reduce(0) { $0 + change[$1.rawValue] * wish.weight($1) } }
    private func clamp(_ value: Int) -> Int { min(100, max(0, value)) }

    // MARK: - Judge and improve a build of one's own

    func build(_ ids: [String], apex: String? = nil, for wish: BuildWish = BuildWish()) -> Build? {
        let parts = ids.compactMap { id in options.first { $0.id == id } }, top = apex.flatMap { id in tops.first { $0.id == id } }
        guard parts.count == ids.count, parts.count <= Self.places, Set(parts.map(\.slot)).count == parts.count, !hasClash(parts), isComplete(parts, top), (apex == nil) == (top == nil), parts.allSatisfy({ !(top?.blocks.contains($0.slot) ?? false) }) else { return nil }
        return total(parts, top, wish)
    }

    /// One change to a build: what goes, what comes, and what that brings.
    struct Swap: Equatable, Sendable {
        let out: [String]
        let into: String?
        /// What the new part needs and brings along.
        let came: [String]
        let result: Build
        /// Below 0 if the build first has to get what was asked for, and that costs something.
        let gain: Int
    }

    /// The single changes that bring the most, best first. As long as something is missing that was asked for, that comes first.
    /// Every one of them is what a tap on that part does, so nothing is offered that does not fit.
    func improvements(of ids: [String], apex: String? = nil, for wish: BuildWish, limit: Int = 3) -> [Swap] {
        let all = ids + (apex.map { [$0] } ?? [])
        guard let now = own(all, for: wish) else { return [] }
        let missing = misses(now, wish)
        var swaps: [(missing: Int, swap: Swap)] = []
        func add(_ out: [String], _ new: String?, _ tap: Tap) {
            guard !tap.isFull, wish.keep.isDisjoint(with: out), tap.came.allSatisfy({ isAllowed($0, wish) }), let result = own(tap.ids, for: wish) else { return }
            let left = misses(result, wish)
            guard left < missing || left == missing && result.score > now.score else { return }
            swaps.append((left, Swap(out: out, into: new, came: tap.came, result: result, gain: result.score - now.score)))
        }
        for old in all {
            let tap = self.tap(old, in: all)
            add([old] + tap.gone, nil, tap)
        }
        func offer(_ id: String) {
            guard !all.contains(id), isAllowed(id, wish) else { return }
            let tap = self.tap(id, in: all)
            if !tap.isFull { return add(tap.gone, id, tap) }
            // No place is free, so it comes instead of any other part.
            for old in ids {
                let tap = self.tap(id, in: all.filter { $0 != old })
                add([old] + tap.gone, id, tap)
            }
        }
        for option in options where option.isKnown { offer(option.id) }
        for top in tops where top.isKnown { offer(top.id) }
        // Values that nobody knows are only risked for something that was asked for and that nothing else brings.
        let open = lacks(now, wish).filter { trait in !swaps.contains { !lacks($0.swap.result, wish).contains(trait) } }
        for option in options where !option.isKnown && !option.traits.isDisjoint(with: open) { offer(option.id) }
        // Several ways to the same place: only the best use of each new part is worth a line.
        var seen = Set<String>()
        let sorted = swaps.sorted { a, b in a.missing != b.missing ? a.missing < b.missing : a.swap.gain != b.swap.gain ? a.swap.gain > b.swap.gain : a.swap.result.id < b.swap.result.id }.map(\.swap)
        return Array(sorted.filter { seen.insert($0.into ?? "-\($0.out)").inserted }.prefix(limit))
    }

    /// The same question for an id, which can also be that of an Apex.
    private func isAllowed(_ id: String, _ wish: BuildWish) -> Bool {
        if let top = tops.first(where: { $0.id == id }) { return wish.apex && (top.isUnlocked || !wish.onlyUnlocked) }
        return options.first { $0.id == id }.map { isAllowed($0, wish) } ?? false
    }

    /// What was asked for by name and is not on it.
    func lacks(_ build: Build, _ wish: BuildWish) -> Set<String> { wish.must.filter { trait in !build.attachments.contains { id in options.contains { $0.id == id && $0.traits.contains(trait) } } } }

    /// How many of the conditions a build does not meet. What the player keeps is never wrong.
    private func misses(_ build: Build, _ wish: BuildWish) -> Int {
        let parts = build.attachments.compactMap { id in options.first { $0.id == id } }, loose = parts.filter { !wish.keep.contains($0.id) }
        return lacks(build, wish).count + loose.filter { !$0.traits.isDisjoint(with: wish.never) || wish.without.contains($0.slot) }.count
            + (knowsBars ? Bar.allCases.filter { build.bars[$0.rawValue] < wish.atLeast[$0] ?? 0 }.count : 0)
    }

    // MARK: - The player's own build, as one list: attachments and perhaps an Apex

    func own(_ ids: [String], for wish: BuildWish = BuildWish()) -> Build? {
        build(ids.filter { id in !tops.contains { $0.id == id } }, apex: ids.first { id in tops.contains { $0.id == id } }, for: wish)
    }

    /// What becomes of a build when a part is tapped: it comes or goes, and so does what cannot stay.
    struct Tap: Equatable, Sendable {
        let ids: [String]
        var gone: [String] = []
        var came: [String] = []
        /// Five are on already, and the new one replaces none of them.
        var isFull = false
        /// The part that would have to come along, if there is no place left for both.
        var needs: String?
    }

    func tap(_ id: String, in ids: [String]) -> Tap {
        let new = options.first { $0.id == id }, top = tops.first { $0.id == id }
        guard new != nil || top != nil else { return Tap(ids: ids) }
        // Parts that an update of the data has removed are dropped here.
        var now = ids.filter { i in options.contains { $0.id == i } || tops.contains { $0.id == i } }
        if now.contains(id) {
            now.removeAll { $0 == id }
        } else {
            now.removeAll { i in
                if let old = options.first(where: { $0.id == i }) { return new.map { $0.slot == old.slot || $0.clashes(with: old) } ?? top!.blocks.contains(old.slot) }
                return new.map { new in tops.contains { $0.id == i && $0.blocks.contains(new.slot) } } ?? true
            }
            now.append(id)
            // What it needs comes along.
            for list in new?.needs ?? [] where list.isDisjoint(with: now) {
                // One that is unlocked, if there is one.
                let ways = (options.map { ($0.id, $0.isUnlocked) } + tops.map { ($0.id, $0.isUnlocked) }).filter { list.contains($0.0) }
                guard let need = (ways.first(where: \.1) ?? ways.first)?.0 else { continue }
                let more = tap(need, in: now)
                if more.isFull { return Tap(ids: ids, isFull: true, needs: need) }
                if more.ids.contains(id) { now = more.ids }
            }
        }
        // And what has lost the part it needs goes as well.
        while let lost = options.first(where: { option in now.contains(option.id) && option.needs.contains { $0.isDisjoint(with: now) } }) { now.removeAll { $0 == lost.id } }
        if now.filter({ i in options.contains { $0.id == i } }).count > Self.places { return Tap(ids: ids, isFull: true) }
        return Tap(ids: now, gone: ids.filter { $0 != id && !now.contains($0) }, came: now.filter { $0 != id && !ids.contains($0) })
    }

    // MARK: - Three to compare

    enum Style: String, CaseIterable, Sendable {
        case fast, balanced, steady

        var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
        var weights: [Bar: BuildWish.Weight] {
            switch self {
            case .fast: return [.mobility: .most, .handling: .most]
            case .balanced: return [.range: .important, .accuracy: .important, .mobility: .important, .handling: .important]
            case .steady: return [.accuracy: .most, .range: .important]
            }
        }
    }

    /// The same must-haves, three different aims. Aims that lead to the same weapon are not shown twice.
    func three(_ wish: BuildWish) -> [(style: Style, build: Build)] {
        var seen = Set<String>()
        return Style.allCases.compactMap { style in
            var one = wish
            one.weights = style.weights
            return best(one).flatMap { seen.insert($0.id).inserted ? (style, $0) : nil }
        }
    }
}

extension Career {
    /// An attachment is unlocked once for all weapons that take it. Weapon Prestige locks everything on that weapon again, on the others it stays.
    func isUnlocked(_ id: String, on weapon: Weapon) -> Bool {
        if profile.done.contains("attachment-\(id)") { return true }
        guard data.attachment(id)?.how == nil else { return false }
        let mine = state(weapon)
        return mine.isPrestiged(weapon) ? opens(id, weapon, at: mine.level) : data.weapons.contains { isEntered($0) && opens(id, $0, at: reached($0)) }
    }

    /// Where nobody knows the level, it is open at the highest one at the latest.
    private func opens(_ id: String, _ weapon: Weapon, at level: Int?) -> Bool {
        guard let level, let fit = data.fits(weapon)?.attachments.first(where: { $0.id == id }), fit.elsewhere != true else { return false }
        return level >= fit.level ?? weapon.maxLevel
    }

    /// The way to a first suppressor and so on: the part, the weapon that opens it and at what level, with the fewest levels to go.
    func quickest(_ trait: String, for weapon: Weapon) -> (part: Attachment, on: Weapon, level: Int)? {
        let parts = (data.fits(weapon)?.attachments ?? []).compactMap { data.attachment($0.id) }.filter { ($0.traits?.contains(trait) == true || $0.slot == trait) && $0.how == nil }, isPrestiged = state(weapon).isPrestiged(weapon)
        let ways = parts.flatMap { part in
            data.weapons.compactMap { other -> (part: Attachment, on: Weapon, level: Int, left: Int)? in
                guard let level = data.fits(other)?.attachments.first(where: { $0.id == part.id })?.level, other.id == weapon.id || !isPrestiged && (isEntered(other) || access(other) == .open) else { return nil }
                // After Weapon Prestige only the level of now counts.
                return (part, other, level, max(0, level - (isPrestiged ? state(other).level ?? 1 : reached(other))))
            }
        }
        // As many levels on the weapon itself are worth more than on another one.
        return ways.enumerated().min { ($0.element.left, $0.element.on.id == weapon.id ? 0 : 1, $0.offset) < ($1.element.left, $1.element.on.id == weapon.id ? 0 : 1, $1.offset) }.map { ($0.element.part, $0.element.on, $0.element.level) }
    }

    func has(_ apex: Apex, on weapon: Weapon) -> Bool {
        profile.done.contains("attachment-\(weapon.id).\(apex.id)") || apex.how == nil && isEntered(weapon) && reached(weapon) >= weapon.maxLevel
    }
}
