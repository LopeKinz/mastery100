import Foundation

@MainActor func testStore() {
    print("saving and taking back")
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("mastery-\(UUID().uuidString)", isDirectory: true)
    try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appendingPathComponent("progress.json")
    let store = ProgressStore(fileURL: file), han = data.weapon("han-86")!, m4 = data.weapon("m4")!, smoke = han.special[0]
    func again() -> ProgressStore { store.flush(); return ProgressStore(fileURL: file) }

    store.setLevel(30, of: han)
    check(again().active.weapons["han-86"]?.level == 30, "a level is there again after a restart")
    store.setDone(true, "red", task: nil, on: han, name: "Red")
    store.setLevel(300, of: han); check(store.active.weapons["han-86"]?.level == 250 && store.active.weapons["han-86"]?.isPrestiged(han) == true, "nothing above 250, and past 72 only after Weapon Prestige")
    store.undo(); check(store.active.weapons["han-86"]?.level == 30 && store.active.weapons["han-86"]?.best == 30, "undo takes one step back")
    for level in 31...72 { store.setLevel(level, of: han) }
    check(store.history.last?.message == "Han 86 level 72", "a held button is one step, and it says where it ended")
    store.undo(); check(store.active.weapons["han-86"]?.level == 30 && store.active.weapons["han-86"]!.done == ["red"], "so one undo is enough")
    store.undo()

    // After a match three numbers are entered: together they are one step.
    store.setLevel(31, of: han, mark: .match("1"))
    store.setCount(12, of: smoke.id, task: smoke.task, on: han, name: smoke.name, mark: .match("1"))
    store.change("Daily", mark: .match("1")) { $0.counts["daily"] = 1 }
    check(store.history.last?.message == "Daily", "the notice names what was entered last")
    let steps = store.history.count
    store.undo()
    check(store.active.weapons["han-86"]?.level == 30 && store.active.weapons["han-86"]?.counts[smoke.id] == nil && store.active.counts["daily"] == nil && store.history.count == steps - 1, "one undo takes back the whole match")
    store.undo(); check(store.active.weapons["han-86"] == nil && store.history.isEmpty, "and the next one the step before it")
    store.undo(); check(store.active.weapons.isEmpty, "with nothing left to take back, nothing happens")

    store.setLevel(30, of: han); store.setLevel(30, of: han)
    check(store.history.count == 1, "a change that changes nothing is no step")
    store.setCount(20, of: smoke.id, task: smoke.task, on: han, name: smoke.name)
    check(store.active.weapons["han-86"]!.done.contains("smoke") && store.active.weapons["han-86"]!.counts["smoke"] == 20, "a full counter finishes the camo")
    store.setCount(500, of: smoke.id, task: smoke.task, on: han, name: smoke.name); check(store.active.weapons["han-86"]!.counts["smoke"] == 20, "it does not run over")
    store.setCount(19, of: smoke.id, task: smoke.task, on: han, name: smoke.name); check(!store.active.weapons["han-86"]!.done.contains("smoke"), "one less opens it again")
    store.setDone(true, smoke.id, task: smoke.task, on: han, name: smoke.name); store.setDone(false, smoke.id, task: smoke.task, on: han, name: smoke.name)
    check(store.active.weapons["han-86"]!.counts["smoke"] == 19 && !store.active.weapons["han-86"]!.done.contains("smoke"), "a wrong tick and back: the number is still there")
    store.setCount(20, of: smoke.id, task: smoke.task, on: han, name: smoke.name); let full = store.active
    store.setDone(false, smoke.id, task: smoke.task, on: han, name: smoke.name)
    check(!Career(data: data, profile: store.active).isDone("smoke", on: han), "a full counter can be opened again")
    store.setDone(true, smoke.id, task: smoke.task, on: han, name: smoke.name); check(store.active == full, "and a second tap gives back exactly what was there")
    check(store.history.last?.message == "Smoke done", "the notice speaks of this tap"); store.undo(); check(!store.active.weapons["han-86"]!.done.contains("smoke"), "and takes back this one"); store.undo()
    store.setDone(false, smoke.id, task: smoke.task, on: han, name: smoke.name); store.setLevel(29, of: han); store.setDone(true, smoke.id, task: smoke.task, on: han, name: smoke.name)
    check(store.active.weapons["han-86"]!.level == 29, "but nothing that came in between")

    print("levels that were reached")
    store.setLevel(60, of: m4); store.setLevel(16, of: m4)
    check(store.active.weapons["m4"]!.best == 16, "a level typed too high and corrected was never reached")
    store.setLevel(72, of: m4); store.setPrestiged(true, m4)
    check(store.active.weapons["m4"]!.level == 1 && store.active.weapons["m4"]!.best == 72 && store.active.weapons["m4"]!.prestige == 1, "Weapon Prestige starts the level over and forgets nothing")
    store.setLevel(5, of: m4); check(store.active.weapons["m4"]!.best == 72, "after that a low level is just the way back up")
    store.setLevel(300, of: m4); check(store.active.weapons["m4"]!.level == 250, "and it goes on past the highest one")
    store.setPrestiged(false, m4); check(store.active.weapons["m4"]!.level == 72 && store.active.weapons["m4"]!.best == 72, "a prestige that was a mistake can be taken back")
    store.setPrestiged(true, m4); check(store.active.weapons["m4"]!.level == 250, "and if that was the mistake, the level is there again"); store.setPrestiged(false, m4)
    // A wrong tick is often noticed only after the next entry, or after a restart.
    store.setLevel(72, of: m4); store.setPrestiged(true, m4); store.setCount(3, of: "myriad", task: m4.special[0].task, on: m4, name: "Myriad"); store.setPrestiged(false, m4)
    check(store.active.weapons["m4"]!.level == 72 && store.active.weapons["m4"]!.best == 72 && store.active.weapons["m4"]!.counts["myriad"] == 3, "a wrong tick on Weapon Prestige costs nothing, also when it is noticed late")
    store.setLevel(120, of: m4); store.setPrestiged(false, m4); store.setPrestiged(true, m4, isTick: false); check(store.active.weapons["m4"]!.level == 1, "who confirms the prestige starts at level 1, whatever was tapped before")
    store.setPrestiged(false, m4, isTick: false)
    store.setLevel(180, of: m4); check(store.active.weapons["m4"]!.isPrestiged(m4) && store.active.weapons["m4"]!.prestige == 0, "a level past the highest one says the same without a tick")
    store.setLevel(18, of: m4); check(!store.active.weapons["m4"]!.isPrestiged(m4) && store.active.weapons["m4"]!.best == 18, "and a slip of the finger leaves nothing behind")
    store.setLevel(20, of: m4); store.setPrestiged(true, m4); check(store.active.weapons["m4"]!.level == 20 && store.active.weapons["m4"]!.best == 72, "one from before the app: level 20 now, everything up to 72 is there")
    store.setAccess(.locked, of: m4, in: data); let byHand = store.active.weapons["m4"]!.access; store.change("Level") { $0.level = 55 }; store.setAccess(.open, of: m4, in: data)
    check(byHand == .locked && store.active.weapons["m4"]!.access == nil, "locked by hand and back: then the player level decides again")
    store.change("Level") { $0.level = 3 }; store.setAccess(.open, of: m4, in: data); check(store.active.weapons["m4"]!.access == .open, "open early needs the word of the player")
    store.forget(m4); check(store.active.weapons["m4"] == nil, "a weapon that was entered by mistake is gone again"); store.undo()

    print("counters of the account")
    store.setCount(249, of: "mercurial-drift", total: 250, name: "Mercurial Drift"); check(!store.active.done.contains("mercurial-drift"), "249 of 250 is open")
    store.setCount(250, of: "mercurial-drift", total: 250, name: "Mercurial Drift"); check(store.active.done.contains("mercurial-drift"), "250 of 250 is done")
    store.setMissed(true, "event-x", name: "X"); store.setDone(true, "event-x", name: "X"); check(!store.active.missed.contains("event-x"), "what is done was not missed")
    for n in 0..<60 { store.setCount(1, of: "many-\(n)", total: nil, name: "Many") }
    check(store.history.count == ProgressStore.historyLimit, "the last \(ProgressStore.historyLimit) steps are kept")

    print("profiles, backups and other files")
    let export = try! store.exportFile(); defer { try? FileManager.default.removeItem(at: export) }
    let weapons = store.active.weapons, first = store.activeID
    store.reset(); check(store.active.weapons.isEmpty && store.activeID == first, "reset empties the profile")
    check(store.backups().first?.reason == "before reset", "and keeps a copy first")
    store.undo(); check(store.active.weapons == weapons, "it can be taken back, too")
    store.reset()
    check(try! store.importFile(export) == 1 && store.active.weapons == weapons && store.profiles.count == 1, "an import brings everything back")
    check(store.backups().first?.reason == "before import", "and keeps what was there before")
    store.addProfile(named: "  Second  "); check(store.active.name == "Second" && store.active.weapons.isEmpty && store.history.isEmpty, "a new profile starts empty")
    store.delete(store.activeID); check(store.profiles.count == 1 && store.activeID == first, "deleting it goes back to the first")
    store.delete(first); check(store.profiles.count == 1, "the last profile stays")
    store.flush(); try! Data("{ broken".utf8).write(to: file)
    let rescued = ProgressStore(fileURL: file)
    check(rescued.rescuedFile != nil && FileManager.default.fileExists(atPath: folder.appendingPathComponent(rescued.rescuedFile!).path), "a file that cannot be read is put aside, not overwritten")
    rescued.flush()
    // Before the first unlock after a restart the file is there, but nobody can read it. A folder in its place cannot be read either.
    let closed = folder.appendingPathComponent("closed.json"); try! FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
    let locked = ProgressStore(fileURL: closed); locked.setLevel(9, of: han); locked.flush()
    var isFolder: ObjCBool = false
    check(locked.isClosed && locked.rescuedFile == nil && FileManager.default.fileExists(atPath: closed.path, isDirectory: &isFolder) && isFolder.boolValue, "a file that cannot be opened is neither moved nor overwritten")
    try! FileManager.default.removeItem(at: closed); try! FileManager.default.copyItem(at: export, to: closed); locked.reopen()
    check(!locked.isClosed && locked.active.weapons == weapons, "and once it can be opened, everything is there")
    let fresh = ProgressStore(fileURL: folder.appendingPathComponent("fresh.json")); _ = try! fresh.importFile(export)
    check(fresh.profiles.count == 1 && fresh.active.weapons == weapons, "a backup on a new installation leaves no empty profile behind")
    fresh.addProfile(named: "Anna"); _ = try! fresh.importFile(export); check(fresh.profiles.contains { $0.name == "Anna" }, "but one that somebody has made stays")
    check((try? store.importFile(folder.appendingPathComponent(rescued.rescuedFile!))) == nil && store.active.weapons == weapons, "and importing it changes nothing")
}
