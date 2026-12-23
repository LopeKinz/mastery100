import Foundation

func testWishes() {
    print("understanding single words")
    // Without the network, which is measured in SentenceChecks.swift: it learns from what these rules say.
    func read(_ text: String) -> WishReader.Reading { WishReader.readWords(text, data: data).reading }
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
    // Sentence, parts that have to be there, parts and slots that must not. A wish turned into its opposite is the worst mistake.
    let can: Set = ["suppressor"], table: [(String, Set<String>, Set<String>)] = [
        // Behind the word, far before it, or alone in the next thought.
        ("Schalldämpfer brauche ich nicht", [], can), ("suppressor isn't needed", [], can), ("not with a suppressor", [], can), ("nicht mit Schalldämpfer", [], can), ("I don't want to play with a suppressor", [], can),
        ("suppressor? no, thanks", [], can), ("scope: no, suppressor: yes", can, ["scope"]), ("Schalldämpfer ja, Zielfernrohr nein", can, ["scope"]), ("cannot use a scope", [], ["scope"]), ("niemals ein Zielfernrohr", [], ["scope"]),
        ("Zielfernrohr brauche ich keins", [], ["scope"]), ("remove the scope and make it faster", [], ["scope"]), ("take off the suppressor", [], can), ("take the suppressor off", [], can), ("anything but a scope", [], ["scope"]), ("i hate scopes", [], ["scope"]),
        ("non-suppressed fast build", [], can), ("alles außer Zielfernrohr", [], ["scope"]), ("weg mit dem Laser", [], ["laser"]), ("enemies should not see my laser", [], ["visible-laser"]), ("Gegner sollen meinen Laser nicht sehen", [], ["visible-laser"]), ("laser that is not visible", [], ["visible-laser"]), ("unsichtbarer Laser", [], ["visible-laser"]),
        ("Verzicht auf Zielfernrohr", [], ["scope"]), ("drop the suppressor", [], can), ("unsuppressed m4", [], can), ("scopeless", [], ["scope"]), ("suppressor-free", [], can), ("Schalldämpfer statt Laser", can, ["laser"]), ("scope rather than laser", ["scope"], ["laser"]),
        // Lists.
        ("weder Laser noch Zielfernrohr", [], ["laser", "scope"]), ("neither a scope nor a suppressor", [], ["scope", "suppressor"]), ("no laser, scope or suppressor", [], ["laser", "scope", "suppressor"]), ("no laser, scope, or suppressor", [], ["laser", "scope", "suppressor"]),
        ("I don't want a scope, laser, or bipod", [], ["scope", "laser", "bipod"]), ("ohne Laser, Zielfernrohr und Schalldämpfer", [], ["laser", "scope", "suppressor"]), ("without laser, scope and suppressor", [], ["laser", "scope", "suppressor"]),
        ("kein Laser, Zielfernrohr oder Zweibein", [], ["laser", "scope", "bipod"]), ("no scope or silencer", [], ["scope", "suppressor"]), ("without scope and silencer", [], ["scope", "suppressor"]), ("laser and suppressor not needed", [], ["laser", "suppressor"]),
        ("no laser, I want a suppressor or a bipod", ["suppressor", "bipod"], ["laser"]), ("neither fast nor silent", [], can),
        ("avoid scopes and lasers", [], ["scope", "laser"]), ("I don't want a scope, a laser, and a bipod", [], ["scope", "laser", "bipod"]), ("no laser/scope", [], ["laser", "scope"]), ("ohne Zielfernrohr und dafür Schalldämpfer", can, ["scope"]),
        ("no scope, suppressor or big magazine would be nice", ["suppressor", "large-magazine"], ["scope"]), ("kein Laser, Schalldämpfer oder großes Magazin wäre super", ["suppressor", "large-magazine"], ["laser"]),
        // A "no" that is none.
        ("no doubt a suppressor", can, []), ("nicht nur leise sondern auch schnell", can, []), ("not just a suppressor, also a big mag", ["suppressor", "large-magazine"], []), ("why not a suppressor", can, []), ("ohne Schalldämpfer geht nichts", can, []),
        ("Schalldämpfer damit ich nicht auf dem Radar bin", can, []), ("no problem with a laser", [], []), ("suppressor isn't a must", [], []), ("ob Schalldämpfer oder nicht ist egal", [], []), ("no muzzle flash", [], []), ("not loud", can, []),
        // What only looks like a "no" to the word before.
        ("suppressor no optic", can, ["optic"]), ("suppressor without a grip", can, ["underbarrel", "rear-grip"]), ("Schalldämpfer ohne Visier", can, ["optic"]), ("big mag no optic", ["large-magazine"], ["optic"]), ("big mag without slowing me down", ["large-magazine"], []),
        ("großes Magazin damit ich nicht nachladen muss", ["large-magazine"], []), ("scope with no glint", ["scope"], []), ("scope not thermal", ["scope"], ["thermal"]), ("suppressor so I don't show up on radar", can, []), ("Schalldämpfer nicht vergessen", can, []),
        ("don't forget the suppressor", can, []), ("suppressor that doesn't slow me down", can, []), ("Schalldämpfer rest ist egal", can, []), ("suppressor no flash", can, []),
        // Twice no is a yes, twice the same is once.
        ("nicht ohne Schalldämpfer", can, []), ("never without a suppressor", can, []), ("no grenade launcher", [], ["launcher"]), ("without a grenade launcher, fast", [], ["launcher"]), ("no scope zoom", [], ["scope"]), ("no silent suppressor", [], can), ("kein Zielfernrohr mit Zoom", [], ["scope"]), ("grenade launcher", ["launcher"], []),
        // Either will do.
        ("I don't care about the suppressor", [], []), ("Schalldämpfer ist mir egal", [], []), ("suppressor doesn't matter", [], []), ("with or without suppressor", [], []), ("mit oder ohne Schalldämpfer", [], []), ("suppressor egal, aber schnell", [], []),
        // Whole slots, and the attachment that is called No Stock.
        ("fast, no grip", [], ["underbarrel", "rear-grip"]), ("no foregrip", [], ["underbarrel"]), ("iron sights", [], ["optic"]), ("kein Visier", [], ["optic"]), ("fast, no stock", [], []), ("with a grip and a stock", [], []), ("no big mag", [], ["large-magazine"])
    ]
    let misread = table.filter { parts($0.0) != [$0.1, $0.2] }.map { "\($0.0) => \(parts($0.0))" }
    check(misread.isEmpty, "\(table.count) ways to want a part or to rule it out \(misread)")
    check(read("fast, no stock").wish.ifPossible == ["no-stock"] && read("schnell ohne Schaft").wish.ifPossible == ["no-stock"] && !read("steady, no apex").wish.apex && read("steady, no apex").understood == ["steady", "no apex"], "no stock is an attachment, no apex is none")
    let bars: [(String, Set<Bar>)] = [("speed instead of accuracy", [.mobility]), ("range over mobility", [.range]), ("Tempo statt Präzision", [.mobility]), ("lieber schnell als genau", [.mobility, .handling]), ("fast, no matter the recoil", [.mobility, .handling]), ("long range no matter the mobility", [.range]),
                                       ("not fast enough", [.mobility, .handling]), ("mein M4 ist nicht schnell genug", [.mobility, .handling]), ("not enough range", [.range]), ("shoots like a laser", [.accuracy]), ("recoil is not a problem", []), ("weniger Rückstoß", [.accuracy]), ("schade", []),
                                       ("recoill", [.accuracy]), ("schnel", [.mobility, .handling]), ("acurate", [.accuracy])]
    let bent = bars.filter { most(read($0.0)) != $0.1 }.map { "\($0.0) => \(read($0.0).understood)" }
    check(bent.isEmpty, "one thing rather than another, complaints, and one wrong letter \(bent)")
    let hurried = ["fast no apex", "schnell ohne Visier", "fast smg without a stock", "fast because I don't camp", "fast, no grip", "fast with a suppressor no optic", "remove the scope and make it faster"].filter { most(read($0)) != [.mobility, .handling] }
    check(hurried.isEmpty && most(read("long range ohne Optik")) == [.range], "and the wish before it stays \(hurried)")
    check(most(read("Range doesn't matter, fast")) == [.mobility, .handling] && read("Reichweite ist egal").understood.isEmpty && read("schnell muss sie nicht sein").understood.isEmpty && read("recoil doesn't matter").understood.isEmpty && read("egal wie schnell").understood.isEmpty, "what does not matter is no wish")
    check(read("recoil is not important").understood.isEmpty && read("Rückstoß ist nicht wichtig").understood.isEmpty && read("I don't care about recoil, fast").understood == ["fast"] && read("doesn't matter how fast it is, steady").understood == ["steady"] && read("nicht schnell oder ruhig").understood.isEmpty && read("no laser or fast").understood == ["no laser", "fast"], "not even recoil")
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
