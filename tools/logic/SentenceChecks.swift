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
    check(share >= 0.77 && Double(turned) <= Double(all) * 0.04, "\(right) of \(all) unknown sentences are read as they are meant (\(Int((share * 100).rounded())) percent), \(turned) turned around")
    print(String(format: "      %.1f ms for a sentence", took))
    let plain = score(folder + "train/known.txt")
    check(plain.right * 100 >= plain.all * 95 && plain.turned <= 4, "of the plain ones \(plain.right) of \(plain.all), \(plain.turned) turned around \(plain.examples)")
}

/// Apple's model reads the same sentence as well (WishModel). It may add to what the app has read and turn it around, no more.
func testOpinion() {
    print("what Apple's model makes of it")
    let known = WishReader.read("fast for small maps, no laser, with a suppressor", data: data)
    func opinion(_ levels: [Bar: Int], with wanted: Set<String> = [], without unwanted: Set<String> = []) -> WishReader.Opinion {
        WishReader.opinion(of: WishReader.Draft(levels: levels, wanted: wanted, unwanted: unwanted), on: known)
    }
    check(opinion([.mobility: 3, .handling: 3]) == WishReader.Opinion(added: [], denied: []), "whoever reads the same has nothing to say")
    check(opinion([.mobility: 3, .handling: 2, .accuracy: 3]).added.map(\.label) == ["more accuracy"], "what the words did not say comes on top")
    check(opinion([.mobility: 0, .handling: 0]).denied.contains("fast"), "a wish it does not see at all was a misunderstanding")
    check(opinion([.mobility: 3], without: ["suppressor"]).denied == ["suppressor"], "a part that is not wanted as well")
    check(opinion([.mobility: 3], with: ["visible-laser"]).added.isEmpty, "a slot that was ruled out stays empty")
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
