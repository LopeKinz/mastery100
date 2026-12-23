import Foundation

func testPlanner() {
    print("what to play next")
    let now = day("2026-12-22 20:00"), today = Planner.day(now)
    var profile = Profile(name: "Test")
    func planner(_ passed: Set<String> = []) -> Planner {
        var copy = profile
        copy.passed = passed
        return Planner(career: Career(data: data, profile: copy), now: now)
    }
    func play(_ passed: Set<String> = []) -> Planner.Suggestion? { if case .play(let s) = planner(passed).answer { return s } else { return nil } }
    func question() -> Planner.Question? { if case .ask(let q) = planner().answer { return q } else { return nil } }
    func task(_ s: Planner.Suggestion?) -> String? { if case .task(let id, _, _, _, _)? = s?.step { return id } else { return nil } }
    func levels(_ s: Planner.Suggestion?) -> Int? { if case .levels(let to, _)? = s?.step { return to } else { return nil } }

    check(question() == .weapon, "nothing entered: it asks for a weapon")
    profile = player(level: nil, ["han-86": 58]); check(question() == .level, "level missing: it asks instead of guessing")
    profile = player(level: 51, ["axion": 40]); check(question() == .otherWeapon, "a locked weapon is never suggested")
    profile = player(level: 51, ["axion": 40, "han-86": 58]); check(play()?.weapon.id == "han-86", "the open one is")

    profile = player([:]); profile.weapons["han-86"] = state(58, ["stormwave": 31], done: ["smoke"])
    check(task(play()) == "stormwave" && play()?.step.killsLeft == 19 && play()?.reason == .closestToGold, "Han 86: 19 suppressed kills for Stormwave")
    profile.weapons["m4"] = state(20); check(play()?.weapon.id == "han-86", "the weapon closest to Gold goes first, not the one that was entered last")
    check(play(["han-86"])?.weapon.id == "m4", "Other gun: the M4")
    profile.later["han-86"] = today; check(play()?.weapon.id == "m4", "Not today: gone until tomorrow")
    profile.later["han-86"] = "2026-12-21"; check(play()?.weapon.id == "han-86", "and back the day after")

    print("least work, counted in kills")
    profile = player([:]); profile.weapons["han-86"] = state(72, ["stormwave": 0, "smoke": 0, "red": 8])
    // Smoke: 20 kills, Red: 7 times 3 = 21, Stormwave: 50
    check(["smoke", "red"].contains(task(play()) ?? ""), "20 mounted kills or 7 times 3, not the 50 suppressed ones: \(task(play()) ?? "-")")
    profile.dailies = [.kind("without-dying")]; profile.dailiesDay = today
    check(task(play()) == "red" && play()!.also.contains { $0.sort == .daily }, "about the same work: the one that also moves a daily wins")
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
    profile.goal = .platinum(group: "ar"); check(task(play()) == "gold" && play()?.reason == .opens("8 gold assault rifles open Platinum"), "Platinum for assault rifles: first 8 gold ones")
    for weapon in data.weapons(in: data.weaponClass("ar")!).prefix(8) { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["gold"]) }
    check(task(play()) == "platinum" && play()?.step.killsLeft == 50, "then 50 headshots")
    profile.goal = .mastery; check(play()?.reason == .opens("Divergence opens the mastery camos"), "mastery camos wait for Divergence")
    for weapon in data.weapons.prefix(33) { profile.weapons[weapon.id] = state(weapon.maxLevel, done: ["harmonic-break"]) }
    check(task(play()) == "mercurial-drift", "with Divergence: Mercurial Drift")
    profile.goal = .gold(weapon: "han-86"); check(question() == .allDone || play() != nil, "a goal that is reached does not end in an error")
    profile = player([:]); profile.weapons["han-86"] = state(72, ["smoke": 5]); profile.goal = .level; profile.dailies = [.kind("suppressed")]; profile.dailiesDay = today
    check(task(play()) == "stormwave" && play()?.reason == .dailies, "goal level: the daily decides")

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
