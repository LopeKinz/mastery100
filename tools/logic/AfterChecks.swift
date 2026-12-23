import Foundation

@MainActor func testAfterMatch() {
    print("after the match")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mastery-\(UUID().uuidString)", isDirectory: true)
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("progress.json"), now = day("2026-12-22 20:00")
    let han = data.weapon("han-86")!, store = ProgressStore(fileURL: file)
    func set(_ profile: Profile) { store.note { let id = $0.id; $0 = profile; $0.id = id } }
    func match(_ first: String? = nil) -> PlayedMatch { PlayedMatch(han, career: Career(data: data, profile: store.active), first: first, now: now) }
    func rows(_ match: PlayedMatch) -> [MatchCounter] { store.counters(of: match, in: data) }

    var profile = player([:]); profile.weapons["han-86"] = state(58, ["stormwave": 31]); profile.passed = ["m4": "2026-12-22"]
    set(profile)
    let played = match("stormwave")
    check(played.entries.map(\.id) == ["stormwave", "smoke", "level"], "level 58: what was suggested, the other open task, the level: \(played.entries.map(\.id))")
    check(match().entries.map(\.id) == ["stormwave", "smoke", "level"], "without a suggestion the one closest to its end comes first (19 left against 20)")
    var row = rows(played)[0]
    check(row.choices.first == 31 && row.choices.last == 50 && row.current == 31 && row.total == 50, "Stormwave: from 31 up to 50, not beyond")
    check(rows(played)[2].choices == Array(58...72), "the level: 58 to 72")

    store.enter(43, for: row, of: played, in: data); store.enter(47, for: row, of: played, in: data); store.enter(61, for: rows(played)[2], of: played, in: data)
    row = rows(played)[0]
    check(row.choices.first == 31 && row.current == 47 && store.active.weapons["han-86"]!.level == 61, "another tap corrects it, the row stays where it was")
    check(store.active.passed.isEmpty, "a match ends \"Other gun\"")
    store.enter(50, for: row, of: played, in: data)
    check(rows(played).count == 3 && rows(played)[0].current == 50 && store.active.weapons["han-86"]!.done.contains("stormwave"), "a full counter is done and stays in the sheet")
    check(store.history.count == 1, "all of it is one step")

    // Five hours later iOS has ended the app: the sheet is part of the saved place, the numbers are in the file.
    store.flush()
    let later = ProgressStore(fileURL: file), sheet = try! JSONDecoder().decode(AppSheet.self, from: JSONEncoder().encode(AppSheet.match(played)))
    guard case .match(let again) = sheet else { failures += 1; return }
    check(again == played && later.counters(of: again, in: data).map(\.current) == [50, 0, 61], "after a restart the same rows with the same numbers")
    later.takeBack(again, in: data)
    check(later.active.weapons["han-86"]!.level == 58 && later.active.weapons["han-86"]!.counts["stormwave"] == 31 && !later.active.weapons["han-86"]!.done.contains("stormwave"), "and the match can still be taken back")
    // Closed in the middle: one number is in the history, the other only in the file.
    let half = ProgressStore(fileURL: file); half.takeBack(again, in: data); let start = half.active.weapons["han-86"]!
    let early = half.counters(of: again, in: data); half.enter(40, for: early[0], of: again, in: data); half.flush()
    let rest = ProgressStore(fileURL: file); rest.enter(60, for: rest.counters(of: again, in: data)[2], of: again, in: data); rest.takeBack(again, in: data)
    check(rest.active.weapons["han-86"]!.level == start.level && rest.active.weapons["han-86"]!.counts["stormwave"] == 31, "also if the app was closed between two numbers of the match")
    store.takeBack(played, in: data)
    check(store.active.weapons == profile.weapons && store.active.passed == ["m4": "2026-12-22"] && store.history.isEmpty, "without a restart it is the undo of the whole match")

    profile.weapons["han-86"] = state(72, ["red": 8], done: ["smoke", "stormwave"]); set(profile)
    check(match().entries.map(\.id) == ["red"] && rows(match())[0].choices == Array(8...15), "highest level: only what is open, no level any more")
    profile.weapons["han-86"] = state(72, done: ["harmonic-break"]); profile.counts["harmonic-all"] = 33; set(profile)
    let shared = match()
    check(shared.entries.map(\.id) == ["mercurial-drift"] && rows(shared)[0].isShared && rows(shared)[0].choices == [0, 1], "everything done and Divergence there: the mastery camo of the account, once a match")
    store.enter(1, for: rows(shared)[0], of: shared, in: data); check(store.active.counts["mercurial-drift"] == 1, "it is counted for the account")
    let jae = data.operators!.operators.first { ($0.task?.amount ?? 0) > 5 }!; profile.counts["operator-\(jae.id)"] = 3; set(profile)
    check(match().entries.map(\.id) == ["operator-\(jae.id)", "mercurial-drift"] && rows(match()).first?.name == "Operator \(jae.name)", "an operator that is being counted is asked for as well")
    profile.counts["operator-\(jae.id)"] = nil
    profile.done = ["mercurial-drift", "polyatomic-reforged", "orion-reforged"]; set(profile)
    check(match().entries.isEmpty, "nothing left: nothing is asked")
    for weapon in data.weapons { set(player([weapon.id: weapon.maxLevel])); let one = PlayedMatch(weapon, career: Career(data: data, profile: store.active), now: now); if one.entries.count > 3 || store.counters(of: one, in: data).count != one.entries.count { failures += 1; print("  FAIL", weapon.name) } }
}

