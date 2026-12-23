import Foundation

/// Turns a sentence into a wish without any model, so it works on every iPhone and offline. It knows the words players
/// use, in English and German, and says what it understood.
enum WishReader {
    struct Reading: Equatable, Sendable {
        /// What was read.
        var sentence = ""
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
        /// Slots that can be ruled out as a whole. "With a grip" says nothing: every build has one if it helps.
        var slots: [String] = []
        /// Welcome if the weapon has such a part.
        var bonus: String?
        /// Ruled out by these words, although no "no" stands before them.
        var bans: String?

        init(_ label: String, _ phrases: [String], weights: [Bar: BuildWish.Weight] = [:], trait: String? = nil, slots: [String] = [], bonus: String? = nil, bans: String? = nil) {
            self.label = label
            self.phrases = phrases.map { $0.split(separator: " ") }
            self.weights = weights
            self.trait = trait
            self.slots = slots
            self.bonus = bonus
            self.bans = bans
        }

        /// It names a part and not what the weapon should be good at.
        var isPart: Bool { trait != nil || !slots.isEmpty }
    }

    private static let words: [Word] = [
        Word("fast to aim", ["ads", "ads speed", "ads time", "ads fast*", "fast* ads", "quick* ads", "schnell* ads", "fast* to ads", "quick* to ads", "aim* speed", "aim* down sight* speed", "fast* handling", "sprint to fire*", "schnell* visier*", "schnell* im visier", "aim fast*", "fast* aim*", "quick* aim*", "aim* quick*", "aim* down", "quick* to aim", "fast* to aim", "schnell* ziel*", "schnell* anvis*", "schnell* zu ziel*", "anvisier*", "handling", "quickscop*", "snap*"], weights: [.handling: .most]),
        Word("fast on your feet", ["movement", "mobility", "mobil*", "move fast*", "run fast*", "speed", "strafe*", "strafing", "beweglich*", "laufen", "tempo", "lauftempo", "bewegung*", "light weapon", "lightweight", "leichte waffe", "leichtgewicht*"], weights: [.mobility: .most]),
        Word("fast", ["fast", "faster", "fsat", "too slow", "so slow", "zu langsam", "so langsam", "short barrel*", "kurz* lauf", "quick*", "rush*", "aggressi*", "agile", "schnell*", "flink*", "flott*", "wendig*"], weights: [.mobility: .most, .handling: .most]),
        Word("steady", ["steady", "stable", "stability", "recoil", "kick", "control", "controllable", "easy to control", "accura*", "precis*", "laser beam*", "laserbeam*", "like a laser*", "wie ein laser*", "ruhig*", "stabil*", "ruckstoss*", "genau", "genauer", "genauigkeit", "prazis*", "kontrollier*", "kontrolle", "treffsicher*"], weights: [.accuracy: .most]),
        Word("mounted", ["mount*", "aufgelegt*", "auflegen"], weights: [.accuracy: .most, .range: .important]),
        Word("close range", ["close range*", "short range*", "close quarter*", "close combat", "close", "near", "small* map*", "tight*", "cqb", "cqc", "point blank", "nah", "nahkampf*", "nahe", "kurz* distanz*", "kurz* reichweite*", "kurz* entfernung*", "klein* map*", "klein* karte*", "eng* map*", "eng* karte*"], weights: [.handling: .most, .mobility: .important]),
        Word("medium range", ["mid* range*", "medium range*", "medium distance*", "mittler* distanz*", "mittler* reichweite*", "mittler* entfernung*"], weights: [.range: .important, .accuracy: .important, .handling: .important]),
        Word("long range", ["long range*", "long distance*", "bullet speed", "bullet velocity", "long barrel*", "lang* lauf", "range", "far", "distance*", "longshot*", "big* map*", "large* map*", "open map*", "reichweite*", "weit", "weite", "distanz*", "entfernung*", "gross* map*", "gross* karte*", "offen* map*", "offen* karte*"], weights: [.range: .most, .accuracy: .important]),
        Word("from the hip", ["hipfire*", "hip fire*", "from the hip", "hufte", "huftfeuer"], weights: [.handling: .most, .accuracy: .important]),
        Word("damage", ["damage", "power*", "hard hitting", "ttk", "schaden", "durchschlag*", "stark*", "wucht*"], weights: [.damage: .most, .range: .important]),
        Word("balanced", ["balanced", "allround*", "all round*", "versatile", "ausgewogen*", "ausgeglichen*", "vielseitig*"], weights: BuildMaker.Style.balanced.weights),
        Word("suppressor", ["suppress*", "supress*", "surpress*", "suppres*", "silenc*", "quiet*", "silent*", "stealth*", "schalld*", "schald*", "schallged*", "schalli*", "supp", "not loud", "too loud", "no noise", "nicht laut", "zu laut", "kein larm", "undetected", "off the radar", "off the minimap", "not on the minimap", "dont show* on the minimap", "dont show* on radar", "dont show* up on*", "nicht auf der minimap", "nicht auf dem radar", "nicht auf der karte", "leise*", "lautlos*", "heimlich*"], trait: "suppressor"),
        Word("scope", ["scope*", "zoom*", "acog*", "optic* with zoom*", "sight* with zoom*", "visier* mit zoom*", "visier* mit vergrosser*", "magnif*", "zielfernrohr*", "vergrosser*"], trait: "scope"),
        Word("bipod", ["bipod*", "zweibein*"], trait: "bipod"),
        Word("large magazine", ["big* mag*", "large* mag*", "extended mag*", "big* clip*", "large* clip*", "erweitert* mag*", "more ammo", "more rounds", "more bullets", "mehr kugeln", "mehr patronen", "viel* kugeln", "viel* schuss", "drum*", "gross* mag*", "mehr munition", "viel munition", "mehr schuss", "trommel*"], trait: "large-magazine"),
        Word("launcher", ["grenade launcher*", "launcher*", "grenade*", "granat*", "werfer*"], trait: "launcher"),
        Word("thermal scope", ["thermal scope*", "thermal optic*", "thermal sight*", "thermal*", "warmebild*"], trait: "thermal"),
        Word("akimbo", ["akimbo", "dual wield*", "beidhandig*"], trait: "akimbo"),
        Word("visible laser", ["visible laser*", "sichtbar* laser*"], trait: "visible-laser"),
        Word("no visible laser", ["invisible laser*", "hidden laser*", "unsichtbar* laser*", "laser* not visible*", "laser* but not visible*", "laser* is not visible*", "laser* that is not visible*", "laser* only if it is not visible*", "not see my laser*",
                                  "laser* nicht sichtbar*", "laser* aber nicht sichtbar*", "laser* der nicht sichtbar*", "laser* nicht sehen"], bans: "visible-laser"),
        Word("laser", ["laser*", "lazer*", "lasr"], slots: ["laser"]),
        Word("optic", ["optic*", "sight*", "red dot*", "reflex*", "holo*", "visier*", "optik*", "rotpunkt*"], slots: ["optic"]),
        Word("", ["muzzle flash*", "mundungsfeuer*", "scope glint*"]),
        Word("muzzle", ["muzzle*", "mundung*"], slots: ["muzzle"]),
        Word("barrel", ["barrel*", "lauf"], slots: ["barrel"]),
        Word("grip", ["grip*", "griff*"], slots: ["underbarrel", "rear-grip"]),
        Word("underbarrel", ["underbarrel*", "under barrel*", "foregrip*", "fore grip*", "vordergriff*", "unterlauf*"], slots: ["underbarrel"]),
        Word("rear grip", ["rear grip*", "pistol grip*", "hintergriff*"], slots: ["rear-grip"]),
        Word("magazine", ["mag", "mags", "magazin*"], slots: ["magazine"]),
        Word("stock", ["stock*", "schaft*", "schulterstutz*"], slots: ["stock"]),
        // An attachment of that name takes the stock off. An empty slot would leave it on.
        Word("no stock", ["no stock*", "without a stock", "without stock*", "stockless", "ohne schaft*", "ohne schulterstutz*", "kein* schaft*", "kein* schulterstutz*"], bonus: "no-stock"),
        Word("iron sights", ["iron sight*", "ironsight*", "kimme*"], slots: ["optic"]),
        Word("apex", ["apex*"], slots: ["apex"]),
        // No bar says how fast a weapon reloads, so this is no wish for a fast one.
        Word("", ["reload speed", "reload time", "fast* reload*", "quick* reload*", "schnell* nachlad*", "schnell* nachzuladen"])
    ]
    private static let groups: [(id: String, phrases: [[Substring]])] = [
        ("ar", ["assault rifle*", "sturmgewehr*", "ar"]), ("smg", ["smg*", "submachine*", "maschinenpistole*", "mp"]), ("shotgun", ["shotgun*", "schrotflinte*", "flinte*"]), ("lmg", ["lmg*", "machine gun*", "maschinengewehr*", "mg"]),
        ("marksman", ["marksman*", "dmr*", "prazisionsgewehr*"]), ("sniper", ["sniper*", "scharfschutz*"]), ("pistol", ["pistol*", "handgun*", "revolver*"])
    ].map { ($0.0, $0.1.map { $0.split(separator: " ") }) }

