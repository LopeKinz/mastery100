import Foundation

/// How well the app reads what players write. tools/wish/train.py explains the codes behind the sentences.
func testSentences() {
    print("what players write")
    let folder = "tools/wish/sentences/", files = ((try? FileManager.default.contentsOfDirectory(atPath: folder + "test")) ?? []).filter { $0.hasSuffix(".txt") }.sorted()
    check(!files.isEmpty && WishNet.shared != nil, "the sentences and the network are there")
    // From these nothing was ever learnt. Better numbers belong in here, so that nobody loses them again without noticing.
    var all = 0, right = 0, turned = 0
    let start = Date()
    for file in files {
        let result = score(folder + "test/" + file)
        print("      \(file.dropLast(4)): \(result.right) of \(result.all)")
        all += result.all; right += result.right; turned += result.turned
    }
    let share = Double(right) / Double(max(1, all)), took = Date().timeIntervalSince(start) / Double(max(1, all)) * 1_000
    check(share >= 0.83 && Double(turned) <= Double(all) * 0.025, "\(right) of \(all) unknown sentences are read as they are meant (\(Int((share * 100).rounded())) percent), \(turned) turned around")
    print(String(format: "      %.1f ms for a sentence", took))
    let plain = score(folder + "train/known.txt")
    check(plain.right * 100 >= plain.all * 98 && plain.turned <= 2, "of the plain ones \(plain.right) of \(plain.all), \(plain.turned) turned around \(plain.examples)")
}

/// Apple's model reads the same sentence as well (WishModel). It may offer something, but it turns nothing around.
func testAdded() {
    print("what Apple's model adds, and what the player taps")
    func kept(_ text: String, _ levels: [Bar: Int], with wanted: Set<String> = [], without unwanted: Set<String> = [], chosen: [String: Bool] = [:]) -> WishReader.Kept {
        WishReader.Kept(sentence: text, added: WishReader.added(by: WishReader.Draft(levels: levels, wanted: wanted, unwanted: unwanted), to: WishReader.read(text, data: data)), chosen: chosen)
    }
    let text = "fast for small maps, no laser, with a suppressor", own = WishReader.read(text, data: data)
    let more = kept(text, [.mobility: 3, .handling: 3, .accuracy: 3, .damage: 1], with: ["bipod"], without: ["scope"])
    check(more.added?.map(\.label) == ["more accuracy", "bipod", "no scope"], "only what the app has not read: \(more.added?.map(\.label) ?? [])")
    check(kept(text, [:], with: ["visible-laser"], without: ["suppressor"]).added == [], "it turns nothing around")
    check(own.with(more).wish == own.wish, "it waits until the player taps it")
    var tapped = more
    tapped.chosen = ["bipod": true, "suppressor": false]
    check(own.with(tapped).wish.must == ["bipod"], "a tap takes it in, and strikes out what the app has read")
    let alone = kept("asdf", [.accuracy: 3], with: ["scope"]), nothing = WishReader.read("asdf", data: data)
    check(nothing.with(alone).wish.weights == [.accuracy: .most] && nothing.with(alone).wish.must == ["scope"], "where the app has understood nothing it counts at once")
    let stored = (try? JSONEncoder().encode(tapped)).flatMap { try? JSONDecoder().decode(WishReader.Kept.self, from: $0) }
    check(stored == tapped, "all of it can be kept over a restart")
    let other = WishReader.read("long range, suppressor", data: data)
    check(other.with(tapped).wish == other.wish && other.with(tapped).items == other.items, "and none of it belongs to another sentence")
    let learnt = WishReader.read(text + " and a bipod", data: data)
    check(learnt.with(WishReader.Kept(sentence: learnt.sentence, added: more.added, chosen: ["bipod": true])).wish.must == ["suppressor", "bipod"], "what the app reads itself by now stays as the player left it")
}

private func score(_ path: String) -> (all: Int, right: Int, turned: Int, examples: [String]) {
    let letters: [Character: String] = ["s": "suppressor", "x": "scope", "b": "bipod", "m": "large-magazine", "l": "launcher", "v": "visible-laser", "r": "laser", "o": "optic"]
    let fast: Set<Bar> = [.mobility, .handling]
    var all = 0, right = 0, turned = 0, examples: [String] = []
    for line in (try? String(contentsOfFile: path, encoding: .utf8))?.split(whereSeparator: \.isNewline) ?? [] {
        let parts = line.components(separatedBy: "||")
        // Once and not again below: Foundation on Windows crashes when the same text is trimmed twice.
        let sentence = parts[0].trimmingCharacters(in: .whitespaces), wish = WishReader.read(sentence, data: data).wish
        var bars = Set<Bar>(), yes = Set<String>(), no = Set<String>(), isFast = false
        for code in parts[1].split(separator: " ").map(String.init) {
            switch code {
            case "D": bars.insert(.damage)
            case "R": bars.insert(.range)
            case "A": bars.insert(.accuracy)
            case "M": bars.insert(.mobility)
            case "H": bars.insert(.handling)
            case "S": bars.formUnion(fast); isFast = true
            default:
                guard let sign = code.first, let part = letters[code.last!] else { continue }
                if sign == "+" { yes.insert(part) } else if sign == "-" { no.insert(part) }
            }
        }
        let found = Set(Bar.allCases.filter { wish.weight($0) > BuildWish.Weight.important.rawValue }), out = wish.never.union(wish.without)
        // "Fast" leaves open whether it is about running or about aiming.
        var isRight = found.isSubset(of: bars) && bars.subtracting(found).allSatisfy { isFast && fast.contains($0) && !found.isDisjoint(with: fast) }
        for part in WishReader.parts where wish.must.contains(part) != yes.contains(part) || out.contains(part) != no.contains(part) {
            switch part {
            // A scope is an optic, and without any laser there is no visible one.
            case "optic": if yes.contains("scope") && !no.contains(part) || no.contains(part) && out.contains("scope") || no.contains("scope") && !yes.contains(part) && !wish.must.contains(part) { continue }
            case "scope": if no.contains(part) && out.contains("optic") { continue }
            case "visible-laser": if no.contains(part) && out.contains("laser") { continue }
            default: break
            }
            isRight = false
        }
        all += 1
        if isRight { right += 1 }
        if !yes.isDisjoint(with: out) || !no.isDisjoint(with: wish.must) { turned += 1; examples.append(sentence) }
    }
    return (all, right, turned, Array(examples.prefix(8)))
}
