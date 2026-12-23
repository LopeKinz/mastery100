import Foundation

func testWishes() {
    print("understanding a wish without a model")
    func read(_ text: String) -> WishReader.Reading { WishReader.read(text, data: data) }
    func most(_ r: WishReader.Reading) -> Set<Bar> { Set(r.wish.weights.filter { $0.value == .most }.keys) }

    let a = read("fast SMG for small maps, no laser")
    check(most(a) == [.mobility, .handling] && a.group == "smg" && a.wish.without == ["laser"] && a.wish.never.isEmpty && a.wish.must.isEmpty, "“fast SMG for small maps, no laser”: \(a.understood)")
    let b = read("Schnelle MP für Shipment ohne Laser")
    check(most(b) == [.mobility, .handling] && b.group == "smg" && b.wish.without == ["laser"], "the same in German, with a map: \(b.understood)")
    let c = read("Han 86 mit wenig Rückstoß und Schalldämpfer für große Karten")
    check(c.weapon == "han-86" && most(c).isSuperset(of: [.accuracy, .range]) && c.wish.must == ["suppressor"], "Han 86, little recoil, suppressor, big maps: \(c.understood)")
    check(read("no recoil m4").weapon == "m4" && most(read("no recoil m4")) == [.accuracy], "“no recoil” is a wish for control")
    check(read("cronen squall long range").weapon == "cronen-squall" && read("kastov762 schnell").weapon == "kastov-762" && read("50 gs").weapon == "50-gs" && read("fast .50 GS, no laser").weapon == "50-gs" && read("WZ.55 Striga").weapon == "wz-55-striga", "names, also written together or without the dot")
    check(read("striga rush").weapon == "wz-55-striga" && read("Mosin mit Zoom").weapon == "mosin-nagant" && read("x58 nyx").weapon == "x-58-nyx" && read("cronen fast").weapon == nil, "half a name is enough if only one weapon has it")
    check(read("Type 73 for hipfire").weapon == "type-73" && read("type 73 for hipfire").understood == ["from the hip"], "a name is not read as a wish")
    check(read("m4 level 46").weapon == "m4" && read("what type of smg is best").weapon == nil && read("burst fire smg").weapon == nil && read("level 46 smg").weapon == nil, "and everyday words are no names")
    check(most(read("aim fast")) == [.handling], "“aim fast” is about aiming, not about running")
    let aiming = ["aim speed", "ADS speed", "fast ADS", "quick to ADS", "fast handling", "schnelles ADS", "schnell im Visier"].filter { most(read($0)) != [.handling] }
    check(aiming.isEmpty && most(read("speed")) == [.mobility] && most(read("bullet speed")) == [.range] && read("fast reload").understood.isEmpty, "other words for it, and other kinds of speed \(aiming)")
    check(read("mehr Munition").wish.must == ["large-magazine"] && read("schnell und mehr Munition").wish.must == ["large-magazine"], "Munition is a map, but also ammo")
    check(["with a supressor", "surpressor", "schallgedämpft", "Schalldämfer", "Schalldaempfer"].allSatisfy { read($0).wish.must == ["suppressor"] }, "however it is spelled")
    check(read("asdf").understood.isEmpty && read("").understood.isEmpty && read(", . !").understood.isEmpty, "nonsense is not understood, and that can be said")

    print("no, or, and, but")
    func parts(_ text: String) -> [Set<String>] { let w = read(text).wish; return [w.must, w.never.union(w.without)] }
    check(parts("quiet but no scope") == [["suppressor"], ["scope"]] && parts("no laser, suppressor") == [["suppressor"], ["laser"]] && parts("no visible laser") == [[], ["visible-laser"]] && parts("no scope, quiet") == [["suppressor"], ["scope"]], "“no” only turns around what follows it in the same thought")
    check(parts("no laser or scope") == [[], ["laser", "scope"]] && parts("ohne Laser und Zielfernrohr") == [[], ["laser", "scope"]] && parts("no suppressor or laser") == [[], ["suppressor", "laser"]], "over an “or” it goes on")
    check(parts("I don't want a scope") == [[], ["scope"]] && parts("kein Laser mit Schalldämpfer") == [["suppressor"], ["laser"]], "don't, kein … mit")
    let wished = ["No recoil and a suppressor", "I want a no recoil and silent M4", "kein Rückstoß und Schalldämpfer", "low recoil and suppressor", "without recoil and a suppressor"].filter { !(parts($0) == [["suppressor"], []] && most(read($0)).contains(.accuracy)) }
    check(wished.isEmpty, "“no recoil and …” wishes for what comes after it \(wished)")
    check(parts("no laser and suppressed") == [["suppressor"], ["laser"]] && parts("kein Laser und leise") == [["suppressor"], ["laser"]] && parts("ohne Laser und leise") == [["suppressor"], ["laser"]] && parts("no laser and a big mag") == [["large-magazine"], ["laser"]], "“no laser and …” too")
    let ruled = ["Schalldämpfer brauche ich nicht", "suppressor isn't needed", "not with a suppressor", "nicht mit Schalldämpfer", "I don't want to play with a suppressor", "suppressor? no, thanks", "neither a suppressor"].filter { parts($0) != [[], ["suppressor"]] }
    check(ruled == ["suppressor? no, thanks"], "a “no” behind the word, or far before it \(ruled)")
    check(parts("weder Laser noch Zielfernrohr") == [[], ["laser", "scope"]] && parts("neither a scope nor a suppressor") == [[], ["scope", "suppressor"]] && parts("no laser, scope or suppressor") == [[], ["laser", "scope", "suppressor"]] && parts("kein Laser, Zielfernrohr oder Zweibein") == [[], ["laser", "scope", "bipod"]], "neither, weder, and a list with commas")
    check(parts("no laser, I want a suppressor or a bipod") == [["suppressor", "bipod"], ["laser"]], "but a new sentence is no list")
    check(most(read("Range doesn't matter, fast")) == [.mobility, .handling] && read("Reichweite ist egal").understood.isEmpty && read("schnell muss sie nicht sein").understood.isEmpty && read("recoil doesn't matter").understood.isEmpty && read("egal wie schnell").understood.isEmpty, "what does not matter is no wish")
    check(most(read("low recoil, no laser, long range")) == [.accuracy, .range] && most(read("no laser, fast")) == [.mobility, .handling] && most(read("no laser and fast")) == [.mobility, .handling], "and nothing that was wished for gets lost")

    print("words that only look alike")
    check(read("close range smg").understood == ["close range"] && read("short range").understood == ["close range"] && read("auf kurze Reichweite").understood == ["close range"] && read("M4 for close quarters").understood == ["close range"], "close range is not long range")
    check((read("mid range").wish.weights[.range] ?? .none).rawValue < BuildWish.Weight.most.rawValue && read("long range").understood == ["long range"], "nor is mid range")
    check(!read("fast smg for farming camos").understood.contains("long range") && !read("best M4 for controller").understood.contains("steady") && read("genauso schnell wie die M4").understood == ["fast"], "farming, controller, genauso")
    check(WishReader.wish(for: "double-kill").never == ["small-magazine"], "for double kills no small magazine")
    check(parts("small magazine") == [[], []] && parts("kleines Magazin") == [[], []] && parts("big magazine") == [["large-magazine"], []] && !read("leicht zu kontrollieren").understood.contains("fast on your feet"), "a small magazine is no large one")
    check(read("Astaroth for mounted kills").wish.must.isEmpty && read("with a bipod").wish.must == ["bipod"], "mounted kills need no bipod")

    print("kept until the next start")
    var full = read("fast, no laser, suppressor, no scope").wish; full.atLeast = [.handling: 50]; full.keep = ["x"]; full.ifPossible = ["bipod"]
    check(try! JSONDecoder().decode(BuildWish.self, from: JSONEncoder().encode(full)) == full, "a wish written down and read again is the same")

    print("from a sentence to a weapon")
    var profile = player(); for weapon in data.weapons { profile.weapons[weapon.id] = state(weapon.maxLevel) }
    let career = Career(data: data, profile: profile), maker = BuildMaker(weapon: data.weapon("han-86")!, career: career)!
    let quiet = maker.best(c.wish)!, loud = maker.best(read("Han 86 long range").wish)!
    print("      ", quiet.attachments.compactMap(data.partName), quiet.bars)
    check(quiet.attachments.contains { ["fss-is300", "fss-is40", "xrk-mil-tac-suppressor", "han-86-silenced-413mm"].contains($0) }, "it has a suppressor")
    check(loud.bars[1] >= 70, "long range reaches \(loud.bars[1])")
    let bare = data.weapons.filter { !$0.slots.isEmpty }.filter { weapon in BuildMaker(weapon: weapon, career: career)!.best(a.wish)?.attachments.contains { data.attachment($0)?.slot == "laser" } ?? true }
    check(bare.isEmpty, "“no laser” means none, on every weapon \(bare.map(\.name))")
    let mosin = BuildMaker(weapon: data.weapon("mosin-nagant")!, career: career)!.best(read("Mosin mit Zoom").wish)
    check(mosin?.attachments.contains { data.attachment($0)?.traits?.contains("scope") == true } == true, "a Mosin-Nagant with a scope is no impossible wish: \(mosin?.attachments.compactMap(data.partName) ?? [])")

    print("from a camo task to a weapon")
    // Every firearm with its own tasks, at the level where they open.
    var none: [String] = [], wrong: [String] = []
    for weapon in data.weapons where !weapon.slots.isEmpty {
        let group = data.weaponClass(of: weapon)
        for (level, task) in weapon.special.map({ ($0.level ?? weapon.maxLevel, $0.task) }) + [(weapon.maxLevel, group.platinum), (weapon.maxLevel, group.harmonic)] {
            let now = Career(data: data, profile: player([weapon.id: level]))
            let wish = WishReader.wish(for: task.kind)
            guard let build = BuildMaker(weapon: weapon, career: now)?.best(wish) else {
                // Then the app has to say how to get the first one.
                if !wish.must.allSatisfy({ now.quickest($0, for: weapon) != nil }) { none.append("\(weapon.id) \(task.kind ?? "-") at \(level)") }
                continue
            }
            let traits = Set(build.attachments.flatMap { data.attachment($0)?.traits ?? [] })
            for (kind, trait) in [("suppressed", "suppressor"), ("akimbo", "akimbo"), ("grenade-launcher", "launcher")] where task.kind == kind && !traits.contains(trait) { wrong.append("\(weapon.id) \(kind)") }
            if !build.attachments.allSatisfy({ now.isUnlocked($0, on: weapon) }) { wrong.append("\(weapon.id): locked parts") }
        }
    }
    check(none.isEmpty, "every task of every weapon gets a build, or the way to the part that is missing \(none)")
    check(wrong.isEmpty, "with what the task asks for, and only with what is unlocked \(wrong)")
}