func testEvents() {
    print("what ends soon")
    let now = day("2026-12-22 20:00")
    func moment(_ date: String?, _ time: String? = nil, _ standing: Standing = .official) -> Moment { Moment(date: date, time: time, zone: time == nil ? nil : "America/Los_Angeles", standing: standing, note: nil) }
    func text(from start: Moment? = nil, _ end: Moment) -> String { EventTime(start: start, end: end, now: now).text(now: now) }
    check(text(moment("2026-12-24", "09:00")) == "Ends in 45 h", "day and time official: a countdown")
    check(text(moment("2026-12-22", "12:30")) == "Ends in 30 min" && text(moment("2026-12-26", "09:00")) == "Ends in 3 days", "in minutes or days")
    check(text(moment("2027-01-05", "09:00", .twoSources)) == "Ends around 5 January", "read by others: no countdown")
    check(text(moment("2027-01-05")) == "Ends 5 January", "only the day: only the day")
    check(text(moment(nil, nil, .unknown)) == "No end announced", "no end: no countdown")
    check(text(from: moment("2026-12-24"), moment("2026-12-25")) == "Starts 24 December" && text(from: moment("2026-12-22"), moment("2026-12-23")) == "Today", "not yet there, and today without an hour")
    check(text(from: moment("2026-12-01"), moment("2026-12-21")) == "Over", "over")
    check(text(from: moment("2027-01-07", nil, .oneSource), moment(nil, nil, .unknown)) == "Starts around 7 January", "a start that only one site names says so")
    // Friday evening to Saturday evening, and nobody has published the hour.
    let berlin = TimeZone(identifier: "Europe/Berlin")!
    func friday(_ now: String) -> String { let now = day(now); return EventTime(start: moment("2026-12-25"), end: moment("2026-12-26", nil, .estimated), now: now, zone: berlin).text(now: now) }
    check(friday("2026-12-24 22:00") == "Starts 25 December" && friday("2026-12-25 22:50") == "Today" && friday("2026-12-25 23:10") == "Ends around 26 December", "after midnight in Europe it has begun")

    let fire = data.events.first { $0.id == "joint-fire" }!
    check(fire.every == 7 && fire.time(at: now).text(now: now) == "Starts 25 December", "Joint Fire: the coming Friday")
    let next = day("2026-12-29 12:00"); check(fire.time(at: next).text(now: next) == "Starts 1 January", "then the one after it")
    let far = day("2027-01-20 12:00"); check(fire.time(at: far) == .over, "but not for ever")
    let list = data.current(at: now)
    check(list.map(\.time.order) == list.map(\.time.order).sorted() && !list.contains { $0.time == .over }, "the nearest comes first")
    for (event, time) in list where event.end.standing != .official && event.end.standing != .inGame { if case .endsAt = time { failures += 1; print("  FAIL", event.id, "counts down without proof") } }
}

