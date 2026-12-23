import Foundation

func testPlanner() {
    print("what to play next")
    let now = day("2026-12-22 20:00"), today = Planner.day(now)
    var profile = Profile(name: "Test")
    func planner(_ passed: Set<String> = []) -> Planner {
        var copy = profile
        for id in passed { copy.passed[id] = today }
        return Planner(career: Career(data: data, profile: copy), now: now)
    }
    func play(_ passed: Set<String> = []) -> Planner.Suggestion? { if case .play(let s) = planner(passed).answer { return s } else { return nil } }
    func question() -> Planner.Question? { if case .ask(let q) = planner().answer { return q } else { return nil } }
    func task(_ s: Planner.Suggestion?) -> String? { if case .task(let id, _, _, _, _)? = s?.step { return id } else { return nil } }
    func levels(_ s: Planner.Suggestion?) -> Int? { if case .levels(let to, _)? = s?.step { return to } else { return nil } }

    check(question() == .weapon, "nothing entered: it asks for a weapon")
    profile = player(level: nil, ["han-86": 58]); check(question() == .level, "level missing: it asks instead of guessing")
    profile = player(level: 51, ["axion": 40]); check(question() == .locked(weapon: "axion"), "a locked weapon is never suggested, and it can be said that it is open")
    profile = player(level: 51, ["axion": 40, "han-86": 58]); check(play()?.weapon.id == "han-86", "the open one is")

    profile = player([:]); profile.weapons["han-86"] = state(58, ["stormwave": 31], done: ["smoke"])
    check(task(play()) == "stormwave" && play()?.step.killsLeft == 19 && play()?.reason == .closestToGold, "Han 86: 19 suppressed kills for Stormwave")
    profile.weapons["m4"] = state(20); check(play()?.weapon.id == "han-86", "the weapon closest to Gold goes first, not the one that was entered last")
    check(play(["han-86"])?.weapon.id == "m4" && play(["han-86"])?.reason == .closestOfOthers, "Other gun: the M4, and nobody claims that it is the closest of all")
    if case .ask(let nothing) = planner(["han-86", "m4"]).answer { check(nothing == .later, "every one passed over: start over") } else { check(false, "every one passed over") }
    profile.later["han-86"] = today; check(play()?.weapon.id == "m4", "Not today: gone until tomorrow")
    profile.later["han-86"] = "2026-12-21"; check(play()?.weapon.id == "han-86", "and back the day after")

    print("least work, counted in kills")
    profile = player([:]); profile.weapons["han-86"] = state(72, ["stormwave": 0, "smoke": 0, "red": 8])
    // Smoke: 20 kills, Red: 7 times 3 = 21, Stormwave: 50
    check(["smoke", "red"].contains(task(play()) ?? ""), "20 mounted kills or 7 times 3, not the 50 suppressed ones: \(task(play()) ?? "-")")
    profile.dailies = [.kind("without-dying")]; profile.dailiesDay = today
    check(play()!.also.contains { $0.text == "Daily: Without dying" }, "a daily that the suggested kills can move as well is named")
    check(play()!.also.contains { $0.text == "50 kills with a suppressor" }, "what counts along says what it asks for: \(play()!.also.map(\.text))")
    // 22 December, 23:40 in Los Angeles, is already the 23rd in Europe.
    check(Planner.gameDay(day("2026-12-23 07:40")) == "2026-12-22" && Planner.day(day("2026-12-23 07:40"), zone: TimeZone(identifier: "Europe/Berlin")!) == "2026-12-23", "dailies last until midnight in Los Angeles")
    profile.dailiesDay = "2026-12-21"; check(!play()!.also.contains { $0.sort == .daily }, "dailies of yesterday no longer count")
    profile.weapons["han-86"]!.counts["red"] = 0; profile.dailiesDay = today
    check(task(play()) == "smoke", "a daily does not outweigh 25 more kills")

    print("levels only if there is nothing to count")
    profile = player([:]); profile.weapons["han-86"] = state(20)
    check(levels(play()) == 25, "level 20, no task open yet: next is level 25")
    profile.weapons["han-86"] = state(60, done: ["smoke", "stormwave"]); check(levels(play()) == 65, "tasks done, Red still locked: level 65")
    profile.weapons["han-86"] = state(25); check(task(play()) == "smoke", "at 25 the first task goes before levels")

    print("goals")
    profile = player([:]); profile.weapons["han-86"] = state(72, done: ["smoke", "stormwave", "red"]); profile.weapons["rezi-12"] = state(30)
    check(task(play()) == "gold", "eleven steps done: Gold")
    profile.goal = .gold(weapon: "rezi-12"); check(play()?.weapon.id == "rezi-12" && play()?.reason == .goal("Gold"), "a chosen weapon goes first")
    profile.goal = .platinum(group: "ar"); check(task(play()) == "gold" && play()?.reason == .because("8 gold assault rifles open Platinum"), "Platinum for assault rifles: first 8 gold ones")
    for weapon in data.weapons(in: data.weaponClass("ar")!).prefix(8) { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["gold"]) }
    check(task(play()) == "platinum" && play()?.step.killsLeft == 50, "then 50 headshots")
    profile.goal = .mastery; check(play()?.reason == .because("Divergence opens the mastery camos"), "mastery camos wait for Divergence")
    for weapon in data.weapons.prefix(33) { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["harmonic-break"]) }
    check(task(play()) == "mercurial-drift", "with Divergence: Mercurial Drift")
    profile.goal = .gold(weapon: "han-86"); check(question() == .allDone || play() != nil, "a goal that is reached does not end in an error")
    profile = player([:]); profile.weapons["han-86"] = state(72, ["smoke": 5]); profile.goal = .level; profile.dailies = [.kind("suppressed")]; profile.dailiesDay = today
    check(task(play()) == "stormwave" && play()?.reason == .dailies, "goal level: the daily decides")
    profile.dailies = []; check(play()?.reason == .mostAtOnce, "goal level without dailies: what moves the most, and it says so")

    print("what is missing is asked for")
    profile = player(["han-86": 58]); profile.goal = .gold(weapon: "axion"); check(question() == .goal(weapon: "axion"), "Gold on a weapon that was never entered: how far is it?")
    profile.level = 20; if case .because(let words)? = play()?.reason { check(words.contains("opens at level 52"), "it is still locked: \(words)") } else { check(false, "a locked goal says so") }
    profile = player([:]); profile.weapons["han-86"] = state(72, done: ["gold"])
    check(question() == .more("Platinum for assault rifles opens with 7 more gold ones."), "one gold weapon is not the end: \(String(describing: question()))")
    profile.goal = .platinum(group: "smg"); profile.weapons["vel-46"] = state(60, done: ["gold"]); check(question() == .goalClass("Platinum for SMGs opens with 4 more gold ones."), "and the goal says which class")
    profile.weapons["han-86"] = state(58); check(question() == .goalClass("Platinum for SMGs opens with 4 more gold ones."), "also while other weapons have open tasks")
    profile = player(level: 9, ["han-86": 58, "vel-46": 20]); profile.goal = .platinum(group: "smg")
    if case .because(let words)? = play()?.reason { check(words == "The VEL 46 opens at level 13. Until then the closest to Gold" && play()?.weapon.id == "han-86", words) } else { check(false, "a class that is locked says so") }
    profile = player(["han-86": 58, "m4": 20]); profile.weapons["m4"]!.access = .locked; profile.goal = .gold(weapon: "m4")
    if case .because(let words)? = play()?.reason { check(words == "The M4 is locked. Until then the closest to Gold", "locked by hand: no level is claimed") } else { check(false, "locked by hand") }
    profile = player([:]); for weapon in data.weapons where weapon.season == 0 { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["platinum"]) }; for weapon in data.weapons.filter({ $0.season == 0 }).prefix(3) { profile.weapons[weapon.id] = nil }
    check(question() == .more("Harmonic Break opens with 3 more Platinum weapons."), "30 times Platinum: \(String(describing: question()))")
    profile = player([:]); for weapon in data.weapons { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["harmonic-break"]) }
    check(task(play()) == "mercurial-drift", "after the last Harmonic Break the mastery camos come by themselves")
    profile.weapons["han-86"] = state(72); for goal in [Goal.divergence, .mastery] { profile.goal = goal; profile.done = ["mercurial-drift", "polyatomic-reforged", "orion-reforged"]; check(play()?.weapon.id == "han-86" && play()?.reason == .closestToGold, "a goal that is reached is no reason any more") }
    profile.goal = .closest; profile.done = []; profile.weapons["han-86"] = state(72, done: ["harmonic-break"])
    profile.done = ["mercurial-drift", "polyatomic-reforged", "orion-reforged"]; check(question() == .allDone, "and after them nothing is left")

    print("what moves along")
    func also(_ id: String, _ level: Int) -> [String] { profile = player([id: level]); return play()?.also.map(\.text) ?? [] }
    check(!also("axion", 69).contains { $0.contains("Miri") } && !also("rpg-8", 60).contains { $0.contains("killstreaks") }, "neither the grenade launcher nor killstreaks: that is another kill")
    profile = player(["zlr-talonhawk": 46]); profile.dailies = [.kind("longshot"), .kind("suppressed"), .kind("quickscope")]; profile.dailiesDay = today
    check(play()?.also.contains { $0.sort == .daily } == false, "no daily that the weapon cannot do: \(play()?.also.map(\.text) ?? [])")
    profile = player([:]); profile.weapons["han-86"] = state(72); profile.weapons["sang-9mm"] = state(data.weapon("sang-9mm")!.maxLevel); profile.goal = .level; profile.dailies = [.kind("akimbo")]; profile.dailiesDay = today
    check(play()?.weapon.id == "sang-9mm" && play()?.reason == .dailies, "a daily for akimbo goes to the SANG 9mm")
    profile.weapons["sang-9mm"] = nil; check(play()?.reason == .mostAtOnce, "and without it nobody claims that it moves")
    let hyeon = data.weapon("hyeon-burst")!, valen = data.operators!.operators.first { $0.id == "valen" }!
    profile = player([:]); profile.weapons[hyeon.id] = state(hyeon.maxLevel, done: Set(hyeon.special.map(\.id)).subtracting(["red-rain"]))
    let before = play()?.also.contains { $0.sort == .person } ?? true; profile.counts["operator-valen"] = 5
    check(task(play()) == "red-rain" && !before && play()!.also.contains { $0.text == "Operator \(valen.name): 15 left" }, "an operator only once the player has begun to count")
    profile = player(["han-86": 58]); let events = play()!.also.filter { $0.sort == .event }.count
    profile.done = ["event-war-on-christmas"]; profile.missed = ["event-resolution-kill"]; check(events > 0 && !play()!.also.contains { $0.sort == .event }, "an event that is done or missed moves no more")
    for group in data.classes { profile = player(Dictionary(uniqueKeysWithValues: data.weapons(in: group).map { ($0.id, 30) })); profile.goal = .platinum(group: group.id); if case .because(let words)? = play()?.reason, words.contains("sMG") || words.contains("lMG") || words.contains("weapons opens") || words.contains("1 gold") { check(false, words) } }

    print("what cannot be suggested")
    var unsure = 0
    for weapon in data.weapons where weapon.special.contains(where: { $0.standing == .conflict || $0.task.amount == nil }) {
        profile = player([:]); profile.weapons[weapon.id] = state(weapon.maxLevel)
        let bad = Set(weapon.special.filter { $0.standing == .conflict || $0.task.amount == nil }.map(\.id))
        if let id = task(play()), bad.contains(id) { failures += 1; print("  FAIL", weapon.name, id, "is not confirmed, but suggested") }
        unsure += bad.count
    }
    print("      \(unsure) special camos are not confirmed and never suggested")

    print("every weapon can be played up to Gold")
    var stuck: [String] = []
    for weapon in data.weapons where !weapon.special.contains(where: { $0.standing == .conflict || $0.task.amount == nil }) {
        profile = player([:]); profile.weapons[weapon.id] = state(1)
        var rounds = 0
        while rounds < 60, !Career(data: data, profile: profile).isDone("gold", on: weapon) {
            rounds += 1
            guard let step = play()?.step else { break }
            switch step {
            case .levels(let to, _): profile.weapons[weapon.id]!.level = to; profile.weapons[weapon.id]!.best = to
            case .task(let id, _, _, _, _): profile.weapons[weapon.id]!.done.insert(id)
            }
        }
        if !Career(data: data, profile: profile).isDone("gold", on: weapon) { stuck.append(weapon.name) }
    }
    check(stuck.isEmpty, "none gets stuck \(stuck)")

    print("events")
    check(data.events.allSatisfy { $0.end.standing != .unknown || $0.end.date == nil || $0.end.exact == nil }, "an event without a known end has no countdown")
    let sure = Moment(date: "2026-12-25", time: "10:00", zone: "America/Los_Angeles", standing: .official, note: nil)
    let guess = Moment(date: "2026-12-25", time: "10:00", zone: "America/Los_Angeles", standing: .oneSource, note: nil)
    let dayOnly = Moment(date: "2026-12-25", time: nil, zone: nil, standing: .official, note: nil)
    check(sure.exact == day("2026-12-25 18:00"), "10 in Los Angeles is 18 UTC")
    check(guess.exact == nil && dayOnly.exact == nil && dayOnly.latest != nil, "no countdown from one unofficial source or from a day alone")
}

