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
    let legs = Option(id: "legs", slot: "underbarrel", change: [0, 0, 12, 0, 0], level: 1, traits: ["bipod"], isUnlocked: true), grip = Option(id: "grip", slot: "rear-grip", change: [0, 0, 14, 0, 0], level: 1, traits: [], isUnlocked: true, needs: [["pistol-stock"]])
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
    check(!swaps.isEmpty && swaps.map(\.gain) == swaps.map(\.gain).sorted(by: >), "best first: \(swaps.map { "\($0.out) > \($0.into ?? "-") +\($0.gain)" })")
    check(swaps[0].out == ["long"] && swaps[0].into == "short", "the long barrel goes first")
    check(maker.improvements(of: maker.best({ var w = quick; w.apex = false; return w }())!.attachments, for: quick).isEmpty, "the best build cannot be improved")
    quick.keep = ["long"]; check(!maker.improvements(of: ["brake", "long"], for: quick).contains { $0.out.contains("long") }, "what is kept is not swapped")
    var silent = quick; silent.keep = []; silent.must = ["suppressor"]
    let first = maker.improvements(of: ["brake", "short"], for: silent)
    check(first.first?.into == "can" && first.first?.out == ["brake"] && first[0].gain < 0, "a suppressor that was asked for comes first, although it slows the weapon down")
    var dark = quick; dark.keep = []; dark.never = ["visible-laser"]
    check(maker.improvements(of: ["dot"], for: dark).first?.out == ["dot"], "what was ruled out is what goes first")
    var calm = BuildWish(); calm.weights = [.accuracy: .most]
    check(picky.improvements(of: ["can"], for: calm, limit: 9).contains { $0.out == ["can"] && $0.into == "quiet" }, "a silenced barrel is offered in exchange for the muzzle it shuts out")
    check(maker.build(["tape", "brake"])! == maker.build(["brake", "tape"])!, "the same parts are the same build, whatever the order")
    let apexed = maker.improvements(of: ["brake", "long"], for: calm)
    check(apexed.first?.into == "apex" && apexed.first?.out == ["long"], "an Apex is offered as well, with what it shuts out: \(apexed.map { "\($0.out) > \($0.into ?? "-")" })")
    var slow = calm; slow.apex = false; check(!maker.improvements(of: ["brake", "long"], for: slow).contains { $0.into == "apex" }, "unless the player wants none")
    var nimble = BuildWish(); nimble.weights = [.handling: .most, .mobility: .most]
    check(maker.improvements(of: ["brake"], apex: "apex", for: nimble).contains { $0.out == ["apex"] && $0.into == nil && $0.result.apex == nil }, "and one that is in the way is taken off")
    var laddered = BuildWish(); laddered.weights = [.accuracy: .most]; laddered.apex = false
    check(picky.improvements(of: ["can"], for: laddered, limit: 9).contains { $0.into == "grip" && $0.came == ["pistol-stock"] }, "a part that needs another one is offered with it")
    check(maker.improvements(of: ["brake"], apex: "apex", for: BuildWish()).allSatisfy { swap in maker.tap(swap.into ?? swap.out[0], in: ["brake", "apex"]).ids.sorted() == (swap.result.attachments + (swap.result.apex.map { [$0] } ?? [])).sorted() }, "what is offered is what a tap does")
    check(maker.lacks(maker.build(["brake"])!, silent) == ["suppressor"] && maker.lacks(maker.build(["can"])!, silent).isEmpty, "what was asked for and is missing can be said")

    print("tapping parts")
    var mineNow = maker.tap("long", in: []).ids; mineNow = maker.tap("short", in: mineNow).ids
    check(mineNow == ["short"], "another barrel takes the place of the first")
    let top = maker.tap("apex", in: ["short", "holo", "brake"])
    check(top.ids == ["brake", "apex"] && Set(top.gone) == ["short", "holo"], "an Apex takes off what it blocks, and it can be said")
    check(maker.tap("holo", in: top.ids).ids == ["brake", "holo"], "a blocked part takes the Apex off again")
    check(picky.tap("grip", in: ["pad"]).ids.sorted() == ["grip", "pistol-stock"] && picky.tap("grip", in: ["pad"]).came == ["pistol-stock"], "a part brings along what it needs")
    check(picky.tap("pistol-stock", in: ["grip", "pistol-stock"]).ids.isEmpty, "and goes when that goes")
    let five = ["brake", "short", "light", "dot", "drum"]
    check(maker.tap("holo", in: five).isFull && maker.tap("holo", in: five).ids == five && !maker.tap("can", in: five).isFull, "a sixth part does not fit, another muzzle does")
    let roomy = BuildMaker(base: picky.base, slots: picky.slots + ["optic"], options: picky.options + [option("holo", "optic", [0, 0, 2, 0, -1]), option("short", "barrel", [0, -9, -3, 5, 8])], tops: [])
    let swapped = roomy.tap("grip", in: ["can", "canted", "holo", "pad"]), full = roomy.tap("grip", in: ["can", "short", "legs", "holo"])
    check(swapped.ids == ["can", "canted", "holo", "grip", "pistol-stock"] && swapped.gone == ["pad"], "what a part needs takes the place of what is in its slot")
    check(full.isFull && full.needs == "pistol-stock" && full.ids == ["can", "short", "legs", "holo"], "four are on, and the new one needs another: nothing happens, and it says why")
    check(maker.own(["brake", "apex"])?.apex == "apex" && maker.own([])?.change == [0, 0, 0, 0, 0], "attachments and Apex in one list")

    print("parts without known values")
    let odd = Option(id: "odd-scope", slot: "optic", change: [0, 0, 0, 0, 0], level: 1, traits: ["scope"], isUnlocked: true, isKnown: false)
    let vague = BuildMaker(base: maker.base, slots: maker.slots, options: maker.options + [odd], tops: [])
    var zoom = quick; zoom.keep = []; zoom.must = ["scope"]
    check(vague.best(zoom)!.unknown == ["odd-scope"], "a scope that was asked for is on it, and it says that its values are not known")
    check(vague.best(quick)!.unknown.isEmpty, "else nothing is used whose values nobody knows")
    var kept = quick; kept.keep = ["odd-scope"]; check(vague.best(kept)!.attachments.contains("odd-scope"), "what is kept stays, known or not")
    zoom.must = []; zoom.ifPossible = ["scope"]; check(vague.best(zoom)!.unknown.isEmpty, "nice to have is no reason to risk it")
    zoom.ifPossible = ["bipod"]; check(vague.best(zoom) != nil, "nice to have, but there is none: then without")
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
    check(sniper.basis == .calculated(asOf: "2026-12-15") && sniper.knowsBars && sniper.base == [85, 68, 78, 32, 23], "the KG-7 Vulcan has its attachments by name and its own five bars")
    check(sniper.options.first { $0.id == "slimline-elite" }?.isKnown == false, "a red dot on a sniper rifle: its effect is not known")
    check(data.weapons.allSatisfy { $0.slots.isEmpty || $0.stats?.list.contains(nil) == false }, "every firearm has its five bars")
    let gs = BuildMaker(weapon: data.weapon("50-gs")!, career: career)!
    check(gs.build(["vlk-trimmer"]) == nil && gs.build(["vlk-trimmer", "tt-iron-guard-kit"]) != nil && real.build(["vlk-trimmer"]) != nil, "a sight on the .50 GS needs the kit with the rail, on the Han 86 it does not")
    var glass = BuildWish(); glass.must = ["scope"]
    check(gs.best(glass)?.unknown.isEmpty == false, "a .50 GS with a scope: possible, but its values are not known: \(gs.best(glass)?.attachments.compactMap(data.partName) ?? [])")
    // Single changes towards a part that nobody has measured.
    for id in ["50-gs", "mojave-357"] {
        let one = BuildMaker(weapon: data.weapon(id)!, career: career)!, bare = one.improvements(of: [], for: glass)
        check(bare.first.map { one.lacks($0.result, glass).isEmpty } == true, "\(data.weapon(id)!.name): a scope is offered although its values are not known: \(bare.first.map { [$0.into ?? "-"] + $0.came } ?? [])")
    }
    let kastov = BuildMaker(weapon: data.weapon("kastov-762")!, career: career)!
    check(kastov.build(["stovl-206mm-agro"]) == nil && kastov.build(["stovl-206mm-agro"], apex: "kastov-545") != nil, "a barrel of the Kastov 545 needs that Apex")
    check(data.weapons.filter { !$0.slots.isEmpty }.allSatisfy { weapon in Set((data.fits(weapon)?.attachments ?? []).compactMap { data.attachment($0.id)?.slot }) == Set(weapon.slots) }, "every slot of every weapon has its attachments by name")
    check(real.build(["han-86-silenced-413mm", "fss-is300"]) == nil, "the silenced barrel of the Han 86 takes no muzzle")
    check(data.weapons.filter { !$0.slots.isEmpty }.allSatisfy { weapon in BuildMaker(weapon: weapon, career: career)?.best(small) != nil }, "every weapon with attachments gets an answer")
    check(BuildMaker(weapon: data.weapon("pila")!, career: career) == nil, "a launcher has nothing to put on")

    print("against trying everything")
    var dice = Dice(state: 7), differences = 0, tried = 0
    var ignored: Set<String> = []
    for weapon in data.weapons where !weapon.slots.isEmpty {
        let maker = BuildMaker(weapon: weapon, career: career)!, all = maker.options.map(\.id) + maker.tops.map(\.id)
        var on: [String] = []
        for _ in 0..<800 {
            let id = all.randomElement(using: &dice)!, tap = maker.tap(id, in: on)
            if tap.isFull ? tap.ids != on : tap.ids.contains(id) == on.contains(id) || maker.own(tap.ids) == nil { ignored.insert("\(weapon.id) \(id)") }
            on = tap.ids
        }
    }
    check(ignored.isEmpty, "no tap is ignored without a word, and what is on always goes together \(ignored.sorted().prefix(5))")
    let traits = ["suppressor", "scope", "visible-laser"]
    for _ in 0..<400 {
        let slots = (0..<Int.random(in: 1...7, using: &dice)).map { "s\($0)" }
        let options = slots.flatMap { slot in (0..<Int.random(in: 1...3, using: &dice)).map { n in
            var one = option("\(slot)-\(n)", slot, (0..<5).map { _ in Int.random(in: -30...30, using: &dice) }, Set(traits.filter { _ in Int.random(in: 0..<4, using: &dice) == 0 }), open: Int.random(in: 0..<5, using: &dice) > 0)
            if Int.random(in: 0..<6, using: &dice) == 0 { one.blocks = [(slots.filter { $0 != slot } + ["scope"]).randomElement(using: &dice)!] }
            for _ in 0..<2 where Int.random(in: 0..<8, using: &dice) == 0 { one.needs.append(Set((0..<Int.random(in: 1...2, using: &dice)).compactMap { _ in slots.filter { $0 != slot }.randomElement(using: &dice).map { "\($0)-\(Int.random(in: 0...1, using: &dice))" } })) }
            return one
        } }
        let tops = Int.random(in: 0..<2, using: &dice) == 0 ? [] : [BuildMaker.Top(id: "top", change: (0..<5).map { _ in Int.random(in: -30...30, using: &dice) }, blocks: Set(slots.filter { _ in Int.random(in: 0..<3, using: &dice) == 0 }), isUnlocked: true)]
        let maker = BuildMaker(base: (0..<5).map { _ in Int.random(in: 0...100, using: &dice) }, slots: slots, options: options, tops: tops)
        var wish = BuildWish()
        for bar in Bar.allCases { wish.weights[bar] = BuildWish.Weight.allCases.randomElement(using: &dice)! }
        if Int.random(in: 0..<3, using: &dice) == 0 { wish.must = [traits.randomElement(using: &dice)!] }
        if Int.random(in: 0..<3, using: &dice) == 0 { wish.never = [traits.randomElement(using: &dice)!].filter { !wish.must.contains($0) }.reduce(into: []) { $0.insert($1) } }
        if Int.random(in: 0..<3, using: &dice) == 0 { wish.atLeast = [Bar.allCases.randomElement(using: &dice)!: Int.random(in: 10...80, using: &dice)] }
        if Int.random(in: 0..<4, using: &dice) == 0 { wish.keep = [options.randomElement(using: &dice)!.id] }
        if Int.random(in: 0..<4, using: &dice) == 0 { wish.without = [slots.randomElement(using: &dice)!] }
        // Every subset of up to five, the slow and simple way.
        var best: Int?
        func all(_ index: Int, _ ids: [String]) {
            if index == slots.count {
                guard ids.count <= 5 else { return }
                for top in [nil] + tops.map({ Optional($0.id) }) {
                    guard let build = maker.build(ids, apex: top, for: wish) else { continue }
                    let have = options.filter { ids.contains($0.id) }
                    guard wish.keep.isSubset(of: ids), have.allSatisfy({ !wish.without.contains($0.slot) && (wish.keep.contains($0.id) || $0.isUnlocked && $0.traits.isDisjoint(with: wish.never)) }), wish.must.allSatisfy({ t in have.contains { $0.traits.contains(t) } }), wish.atLeast.allSatisfy({ build.bars[$0.key.rawValue] >= $0.value }) else { continue }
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

    print("what is unlocked")
    var mine = player(["m4": 1]); func now() -> Career { Career(data: data, profile: mine) }
    let start4 = BuildMaker(weapon: m4, career: now())!
    check(!start4.options.contains(where: \.isUnlocked), "the M4 at level 1: nothing is unlocked, also not what other weapons open")
    mine.weapons["han-86"] = state(21); check(now().isUnlocked("mire-50-tac-grip", on: m4) == now().isUnlocked("mire-50-tac-grip", on: han), "what the Han 86 has opened is there on the M4")
    mine.weapons["han-86"] = state(72); let shared = data.fits(m4)!.attachments.filter { part in data.fits(han)!.attachments.contains { $0.id == part.id } }.map(\.id)
    check(shared.count > 20 && shared.allSatisfy { now().isUnlocked($0, on: m4) }, "a Han 86 at its highest level opens all \(shared.count) shared attachments for the M4")
    mine.weapons["han-86"]!.prestige = 1; mine.weapons["han-86"]!.level = 1
    check(!now().isUnlocked("sa-k556-16", on: han) && shared.allSatisfy { now().isUnlocked($0, on: m4) }, "Weapon Prestige locks them on the Han 86 again, on the M4 they stay")
    let finn = data.weapon("finn-lmg")!; mine.weapons["finn-lmg"] = state(finn.maxLevel)
    check(!now().isUnlocked("chainsaw-grip", on: finn) && !data.weapon("m4")!.apex.filter { $0.how != nil }.contains { now().has($0, on: m4) }, "rewards of events are not there by themselves")
    let lonely = Career(data: data, profile: player(level: nil, ["m4": 1])).quickest("large-magazine", for: m4)
    check(lonely?.on.id == "m4" && lonely?.level == 9, "without a player level the weapon itself still shows the way")
    mine = player(["han-86": 46]); let way = now().quickest("suppressor", for: han)
    check(way?.part.id == "fss-is300" && way?.on.id == "m4" && way?.level == 4, "no suppressor yet on the Han 86: the M4 opens one at level 4")
    mine = player([:]); for weapon in data.weapons { mine.weapons[weapon.id] = state(1); mine.weapons[weapon.id]!.best = weapon.maxLevel; mine.weapons[weapon.id]!.prestige = 1 }
    let late = data.weapons.filter { weapon in
        let first = (data.fits(weapon)?.attachments ?? []).filter { $0.elsewhere != true && data.attachment($0.id)?.traits?.contains("suppressor") == true && data.attachment($0.id)?.how == nil }.compactMap(\.level).min()
        return first != now().quickest("suppressor", for: weapon)?.level
    }
    check(late.isEmpty, "after Weapon Prestige the first suppressor is the one with the lowest level \(late.map(\.name))")
    mine.done = ["attachment-chainsaw-grip"]; check(now().isUnlocked("chainsaw-grip", on: finn), "but the player can say so")

    // As large as a real weapon: 23 optics, 8 muzzles, 6 barrels and so on.
    let sizes = ["optic": 23, "muzzle": 8, "barrel": 6, "underbarrel": 8, "magazine": 2, "rear-grip": 3, "stock": 4, "laser": 7, "ammunition": 5]
    let big = BuildMaker(base: [27, 49, 57, 58, 62], slots: sizes.keys.sorted(), options: sizes.sorted { $0.key < $1.key }.flatMap { slot, n in (0..<n).map { option("\(slot)-\($0)", slot, (0..<5).map { _ in Int.random(in: -12...12, using: &dice) }) } },
                         tops: [.init(id: "apex", change: [0, 0, 18, -4, -13], blocks: ["optic", "stock", "barrel"], isUnlocked: true)])
    let start = Date()
    for weights in BuildMaker.Style.allCases.map(\.weights) { var w = BuildWish(); w.weights = weights; w.atLeast = [.handling: 55]; _ = big.best(w) }
    let took = Date().timeIntervalSince(start)
    check(took < 1, String(format: "three builds from 66 attachments in %.0f ms", took * 1000))
}
