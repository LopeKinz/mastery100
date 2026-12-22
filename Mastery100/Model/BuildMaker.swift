import Foundation

/// The five bars of the Gunsmith.
enum Bar: Int, CaseIterable, Codable, Sendable {
    case damage, range, accuracy, mobility, handling
    var name: String { Stats.names[rawValue] }
}

/// What a player wants from a weapon. A sentence, the switches, a task and "make mine better" all end up here,
/// so they all get the same arithmetic.
struct BuildWish: Equatable, Sendable {
    /// How much a bar matters. What nobody asked for still counts a little, or it would be thrown away.
    enum Weight: Int, Sendable, CaseIterable { case none = 0, some = 1, important = 4, most = 8 }

    var weights: [Bar: Weight] = [:]
    /// A bar that must not fall below this.
    var atLeast: [Bar: Int] = [:]
    /// Traits that have to be there ("suppressor") or must not be ("visible-laser").
    var must: Set<String> = []
    var never: Set<String> = []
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
        let traits: Set<String>
        let isUnlocked: Bool
        /// Slots it leaves empty, or traits it does not go with.
        var blocks: Set<String> = []
        /// It only fits together with one of these.
        var needs: Set<String> = []

        func clashes(with other: Option) -> Bool {
            blocks.contains(other.slot) || other.blocks.contains(slot) || !blocks.isDisjoint(with: other.traits) || !other.blocks.isDisjoint(with: traits)
        }
    }

    struct Top: Equatable, Sendable {
        let id: String
        let change: [Int]
        let blocks: Set<String>
        let isUnlocked: Bool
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
        let state = career.state(weapon), level = max(state.level ?? 0, state.best)
        func list(_ stats: Stats?) -> [Int] { stats.map { $0.list.map { $0 ?? 0 } } ?? [0, 0, 0, 0, 0] }
        let tops = weapon.apex.map { Top(id: $0.id, change: list($0.change), blocks: Set($0.blocks), isUnlocked: $0.how == nil && level >= weapon.maxLevel) }
        let fits = career.data.fits(weapon), types = career.data.types
        let named = (fits?.attachments ?? []).compactMap { fit -> Option? in
            guard let change = fit.change, let part = career.data.attachment(fit.id) else { return nil }
            return Option(id: fit.id, slot: part.slot, change: list(change), level: fit.level, traits: Set(part.traits ?? []), isUnlocked: fit.level == nil || career.isUnlocked(fit.id), blocks: Set(part.blocks ?? []), needs: Set(part.needs ?? []))
        }
        // Slots whose attachments nobody has listed for this weapon yet offer the kinds instead.
        let open = Set(weapon.slots).subtracting((fits?.attachments ?? []).compactMap { career.data.attachment($0.id)?.slot })
        let kinds = (types?.types ?? []).filter { open.contains($0.slot) }.compactMap { kind in
            kind.change.map { Option(id: kind.id, slot: kind.slot, change: list($0), level: nil, traits: Set(kind.traits ?? []), isUnlocked: true) }
        }
        guard !(named + kinds).isEmpty else { return nil }
        // Without its own bars a weapon starts in the middle, so that nothing runs into their ends.
        self.init(base: weapon.stats.map(list) ?? [50, 50, 50, 50, 50], slots: weapon.slots, options: named + kinds, tops: tops.filter { top in weapon.apex.first { $0.id == top.id }?.change != nil })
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
        let apexes: [Top?] = [nil] + (wish.apex ? tops.filter { $0.isUnlocked || !wish.onlyUnlocked } : [])
        return apexes.compactMap { search(wish, apex: $0) }.max(by: isWorse)
    }

    private func isWorse(_ a: Build, _ b: Build) -> Bool {
        // Of two equal builds the one with fewer parts is easier to get; after that the order of the names decides.
        a.score != b.score ? a.score < b.score : a.attachments.count != b.attachments.count ? a.attachments.count > b.attachments.count : a.id > b.id
    }

    private func search(_ wish: BuildWish, apex: Top?) -> Build? {
        let blocked = (apex?.blocks ?? []).union(wish.without)
        // Kept attachments are fixed, everything else in their slot is out.
        let kept = options.filter { wish.keep.contains($0.id) }
        guard kept.allSatisfy({ !blocked.contains($0.slot) }), Set(kept.map(\.slot)).count == kept.count, kept.count <= Self.places, !hasClash(kept) else { return nil }
        let open = slots.filter { slot in !blocked.contains(slot) && !kept.contains { $0.slot == slot } }
        // The slots that can add the most come first: a good build is found early, and most of the rest can be skipped.
        let groups = open.map { slot in
            sensible(options.filter { $0.slot == slot && $0.traits.isDisjoint(with: wish.never) && ($0.isUnlocked || !wish.onlyUnlocked) }, wish).sorted { gain($0.change, wish) > gain($1.change, wish) }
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
                guard isComplete(chosen), wish.must.allSatisfy({ trait in chosen.contains { $0.traits.contains(trait) } }), Bar.allCases.allSatisfy({ clamp(sum[$0.rawValue]) >= wish.atLeast[$0] ?? 0 }) else { return }
                let bars = sum.map(clamp), order = Dictionary(slots.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
                let build = Build(apex: apex?.id, attachments: chosen.sorted { (order[$0.slot] ?? 99) < (order[$1.slot] ?? 99) }.map(\.id), bars: bars, base: base, score: gain(zip(bars, base).map { $0 - $1 }, wish))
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
    private func isComplete(_ parts: [Option]) -> Bool { parts.allSatisfy { part in part.needs.isEmpty || parts.contains { part.needs.contains($0.id) } } }

    /// Options that another one in the same slot beats in everything can never be part of the best build.
    private func sensible(_ all: [Option], _ wish: BuildWish) -> [Option] {
        // What others need stays, and one that goes with fewer parts beats nobody.
        let wanted = options.reduce(into: Set<String>()) { $0.formUnion($1.needs) }, blocked = options.reduce(into: Set<String>()) { $0.formUnion($1.blocks) }
        return all.enumerated().filter { n, a in
            wanted.contains(a.id) || !all.enumerated().contains { m, b in
                m != n && b.blocks.isSubset(of: a.blocks) && b.needs.isSubset(of: a.needs) && b.traits.intersection(blocked).isSubset(of: a.traits) && a.traits.intersection(wish.must).isSubset(of: b.traits) && Bar.allCases.allSatisfy { worth(b.change, $0, wish) >= worth(a.change, $0, wish) }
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
        guard parts.count == ids.count, parts.count <= Self.places, Set(parts.map(\.slot)).count == parts.count, !hasClash(parts), isComplete(parts), (apex == nil) == (top == nil), parts.allSatisfy({ !(top?.blocks.contains($0.slot) ?? false) }) else { return nil }
        var sum = base
        for change in parts.map(\.change) + [top?.change].compactMap({ $0 }) { for i in sum.indices { sum[i] += change[i] } }
        let bars = sum.map(clamp)
        return Build(apex: top?.id, attachments: ids, bars: bars, base: base, score: gain(zip(bars, base).map { $0 - $1 }, wish))
    }

    /// One change to a build: what goes, what comes, and what that brings.
    struct Swap: Equatable, Sendable {
        let out: String?
        let into: String?
        let result: Build
        let gain: Int
    }

    /// The single changes that bring the most, best first.
    func improvements(of ids: [String], apex: String? = nil, for wish: BuildWish, limit: Int = 3) -> [Swap] {
        guard let now = build(ids, apex: apex, for: wish) else { return [] }
        let mine = ids.compactMap { id in options.first { $0.id == id } }
        var swaps: [Swap] = []
        func add(_ out: String?, _ into: String?, _ new: [String]) {
            guard let result = build(new, apex: apex, for: wish), result.score > now.score, meets(result, wish) else { return }
            swaps.append(Swap(out: out, into: into, result: result, gain: result.score - now.score))
        }
        for old in mine where !wish.keep.contains(old.id) { add(old.id, nil, ids.filter { $0 != old.id }) }
        for new in options where !ids.contains(new.id) && !wish.without.contains(new.slot) && new.traits.isDisjoint(with: wish.never) && (new.isUnlocked || !wish.onlyUnlocked) {
            if let old = mine.first(where: { $0.slot == new.slot }) {
                if !wish.keep.contains(old.id) { add(old.id, new.id, ids.map { $0 == old.id ? new.id : $0 }) }
            } else if ids.count < Self.places {
                add(nil, new.id, ids + [new.id])
            } else {
                for old in mine where !wish.keep.contains(old.id) { add(old.id, new.id, ids.filter { $0 != old.id } + [new.id]) }
            }
        }
        // Several ways to the same place: only the best use of each new part is worth a line.
        var seen = Set<String>()
        return Array(swaps.sorted { ($0.gain, $1.result.id) > ($1.gain, $0.result.id) }.filter { seen.insert($0.into ?? "-\($0.out ?? "")").inserted }.prefix(limit))
    }

    private func meets(_ build: Build, _ wish: BuildWish) -> Bool {
        let traits = build.attachments.reduce(into: Set<String>()) { set, id in set.formUnion(options.first { $0.id == id }?.traits ?? []) }
        return wish.must.isSubset(of: traits) && Bar.allCases.allSatisfy { build.bars[$0.rawValue] >= wish.atLeast[$0] ?? 0 }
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
    /// An attachment is unlocked once for all weapons that take it, so the level of any of them will do.
    func isUnlocked(_ attachment: String) -> Bool {
        data.weapons.contains { weapon in
            let state = state(weapon)
            guard state.level != nil, let fit = data.fits(weapon)?.attachments.first(where: { $0.id == attachment }), let level = fit.level else { return false }
            return max(state.best, state.level ?? 0) >= level
        }
    }
}
