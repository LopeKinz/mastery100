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
    store.setLevel(300, of: han); check(store.active.weapons["han-86"]?.level == 72, "no level above the highest one")
    store.undo(); check(store.active.weapons["han-86"]?.level == 30 && store.active.weapons["han-86"]?.best == 30, "undo takes one step back")

    // After a match three numbers are entered: together they are one step.
    store.setLevel(31, of: han, mark: "match-1")
    store.setCount(12, of: smoke.id, task: smoke.task, on: han, name: smoke.name, mark: "match-1")
    store.change("Daily", mark: "match-1") { $0.counts["daily"] = 1 }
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
    store.setDone(true, smoke.id, task: smoke.task, on: han, name: smoke.name); check(store.active.weapons["han-86"]!.counts["smoke"] == 20, "ticking it off fills the counter")

    print("levels that were reached")
    store.setLevel(60, of: m4); store.setLevel(16, of: m4)
    check(store.active.weapons["m4"]!.best == 16, "a level typed too high and corrected was never reached")
    store.setLevel(72, of: m4); store.prestige(m4)
    check(store.active.weapons["m4"]!.level == 1 && store.active.weapons["m4"]!.best == 72 && store.active.weapons["m4"]!.prestige == 1, "Weapon Prestige starts the level over and forgets nothing")
    store.setLevel(5, of: m4); check(store.active.weapons["m4"]!.best == 72, "after that a low level is just the way back up")

    print("counters of the account")
    store.setCount(249, of: "mercurial-drift", total: 250, name: "Mercurial Drift"); check(!store.active.done.contains("mercurial-drift"), "249 of 250 is open")
    store.setCount(250, of: "mercurial-drift", total: 250, name: "Mercurial Drift"); check(store.active.done.contains("mercurial-drift"), "250 of 250 is done")
    store.setMissed(true, "event-x", name: "X"); store.setDone(true, "event-x", name: "X"); check(!store.active.missed.contains("event-x"), "what is done was not missed")
    for n in 0..<60 { store.setCount(n, of: "many", total: nil, name: "Many") }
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
    check((try? store.importFile(folder.appendingPathComponent(rescued.rescuedFile!))) == nil && store.active.weapons == weapons, "and importing it changes nothing")
}
