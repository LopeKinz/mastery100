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

    private struct Word: Sendable {
        let label: String
        /// Phrases, word by word; "aim*" stands for everything that begins with "aim".
        let phrases: [[Substring]]
        var weights: [Bar: BuildWish.Weight] = [:]
        var trait: String?

        init(_ label: String, _ phrases: [String], weights: [Bar: BuildWish.Weight] = [:], trait: String? = nil) {
            self.label = label
            self.phrases = phrases.map { $0.split(separator: " ") }
            self.weights = weights
            self.trait = trait
        }
    }

    private static let words: [Word] = [
        Word("fast to aim", ["ads", "aim fast*", "fast* aim*", "quick* aim*", "aim* quick*", "aim* down", "quick* to aim", "fast* to aim", "schnell* ziel*", "schnell* anvis*", "schnell* zu ziel*", "anvisier*", "handling", "quickscop*", "snap*"], weights: [.handling: .most]),
        Word("fast on your feet", ["movement", "mobility", "mobil*", "move fast*", "run fast*", "speed", "strafe*", "strafing", "beweglich*", "laufen", "lauftempo", "bewegung*", "light weapon", "lightweight", "leichte waffe", "leichtgewicht*"], weights: [.mobility: .most]),
        Word("fast", ["fast", "faster", "quick*", "rush*", "aggressi*", "agile", "schnell*", "flink*", "flott*", "wendig*"], weights: [.mobility: .most, .handling: .most]),
        Word("steady", ["steady", "stable", "stability", "recoil", "kick", "control", "controllable", "easy to control", "accura*", "precis*", "laser beam*", "ruhig*", "stabil*", "ruckstoss*", "genau", "genauer", "genauigkeit", "prazis*", "kontrollier*", "kontrolle", "treffsicher*"], weights: [.accuracy: .most]),
        Word("mounted", ["mount*", "aufgelegt*", "auflegen"], weights: [.accuracy: .most, .range: .important]),
        Word("close range", ["close range*", "short range*", "close quarter*", "close combat", "close", "near", "small* map*", "tight*", "cqb", "cqc", "point blank", "nah", "nahkampf*", "nahe", "kurz* distanz*", "kurz* reichweite*", "kurz* entfernung*", "klein* map*", "klein* karte*", "eng* map*", "eng* karte*"], weights: [.handling: .most, .mobility: .important]),
        Word("medium range", ["mid* range*", "medium range*", "medium distance*", "mittler* distanz*", "mittler* reichweite*", "mittler* entfernung*"], weights: [.range: .important, .accuracy: .important, .handling: .important]),
        Word("long range", ["long range*", "long distance*", "range", "far", "distance*", "longshot*", "big* map*", "large* map*", "open map*", "reichweite*", "weit", "weite", "distanz*", "entfernung*", "gross* map*", "gross* karte*", "offen* map*", "offen* karte*"], weights: [.range: .most, .accuracy: .important]),
        Word("from the hip", ["hipfire*", "hip fire*", "from the hip", "hufte", "huftfeuer"], weights: [.handling: .most, .accuracy: .important]),
        Word("damage", ["damage", "power*", "hard hitting", "ttk", "schaden", "durchschlag*", "stark*", "wucht*"], weights: [.damage: .most, .range: .important]),
        Word("balanced", ["balanced", "allround*", "all round*", "versatile", "ausgewogen*", "ausgeglichen*", "vielseitig*"], weights: BuildMaker.Style.balanced.weights),
        Word("suppressor", ["suppress*", "silenc*", "quiet*", "silent*", "stealth*", "schalldampf*", "leise*", "lautlos*", "heimlich*"], trait: "suppressor"),
        Word("scope", ["scope*", "zoom*", "magnif*", "zielfernrohr*", "vergrosser*"], trait: "scope"),
        Word("bipod", ["bipod*", "zweibein*"], trait: "bipod"),
        Word("large magazine", ["big* mag*", "large* mag*", "extended mag*", "more ammo", "more rounds", "more bullets", "drum*", "gross* mag*", "mehr munition", "viel munition", "mehr schuss", "trommel*"], trait: "large-magazine"),
        Word("launcher", ["launcher*", "grenade*", "granat*", "werfer*"], trait: "launcher"),
        Word("visible laser", ["laser*"], trait: "visible-laser")
    ]
    private static let longest = words.flatMap(\.phrases).map(\.count).max() ?? 1
    private static let groups: [(id: String, phrases: [[Substring]])] = [
        ("ar", ["assault rifle*", "sturmgewehr*", "ar"]), ("smg", ["smg*", "submachine*", "maschinenpistole*", "mp"]), ("shotgun", ["shotgun*", "schrotflinte*", "flinte*"]), ("lmg", ["lmg*", "machine gun*", "maschinengewehr*", "mg"]),
        ("marksman", ["marksman*", "dmr*", "prazisionsgewehr*"]), ("sniper", ["sniper*", "scharfschutz*"]), ("pistol", ["pistol*", "handgun*", "revolver*"])
    ].map { ($0.0, $0.1.map { $0.split(separator: " ") }) }

    private static let no: Set = ["no", "not", "without", "ohne", "kein", "keine", "keinen", "keinem", "keiner", "nicht", "never", "nie", "dont", "doesnt", "avoid"], joins: Set = ["or", "and", "nor", "oder", "und", "noch"]
    /// A new thought begins: a "no" before it does not reach further.
    private static let breaks: Set = ["but", "with", "however", "aber", "mit", "sondern", "doch"]
    /// Words of weapon names that also mean something else.
    private static let everyday: Set = ["type", "burst", "edge", "carbon", "signal"]

    /// Small letters without accents; "|" where a thought ends.
    private static func split(_ sentence: String) -> [String] {
        let text = Array(sentence.lowercased().map { $0 == "ß" ? "ss" : String($0) }.joined().folding(options: .diacriticInsensitive, locale: nil))
        var list: [String] = [], word = ""
        func end() {
            if !word.isEmpty { list.append(breaks.contains(word) ? "|" : word) }
            word = ""
        }
        for (i, letter) in text.enumerated() where !"'’‘`´".contains(letter) {
            if letter.isLetter || letter.isNumber { word.append(letter); continue }
            end()
            // The dot in "WZ.55", "8.6" and ".50" ends no thought.
            let isInName = letter == "." && i + 1 < text.count && (text[i + 1].isLetter || text[i + 1].isNumber)
            if ",;:!?()\n".contains(letter) || letter == "." && !isInName { list.append("|") }
        }
        end()
        return list
    }

    private static func fits(_ phrase: [Substring], _ list: ArraySlice<String>) -> Bool {
        phrase.count <= list.count && zip(phrase, list).allSatisfy { $0.hasSuffix("*") ? $1.hasPrefix($0.dropLast()) : $1 == $0 }
    }

    static func read(_ sentence: String, data: GameData) -> Reading {
        var reading = Reading(), list = split(sentence)
        // Names first: "Silkworm" and "Type 73" must not be read as wishes.
        if let (weapon, place) = find(in: list, data) {
            reading.weapon = weapon.id
            reading.group = data.weaponClass(of: weapon).id
            list.removeSubrange(place)
        }
        for map in data.maps {
            let name = split(map.name)
            guard let start = list.indices.first(where: { list[$0...].starts(with: name) }) else { continue }
            list.replaceSubrange(start..<start + name.count, with: map.kind == "small" || map.kind == "gunfight" ? ["small", "map"] : map.kind == "ground-war" ? ["big", "map"] : [])
        }
        if reading.group == nil { reading.group = list.indices.lazy.compactMap { i in groups.first { $0.phrases.contains { fits($0, list[i...]) } }?.id }.first }

        var isNo = false, isCarried = false, i = 0
        while i < list.count {
            if list[i] == "|" { (isNo, isCarried) = (false, false); i += 1; continue }
            if no.contains(list[i]) { (isNo, isCarried) = (true, false); i += 1; continue }
            // The longest phrase wins: "close range" is no "range", and a small magazine is no large one.
            let hits = words.compactMap { word in word.phrases.filter { fits($0, list[i...]) }.map(\.count).max().map { (word: word, count: $0) } }
            guard let hit = hits.max(by: { $0.count < $1.count }) else { i += 1; continue }
            take(hit.word, said: list[i], isNo: isNo, isCarried: isCarried, &reading)
            i += hit.count
            // "no laser or scope" rules out both.
            isCarried = isNo && i < list.count && joins.contains(list[i])
            isNo = isCarried
        }
        return reading
    }

    /// The weapon that is named, written together or not: "kastov762", "x58 nyx". One word of the name is enough if only one weapon has it.
    private static func find(in list: [String], _ data: GameData) -> (Weapon, Range<Int>)? {
        let names = Dictionary(data.weapons.map { (split($0.name).joined(), $0) }, uniquingKeysWith: { a, _ in a })
        for count in stride(from: min(5, list.count), to: 0, by: -1) {
            for start in 0...(list.count - count) { if let weapon = names[list[start..<start + count].joined()] { return (weapon, start..<start + count) } }
        }
        for (i, word) in list.enumerated() where word.count > 3 && word.allSatisfy(\.isLetter) && !everyday.contains(word) {
            let found = data.weapons.filter { split($0.name).contains(word) }
            if found.count == 1 { return (found[0], i..<i + 1) }
        }
        return nil
    }

    private static func take(_ word: Word, said: String, isNo: Bool, isCarried: Bool, _ reading: inout Reading) {
        func note(_ text: String) { if !reading.understood.contains(text) { reading.understood.append(text) } }
        if let trait = word.trait {
            if isNo {
                reading.wish.never.insert(trait)
                reading.wish.must.remove(trait)
                note("no \(word.label)")
            } else if trait != "visible-laser" {
                reading.wish.must.insert(trait)
                reading.wish.never.remove(trait)
                note(word.label)
            }
            return
        }
        // "no recoil" is a wish for control, not against it, and "no laser and fast" still wants to be fast.
        guard !isNo || isCarried || ["recoil", "kick"].contains(said) || said.hasPrefix("ruckstoss") else { return }
        for (bar, weight) in word.weights where (reading.wish.weights[bar] ?? .none).rawValue < weight.rawValue { reading.wish.weights[bar] = weight }
        note(word.label)
    }

    /// The wish that a camo task brings along: longshots want range, suppressed kills a suppressor.
    static func wish(for kind: String?) -> BuildWish {
        var wish = BuildWish()
        switch kind {
        case "longshot": wish.weights = [.range: .most, .accuracy: .most]
        case "point-blank", "sliding", "jumping", "moving", "from-behind": wish.weights = [.mobility: .most, .handling: .most]
        case "hipfire": wish.weights = [.accuracy: .important, .mobility: .important, .handling: .most]
        case "akimbo": wish.weights = [.accuracy: .important, .mobility: .important, .handling: .important]; wish.must = ["akimbo"]
        case "suppressed": wish.weights = BuildMaker.Style.balanced.weights; wish.must = ["suppressor"]
        case "headshot", "one-shot", "focused": wish.weights = [.accuracy: .most, .handling: .important]
        case "quickscope": wish.weights = [.handling: .most]; wish.ifPossible = ["scope"]
        case "prone", "mounted", "crouched", "stationary": wish.weights = [.accuracy: .most, .range: .important]
        case "double-kill", "rapid", "without-reloading", "without-releasing": wish.weights = [.accuracy: .important, .handling: .important]; wish.ifPossible = ["large-magazine"]
        case "grenade-launcher": wish.must = ["launcher"]
        default: wish.weights = BuildMaker.Style.balanced.weights
        }
        return wish
    }
}
