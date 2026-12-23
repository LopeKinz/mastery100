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
        /// A slot that can be ruled out as a whole.
        var slot: String?

        init(_ label: String, _ phrases: [String], weights: [Bar: BuildWish.Weight] = [:], trait: String? = nil, slot: String? = nil) {
            self.label = label
            self.phrases = phrases.map { $0.split(separator: " ") }
            self.weights = weights
            self.trait = trait
            self.slot = slot
        }

        /// It names a part and not what the weapon should be good at.
        var isPart: Bool { trait != nil || slot != nil }
    }

    private static let words: [Word] = [
        Word("fast to aim", ["ads", "ads speed", "ads time", "ads fast*", "fast* ads", "quick* ads", "schnell* ads", "fast* to ads", "quick* to ads", "aim* speed", "aim* down sight* speed", "fast* handling", "sprint to fire*", "schnell* visier*", "schnell* im visier", "aim fast*", "fast* aim*", "quick* aim*", "aim* quick*", "aim* down", "quick* to aim", "fast* to aim", "schnell* ziel*", "schnell* anvis*", "schnell* zu ziel*", "anvisier*", "handling", "quickscop*", "snap*"], weights: [.handling: .most]),
        Word("fast on your feet", ["movement", "mobility", "mobil*", "move fast*", "run fast*", "speed", "strafe*", "strafing", "beweglich*", "laufen", "lauftempo", "bewegung*", "light weapon", "lightweight", "leichte waffe", "leichtgewicht*"], weights: [.mobility: .most]),
        Word("fast", ["fast", "faster", "quick*", "rush*", "aggressi*", "agile", "schnell*", "flink*", "flott*", "wendig*"], weights: [.mobility: .most, .handling: .most]),
        Word("steady", ["steady", "stable", "stability", "recoil", "kick", "control", "controllable", "easy to control", "accura*", "precis*", "laser beam*", "ruhig*", "stabil*", "ruckstoss*", "genau", "genauer", "genauigkeit", "prazis*", "kontrollier*", "kontrolle", "treffsicher*"], weights: [.accuracy: .most]),
        Word("mounted", ["mount*", "aufgelegt*", "auflegen"], weights: [.accuracy: .most, .range: .important]),
        Word("close range", ["close range*", "short range*", "close quarter*", "close combat", "close", "near", "small* map*", "tight*", "cqb", "cqc", "point blank", "nah", "nahkampf*", "nahe", "kurz* distanz*", "kurz* reichweite*", "kurz* entfernung*", "klein* map*", "klein* karte*", "eng* map*", "eng* karte*"], weights: [.handling: .most, .mobility: .important]),
        Word("medium range", ["mid* range*", "medium range*", "medium distance*", "mittler* distanz*", "mittler* reichweite*", "mittler* entfernung*"], weights: [.range: .important, .accuracy: .important, .handling: .important]),
        Word("long range", ["long range*", "long distance*", "bullet speed", "bullet velocity", "range", "far", "distance*", "longshot*", "big* map*", "large* map*", "open map*", "reichweite*", "weit", "weite", "distanz*", "entfernung*", "gross* map*", "gross* karte*", "offen* map*", "offen* karte*"], weights: [.range: .most, .accuracy: .important]),
        Word("from the hip", ["hipfire*", "hip fire*", "from the hip", "hufte", "huftfeuer"], weights: [.handling: .most, .accuracy: .important]),
        Word("damage", ["damage", "power*", "hard hitting", "ttk", "schaden", "durchschlag*", "stark*", "wucht*"], weights: [.damage: .most, .range: .important]),
        Word("balanced", ["balanced", "allround*", "all round*", "versatile", "ausgewogen*", "ausgeglichen*", "vielseitig*"], weights: BuildMaker.Style.balanced.weights),
        Word("suppressor", ["suppress*", "supress*", "surpress*", "suppres*", "silenc*", "quiet*", "silent*", "stealth*", "schalld*", "schald*", "schallged*", "leise*", "lautlos*", "heimlich*"], trait: "suppressor"),
        Word("scope", ["scope*", "zoom*", "magnif*", "zielfernrohr*", "vergrosser*"], trait: "scope"),
        Word("bipod", ["bipod*", "zweibein*"], trait: "bipod"),
        Word("large magazine", ["big* mag*", "large* mag*", "extended mag*", "more ammo", "more rounds", "more bullets", "drum*", "gross* mag*", "mehr munition", "viel munition", "mehr schuss", "trommel*"], trait: "large-magazine"),
        Word("launcher", ["launcher*", "grenade*", "granat*", "werfer*"], trait: "launcher"),
        Word("visible laser", ["visible laser*", "sichtbar* laser*"], trait: "visible-laser"),
        Word("laser", ["laser*"], slot: "laser"),
        // No bar says how fast a weapon reloads, so this is no wish for a fast one.
        Word("", ["reload speed", "reload time", "fast* reload*", "quick* reload*", "schnell* nachlad*", "schnell* nachzuladen"])
    ]
    private static let groups: [(id: String, phrases: [[Substring]])] = [
        ("ar", ["assault rifle*", "sturmgewehr*", "ar"]), ("smg", ["smg*", "submachine*", "maschinenpistole*", "mp"]), ("shotgun", ["shotgun*", "schrotflinte*", "flinte*"]), ("lmg", ["lmg*", "machine gun*", "maschinengewehr*", "mg"]),
        ("marksman", ["marksman*", "dmr*", "prazisionsgewehr*"]), ("sniper", ["sniper*", "scharfschutz*"]), ("pistol", ["pistol*", "handgun*", "revolver*"])
    ].map { ($0.0, $0.1.map { $0.split(separator: " ") }) }

    private static let no = Set(["no", "not", "without", "ohne", "kein", "keine", "keinen", "keinem", "keiner", "nicht", "nichts", "never", "nie", "dont", "doesnt", "isnt", "arent", "wont", "avoid", "neither", "weder"]).union(idle)
    /// "Range doesn't matter", "Reichweite ist egal". Behind "recoil" only these take the wish back: nobody wishes for recoil.
    private static let idle: Set = ["egal", "unwichtig", "unimportant", "irrelevant"]
    private static let or: Set = ["or", "nor", "oder", "noch"], and: Set = ["and", "und"], with: Set = ["with", "mit"], articles: Set = ["a", "an", "the", "any", "ein", "eine", "einen", "einem", "einer", "der", "die", "das", "den"]
    /// A new thought begins: a "no" before it does not reach further.
    private static let breaks: Set = ["but", "however", "aber", "sondern", "doch"]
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

    private enum Token {
        case wish(Word, said: String), no(String), or, and, with, end, other

        var isWish: Bool { if case .wish = self { return true } else { return false } }
        var isPart: Bool { if case .wish(let word, _) = self { return word.isPart } else { return false } }
        var isOr: Bool { if case .or = self { return true } else { return false } }
        var isEnd: Bool { if case .end = self { return true } else { return false } }
        /// Up to here a "no" looks for the word it belongs to.
        var isBreak: Bool { if case .and = self { return true } else { return isOr || isEnd } }
    }

    private static func tokens(_ list: [String]) -> [Token] {
        var result: [Token] = [], i = 0
        while i < list.count {
            let word = list[i]
            // The longest phrase wins: "close range" is no "range", and a small magazine is no large one.
            let hits = words.compactMap { word in word.phrases.filter { fits($0, list[i...]) }.map(\.count).max().map { (word: word, count: $0) } }
            if let hit = hits.max(by: { $0.count < $1.count }) {
                result.append(.wish(hit.word, said: word))
                i += hit.count
                continue
            }
            if word == "|" { result.append(.end) } else if no.contains(word) { result.append(.no(word)) } else if or.contains(word) { result.append(.or) } else if and.contains(word) { result.append(.and) }
            else if with.contains(word) { result.append(.with) } else if !articles.contains(word) { result.append(.other) }
            i += 1
        }
        return result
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
            // Others say nothing about the weapon, and one of them is called Munition.
            guard ["small", "gunfight", "ground-war"].contains(map.kind), let start = list.indices.first(where: { list[$0...].starts(with: name) }) else { continue }
            list.replaceSubrange(start..<start + name.count, with: [map.kind == "ground-war" ? "big" : "small", "map"])
        }
        if reading.group == nil { reading.group = list.indices.lazy.compactMap { i in groups.first { $0.phrases.contains { fits($0, list[i...]) } }?.id }.first }

        /// Where a "no" stands: it waits for its word, it has had it, or it goes on to the next one.
        enum No { case none, waits(String), used(String), goesOn(String) }
        /// "No laser, scope or suppressor": nothing but parts, up to an "or" and one more.
        func isList(_ rest: ArraySlice<Token>) -> Bool {
            guard let or = rest.firstIndex(where: \.isOr), or + 1 < rest.endIndex else { return false }
            return rest[..<or].allSatisfy { $0.isPart || $0.isEnd } && rest[or + 1].isPart
        }
        let tokens = Self.tokens(list)
        var state = No.none
        for (i, token) in tokens.enumerated() {
            let rest = tokens[(i + 1)...], part = rest.prefix { !$0.isBreak }
            switch token {
            case .wish(let word, let said):
                // "No recoil" is a wish for control, not against it.
                let isRecoil = ["recoil", "kick"].contains(said) || said.hasPrefix("ruckstoss")
                switch state {
                case .waits(let no):
                    take(word, isNo: !isRecoil, &reading)
                    state = .used(isRecoil ? "" : no)
                case .goesOn(let no):
                    // "No laser or fast" still wants to be fast, and "quiet" is always a wish.
                    take(word, isNo: word.isPart && !["quiet", "silen", "suppressed", "stealth", "leise", "lautlos"].contains(where: said.hasPrefix), &reading)
                    state = .used(no)
                case .none, .used:
                    // "Scope not needed", "Schalldämpfer brauche ich nicht": a "no" that no other word follows belongs to the one before it.
                    let isBehind = !part.contains(where: \.isWish) && part.contains { if case .no(let no) = $0 { return !isRecoil || idle.contains(no) || ["doesnt", "isnt"].contains(no) } else { return false } }
                    take(word, isNo: isBehind, &reading)
                    state = .none
                }
            case .no(let word): state = part.contains(where: \.isWish) ? .waits(word) : .none
            case .or: if case .used(let no) = state { state = .goesOn(no) } else { state = .none }
            // "Without laser and scope" rules out both, "no laser and a scope" does not.
            case .and: if case .used(let no) = state, ["without", "ohne"].contains(no) { state = .goesOn(no) } else { state = .none }
            case .end: if case .used(let no) = state, !no.isEmpty, isList(rest) { state = .goesOn(no) } else { state = .none }
            // "Not with a scope" still waits for its word, "no laser with a suppressor" has had it.
            case .with: if case .waits = state { break } else { state = .none }
            case .other: break
            }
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

    private static func take(_ word: Word, isNo: Bool, _ reading: inout Reading) {
        func note(_ text: String) { if !reading.understood.contains(text) { reading.understood.append(text) } }
        if let slot = word.slot {
            // With one is what every build has if it helps.
            if isNo { reading.wish.without.insert(slot); note("no \(word.label)") }
            return
        }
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
        guard !isNo, !word.label.isEmpty else { return }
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
        case "headshot", "focused": wish.weights = [.accuracy: .most, .handling: .important]
        // Within the distance of full damage, and that ends sooner with less range.
        case "one-shot": wish.weights = [.range: .most, .accuracy: .most, .handling: .important]
        case "quickscope": wish.weights = [.handling: .most]; wish.ifPossible = ["scope"]
        case "prone", "mounted", "crouched", "stationary": wish.weights = [.accuracy: .most, .range: .important]
        case "double-kill", "rapid", "without-reloading", "without-releasing": wish.weights = [.accuracy: .important, .handling: .important]; wish.ifPossible = ["large-magazine"]; wish.never = ["small-magazine"]
        case "grenade-launcher": wish.must = ["launcher"]
        default: wish.weights = BuildMaker.Style.balanced.weights
        }
        return wish
    }
}