    private static let no: Set = ["no", "not", "non", "nope", "without", "never", "neither", "dont", "doesnt", "isnt", "arent", "wont", "cant", "cannot", "shouldnt", "avoid", "remove", "exclude", "skip", "hate", "except", "than", "off",
                                  "ohne", "kein", "keine", "keinen", "keinem", "keiner", "keins", "keinerlei", "nicht", "nichts", "nie", "niemals", "nein", "weder", "ausser", "statt", "anstatt", "anstelle", "verzicht", "verzichte", "verzichten", "hasse", "weg", "runter", "raus"]
    /// These go on over an "and": "I don't want a scope and a laser".
    private static let lasting: Set = ["without", "ohne", "dont", "wont", "cant", "cannot", "avoid", "remove", "exclude", "hate", "hasse"]
    /// Said with a "no", but none: "no doubt", "not only fast", "why not", "not fast enough".
    private static let idioms: Set = ["problem", "doubt", "zweifel", "idea", "question", "frage", "only", "just", "nur", "bloss"], why: Set = ["why", "warum", "wieso"], enough: Set = ["enough", "genug"], must: Set = ["must", "muss"]
    private static let praise: Set = ["nice", "good", "great", "fine", "ok", "okay", "cool", "perfect", "gut", "super", "schon", "toll", "perfekt", "gern", "gerne"]
    /// Two of them take each other back: "not without a suppressor".
    private static let without: Set = ["without", "ohne"]
    /// "Range doesn't matter", "Reichweite ist egal": no wish, and nothing is ruled out either.
    private static let idle: Set = ["egal", "unwichtig", "unimportant", "irrelevant", "whatever"], care: Set = ["care", "cares", "matter", "matters", "important", "wichtig", "interessiert", "problem"]
    /// Between "I don't care" and what it is about.
    private static let about: Set = ["about", "if", "how", "whether", "for", "wie", "ob", "um", "was"]
    private static let or: Set = ["or", "nor", "oder", "noch"], and: Set = ["and", "und"], with: Set = ["with", "mit"], articles: Set = ["a", "an", "the", "any", "some", "ein", "eine", "einen", "einem", "einer", "der", "die", "das", "den"]
    /// A new thought begins: a "no" before it does not reach further.
    private static let breaks: Set = ["but", "however", "aber", "sondern", "doch"]
    /// Words that add nothing. Only if a "no" stands among them and nothing else does it belong to the word before:
    /// "scope is not needed" rules it out, "suppressor so I don't show up on radar" does not.
    private static let fillers: Set = [
        "i", "we", "you", "it", "its", "is", "are", "be", "this", "that", "them", "one", "do", "to", "for", "me", "my", "at", "all", "really", "actually", "need", "needs", "needed", "necessary", "required", "want", "wanted", "wants", "use", "used", "using",
        "have", "having", "like", "please", "thanks", "thank", "either", "too", "anymore", "on", "there", "here", "would", "should", "will", "must", "yes",
        "ich", "wir", "man", "er", "sie", "es", "mir", "mich", "uns", "ist", "sind", "sein", "wird", "werden", "brauch", "brauche", "brauchen", "braucht", "gebraucht", "will", "wollen", "mag", "mochte", "muss", "mussen", "soll", "sollen", "haben", "habe",
        "notig", "benotigt", "erforderlich", "bitte", "danke", "unbedingt", "gar", "auch", "mehr", "dabei", "drauf", "dran", "drin", "rein", "dafur", "eigentlich", "wirklich", "sehen", "sichtbar", "nutzen", "benutzen", "verwenden", "ja"
    ]
    /// Everyday words that are one letter away from a wish.
    private static let familiar: Set = ["wenig", "weniger", "wenigen", "schade", "schafft", "schaffen", "schaffe", "werfen", "laufend", "launched", "precious"]
    private static let forget: Set = ["forget", "vergessen", "vergiss"]
    /// Words of weapon names that also mean something else.
    private static let everyday: Set = ["type", "burst", "edge", "carbon", "signal"]

