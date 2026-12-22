import Foundation

/// Turns a sentence into a wish without any model, so it works on every iPhone and offline. It knows the words players
/// use, in English and German, and says what it understood.
enum WishReader {
    struct Reading: Equatable, Sendable {
        var wish = BuildWish()
        /// Id of the weapon or the class that was named.
        var weapon: String?
        var group: String?
        /// In the player's words: "fast", "no visible laser".
        var understood: [String] = []
    }

    private struct Word {
        let label: String
        let words: [String]
        var weights: [Bar: BuildWish.Weight] = [:]
        var trait: String?
    }

    private static let words: [Word] = [
        Word(label: "fast to aim", words: ["ads", "aim fast", "fast aim", "quick aim", "aim down", "schnell ziel", "schnell anvis", "schneller ziel", "schneller anvis", "anvisier", "handling", "quickscope", "snap"], weights: [.handling: .most]),
        Word(label: "fast on your feet", words: ["movement", "mobility", "mobil", "move fast", "run fast", "speed", "strafe", "beweglich", "laufen", "lauftempo", "bewegung", "leicht"], weights: [.mobility: .most]),
        Word(label: "fast", words: ["fast", "quick", "rush", "aggressive", "agile", "schnell", "flink", "flott", "aggressiv", "wendig"], weights: [.mobility: .most, .handling: .most]),
        Word(label: "steady", words: ["steady", "stable", "recoil", "control", "accura", "precis", "laser beam", "no kick", "ruhig", "stabil", "ruckstoss", "genau", "prazis", "kontroll", "treffsicher"], weights: [.accuracy: .most]),
        Word(label: "long range", words: ["long range", "range", "far", "distance", "longshot", "big map", "large map", "open map", "reichweite", "weit", "distanz", "entfernung", "grosse map", "grosse karte", "offene map"], weights: [.range: .most, .accuracy: .important]),
        Word(label: "close range", words: ["close", "near", "small map", "tight", "cqb", "point blank", "nah", "kleine map", "kleine karte", "enge map", "enge karte"], weights: [.handling: .most, .mobility: .important]),
        Word(label: "from the hip", words: ["hipfire", "hip fire", "from the hip", "hufte", "huftfeuer"], weights: [.handling: .most, .accuracy: .important]),
        Word(label: "damage", words: ["damage", "power", "hard hitting", "ttk", "schaden", "durchschlag", "stark", "wucht"], weights: [.damage: .most, .range: .important]),
        Word(label: "balanced", words: ["balanced", "allround", "all round", "versatile", "ausgewogen", "ausgeglichen", "allrounder", "vielseitig"], weights: BuildMaker.Style.balanced.weights),
        Word(label: "suppressor", words: ["suppress", "silenc", "quiet", "silent", "stealth", "schalldampf", "leise", "lautlos", "heimlich"], trait: "suppressor"),
        Word(label: "scope", words: ["scope", "zoom", "magnif", "zielfernrohr", "vergrosser"], trait: "scope"),
        Word(label: "bipod", words: ["bipod", "mount", "zweibein", "aufleg"], trait: "bipod"),
        Word(label: "large magazine", words: ["magazin", "big mag", "large mag", "more ammo", "more rounds", "drum", "mehr munition", "viel munition", "mehr schuss", "trommel"], trait: "large-magazine"),
        Word(label: "launcher", words: ["launcher", "grenade", "granat", "werfer"], trait: "launcher"),
        Word(label: "visible laser", words: ["laser"], trait: "visible-laser")
    ]
    private static let groups: [String: [String]] = [
        "ar": ["assault rifle", "sturmgewehr", " ar "], "smg": ["smg", "submachine", "maschinenpistole", " mp "], "shotgun": ["shotgun", "schrotflinte", "flinte"], "lmg": ["lmg", "machine gun", " mg "],
        "marksman": ["marksman", "dmr", "prazisionsgewehr"], "sniper": ["sniper", "scharfschutz"], "pistol": ["pistol", "handgun", "revolver"]
    ]
    private static let no = ["no", "not", "without", "ohne", "kein", "keine", "keinen", "nicht", "never", "nie"]

    static func plain(_ text: String) -> String {
        let folded = text.lowercased().map { $0 == "ß" ? "ss" : String($0) }.joined().folding(options: .diacriticInsensitive, locale: nil)
        return " " + folded.map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ") + " "
    }

