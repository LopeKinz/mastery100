import Foundation

/// How well the wish reader does on what players write, in tools/logic/sentences.txt: "sentence || what is meant".
/// D damage, R range, A accuracy, M mobility, H handling, S speed (M and H): it matters. With a 0 behind it: it does not.
/// +s wants a suppressor, -s wants none, s0 either will do. The same with x scope, b bipod, m large magazine, l launcher, v visible laser.
/// ^slot stays empty, w=weapon and g=class are named.
func testSentences() {
    print("what players write")
    let traits: [Character: String] = ["s": "suppressor", "x": "scope", "b": "bipod", "m": "large-magazine", "l": "launcher", "v": "visible-laser"], slots: [Character: String] = ["x": "optic", "v": "laser"]
    let bars: [Character: [Bar]] = ["D": [.damage], "R": [.range], "A": [.accuracy], "M": [.mobility], "H": [.handling], "S": [.mobility, .handling]]
    var right = 0, all = 0, turned: [String] = []
    let text = try! String(contentsOfFile: "tools/logic/sentences.txt", encoding: .utf8)
    for line in text.split(whereSeparator: \.isNewline) {
        let parts = line.components(separatedBy: "||"), sentence = parts[0].trimmingCharacters(in: .whitespaces)
        let reading = WishReader.read(sentence, data: data), wish = reading.wish, must = wish.must.union(wish.ifPossible)
        /// Another trait, slot or bar than the ones that are meant.
        var isRight = true, isTurned = false, meant = (traits: Set<String>(), slots: Set<String>(), bars: Set<Bar>())
        for code in parts[1].split(separator: " ").map(String.init) {
            let first = code.first!, last = code.last!
            if first == "w" || first == "g" { if (first == "w" ? reading.weapon : reading.group) != String(code.dropFirst(2)) { isRight = false }; continue }
            if first == "^" { meant.slots.insert(String(code.dropFirst())); if !wish.without.contains(String(code.dropFirst())) { isRight = false }; continue }
            if let trait = traits[last == "0" ? first : last], first != last {
                let isOut = wish.never.contains(trait) || slots[last].map(wish.without.contains) == true
                meant.traits.insert(trait)
                if let slot = slots[last] { meant.slots.insert(slot) }
                if last == "0" { if must.contains(trait) || isOut { isRight = false } } else if first == "+" { if !must.contains(trait) { isRight = false }; if isOut { isTurned = true } } else { if !isOut { isRight = false }; if must.contains(trait) { isTurned = true } }
                continue
            }
            guard let named = bars[first] else { continue }
            meant.bars.formUnion(named)
            if last == "0" { if named.contains(where: { wish.weight($0) > 1 }) { isTurned = true } } else if !named.contains(where: { wish.weight($0) > 1 }) { isRight = false }
        }
        if !must.isSubset(of: meant.traits) || !wish.never.isSubset(of: meant.traits) || !wish.without.isSubset(of: meant.slots) || Bar.allCases.contains(where: { wish.weight($0) > 4 && !meant.bars.contains($0) }) { isRight = false }
        all += 1
        if isTurned { turned.append(sentence) } else if isRight { right += 1 }
    }
    // Whoever teaches it new words sees at once if others get lost. Better numbers belong in here.
    check(right >= 1_070 && turned.count <= 7, "\(right) of \(all) sentences are read as they are meant, \(turned.count) turned around \(turned.count > 7 ? turned.description : "")")
}