func testSearch() {
    print("search")
    let index = SearchIndex(data: data)
    func top(_ query: String) -> SearchHit? { index.search(query).first?.hits.first }
    check(top("han 86")?.route == .weapon("han-86") && top("HAN-86")?.route == .weapon("han-86") && top("han86")?.route == .weapon("han-86"), "a weapon, however it is written")
    check(top("stormwafe")?.title == "Stormwave" && top("hyoen")?.route == .weapon("hyeon-burst"), "one wrong letter, two swapped")
    check(top("longshot")?.kind == .tasks, "Longshot is a kind of task")
    check(top("suppressor")?.kind == .attachments, "suppressors")
    check(top("domination")?.kind == .modes && index.search("hardpoint").contains { $0.kind == .maps && $0.hits.count > 10 } && index.search("m4 camos").contains { $0.hits.contains { $0.route == .weapon("m4") } } && index.search("hardpoint cachette").contains { $0.hits.contains { $0.route == .map("cachette") } }, "modes, the maps for them, and the camos of a weapon")
    check(index.search("").isEmpty && index.search("  ").isEmpty && index.search("qqqqqq").isEmpty, "nothing for nothing")
    check(index.search("a").allSatisfy { $0.hits.allSatisfy { SearchIndex.plain($0.title).contains(" a") } }, "one letter only finds beginnings")
    var lost: [String] = []
    for weapon in data.weapons where top(weapon.name)?.route != .weapon(weapon.id) { lost.append(weapon.name) }
    for map in data.maps where !index.search(map.name).contains(where: { $0.hits.contains { $0.route == .map(map.id) } }) { lost.append(map.name) }
    for part in data.attachments where !index.search(part.name).contains(where: { $0.hits.contains { $0.route == .attachment(part.id) } }) { lost.append(part.name) }
    for event in data.events where top(event.name) == nil { lost.append(event.name) }
    for weapon in data.weapons { for camo in weapon.special where !index.search("\(camo.name) \(weapon.name)").contains(where: { $0.hits.contains { $0.kind == .camos && $0.route == .weapon(weapon.id) } }) { lost.append("\(weapon.name): \(camo.name)") } }
    check(lost.isEmpty, "everything is found by its own name \(lost.prefix(8))")
    let hits = index.search("30 round mag").flatMap(\.hits)
    check(Set(hits.map(\.id)).count == hits.count, "no hit twice")
    let begin = Date(); for query in ["s", "st", "sto", "stor", "storm", "stormw", "stormwa", "stormwav", "stormwave", "round", "barrel", "xyzxyz"] { _ = index.search(query) }
    print("      12 searches take \(Int(Date().timeIntervalSince(begin) * 1000)) ms over \(index.count) entries")
}

func testWords() {
    print("in words")
    func rest(_ text: String, _ amount: Int, _ count: Int, each: Int? = nil) -> String { Challenge(kind: nil, amount: amount, each: each, text: text, equip: nil, bug: nil).rest(after: count) }
    check(rest("Get 50 kills with a suppressor", 50, 31) == "19 more kills with a suppressor" && rest("Get 50 kills with a suppressor", 50, 49) == "1 more kill with a suppressor", "31 of 50: 19 more kills")
    check(rest("Get 3 kills without dying, 15 times", 15, 8, each: 3) == "3 kills without dying, 7 more times" && rest("Get 2 kills within 5 seconds, 25 times", 25, 24, each: 2) == "2 kills within 5 seconds, 1 more time", "in sets: 7 more times")
    check(rest("Get 20 longshots", 20, 19) == "1 more longshot" && rest("Destroy 30 killstreaks or vehicles", 30, 10) == "Destroy 20 more killstreaks or vehicles", "longshots, killstreaks")
    check(rest("Get 50 kills with a suppressor", 50, 0) == "50 kills with a suppressor" && rest("Get 15 eliminations in one match", 1, 0, each: 15) == "15 eliminations in one match", "nothing done yet: the whole task")
    var odd: [String] = []
    let all = data.weapons.flatMap { $0.special.map(\.task) } + data.classes.flatMap { [$0.platinum, $0.harmonic] } + data.stages.compactMap(\.task) + (data.operators?.operators.compactMap(\.task) ?? [])
    for task in all { if let amount = task.amount, amount > 2, !task.rest(after: 1).contains("\(amount - 1) more ") { odd.append(task.text) } }
    check(odd.isEmpty, "every task of the game can be said that way \(odd)")
    let now = day("2026-12-24 12:00"), late = day("2027-02-01 12:00")
    check(data.place(for: "suppressed", now: late).map { name in !data.playlists.playlists.contains { $0.name == name } } ?? true, "an old list of playlists is not named any more")
    check(data.place(for: "point-blank", now: day("2026-12-24 12:00")) == "Face Off: Small maps without killstreaks and field upgrades.", "a playlist says what it is: \(data.place(for: "point-blank", now: day("2026-12-24 12:00")) ?? "-")")
    print("      suppressed: \(data.place(for: "suppressed", now: now) ?? "-"), longshot: \(data.place(for: "longshot", now: now) ?? "-")")
}