    /// Small letters without accents; "|" where a thought ends.
    private static func split(_ sentence: String) -> [String] {
        let text = Array(sentence.lowercased().map { $0 == "ß" ? "ss" : String($0) }.joined().folding(options: .diacriticInsensitive, locale: nil))
        var list: [String] = [], word = ""
        func end() {
            defer { word = "" }
            guard !word.isEmpty else { return }
            // "Unsuppressed", "scopeless"
            if ["unsuppress", "unsilenc", "ungedampf"].contains(where: word.hasPrefix) { list += ["no", "suppressor"]; return }
            let stem = String(word.dropLast(4))
            if word.hasSuffix("less"), words.contains(where: { $0.phrases.contains { fits($0, [stem]) } }) { list += ["no", stem]; return }
            list.append(word)
        }
        for (i, letter) in text.enumerated() where !"'’‘`´".contains(letter) {
            if letter.isLetter || letter.isNumber { word.append(letter); continue }
            end()
            // The dot in "WZ.55", "8.6" and ".50" ends no thought.
            let isInName = letter == "." && i + 1 < text.count && (text[i + 1].isLetter || text[i + 1].isNumber)
            if letter == "/" { list.append("or") }
            if ",;:!?()\n".contains(letter) || letter == "." && !isInName { list.append("|") }
        }
        end()
        return list
    }

