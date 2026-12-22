import Foundation

/// Text that Windows recognised on official pictures of the Gunsmith, mistakes included. Apple's recognition is better, so what works here works there.
func testReader() {
    print("reading values off the screen")
    let screens = try! JSONDecoder().decode([String: [ScreenLine]].self, from: Data(contentsOf: URL(fileURLWithPath: "tools/logic/screens.json")))
    func values(_ page: GunsmithReader.Page?) -> [Int?] { Bar.allCases.map { page?.bars[$0]?.value } }
    func changes(_ page: GunsmithReader.Page?) -> [Int?] { Bar.allCases.map { page?.bars[$0]?.change } }

    let apex = GunsmithReader.page(screens["apex"]!)
    check(values(apex).dropFirst() == [49, 75, 54, 49] && changes(apex).dropFirst() == [nil, 18, -4, -13], "Han 86 with its Apex: 49, 75 +18, 54 -4, 49 -13")
    check(apex?.weapon == "HAN 86", "it knows the weapon")
    let five = GunsmithReader.page(screens["five"]!)
    check(values(five) == [27, 63, 66, 54, 58] && changes(five) == [nil, 14, 9, -4, -4], "five attachments on, with a torn number: \(values(five).map { $0 ?? -1 })")
    check(Bar.allCases.map { five!.bars[$0]!.base } == [27, 49, 57, 58, 62], "value minus change is the bare weapon")
    let optic = GunsmithReader.page(screens["optic"]!)
    check(values(optic) == [27, 49, 57, 58, 62] && optic?.slot == "optic" && optic?.weapon == "HAN 86", "choosing an optic: slot and weapon")
    check(optic.flatMap(\.name).map { GunsmithReader.isSame("Bruen THRM-60 Optic", $0) } == true && optic?.isShared == true, "the attachment in focus, although a 6 was read as S: \(optic?.name ?? "-")")
    print("      pros:", optic?.pros ?? [])
    let bare = GunsmithReader.page(screens["overview"]!)
    check(bare?.bars[.damage]?.value == 21, "here the 27 was read as 21")
    check(GunsmithReader.page(screens["levels-2-7"]!) == nil, "the Progression tab is not taken for the Gunsmith")

    print("reading unlock levels")
    let early = GunsmithReader.unlocks(screens["levels-2-7"]!), late = GunsmithReader.unlocks(screens["levels-66-72"]!)
    print("      ", early?.entries.map { "\($0.level) \($0.name) (\($0.slot))" } ?? [])
    print("      ", late?.entries.map { "\($0.level) \($0.name) (\($0.slot))" } ?? [])
    check(early?.entries.first { $0.level == 2 }.map { $0.slot == "rear-grip" && GunsmithReader.isSame($0.name, "FTAC Griplord 80") } == true, "level 2: FTAC Griplord 80, a rear grip")
    check(late?.entries.contains { $0.level == 72 && $0.slot == "apex" } == true, "level 72: the Apex")

    print("many pictures of one weapon")
    let base = [27, 49, 57, 58, 62]
    func shot(_ name: String, _ change: [Int], misread: Int? = nil) -> GunsmithReader.Page {
        var page = GunsmithReader.Page(); page.name = name; page.slot = "muzzle"
        for bar in Bar.allCases { let n = change[bar.rawValue]; page.bars[bar] = .init(value: base[bar.rawValue] + n + (misread == bar.rawValue ? 6 : 0), change: n == 0 ? nil : n) }
        return page
    }
    var scan = ScanCollector(base: base, known: ["FSS IS300", "Corvus LVL-40"])
    scan.add(shot("FSS IS3OO", [0, 5, 3, 0, -2])); check(scan.results.isEmpty && scan.unsure == ["FSS IS300"], "one picture is not enough")
    scan.add(shot("F5S IS300", [0, 5, 3, 0, -2], misread: 1)); check(scan.rejected == 1 && scan.results.isEmpty, "a sum that does not add up is thrown away")
    scan.add(shot("FSS Is300", [0, 5, 3, 0, -2])); check(scan.results.map(\.name) == ["FSS IS300"] && scan.results[0].change == [0, 5, 3, 0, -2], "two that agree are, under the right name")
    scan.add(shot("New Thing 9", [1, 0, 0, 0, 0])); scan.add(shot("NEW THING 9", [1, 0, 0, 0, 0])); check(scan.results.count == 2, "an attachment nobody knew is kept as well")
    let barrels = ["SA H86 465mm", "Hanbit RK8 406mm", "Bruen THRM-60 Optic"]
    check(GunsmithReader.match("SA H86 465MM", in: barrels) == barrels[0] && GunsmithReader.match("5A HB6 465MM", in: barrels) == barrels[0], "a barrel is found although letters were misread")
    check(GunsmithReader.match("SA H86 413MM", in: barrels) == nil, "one of another length is not taken for it")
    check(GunsmithReader.match("BRUEN THRM-SO OPTIC", in: barrels) == barrels[2], "a single wrong digit is forgiven if nothing else comes near")
    check(GunsmithReader.match("SA H86 46SMM", in: ["SA H86 465mm", "SA H86 468mm"]) == "SA H86 465mm" && GunsmithReader.match("SA H86 467MM", in: ["SA H86 465mm", "SA H86 468mm"]) == nil, "between two that are alike it does not guess")
}
