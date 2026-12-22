import Foundation

func testWishes() {
    print("understanding a wish without a model")
    func read(_ text: String) -> WishReader.Reading { WishReader.read(text, data: data) }
    func most(_ r: WishReader.Reading) -> Set<Bar> { Set(r.wish.weights.filter { $0.value == .most }.keys) }

    let a = read("fast SMG for small maps, no laser")
    check(most(a) == [.mobility, .handling] && a.group == "smg" && a.wish.never == ["visible-laser"] && a.wish.must.isEmpty, "“fast SMG for small maps, no laser”: \(a.understood)")
    let b = read("Schnelle MP für Shipment ohne Laser")
    check(most(b) == [.mobility, .handling] && b.group == "smg" && b.wish.never == ["visible-laser"], "the same in German, with a map: \(b.understood)")
    let c = read("Han 86 mit wenig Rückstoß und Schalldämpfer für große Karten")
    check(c.weapon == "han-86" && most(c).isSuperset(of: [.accuracy, .range]) && c.wish.must == ["suppressor"], "Han 86, little recoil, suppressor, big maps: \(c.understood)")
    check(read("no recoil m4").weapon == "m4" && most(read("no recoil m4")) == [.accuracy], "“no recoil” is a wish for control")
    check(read("quiet but no scope").wish.must == ["suppressor"] && read("quiet but no scope").wish.never == ["scope"], "“no” only turns around what follows it")
    check(read("cronen squall long range").weapon == "cronen-squall" && read("kastov762 schnell").weapon == "kastov-762" && read("50 gs").weapon == "50-gs", "names, also written together or without the dot")
    check(read("striga rush").weapon == "wz-55-striga" && read("Mosin mit Zoom").weapon == "mosin-nagant" && read("x58 nyx").weapon == "x-58-nyx" && read("cronen fast").weapon == nil, "half a name is enough if only one weapon has it")
    check(read("Type 73 for hipfire").weapon == "type-73" && read("type 73 for hipfire").understood == ["from the hip"], "a name is not read as a wish")
    check(most(read("aim fast")) == [.handling], "“aim fast” is about aiming, not about running")
    check(read("asdf").understood.isEmpty, "nonsense is not understood, and that can be said")

    print("from a sentence to a weapon")
    var profile = player(); for weapon in data.weapons { profile.weapons[weapon.id] = state(weapon.maxLevel) }
    let maker = BuildMaker(weapon: data.weapon("han-86")!, career: Career(data: data, profile: profile))!
    let quiet = maker.best(c.wish)!, loud = maker.best(read("Han 86 long range").wish)!
    print("      ", quiet.attachments.compactMap(data.partName), quiet.bars)
    check(quiet.attachments.contains { ["fss-is300", "fss-is40", "xrk-mil-tac-suppressor", "han-86-silenced-413mm"].contains($0) }, "it has a suppressor")
    check(loud.bars[1] >= 70, "long range reaches \(loud.bars[1])")

    print("from a camo task to a weapon")
    let kinds = Set(data.weapons.flatMap(\.special).compactMap(\.task.kind))
    let without = kinds.filter { maker.best(WishReader.wish(for: $0)) == nil }
    check(without.isEmpty, "every kind of task gets a build \(without)")
    check(maker.best(WishReader.wish(for: "suppressed"))!.attachments.contains { data.attachment($0)?.traits?.contains("suppressor") == true }, "suppressed kills: with a suppressor")
}