    private static func fits(_ phrase: [Substring], _ list: ArraySlice<String>) -> Bool {
        phrase.count <= list.count && zip(phrase, list).allSatisfy { $0.hasSuffix("*") ? $1.hasPrefix($0.dropLast()) : $1 == $0 }
    }

    private enum Token {
        case wish(Word, said: String), no(String), or, and, with, end, other(String)

        var isWish: Bool { if case .wish = self { return true } else { return false } }
        var isPart: Bool { if case .wish(let word, _) = self { return word.isPart } else { return false } }
        var isNo: Bool { if case .no = self { return true } else { return false } }
        var isOr: Bool { if case .or = self { return true } else { return false } }
        var isAnd: Bool { if case .and = self { return true } else { return false } }
        var isWith: Bool { if case .with = self { return true } else { return false } }
        var isEnd: Bool { if case .end = self { return true } else { return false } }
        /// Up to here a "no" looks for the word it belongs to.
        var isBreak: Bool { isOr || isAnd || isEnd }
        func isIn(_ words: Set<String>) -> Bool { if case .other(let word) = self { return words.contains(word) } else { return false } }
    }

    private static func tokens(_ list: [String]) -> [Token] {
        var result: [Token] = [], i = 0
        func isEnd(_ i: Int) -> Bool { i >= list.count || list[i] == "|" || breaks.contains(list[i]) }
        /// Whether one of these words came before in the same thought.
        func said(_ words: Set<String>) -> Bool { list[..<i].reversed().prefix { $0 != "|" && !breaks.contains($0) }.contains(where: words.contains) }
        while i < list.count {
            let word = list[i], next = i + 1 < list.count ? list[i + 1] : "|"
            // The longest phrase wins: "close range" is no "range", and a small magazine is no large one.
            let hits = words.compactMap { word in word.phrases.filter { fits($0, list[i...]) }.map(\.count).max().map { (word: word, count: $0) } }
            if let hit = hits.max(by: { $0.count < $1.count }) {
                result.append(.wish(hit.word, said: word))
                i += hit.count
                continue
            }
            let isNo: Bool
            switch word {
            case "but": isNo = i > 0 && ["anything", "everything", "all"].contains(list[i - 1])
            // One thing rather than another: "instead of a laser", "speed over range", "lieber leise als schnell".
            case "instead": isNo = next == "of"
            case "over": isNo = result.last?.isWish == true
            case "als": isNo = said(["lieber", "eher", "mehr", "wichtiger"])
            case "free": isNo = result.last?.isWish == true
            case "drop", "lose", "ditch": isNo = ["the", "my", "that"].contains(next)
            default: isNo = no.contains(word) && !idioms.contains(next) && !said(why)
            }
            if word == "no", next == "matter" {
                // "No matter the recoil" is about what follows.
                result += [.other("egal"), .other("about")]
                i += 1
            } else if isNo, let end = [i + 1, i + 2].first(where: { $0 < list.count && must.contains(list[$0]) }), isEnd(end + 1), end == i + 1 || articles.contains(next) {
                // "Not a must": either will do.
                result.append(.other("egal"))
                i = end
            } else if isNo { result.append(.no(word)) }
            else if isEnd(i) { result.append(.end) }
            else if or.contains(word) { result.append(.or) } else if and.contains(word) { result.append(.and) } else if with.contains(word) { result.append(.with) }
            else if let guess = guess(word) { result.append(.wish(guess, said: word)) }
            else if !articles.contains(word) { result.append(.other(word)) }
            i += 1
        }
        return result
    }

