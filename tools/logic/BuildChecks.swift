import Foundation

/// A small generator with a fixed start, so a failure can be repeated.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state ^ (state >> 29) }
}

func testBuilds() {
    print("putting a weapon together")
    typealias Option = BuildMaker.Option
    func option(_ id: String, _ slot: String, _ change: [Int], _ traits: Set<String> = [], open: Bool = true) -> Option { Option(id: id, slot: slot, change: change, level: 1, traits: traits, isUnlocked: open) }
    let maker = BuildMaker(base: [27, 49, 57, 58, 62], slots: ["muzzle", "barrel", "stock", "laser", "magazine", "optic", "rear-grip"], options: [
        option("can", "muzzle", [0, -4, 6, 0, -5], ["suppressor"]), option("brake", "muzzle", [0, 0, 12, 0, -3]), option("long", "barrel", [0, 14, 5, -4, -8]), option("short", "barrel", [0, -9, -3, 5, 8]),
        option("light", "stock", [0, 0, -7, 9, 7]), option("heavy", "stock", [0, 0, 9, -4, -5]), option("dot", "laser", [0, 0, 3, 0, 10], ["visible-laser"]), option("drum", "magazine", [0, 0, 0, -6, -9], ["large-magazine"]),
        option("holo", "optic", [0, 0, 2, 0, -1]), option("tape", "rear-grip", [0, 0, 0, 2, 6]), option("later", "rear-grip", [0, 0, 20, 5, 20], open: false)
    ], tops: [.init(id: "apex", change: [0, 0, 18, -4, -13], blocks: ["optic", "stock", "barrel"], isUnlocked: true)])

    var wish = BuildWish(); wish.weights = [.mobility: .most, .handling: .most]; wish.apex = false
    let fast = maker.best(wish)!
    check(Set(fast.attachments).isSuperset(of: ["short", "light", "dot", "tape"]) && !fast.attachments.contains("drum"), "fast: \(fast.attachments) \(fast.bars)")
    wish.never = ["visible-laser"]; check(!maker.best(wish)!.attachments.contains("dot"), "no visible laser")
    wish.must = ["suppressor"]; check(maker.best(wish)!.attachments.contains("can"), "with a suppressor, although it slows the weapon down")
    wish.keep = ["drum"]; check(maker.best(wish)!.attachments.contains("drum"), "what the player keeps stays on")
    wish.onlyUnlocked = false; check(maker.best(wish)!.attachments.contains("later"), "with locked ones allowed it takes the better grip")
    wish.onlyUnlocked = true; check(!maker.best(wish)!.attachments.contains("later"), "else it does not")
    var steady = BuildWish(); steady.weights = [.accuracy: .most]
    let apex = maker.best(steady)!
    check(apex.apex == "apex" && !apex.attachments.contains { ["holo", "heavy", "long"].contains($0) }, "the Apex blocks its slots: \(apex.attachments)")
    var limit = BuildWish(); limit.weights = [.accuracy: .most]; limit.atLeast = [.handling: 60]
    check(maker.best(limit)!.bars[4] >= 60, "handling stays at 60 or more: \(maker.best(limit)!.bars)")
    limit.atLeast = [.damage: 90]; check(maker.best(limit) == nil, "a wish that cannot be met has no answer")
    var bipod = BuildWish(); bipod.must = ["bipod"]; check(maker.best(bipod) == nil, "nor one for a part that does not exist")
    let barrel = Option(id: "quiet", slot: "barrel", change: [0, 10, 10, 0, 0], level: 1, traits: ["suppressor"], isUnlocked: true, blocks: ["muzzle"]), canted = Option(id: "canted", slot: "laser", change: [0, 0, 0, 0, 30], level: 1, traits: ["visible-laser"], isUnlocked: true, blocks: ["bipod"])
    let legs = Option(id: "legs", slot: "underbarrel", change: [0, 0, 12, 0, 0], level: 1, traits: ["bipod"], isUnlocked: true), grip = Option(id: "grip", slot: "rear-grip", change: [0, 0, 14, 0, 0], level: 1, traits: [], isUnlocked: true, needs: ["pistol-stock"])
    let picky = BuildMaker(base: [50, 50, 50, 50, 50], slots: ["muzzle", "barrel", "laser", "underbarrel", "rear-grip", "stock"], options: [barrel, canted, legs, grip, option("can", "muzzle", [0, 0, 8, 0, 0]), option("pistol-stock", "stock", [0, 0, -3, 0, 0]), option("pad", "stock", [0, 0, 2, 0, 0])], tops: [])
    var aim = BuildWish(); aim.weights = [.accuracy: .most]
    let fitting = picky.best(aim)!.attachments
    check(fitting.contains("quiet") && !fitting.contains("can"), "a silenced barrel takes no muzzle: \(fitting)")
    check(fitting.contains("legs") && !fitting.contains("canted"), "a canted laser does not go with a bipod")
    check(fitting.contains("grip") && fitting.contains("pistol-stock"), "a part that needs another one brings it along, although it costs something")
    check(picky.build(["quiet", "can"]) == nil && picky.build(["grip"]) == nil && picky.build(["grip", "pad"]) == nil && picky.build(["grip", "pistol-stock"]) != nil, "what does not go together is no build")
    let three = maker.three(BuildWish()); check(three.count == 3 && Set(three.map(\.build.id)).count == 3, "three to compare: \(three.map { "\($0.style.name) \($0.build.bars)" })")
    check(three.allSatisfy { $0.build.attachments.count <= 5 }, "never more than five attachments")

    print("making a build better")
    var quick = BuildWish(); quick.weights = [.handling: .most]
    let swaps = maker.improvements(of: ["brake", "long"], for: quick)
    check(!swaps.isEmpty && swaps.map(\.gain) == swaps.map(\.gain).sorted(by: >), "best first: \(swaps.map { "\($0.out ?? "+") > \($0.into ?? "-") +\($0.gain)" })")
    check(swaps[0].out == "long" && swaps[0].into == "short", "the long barrel goes first")
    check(maker.improvements(of: maker.best({ var w = quick; w.apex = false; return w }())!.attachments, for: quick).isEmpty, "the best build cannot be improved")
    quick.keep = ["long"]; check(!maker.improvements(of: ["brake", "long"], for: quick).contains { $0.out == "long" }, "what is kept is not swapped")
    check(maker.build(["short", "long"]) == nil && maker.build(["holo"], apex: "apex") == nil, "two barrels or a blocked slot are no build")

    print("real weapons")
    var profile = player(); for weapon in data.weapons { profile.weapons[weapon.id] = state(weapon.maxLevel) }
    let career = Career(data: data, profile: profile), han = data.weapon("han-86")!, real = BuildMaker(weapon: han, career: career)!
    check(real.basis == .measured(asOf: "2026-11-14") && real.options.count == 66, "the Han 86 has its own 66 values")
    // The official picture shows this build with accuracy +9 and mobility -4.
    let gunny = real.build(["schlager-visiv-5", "iota-d", "sa-h86-465mm", "xrk-justice-ii-grip", "fss-fireline-grip"])!
    check(gunny.change[2] == 9 && gunny.change[3] == -4, "Activision's own example adds up: accuracy \(gunny.change[2]), mobility \(gunny.change[3])")
    var small = BuildWish(); small.weights = [.mobility: .most, .handling: .most]; small.never = ["visible-laser"]
    let run = real.best(small)!; print("       fast, no visible laser:", run.attachments.compactMap(data.partName), run.bars, run.apex ?? "")
    check(run.attachments.count == 5 && run.change[3] > 5 && run.change[4] > 5, "a fast Han 86 is faster")
    var far = BuildWish(); far.weights = [.range: .most, .accuracy: .important]; far.must = ["scope"]
    print("       far, with a scope:", real.best(far)!.attachments.compactMap(data.partName), real.best(far)!.bars)
    let m4 = data.weapon("m4")!, calculated = BuildMaker(weapon: m4, career: career)!
    check(calculated.basis == .calculated(asOf: "2026-12-19") && calculated.knowsBars, "the M4's attachments are known by name, their values are calculated, and it says so")
    print("       M4, fast:", calculated.best(small)!.attachments.compactMap(data.partName), calculated.best(small)!.bars)
    // Totals that COD Central shows for its own builds: the calculation has to come out within two points.
    for (id, parts, wanted) in [("m4", ["slimline-elite", "fss-is300", "18-le-crosswind", "fss-fireline-grip", "45-round-mag-m4"], [0, 23, 14, -9, -17]),
                                ("m4", ["11-5-shortline-barrel", "mire-50-tac-grip", "zlr-phase-grip", "no-stock-m4", "sz-gen-6-peq"], [0, -3, -11, 22, 24])] {
        let change = data.weapon(id).flatMap { BuildMaker(weapon: $0, career: career) }?.build(parts)?.change ?? []
        check(change.count == 5 && zip(change, wanted).allSatisfy { abs($0 - $1) <= 2 }, "\(id): \(change), published \(wanted)")
    }
    let kg7 = data.weapon("kg-7-vulcan")!, sniper = BuildMaker(weapon: kg7, career: career)!
    check(sniper.basis == .calculated(asOf: "2026-12-15") && !sniper.knowsBars, "the KG-7 Vulcan has its attachments by name, but nobody has published its own bars")
    check(!sniper.options.contains { $0.id == "slimline-elite" }, "a red dot on a sniper rifle: its effect is not known, so it is not offered")
    check(data.weapons.filter { !$0.slots.isEmpty }.allSatisfy { weapon in Set((data.fits(weapon)?.attachments ?? []).compactMap { data.attachment($0.id)?.slot }) == Set(weapon.slots) }, "every slot of every weapon has its attachments by name")
    let quietest = data.weapon("han-86")!, silent = BuildMaker(weapon: quietest, career: career)!
    check(silent.build(["han-86-silenced-413mm", "fss-is300"]) == nil, "the silenced barrel of the Han 86 takes no muzzle")
    check(data.weapons.filter { !$0.slots.isEmpty }.allSatisfy { weapon in BuildMaker(weapon: weapon, career: career)?.best(small) != nil }, "every weapon with attachments gets an answer")
    check(BuildMaker(weapon: data.weapon("pila")!, career: career) == nil, "a launcher has nothing to put on")

    print("against trying everything")
    var dice = Dice(state: 7), differences = 0, tried = 0
    let traits = ["suppressor", "scope", "visible-laser"]
    for _ in 0..<400 {
        let slots = (0..<Int.random(in: 1...7, using: &dice)).map { "s\($0)" }
        let options = slots.flatMap { slot in (0..<Int.random(in: 1...3, using: &dice)).map { n in
            var one = option("\(slot)-\(n)", slot, (0..<5).map { _ in Int.random(in: -30...30, using: &dice) }, Set(traits.filter { _ in Int.random(in: 0..<4, using: &dice) == 0 }), open: Int.random(in: 0..<5, using: &dice) > 0)
            if Int.random(in: 0..<6, using: &dice) == 0 { one.blocks = [(slots.filter { $0 != slot } + ["scope"]).randomElement(using: &dice)!] }
            if Int.random(in: 0..<8, using: &dice) == 0, let other = slots.filter({ $0 != slot }).randomElement(using: &dice) { one.needs = ["\(other)-0"] }
            return one
        } }
        let tops = Int.random(in: 0..<2, using: &dice) == 0 ? [] : [BuildMaker.Top(id: "top", change: (0..<5).map { _ in Int.random(in: -30...30, using: &dice) }, blocks: Set(slots.filter { _ in Int.random(in: 0..<3, using: &dice) == 0 }), isUnlocked: true)]
        let maker = BuildMaker(base: (0..<5).map { _ in Int.random(in: 0...100, using: &dice) }, slots: slots, options: options, tops: tops)
        var wish = BuildWish()
        for bar in Bar.allCases { wish.weights[bar] = BuildWish.Weight.allCases.randomElement(using: &dice)! }
        if Int.random(in: 0..<3, using: &dice) == 0 { wish.must = [traits.randomElement(using: &dice)!] }
        if Int.random(in: 0..<3, using: &dice) == 0 { wish.never = [traits.randomElement(using: &dice)!].filter { !wish.must.contains($0) }.reduce(into: []) { $0.insert($1) } }
        if Int.random(in: 0..<3, using: &dice) == 0 { wish.atLeast = [Bar.allCases.randomElement(using: &dice)!: Int.random(in: 10...80, using: &dice)] }
        // Every subset of up to five, the slow and simple way.
        var best: Int?
        func all(_ index: Int, _ ids: [String]) {
            if index == slots.count {
                guard ids.count <= 5 else { return }
                for top in [nil] + tops.map({ Optional($0.id) }) {
                    guard let build = maker.build(ids, apex: top, for: wish) else { continue }
                    let have = options.filter { ids.contains($0.id) }
                    guard have.allSatisfy({ $0.isUnlocked && $0.traits.isDisjoint(with: wish.never) }), wish.must.allSatisfy({ t in have.contains { $0.traits.contains(t) } }), wish.atLeast.allSatisfy({ build.bars[$0.key.rawValue] >= $0.value }) else { continue }
                    best = max(best ?? .min, build.score)
                }
                return
            }
            all(index + 1, ids)
            for o in options where o.slot == slots[index] { all(index + 1, ids + [o.id]) }
        }
        all(0, [])
        tried += 1
        if maker.best(wish)?.score != best { differences += 1 }
    }
    check(differences == 0, "\(tried) random weapons and wishes: the same score as trying every combination")

    // As large as a real weapon: 23 optics, 8 muzzles, 6 barrels and so on.
    let sizes = ["optic": 23, "muzzle": 8, "barrel": 6, "underbarrel": 8, "magazine": 2, "rear-grip": 3, "stock": 4, "laser": 7, "ammunition": 5]
    let big = BuildMaker(base: [27, 49, 57, 58, 62], slots: sizes.keys.sorted(), options: sizes.sorted { $0.key < $1.key }.flatMap { slot, n in (0..<n).map { option("\(slot)-\($0)", slot, (0..<5).map { _ in Int.random(in: -12...12, using: &dice) }) } },
                         tops: [.init(id: "apex", change: [0, 0, 18, -4, -13], blocks: ["optic", "stock", "barrel"], isUnlocked: true)])
    let start = Date()
    for weights in BuildMaker.Style.allCases.map(\.weights) { var w = BuildWish(); w.weights = weights; w.atLeast = [.handling: 55]; _ = big.best(w) }
    let took = Date().timeIntervalSince(start)
    check(took < 1, String(format: "three builds from 66 attachments in %.0f ms", took * 1000))
}
