import Foundation

/// Turns a sentence in English or German into a wish, on every iPhone and offline, and says what it understood. First it
/// goes by the words that players use, then a small network reads the sentence as a whole (`WishNet`).
enum WishReader {
    struct Reading: Equatable, Sendable {
        /// What was read.
        var sentence = ""
        var items: [Item] = []
        /// Id of the weapon or the class that was named.
        var weapon: String?
        var group: String?
        /// In the player's words: "fast", "no visible laser".
        var understood: [String] { items.map(\.label) }
        var wish: BuildWish { wish(without: []) }

        /// What is left if the player strikes some of it out.
        func wish(without struck: Set<String>) -> BuildWish { items.filter { !struck.contains($0.label) }.reduce(into: BuildWish()) { $1.apply(to: &$0) } }
    }

    /// One thing that was understood. A sentence can be misread, so the screen shows them one by one.
    struct Item: Equatable, Sendable, Identifiable {
        enum Effect: Equatable, Sendable { case more([Bar: BuildWish.Weight]), with(String), without(String), empty([String]), bonus(String), noApex }
        let label: String
        let effect: Effect
        var id: String { label }

        fileprivate func apply(to wish: inout BuildWish) {
            switch effect {
            case .more(let weights): for (bar, weight) in weights where (wish.weights[bar] ?? .none).rawValue < weight.rawValue { wish.weights[bar] = weight }
            case .with(let trait): wish.must.insert(trait)
            case .without(let trait): wish.never.insert(trait)
            case .empty(let slots): wish.without.formUnion(slots)
            case .bonus(let trait): wish.ifPossible.insert(trait)
            case .noApex: wish.apex = false
            }
        }

        /// What a wish has more than another one.
        static func added(by wish: BuildWish, to old: BuildWish) -> [Item] {
            // One after the other: as one expression it takes the compiler longer than it is given.
            var items: [Item] = []
            for bar in Bar.allCases {
                guard let weight = wish.weights[bar], weight.rawValue > (old.weights[bar] ?? .none).rawValue else { continue }
                items.append(Item(label: "more \(bar.name.lowercased())", effect: .more([bar: weight])))
            }
            for trait in wish.must.subtracting(old.must).sorted() { items.append(Item(label: SearchIndex.slotName(trait).lowercased(), effect: .with(trait))) }
            for trait in wish.never.subtracting(old.never).sorted() { items.append(Item(label: "no \(SearchIndex.slotName(trait).lowercased())", effect: .without(trait))) }
            return items
        }
    }