    /// One wrong letter in a long word, but not the first one: "recoill", "schnel", "silecner".
    private static func guess(_ word: String) -> Word? {
        guard word.count > 5, !fillers.contains(word), !familiar.contains(word) else { return nil }
        return words.first { known in
            known.phrases.contains { phrase in
                guard phrase.count == 1, let one = phrase.first, one.count > 5, one.first == word.first else { return false }
                guard one.hasSuffix("*") else { return SearchIndex.isTypo(word, of: one) }
                let stem = one.dropLast()
                return stem.count > 5 && (stem.count - 1...stem.count + 1).contains { $0 <= word.count && SearchIndex.isTypo(String(word.prefix($0)), of: stem) }
            }
        }
    }

    static func read(_ sentence: String, data: GameData) -> Reading {
        var reading = Reading(sentence: sentence), list = split(sentence)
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

        let tokens = Self.tokens(list)
        /// Where a "no" stands: it waits for its word, it has had it, or it goes on to the next one.
        enum No { case none, waits(String), used(String), goesOn(String, isAnd: Bool) }
        var state = No.none, wasPart = true, i = 0
        while i < tokens.count {
            let rest = tokens[(i + 1)...]
            switch tokens[i] {
            case .wish(let word, let said):
                // "Scope with zoom": the same thing said twice.
                if let trait = word.trait, i > 0, case .wish(let before, _) = (tokens[i - 1].isWith && i > 1 ? tokens[i - 2] : tokens[i - 1]), before.trait == trait { break }
                // "No recoil" is a wish for control, not against it.
                let isRecoil = ["recoil", "kick"].contains(said) || said.hasPrefix("ruckstoss")
                if isIdle(i, tokens) {
                    state = .none
                    i += near(i, tokens).count
                } else if case .waits(let no) = state {
                    take(word, isNo: !isRecoil, &reading)
                    (state, wasPart) = (.used(isRecoil ? "" : no), word.isPart)
                } else if case .goesOn(let no, let isAnd) = state {
                    // "No laser or fast" still wants to be fast, "neither fast nor steady" wants neither, and "without laser and quiet" wants to be quiet.
                    let isWish = word.isPart ? isAnd && ["quiet", "silent", "silenced", "suppressed", "stealth", "leise", "lautlos"].contains(where: said.hasPrefix) : wasPart
                    take(word, isNo: !isWish, &reading)
                    state = .used(no)
                } else {
                    let isOut = !isRecoil && isRuledOutBehind(i, tokens)
                    take(word, isNo: isOut, &reading)
                    state = .none
                    if isOut { i += near(i, tokens).count }
                }
            case .no(let word):
                let part = rest.prefix { !$0.isBreak }
                if i > 1, tokens[i - 1].isOr, tokens[i - 2].isWith, let next = rest.firstIndex(where: \.isWish) {
                    // "With or without a scope": either will do.
                    i = next
                    state = .none
                } else if case .waits = state, without.contains(word) {
                    state = .none
                } else if part.contains(where: { $0.isIn(enough) }) || without.contains(word) && part.contains(where: { $0.isIn(["geht", "gehts", "works"]) }) && part.contains(where: \.isNo) {
                    // "Not fast enough", "ohne Schalldämpfer geht nichts": exactly that is wanted.
                    state = .none
                } else {
                    // If no word follows, it has done its work already. "Don't forget the suppressor" wants one.
                    state = part.contains(where: \.isWish) && !part.prefix { !$0.isWish }.contains { $0.isIn(forget) } ? .waits(word) : .none
                }
            case .or:
                switch state {
                case .used(let no), .goesOn(let no, _): state = .goesOn(no, isAnd: false)
                default: state = .none
                }
            case .and:
                // "Without laser and scope" rules out both, "no laser and a scope" and "ohne Laser und dafür leise" do not.
                switch state {
                case .used(let no), .goesOn(let no, _): state = lasting.contains(no) && rest.first?.isWish == true ? .goesOn(no, isAnd: true) : .none
                default: state = .none
                }
            case .end: if case .used(let no) = state, !no.isEmpty, isList(rest, after: no) { state = .goesOn(no, isAnd: false) } else { state = .none }
            // "Not with a scope" still waits for its word, "no laser with a suppressor" has had it.
            case .with: if case .waits = state { break } else { state = .none }
            case .other: break
            }
            i += 1
        }
        return reading
    }