    static func read(_ sentence: String, data: GameData) -> Reading {
        var reading = Reading()
        var text = plain(sentence)
        // Names first: "Silkworm" and "Type 73" must not be read as wishes. The longest name wins ("Cronen Squall", not "Cronen").
        let compact: (String) -> String = { $0.filter { $0.isLetter || $0.isNumber } }
        for weapon in data.weapons.sorted(by: { $0.name.count > $1.name.count }) where reading.weapon == nil {
            let name = plain(weapon.name)
            if text.contains(name) || compact(name).count > 2 && text.split(separator: " ").contains(where: { compact(String($0)) == compact(name) }) || compact(name).count > 4 && compact(text).contains(compact(name)) {
                reading.weapon = weapon.id
                reading.group = data.weaponClass(of: weapon).id
                text = text.replacingOccurrences(of: name, with: " ")
            }
        }
        if reading.weapon == nil {
            // "Striga" or "Mosin" is enough, "Cronen" is not: there are two.
            let said = text.split(separator: " ").map(String.init).filter { $0.count > 3 && $0.allSatisfy(\.isLetter) }
            let hits = said.compactMap { word -> (String, Weapon)? in
                let found = data.weapons.filter { plain($0.name).split(separator: " ").contains(Substring(word)) }
                return found.count == 1 ? (word, found[0]) : nil
            }
            if let (word, weapon) = hits.first {
                reading.weapon = weapon.id
                reading.group = data.weaponClass(of: weapon).id
                text = text.replacingOccurrences(of: " \(word) ", with: " ")
            }
        }
        if reading.group == nil { reading.group = groups.filter { $0.value.contains { text.contains($0) } }.keys.min() }
        for map in data.maps where text.contains(plain(map.name)) {
            text = text.replacingOccurrences(of: plain(map.name), with: map.kind == "small" || map.kind == "gunfight" ? " small map " : map.kind == "ground-war" ? " big map " : " ")
        }

        // Part by part: a "no" only turns around what follows it in the same part.
        var used = Set<String>()
        for word in words {
            guard let (hit, range) = word.words.lazy.compactMap({ w in text.range(of: w.hasPrefix(" ") ? w : " " + w).map { (w, $0) } }).first else { continue }
            let before = text[..<range.lowerBound].split(separator: " ").suffix(2).map(String.init), isNegated = before.contains { no.contains($0) }
            if let trait = word.trait {
                if isNegated {
                    reading.wish.never.insert(trait)
                    reading.understood.append("no \(word.label)")
                } else if trait != "visible-laser" {
                    reading.wish.must.insert(trait)
                    reading.understood.append(word.label)
                }
            } else if isNegated, word.label == "steady", hit.hasPrefix("recoil") || hit.hasPrefix("ruckstoss") || hit == "no kick" {
                // "no recoil" is a wish for control, not against it.
                merge(word, &reading)
            } else if !isNegated {
                // "fast to aim" already says what "fast" would say again.
                if word.label == "fast", !used.isDisjoint(with: ["fast to aim", "fast on your feet"]) { continue }
                merge(word, &reading)
            }
            used.insert(word.label)
        }
        return reading
    }

    private static func merge(_ word: Word, _ reading: inout Reading) {
        for (bar, weight) in word.weights where (reading.wish.weights[bar] ?? .none).rawValue < weight.rawValue { reading.wish.weights[bar] = weight }
        reading.understood.append(word.label)
    }

    /// The wish that a camo task brings along: longshots want range, suppressed kills a suppressor.
    static func wish(for kind: String?) -> BuildWish {
        var wish = BuildWish()
        switch kind {
        case "longshot": wish.weights = [.range: .most, .accuracy: .most]
        case "point-blank", "sliding", "jumping", "moving", "from-behind": wish.weights = [.mobility: .most, .handling: .most]
        case "hipfire", "akimbo": wish.weights = [.accuracy: .important, .mobility: .important, .handling: .most]
        case "suppressed": wish.weights = BuildMaker.Style.balanced.weights; wish.must = ["suppressor"]
        case "headshot", "one-shot", "focused": wish.weights = [.accuracy: .most, .handling: .important]
        case "quickscope": wish.weights = [.handling: .most]; wish.must = ["scope"]
        case "prone", "mounted", "crouched", "stationary": wish.weights = [.accuracy: .most, .range: .important]
        case "double-kill", "rapid", "without-reloading", "without-releasing": wish.weights = [.accuracy: .important, .handling: .important]; wish.must = ["large-magazine"]
        case "grenade-launcher": wish.must = ["launcher"]
        default: wish.weights = BuildMaker.Style.balanced.weights
        }
        return wish
    }
}