    /// Small letters without accents; "|" where a thought ends.
    static func split(_ sentence: String) -> [String] {
        let text = Array(sentence.lowercased().map { $0 == "ß" ? "ss" : String($0) }.joined().folding(options: .diacriticInsensitive, locale: nil))
        var list: [String] = [], word = ""
        func end() {
            defer { word = "" }
            guard !word.isEmpty else { return }
            // "Unsuppressed", "scopeless"
            if ["unsuppress", "unsilenc", "ungedampf"].contains(where: word.hasPrefix) { list += ["no", "suppressor"]; return }
            let letters = Array(word)
            if letters.indices.dropFirst(2).contains(where: { letters[$0] == letters[$0 - 1] && letters[$0] == letters[$0 - 2] }) {
                // "Faaast", "speeeed": the same letter once or twice in a row, whichever is a word.
                func short(_ most: Int) -> String {
                    var text = "", run = 0
                    for (i, letter) in letters.enumerated() {
                        run = i > 0 && letters[i - 1] == letter ? run + 1 : 1
                        if run <= most { text.append(letter) }
                    }
                    return text
                }
                word = isKnown(short(2)) ? short(2) : short(1)
            }
            let stem = String(word.dropLast(4))
            if word.hasSuffix("less"), isKnown(stem) { list += ["no", stem]; return }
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

    private static func isKnown(_ one: String) -> Bool { words.contains { word in word.phrases.contains { fits($0, [one]) } } }

    private static func fits(_ phrase: [Substring], _ list: ArraySlice<String>) -> Bool {
        phrase.count <= list.count && zip(phrase, list).allSatisfy { $0.hasSuffix("*") ? $1.hasPrefix($0.dropLast()) : $1 == $0 }
    }

    /// The longest phrase wins: "close range" is no "range", and a small magazine is no large one.
    static func longest(at i: Int, in list: [String]) -> (word: Word, count: Int)? {
        words.compactMap { word in word.phrases.filter { fits($0, list[i...]) }.map(\.count).max().map { (word: word, count: $0) } }.max { $0.count < $1.count }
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
        func isEnd(_ i: Int) -> Bool {
            if i >= list.count || list[i] == "|" || breaks.contains(list[i]) || starts.contains(list[i]) { return true }
            guard i > 0 else { return false }
            if opens.contains(list[i]) { return !no.contains(list[i - 1]) && !["ever", "even", "to", "please", "bitte", "wieder", "is", "ist"].contains(list[i - 1]) }
            return ["i", "ich"].contains(list[i]) && i + 1 < list.count && ["want", "need", "like", "rush", "will", "brauche", "brauch", "mochte"].contains(list[i + 1]) && !["think", "if", "why", "when", "that", "dass", "ob", "warum", "wenn", "was", "what"].contains(list[i - 1])
        }
        /// Whether one of these words came before in the same thought.
        func said(_ words: Set<String>) -> Bool { (0..<i).reversed().prefix { !isEnd($0) }.contains { words.contains(list[$0]) } }
        while i < list.count {
            let word = list[i], next = i + 1 < list.count ? list[i + 1] : "|"
            if let phrase = settled.first(where: { fits($0, list[i...]) }) {
                result.append(.other("egal"))
                i += phrase.count
                continue
            }
            // "I can't aim with scopes" is about the scopes, "I can't aim" about the weapon.
            if word == "cant", i + 2 < list.count, with.contains(list[i + 2]) {
                result.append(.no(word))
                i += 1
                continue
            }
            // German for close, English for no.
            if word == "nah", no.contains(next) || isEnd(i + 1) && (result.last?.isPart == true || i > 1 && isEnd(i - 1) && result.dropLast().last?.isPart == true) {
                if !no.contains(next) { result.append(.no(word)) }
                i += 1
                continue
            }
            if let hit = longest(at: i, in: list) {
                // "Reichweitenverlust" is what nobody wants.
                if word.hasSuffix("verlust") { result.append(.other("verlust")) }
                result.append(.wish(hit.word, said: list[i..<i + hit.count].first(where: isEvil) ?? word))
                i += hit.count
                continue
            }
            if let opposite = opposites.first(where: { $0.words.contains(where: word.hasPrefix) }), said(no.union(["nothing", "nobody", "niemand"])), let wish = words.first(where: { $0.label == opposite.label }) {
                // "I play slow" is no wish, "nothing slow" is one.
                result.append(.wish(wish, said: "too"))
                i += 1
                continue
            }
            let isNo: Bool
            switch word {
            case "but": isNo = i > 0 && ["anything", "everything", "all"].contains(list[i - 1])
            // One thing rather than another: "instead of a laser", "speed over range", "lieber leise als schnell".
            case "instead": isNo = next == "of"
            case "over": isNo = result.last?.isWish == true
            case "als": isNo = said(["lieber", "eher", "mehr", "wichtiger"])
            case "away": isNo = said(["take"])
            case "ab": isNo = isEnd(i + 1) && ["nimm", "mach", "muss", "soll", "kann"].contains(where: list[..<i].contains)
            case "forget", "screw", "vergiss": isNo = !said(no) && !list[i...].prefix { $0 != "|" }.contains("nicht")
            case "free": isNo = result.last?.isWish == true
            case "drop", "lose", "ditch", "kill": isNo = ["the", "my", "that"].contains(next)
            // "Der macht gar keinen Schaden": who says so wants more of it.
            case "kein", "keine", "keinen", "no": isNo = !idioms.contains(next) && !said(why) && !["schaden", "damage", "dmg"].contains(next)
            // "Bipod can go", "Laser aus", "bipod? nah": only as the last word.
            case "go": isNo = isEnd(i + 1) && i > 0 && ["can", "to", "must", "should"].contains(list[i - 1])
            case "aus": isNo = isEnd(i + 1) && result.last?.isPart == true
            case "bad", "terrible", "schlecht", "mies": isNo = with.contains(next)
            default: isNo = no.contains(word) && !(i > 0 && list[i - 1] == "weiss") && !idioms.contains(next) && !(word == "nicht" && said(["vergiss"])) && !said(why)
            }
            if ["ignore", "ignorier", "ignoriere"].contains(word) {
                result += [.other("egal"), .other("about")]
            } else if word == "no" && next == "matter" || word == "who" && ["needs", "wants", "uses"].contains(next) || word == "why" && ["would", "do", "should"].contains(next) {
                // "No matter the recoil" is about what follows.
                result += [.other("egal"), .other("about")]
                i += 1
            } else if ["no", "kein", "keine"].contains(word), ["problem", "rolle"].contains(next) {
                // "No problem with recoil", "Rückstoß ist kein Problem".
                result += [.other("egal")] + (i + 2 < list.count && with.contains(list[i + 2]) ? [.other("about")] : [])
                i += i + 2 < list.count && with.contains(list[i + 2]) ? 2 : 1
            } else if isNo, let end = [i + 1, i + 2].first(where: { $0 < list.count && must.contains(list[$0]) }), isEnd(end + 1), end == i + 1 || articles.contains(next) {
                // "Not a must": either will do.
                result.append(.other("egal"))
                i = end
            } else if isNo, i + 2 < list.count && ["have", "need"].contains(next) && list[i + 2] == "to" || ["necessarily", "zwingend"].contains(next) || word == "nicht" && i > 0 && list[i - 1] == "muss" {
                // "Doesn't have to be quiet", "muss nicht leise sein": either will do.
                result.append(.other("egal"))
                if !["sein", "unbedingt", "zwingend"].contains(next) { result.append(.other("about")) }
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
        guard word.count > 3, !fillers.contains(word), !familiar.contains(word) else { return nil }
        return words.first { known in
            known.phrases.contains { phrase in
                guard phrase.count == 1, let one = phrase.first, one.first == word.first else { return false }
                // Short words only with two letters changed over: "later" is no laser, but "scpoe" is a scope.
                guard word.count > 5, one.count > 5 else {
                    let known = Array(one.hasSuffix("*") ? one.dropLast() : one), typed = Array(word), differ = zip(known, typed).enumerated().filter { $0.element.0 != $0.element.1 }.map(\.offset)
                    return known.count == typed.count && differ.count == 2 && differ[1] == differ[0] + 1 && known[differ[0]] == typed[differ[1]] && known[differ[1]] == typed[differ[0]]
                }
                guard one.hasSuffix("*") else { return SearchIndex.isTypo(word, of: one) }
                let stem = one.dropLast()
                return stem.count > 5 && (stem.count - 1...stem.count + 1).contains { $0 <= word.count && SearchIndex.isTypo(String(word.prefix($0)), of: stem) }
            }
        }
    }

    /// First the single words, then the sentence as a whole.
    static func read(_ sentence: String, data: GameData) -> Reading {
        var (reading, whole) = readWords(sentence, data: data)
        if let net = WishNet.shared { refine(&reading, whole, net) }
        // "Scope, no red dot": a slot that a part was asked for cannot stay empty.
        for case .with(let trait) in reading.items.map(\.effect) {
            if let seat = seats[trait] { reading.items.removeAll { if case .empty(let slots) = $0.effect { return slots.contains(seat) } else { return false } } }
        }
        return reading
    }

    /// What Apple's model makes of the same sentence (`WishModel`): how much each bar matters from 0 to 3, and the parts by their trait.
    struct Draft: Equatable, Sendable {
        var levels: [Bar: Int] = [:]
        var wanted: Set<String> = []
        var unwanted: Set<String> = []
    }

    /// What it reads otherwise than the app.
    struct Opinion: Equatable, Sendable {
        let added: [Item]
        /// Labels of what it takes for a misunderstanding.
        let denied: Set<String>
    }

    /// Where the model says nothing about a word that the app knows, the word counts. Where it says the opposite, it has read
    /// the sentence as a whole.
    static func opinion(of draft: Draft, on known: Reading) -> Opinion {
        let unwanted = draft.unwanted.subtracting(draft.wanted)
        let denied = Set(known.items.filter { item in
            switch item.effect {
            case .more(let weights): return weights.filter { $0.value == .most }.keys.allSatisfy { draft.levels[$0] == 0 }
            case .with(let trait): return unwanted.contains(trait)
            case .without(let trait): return draft.wanted.contains(trait)
            case .empty, .bonus, .noApex: return false
            }
        }.map(\.label))
        let kept = known.wish(without: denied)
        var wish = BuildWish()
        wish.weights = draft.levels.filter { $0.value > 1 }.mapValues { $0 == 2 ? .important : .most }
        wish.must = draft.wanted.subtracting(kept.never).subtracting(kept.without.contains("laser") ? ["visible-laser"] : [])
        wish.never = unwanted.subtracting(kept.must)
        return Opinion(added: Item.added(by: wish, to: kept), denied: denied)
    }

    /// What the single words say, and the words for the network. The tool that prepares its training calls this as well.
    static func readWords(_ sentence: String, data: GameData) -> (reading: Reading, words: [String]) {
        var reading = Reading(sentence: sentence), list = split(sentence), whole = list
        // Names first: "Silkworm" and "Type 73" must not be read as wishes.
        if let (weapon, place) = find(in: list, data) {
            reading.weapon = weapon.id
            reading.group = data.weaponClass(of: weapon).id
            list.removeSubrange(place)
            whole.replaceSubrange(place, with: ["weapon"])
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
        /// `wanted`: although a "no" is near, the next word is a wish.
        enum No { case none, wanted, waits(String), used(String), goesOn(String, isAnd: Bool) }
        var state = No.none, wasPart = true, i = 0
        while i < tokens.count {
            let rest = tokens[(i + 1)...]
            switch tokens[i] {
            case .wish(let word, let said):
                // "Scope with zoom": the same thing said twice.
                if let trait = word.trait, i > 0, case .wish(let before, _) = (tokens[i - 1].isWith && i > 1 ? tokens[i - 2] : tokens[i - 1]), before.trait == trait { break }
                if !word.isPart, i + 1 < tokens.count, case .wish(let next, _) = tokens[i + 1], next.label == word.label { break }
                // "Suppressor or no suppressor": either will do.
                if let trait = word.trait, i + 3 < tokens.count, tokens[i + 1].isOr, tokens[i + 2].isNo, case .wish(let next, _) = tokens[i + 3], next.trait == trait {
                    i += 3
                    state = .none
                    break
                }
                // "No recoil" is a wish for control, not against it.
                let isRecoil = isEvil(said)
                if isIdle(i, tokens) {
                    state = .none
                    i += near(i, tokens).count
                    // "I don't care about recoil or range"
                    while i + 2 < tokens.count, tokens[i + 1].isOr || tokens[i + 1].isAnd, tokens[i + 2].isWish { i += 2 }
                } else if case .waits(let no) = state {
                    // "Never take the suppressor off".
                    let isKept = denials.contains(no) && near(i, tokens).contains { if case .no(let word) = $0 { return off.contains(word) } else { return false } }
                    take(word, said: said, isNo: !isRecoil && !isKept, &reading)
                    (state, wasPart) = (.used(isRecoil ? "" : no), word.isPart)
                } else if case .goesOn(let no, let isAnd) = state {
                    // "No laser or fast" still wants to be fast, "neither fast nor steady" wants neither, and "without laser and quiet" wants to be quiet.
                    let isWish = word.isPart ? isAnd && ["quiet", "silent", "silenced", "suppressed", "stealth", "leise", "lautlos"].contains(where: said.hasPrefix) : wasPart
                    take(word, said: said, isNo: !isWish, &reading)
                    state = .used(no)
                } else {
                    let isWanted = if case .wanted = state { true } else { false }
                    let isOut = !isRecoil && !isWanted && isRuledOutBehind(i, tokens)
                    take(word, said: said, isNo: isOut, &reading)
                    state = .none
                    // "Recoil runter, range rauf": the "no" behind it has done its work.
                    if isOut || isRecoil && isRuledOutBehind(i, tokens) { i += near(i, tokens).count }
                }
            case .no(let word):
                let part = rest.prefix { !$0.isBreak }
                if i > 1, tokens[i - 1].isOr, tokens[i - 2].isWith, let next = rest.firstIndex(where: \.isWish) {
                    // "With or without a scope": either will do.
                    i = next
                    state = .none
                } else if case .waits(let first) = state, without.contains(word) && !["no", "nope", "nein"].contains(first) || off.contains(word) && denials.contains(first) {
                    state = .wanted
                } else if !part.contains(where: { $0.isIn(["mind", "care"]) }), part.prefix(while: { !$0.isWish }).contains(where: { $0.isIn(losing) }) || part.contains(where: { $0.isIn(losing) }) && part.first(where: \.isWish)?.isPart == false {
                    // "Without losing range"
                    state = .wanted
                } else if part.contains(where: { $0.isIn(enough) }) || without.contains(word) && (isTwice(part) || part.contains(where: { $0.isIn(dislike) }) || i > 0 && tokens[i - 1].isIn(dislike)) {
                    // "Not fast enough", "ohne Schalldämpfer geht nichts"
                    state = .wanted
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
        return (reading, whole)
    }

    /// The network has read the sentence as a whole. Where it sees something else than the single words say, it counts.
    private static func refine(_ reading: inout Reading, _ list: [String], _ net: WishNet) {
        guard let result = net(signals(list), hints: hints(reading.wish)) else { return }
        let wanted = Set(Bar.allCases.filter { result[$0.rawValue] > 0 })
        var covered = Set<Bar>(), items: [Item] = []
        for item in reading.items {
            guard case .more(let weights) = item.effect else { items.append(item); continue }
            let main = Set(weights.filter { $0.value == .most }.keys)
            // "Balanced" and "medium range" want a little of much, and nobody has taught it that.
            if main.isSubset(of: wanted) { items.append(item); covered.formUnion(main) }
        }
        func add(_ label: String) { if let word = words.first(where: { $0.label == label }) { items.append(Item(label: label, effect: .more(word.weights))) } }
        let missing = wanted.subtracting(covered), both: Set<Bar> = [.mobility, .handling]
        if both.isSubset(of: missing) { add("fast") }
        for (bar, label) in [(Bar.damage, "damage"), (.range, "long range"), (.accuracy, "steady"), (.mobility, "fast on your feet"), (.handling, "fast to aim")] where missing.contains(bar) && !(both.isSubset(of: missing) && both.contains(bar)) { add(label) }

        for (n, part) in parts.enumerated() {
            let place = Bar.allCases.count + 3 * n, neither = result[place], yes = result[place + 1], no = result[place + 2]
            let isSlot = part == "laser" || part == "optic", name = SearchIndex.slotName(part).lowercased()
            let with = Item(label: name, effect: .with(part)), without = Item(label: "no \(name)", effect: isSlot ? .empty([part]) : .without(part))
            let verdict = yes > max(neither, no) ? with : no > neither ? without : nil
            for effect in [with.effect, without.effect] where effect != verdict?.effect { items.removeAll { $0.effect == effect } }
            if let verdict, !items.contains(where: { $0.effect == verdict.effect }) { items.append(verdict) }
        }
        reading.items = items
    }

    private static let seats = ["scope": "optic", "thermal": "optic", "suppressor": "muzzle", "bipod": "underbarrel", "launcher": "underbarrel", "large-magazine": "magazine", "akimbo": "rear-grip"]

    /// "Ohne Zielfernrohr sehe ich keinen": a second "no" that belongs to nothing else. "Without a suppressor, I don't need it" is none.
    private static func isTwice(_ part: ArraySlice<Token>) -> Bool {
        guard let last = part.lastIndex(where: \.isNo), let wish = part.lastIndex(where: \.isWish), last > wish, case .no(let word) = part[last] else { return false }
        return !without.contains(word) && !part.contains { $0.isIn(["need", "brauch", "brauche"]) }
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
        // "Running speed, who cares"
        let next = i + 1 + near(i, tokens).count
        if near(i, tokens).allSatisfy({ $0.isIn(fillers) }), next < tokens.count, tokens[next].isEnd {
            let answer = tokens[(next + 1)...].prefix { !$0.isEnd }
            if !answer.contains(where: \.isWish), answer.first?.isIn(["who", "egal", "whatever", "idc"]) == true { return true }
        }
        // "Suppressor or not"
        if i + 2 < tokens.count, tokens[i + 1].isOr, tokens[i + 2].isNo, !tokens[(i + 3)...].prefix(while: { !$0.isBreak }).contains(where: \.isWish) { return true }
        let after = near(i, tokens), before = tokens[..<i].reversed().prefix { !$0.isBreak && !$0.isWish }
        func says(_ list: some Sequence<Token>) -> Bool { let list = Array(list); return list.contains { $0.isIn(idle) } || list.contains(where: { $0.isNo || $0.isIn(["who", "nobody", "niemand", "wen"]) }) && list.contains { $0.isIn(care) } }
        // What comes behind it does not count ("recoil doesn't matter I can control it"), unless it says what does not matter: "fast don't care about the rest".
        let end = after.firstIndex { $0.isIn(idle) || $0.isIn(care) } ?? after.endIndex, rest = after[min(end + 1, after.endIndex)...]
        // "Recoil is fine", but not "long range would be fine".
        if let end = after.firstIndex(where: { $0.isIn(content) }), after[..<end].allSatisfy({ $0.isIn(fillers) && !$0.isIn(["would", "should"]) }) { return true }
        return says(after) && after[..<end].allSatisfy { $0.isNo || $0.isIn(fillers) } && !rest.contains { $0.isIn(about.subtracting(["for", "um"])) || $0.isIn(["what", "wer"]) } || says(before) && (before.contains { $0.isIn(about) } || before.first.map { $0.isIn(["mind", "idc", "optional", "egal"]) } == true && !(i > before.count && tokens[i - before.count - 1].isWish))
    }

    /// "Scope not needed", "Schalldämpfer brauche ich nicht", "suppressor? No.", "laser and scope not needed".
    private static func isRuledOutBehind(_ i: Int, _ tokens: [Token]) -> Bool {
        let after = near(i, tokens), next = i + 1 + after.count
        // "Scopes suck". Not "scopes are not useless", and slow aiming that is annoying is a wish.
        if tokens[i].isPart, !after.contains(where: \.isNo) || after.first(where: { !$0.isIn(fillers) })?.isIn(dislike) == true {
            if after.first(where: { !$0.isIn(fillers) })?.isIn(dislike) == true { return true }
            // "The suppressor makes me slow", "der Schalldämpfer kostet zu viel Reichweite"
            let isSlow = after.contains { token in if case .other(let word) = token { return ["slow", "langsam"].contains(where: word.hasPrefix) } else { return false } }
            if after.contains(where: { $0.isIn(["makes", "make", "macht"]) }), isSlow || { if next < tokens.count, case .wish(_, let said) = tokens[next] { return ["too", "so", "zu"].contains(said) } else { return false } }() { return true }
            if after.contains(where: { $0.isIn(["costs", "kostet"]) }), after.contains(where: { $0.isIn(["too", "zu"]) }) { return true }
        }
        guard after.allSatisfy({ $0.isNo || $0.isIn(fillers) }), after.filter(\.isNo).count < 2 else { return false }
        // "Auf weite Distanz treffe ich nichts" is a complaint.
        if !tokens[i].isPart, (after + tokens[..<i].reversed().prefix { !$0.isBreak }).contains(where: { $0.isIn(["treffe", "treff", "hit"]) }) { return false }
        if after.contains(where: \.isNo) { return next >= tokens.count || !tokens[next].isWish }
        guard next < tokens.count - 1 else { return false }
        if tokens[next].isEnd {
            let answer = tokens[(next + 1)...].prefix { !$0.isEnd }
            return answer.contains(where: \.isNo) && answer.allSatisfy { $0.isNo || $0.isIn(fillers) }
        }
        return after.isEmpty && (tokens[next].isAnd || tokens[next].isOr) && tokens[i].isPart && tokens[next + 1].isPart && isRuledOutBehind(next + 1, tokens)
    }

    /// The weapon that is named, written together or not: "kastov762", "x58 nyx". One word of the name is enough if only one weapon has it.
    static func find(in list: [String], _ data: GameData) -> (Weapon, Range<Int>)? {
        let names = Dictionary(data.weapons.map { (split($0.name).joined(), $0) }, uniquingKeysWith: { a, _ in a })
        for count in stride(from: min(5, list.count), to: 0, by: -1) {
            for start in 0...(list.count - count) { if let weapon = names[list[start..<start + count].joined()] { return (weapon, start..<start + count) } }
        }
        for (i, word) in list.enumerated() where word.count > 2 && word.allSatisfy(\.isLetter) && !everyday.contains(word) {
            let found = data.weapons.filter { split($0.name).contains(word) }
            if found.count == 1 { return (found[0], i..<i + 1) }
        }
        return nil
    }

    private static func take(_ word: Word, said: String, isNo: Bool, _ reading: inout Reading) {
        func add(_ label: String, _ effect: Item.Effect) { if !reading.items.contains(where: { $0.label == label }) { reading.items.append(Item(label: label, effect: effect)) } }
        func drop(_ effect: Item.Effect) { reading.items.removeAll { $0.effect == effect } }
        if let trait = word.bans {
            // "I don't want people to see my laser" says it as well.
            add(word.label, .without(trait))
        } else if !word.slots.isEmpty {
            // "With a grip" says nothing: every build has one if it helps. Iron sights are what is there without an optic.
            if !isNo, word.canAsk { drop(.empty(word.slots)); return add(word.label, .with(word.slots[0])) }
            guard isNo != (word.label == "iron sights") else { return }
            drop(.with(word.slots[0]))
            add(isNo ? "no \(word.label)" : word.label, word.slots == ["apex"] ? .noApex : .empty(word.slots))
        } else if let bonus = word.bonus {
            if !isNo { add(word.label, .bonus(bonus)) }
        } else if let trait = word.trait {
            let isThere = reading.items.contains { $0.effect == .with(trait) }
            if !isNo {
                drop(.without(trait))
                add(word.label, .with(trait))
            } else if !isThere || !["drum", "trommel", "zoom"].contains(where: said.hasPrefix) {
                // "Big mag but not a drum" and "scope but not too much zoom" do not take back the part itself.
                drop(.with(trait))
                add("no \(word.label)", .without(trait))
            }
        } else if !isNo, !word.label.isEmpty {
            add(word.label, .more(word.weights))
        }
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