/// Whatever a player has entered: the answer must never be impossible or untrue.
func testAnyProfile() {
    print("three thousand random players")
    let now = day("2026-12-22 20:00")
    var dice = Dice(state: 11), wrong: [String: Int] = [:], answers: [String: Int] = [:]
    func expect(_ ok: Bool, _ what: String) { if !ok { wrong[what, default: 0] += 1 } }
    func chance(_ one: Int) -> Bool { Int.random(in: 0..<one, using: &dice) == 0 }
    for _ in 0..<3_000 {
        var profile = player(level: chance(9) ? nil : Int.random(in: 1...(chance(6) ? 400 : 55), using: &dice), prestige: chance(2) ? 0 : Int.random(in: 1...10, using: &dice), classic: chance(3))
        for weapon in data.weapons where chance(chance(2) ? 3 : 9) {
            var one = state(Int.random(in: 1...weapon.maxLevel, using: &dice))
            if chance(4) { one.level = weapon.maxLevel; one.best = weapon.maxLevel }
            for camo in weapon.special { if chance(3) { one.done.insert(camo.id) } else if let amount = camo.task.amount { one.counts[camo.id] = Int.random(in: 0...amount, using: &dice) } }
            if chance(4) { one.done.insert(["gold", "gold", "platinum", "harmonic-break"].randomElement(using: &dice)!) }
            if chance(12) { one.access = chance(2) ? .open : .locked }
            if chance(12) { one.prestige = 1 }
            if chance(15) { profile.passed[weapon.id] = Planner.day(now) }
            if chance(15) { profile.later[weapon.id] = Planner.day(now) }
            profile.weapons[weapon.id] = one
        }
        profile.goal = [.closest, .closest, .gold(weapon: data.weapons.randomElement(using: &dice)!.id), .platinum(group: data.classes.randomElement(using: &dice)!.id), .divergence, .mastery, .level].randomElement(using: &dice)!
        if chance(2) { profile.dailies = (0..<3).map { _ in chance(4) ? .kills : .kind(data.kinds.randomElement(using: &dice)!.id) }; profile.dailiesDay = Planner.gameDay(now) }
        if chance(9) { profile.counts["platinum-all"] = Int.random(in: 0...37, using: &dice); profile.counts["harmonic-all"] = Int.random(in: 0...37, using: &dice) }
        profile.countsSeasons = !chance(4)
        let career = Career(data: data, profile: profile), planner = Planner(career: career, now: now)
        let entered = data.weapons.filter(career.isEntered), open = entered.filter { career.access($0) == .open }, usable = open.filter { profile.passed[$0.id] == nil && profile.later[$0.id] == nil }
        let work = usable.filter { !planner.steps($0, until: Career.harmonic).isEmpty }
        switch planner.answer {
        case .play(let s):
            answers["play", default: 0] += 1
            expect(usable.contains { $0.id == s.weapon.id }, "a weapon that is locked, away or not entered")
            if case .task(let id, _, let task, let count, let left) = s.step {
                expect(left > 0 && count + left == task.amount, "a task with nothing left")
                expect(data.stage(id)?.group == "mastery" || career.ladder(s.weapon).contains { $0.id == id && $0.state == .open(count: count) }, "a task that is not open")
                for case .kind(let kind) in profile.dailies where s.also.contains(where: { $0.text == "Daily: \(data.kind(kind)!.name)" }) { expect(career.canDo(kind, with: s.weapon), "a daily that the weapon cannot do") }
            } else if case .levels(let to, _) = s.step {
                expect(to > career.state(s.weapon).level ?? 0 && to <= s.weapon.maxLevel, "levels that are there or do not exist")
            }
            let best = open.filter { !career.isDone(Career.gold, on: $0) }.map(career.shareToGold).max() ?? 0
            if s.reason == .closestToGold { expect(career.shareToGold(s.weapon) >= best, "not the closest to Gold") }
            if s.reason == .dailies { expect(s.also.contains { $0.sort == .daily }, "no daily moves") }
            expect(!s.reasonText.isEmpty && s.also.count <= 3, "no reason, or too much at once")
        case .ask(let question):
            switch question {
            case .weapon: answers["weapon", default: 0] += 1; expect(entered.isEmpty, "asks for a weapon although one is there")
            case .level: answers["level", default: 0] += 1; expect(profile.level == nil, "asks for a level that is there")
            case .goal(let id): answers["goal", default: 0] += 1; expect(!career.isEntered(data.weapon(id)!), "asks for a weapon that is there")
            case .goalClass: answers["class", default: 0] += 1
            case .locked(let id): answers["locked", default: 0] += 1; expect(open.isEmpty && career.isEntered(data.weapon(id)!), "says locked although one is open")
            case .later: answers["later", default: 0] += 1; expect(open.count > usable.count && work.isEmpty, "gives up although a weapon is left")
            case .more: answers["more", default: 0] += 1; expect(work.isEmpty && open.count == usable.count, "says that nothing is left although something is")
            case .allDone: answers["done", default: 0] += 1; expect(work.isEmpty, "says finished although something is open")
            }
        }
    }
    check(wrong.isEmpty, "none gets an answer that is impossible or untrue \(wrong)")
    print("      \(answers.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
}