    /// Up to the next word that means something, or the end of the thought.
    private static func near(_ i: Int, _ tokens: [Token]) -> ArraySlice<Token> { tokens[(i + 1)...].prefix { !$0.isBreak && !$0.isWish } }

    /// "No laser, scope or suppressor": nothing but parts, up to an "or" and one more. After "without" an "and" ends it as well.
    /// "No laser, suppressor or bipod would be nice" is no such list.
    private static func isList(_ rest: ArraySlice<Token>, after no: String) -> Bool {
        guard let last = rest.firstIndex(where: { $0.isOr || lasting.contains(no) && $0.isAnd }), last + 1 < rest.endIndex else { return false }
        return rest[..<last].allSatisfy { $0.isPart || $0.isEnd } && rest[last + 1].isPart && !rest[(last + 2)...].prefix { !$0.isEnd }.contains { $0.isIn(praise) }
    }

    /// "Range doesn't matter", "I don't care about recoil", "egal wie schnell".
    private static func isIdle(_ i: Int, _ tokens: [Token]) -> Bool {
        // "Suppressor or not"
        if i + 2 < tokens.count, tokens[i + 1].isOr, tokens[i + 2].isNo, !tokens[(i + 3)...].prefix(while: { !$0.isBreak }).contains(where: \.isWish) { return true }
        let after = near(i, tokens), before = tokens[..<i].reversed().prefix { !$0.isBreak && !$0.isWish }
        func says(_ list: some Sequence<Token>) -> Bool { let list = Array(list); return list.contains { $0.isIn(idle) } || list.contains(where: \.isNo) && list.contains { $0.isIn(care) } }
        return says(after) && after.allSatisfy { $0.isNo || $0.isIn(fillers) || $0.isIn(care) || $0.isIn(idle) } || says(before) && before.contains { $0.isIn(about) }
    }

    /// "Scope not needed", "Schalldämpfer brauche ich nicht", "suppressor? No.", "laser and scope not needed".
    private static func isRuledOutBehind(_ i: Int, _ tokens: [Token]) -> Bool {
        let after = near(i, tokens), next = i + 1 + after.count
        guard after.allSatisfy({ $0.isNo || $0.isIn(fillers) }) else { return false }
        if after.contains(where: \.isNo) { return next >= tokens.count || !tokens[next].isWish }
        guard next < tokens.count - 1 else { return false }
        if tokens[next].isEnd {
            let answer = tokens[(next + 1)...].prefix { !$0.isEnd }
            return answer.contains(where: \.isNo) && answer.allSatisfy { $0.isNo || $0.isIn(fillers) }
        }
        return after.isEmpty && (tokens[next].isAnd || tokens[next].isOr) && tokens[i].isPart && tokens[next + 1].isPart && isRuledOutBehind(next + 1, tokens)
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
        if !word.slots.isEmpty {
            // Iron sights are what is there without an optic.
            guard isNo != (word.label == "iron sights") else { return }
            if word.slots == ["apex"] { reading.wish.apex = false } else { reading.wish.without.formUnion(word.slots) }
            note(isNo ? "no \(word.label)" : word.label)
            return
        }
        if let bonus = word.bonus {
            if !isNo { reading.wish.ifPossible.insert(bonus); note(word.label) }
            return
        }
        if let trait = word.bans {
            if !isNo { reading.wish.never.insert(trait); note(word.label) }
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
