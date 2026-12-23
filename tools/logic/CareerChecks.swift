import Foundation

func day(_ text: String) -> Date {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter.date(from: text)!
}

/// A profile at the highest player level, so nothing is locked unless a check wants it.
func player(level: Int? = 55, prestige: Int = 0, classic: Bool = false, _ weapons: [String: Int] = [:]) -> Profile {
    var profile = Profile(name: "Test")
    profile.level = level; profile.prestige = prestige; profile.classic = classic
    for (id, level) in weapons { profile.weapons[id] = state(level) }
    return profile
}

func state(_ level: Int, _ counts: [String: Int] = [:], done: Set<String> = []) -> WeaponState {
    var state = WeaponState()
    state.level = level; state.best = level; state.counts = counts; state.done = done
    return state
}

func testCareer() {
    print("data")
    check(data.weapons.count == 37 && data.weapons.filter { $0.season == 0 }.count == 33, "37 weapons, 33 of them from launch")
    check(data.weapons.allSatisfy { $0.special.count == 3 && [0, 8].contains($0.military.count) }, "each has 3 special camos and 8 Military steps, or none if nobody knows their levels")
    check(data.weapons.allSatisfy { weapon in weapon.special.contains { $0.level == weapon.maxLevel } }, "one special camo opens at the highest level")
    let han = data.weapon("han-86")!
    check(han.military == [10, 18, 25, 34, 42, 50, 57, 65] && han.special.map(\.level) == [25, 46, 72], "Han 86 as Activision prints it")
    check(han.special[2].task.killsLeft(after: 0) == 45, "15 times 3 kills without dying are 45 kills")
    check(Stats.names.count == 5 && han.stats?.list == [27, 49, 55, 58, 62], "its five bars")
    check(han.damage?.amount(at: 20) == 23 && han.damage?.amount(at: 32) == 23 && han.damage?.amount(at: 40) == 19, "its damage by distance")
    let tunings = data.tunings(of: han)
    check(tunings.first?.patch.date == "2026-12-14" && tunings.first?.changes.contains { $0.name == "Damage to head" && $0.before == "1.3" && $0.after == "1.35" && $0.better == true } == true, "its last tuning: hits to the head count 1.35 instead of 1.3")
    check(tunings.map(\.patch.date) == tunings.map(\.patch.date).sorted(by: >), "newest tuning first")

    let tasks = data.weapons.flatMap { $0.special.map(\.task) } + data.classes.flatMap { [$0.platinum, $0.harmonic] } + data.stages.compactMap(\.task)
    check(han.special[1].task.what == "Kills with a suppressor" && han.special[1].task.unit(after: 31) == "to go", "what has to be done, without how often: \(han.special[1].task.what)")
    check(han.special[2].task.what == "3 kills without dying" && han.special[2].task.unit(after: 0) == "times to go" && han.special[2].task.unit(after: 14) == "time to go", "one time can be more than one kill: \(han.special[2].task.what)")
    let clumsy = tasks.filter { task in task.what.hasPrefix("Get") || task.what.contains("  ") || (task.amount ?? 0) > 1 && task.what.range(of: "\\b\(task.amount!)\\b", options: .regularExpression) != nil || task.what.first?.isLowercase == true }
    check(clumsy.isEmpty, "that reads well for all \(tasks.count) tasks \(clumsy.map(\.what))")

    print("ladder")
    var profile = player(["han-86": 58])
    func career() -> Career { Career(data: data, profile: profile) }
    func rung(_ id: String) -> Rung { career().ladder(han).first { $0.id == id }! }
    check(career().ladder(han).count == 14, "14 steps")
    check(rung("military-7").isDone && rung("military-8").state == .locked(.level(65)), "level 58: Military 7 done, 8 comes at 65")
    // A new weapon whose Military levels nobody knows yet.
    let gaps = try! GameData { name in
        let body = try Data(contentsOf: folder.appendingPathComponent(name))
        guard name == "weapons/smg.json", var file = try JSONSerialization.jsonObject(with: body) as? [String: Any], var list = file["weapons"] as? [[String: Any]] else { return body }
        for i in list.indices { list[i]["military"] = [Int]() }
        file["weapons"] = list
        return try JSONSerialization.data(withJSONObject: file)
    }
    let csg = gaps.weapon("csg-35")!
    func ladder(_ level: Int) -> [Rung] { Career(data: gaps, profile: player(["csg-35": level])).ladder(csg) }
    check(ladder(csg.maxLevel - 1)[0].state == .locked(.unconfirmed), "unknown Military levels are not claimed")
    check(ladder(csg.maxLevel).prefix(8).allSatisfy(\.isDone), "but at the highest level they are all there")
    check(rung("stormwave").state == .open(count: 0) && rung("red").state == .locked(.level(72)), "Stormwave is open, Red opens at 72")
    profile.weapons["han-86"]!.counts["stormwave"] = 31
    check(career().lamps(han) == [1, 1, 1, 1, 1, 1, 1, 0, 0, 0.62, 0, 0, 0, 0], "as lamps: seven are on, and one as far as its task: \(career().lamps(han))")
    profile.weapons["han-86"]!.counts["stormwave"] = nil
    check(rung("gold").state == .locked(.steps(done: 7, of: 11)), "Gold waits for 11 steps, 7 are done")
    profile.weapons["han-86"]!.done = ["smoke", "stormwave", "red"]; profile.weapons["han-86"]!.level = 72; profile.weapons["han-86"]!.best = 72
    check(rung("gold").state == .open(count: 0), "all eleven done: Gold is open")
    check(rung("platinum").state == .locked(.steps(done: 11, of: 12)), "Platinum waits for Gold")
    profile.weapons["han-86"] = state(5, done: ["gold"])
    check(career().ladder(han).prefix(12).allSatisfy(\.isDone), "Gold ticked: everything below it counts as done, whatever the level says")
    check(rung("platinum").state == .locked(.gold(have: 1, need: 8)), "Platinum needs 8 gold assault rifles")
    for weapon in data.weapons(in: data.weaponClass("ar")!).prefix(8) { profile.weapons[weapon.id] = state(60, done: ["gold"]) }
    check(rung("platinum").state == .open(count: 0) && rung("harmonic-break").state == .locked(.platinum(have: 0, need: 33)), "with 8 it is open, Harmonic Break needs 33 Platinum")
    profile.weapons["cronen-osprey"] = state(60, done: ["gold"]); profile.weapons[data.weapons(in: data.weaponClass("ar")!)[7].id] = nil
    check(rung("platinum").state == .open(count: 0), "seven from the release and the Cronen Osprey are eight")
    profile.countsSeasons = false; check(rung("platinum").state == .locked(.gold(have: 7, need: 8)), "unless the player says that later weapons do not count")
    profile.countsSeasons = true

    print("what a finished camo proves")
    profile = player([:]); profile.weapons["han-86"] = state(12, done: ["smoke", "stormwave", "red"])
    check(rung("military-8").isDone && rung("gold").state == .open(count: 0), "Red opens at 72, so whoever has it had every Military camo, whatever the level says now")
    profile = player([:]); profile.weapons["han-86"] = WeaponState(); profile.weapons["han-86"]!.done = ["gold"]
    check(career().isEntered(han) && career().reached(han) == 72, "one tap on Gold is enough to enter a weapon")
    profile.weapons["han-86"] = state(60, ["stormwave": 50]); check(rung("stormwave").isDone, "a counter that is full is done, also when an update has lowered the amount")
    profile = player([:]); profile.counts = ["mercurial-drift": 250, "harmonic-all": 33]; check(career().mastery?.id == "polyatomic-reforged", "the same for the mastery camos")

    print("Weapon Prestige")
    profile = player(["han-86": 1]); profile.weapons["han-86"]!.best = 72; profile.weapons["han-86"]!.prestige = 1
    check(rung("military-8").isDone && rung("smoke").state == .locked(.level(25)), "level 1 again: finished camos stay, open tasks need the level again")

    print("locked or not")
    let axion = data.weapon("axion")!, osprey = data.weapon("cronen-osprey")!
    profile = player(level: 51); check(career().access(axion) == .locked(level: 52), "level 51: the Axion opens at 52")
    profile.level = 52; check(career().access(axion) == .open, "level 52: open")
    profile = player(level: nil); check(career().access(axion) == .unknown, "level unknown: nobody guesses")
    profile = player(level: 3, prestige: 2); check(career().access(axion) == .open, "Regular prestige keeps everything open")
    profile = player(level: 3, prestige: 2, classic: true); check(career().access(axion) == .locked(level: 52), "Classic locks it again")
    profile = player(level: 511); check(career().prestige == 10 && career().access(axion) == .open, "a level above 55 is Prestige Master")
    profile.level = 11; check(career().prestige == 0 && career().access(axion) == .locked(level: 52), "and after a slip everything is as before")
    profile = player(level: 55); profile.weapons["axion"] = state(10); profile.weapons["axion"]!.access = .locked; check(career().access(axion) == .locked(level: 0), "locked by hand: no level opens it")
    profile = player(level: 3, prestige: 2, classic: true)
    profile.weapons["axion"] = state(10); profile.weapons["axion"]!.access = .open; check(career().access(axion) == .open, "a token opens it by hand")
    check(career().access(osprey) == .unknown, "a battle pass weapon: only its owner knows"); profile.weapons["cronen-osprey"] = state(4)
    check(career().access(osprey) == .open, "whoever entered its level owns it, even after a Classic prestige")

    print("what a weapon can do")
    let can = { (kind: String, id: String) in career().canDo(kind, with: data.weapon(id)!) }
    check(!can("longshot", "zlr-talonhawk") && !can("suppressed", "pila") && !can("akimbo", "han-86") && !can("quickscope", "m4") && !can("suppressed", "zlr-talonhawk"), "no longshots with a knife, no suppressor on a launcher")
    check(can("akimbo", "sang-9mm") && can("suppressed", "m4") && can("longshot", "pila") && can("jumping", "zlr-talonhawk") && can("quickscope", "signal-50") && can("double-kill", "pila"), "but what it can do")
    check(data.weapons.allSatisfy { weapon in weapon.special.allSatisfy { $0.task.kind.map { career().canDo($0, with: weapon) } ?? true } }, "every weapon can do its own tasks")

    print("100 percent")
    profile = player(level: 0); profile.level = nil
    check(career().overall == 0, "a new profile is at 0")
    for weapon in data.weapons.prefix(33) { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["harmonic-break"]) }
    let camos = { career().parts.first { $0.id == "camos" }! }
    check(career().hasDivergence && camos().count == "\(33 * 14 + 1) of \(33 * 14 + 4)", "33 weapons up to Harmonic Break bring Divergence: \(camos().count ?? "-")")
    check(career().mastery?.id == "mercurial-drift", "then Mercurial Drift comes first")
    profile.done = ["mercurial-drift"]; check(career().mastery?.id == "polyatomic-reforged", "and Polyatomic Reforged after it")
    profile.done.formUnion(["polyatomic-reforged", "orion-reforged"]); check(camos().share == 1 && career().mastery == nil, "all three: camos are at 100 percent")
    let before = career().overall
    for weapon in data.weapons.suffix(4) { profile.weapons[weapon.id] = state(1) }
    check(career().overall == before, "weapons beyond the 33 never lower the number")
    check(career().parts.allSatisfy { (0...1).contains($0.share) }, "no part is above 100 percent")
    // A new weapon, with more levels than any other, while not every one of the 33 is at its end.
    let more = try! GameData { name in
        let body = try Data(contentsOf: folder.appendingPathComponent(name))
        guard name == "weapons/ar.json", var file = try JSONSerialization.jsonObject(with: body) as? [String: Any], var list = file["weapons"] as? [[String: Any]] else { return body }
        var new = list[0]
        new["id"] = "new-one"; new["name"] = "New One"; new["maxLevel"] = 99; new["season"] = 2
        list.append(new)
        file["weapons"] = list
        return try JSONSerialization.data(withJSONObject: file)
    }
    var falls = 0, dice = Dice(state: 3)
    for _ in 0..<40 {
        profile = player([:]); for weapon in data.weapons where Bool.random(using: &dice) { profile.weapons[weapon.id] = state(Int.random(in: 1...weapon.maxLevel, using: &dice)) }
        let now = career().overall
        if Career(data: more, profile: profile).overall < now { falls += 1 }
        for weapon in data.weapons { var one = profile; one.weapons[weapon.id] = state(min(weapon.maxLevel, (profile.weapons[weapon.id]?.level ?? 0) + 1)); if Career(data: data, profile: one).overall < now { falls += 1 } }
    }
    check(falls == 0, "neither a new weapon nor a level gained ever lowers the number")

    print("files of older and newer builds")
    let odd = try! JSONDecoder().decode(Profile.self, from: Data(#"{"name":"x","level":-4,"prestige":99,"weapons":{"han-86":{"level":99999,"counts":{"red":-7}}},"goal":{"later":{}},"dailies":[{"new":{}}],"done":["a"],"missed":["a","b"]}"#.utf8))
    check(odd.level == 1 && odd.prestige == 10 && odd.weapons["han-86"]!.level == 1000 && odd.weapons["han-86"]!.counts["red"] == 0, "absurd numbers are corrected")
    check(odd.goal == .closest && odd.dailies.isEmpty && odd.missed == ["b"], "an unknown goal is dropped, a tick wins over missed")
    var full = player(["han-86": 58]); full.goal = .platinum(group: "ar"); full.dailies = [.kind("headshot"), .wins, .group("smg")]
    let encoder = JSONEncoder(), decoder = JSONDecoder()
    check(try! decoder.decode(Profile.self, from: encoder.encode(full)) == full, "written and read again it is the same")
}
