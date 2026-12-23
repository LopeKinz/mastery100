import Foundation

enum SearchKind: Int, CaseIterable, Sendable {
    case weapons, camos, attachments, tasks, maps, modes, events, cards, operators

    var name: String {
        switch self {
        case .weapons: return "Weapons"
        case .camos: return "Camos"
        case .attachments: return "Attachments"
        case .tasks: return "Kinds of tasks"
        case .maps: return "Maps"
        case .modes: return "Modes"
        case .events: return "Events"
        case .cards: return "Calling cards"
        case .operators: return "Operators"
        }
    }
}

struct SearchHit: Identifiable, Sendable {
    /// Unique across all kinds.
    let id: String
    let kind: SearchKind
    let title: String
    let detail: String?
    let route: Route

    init(_ kind: SearchKind, id: String, title: String, detail: String?, route: Route) {
        self.id = "\(kind.rawValue)-\(id)"
        self.kind = kind
        self.title = title
        self.detail = detail
        self.route = route
    }
}

/// Everything that can be found, with its texts prepared once: no case, no accents, no punctuation.
/// Every word of the query has to occur, in any order. Names count more than places, places more than descriptions.
/// Only when nothing fits, words written together or with one wrong letter are accepted.
struct SearchIndex: Sendable {
    struct Group: Identifiable, Sendable {
        let kind: SearchKind
        let hits: [SearchHit]
        var id: SearchKind { kind }
    }

    private struct Entry: Sendable {
        let hit: SearchHit
        /// Each starts with a space, so " word" finds the beginning of a word; place and text end with one too.
        let name: String
        let place: String
        let text: String

        init(_ hit: SearchHit, place: [String?] = [], text: [String?] = []) {
            self.hit = hit
            name = SearchIndex.plain(hit.title)
            self.place = SearchIndex.plain(place.compactMap { $0 }.joined(separator: " ")) + " "
            self.text = SearchIndex.plain(text.compactMap { $0 }.joined(separator: " ")) + " "
        }

        /// 0 is the best match, nil none.
        func rank(_ phrase: String, _ words: [String]) -> Int? {
            if name == phrase { return 0 }
            if name.hasPrefix(phrase) { return 1 }
            if words.allSatisfy({ name.contains(" " + $0) }) { return 2 }
            // Single letters are in every text, and "13" is not meant to find 113.
            let isNumber = words.allSatisfy { Int($0) != nil }
            if !isNumber, words.allSatisfy({ $0.count == 1 }) { return nil }
            let parts = words.map { word -> (name: String, rest: String) in
                if Int(word) != nil { return (" " + word, " " + word + " ") }
                return word.count < 3 ? (" " + word, " " + word) : (word, word)
            }
            if parts.allSatisfy({ name.contains($0.name) }) { return 3 }
            if parts.allSatisfy({ name.contains($0.name) || place.contains($0.rest) }) { return 4 }
            if !isNumber, parts.allSatisfy({ name.contains($0.name) || place.contains($0.rest) || text.contains($0.rest) }) { return 5 }
            return nil
        }

        /// "mar9" for "MAR-9", "stormwafe" for "Stormwave".
        func looseRank(_ words: [String]) -> Int? {
            let joined = words.joined()
            guard joined.count > 2 else { return nil }
            if SearchIndex.solid(name).contains(joined) { return 6 }
            guard joined.count > 3 else { return nil }
            let known = (name + place).split(separator: " ")
            if words.allSatisfy({ word in known.contains { $0 == word || word.count > 3 && SearchIndex.isTypo(word, of: $0) } }) { return 7 }
            return SearchIndex.solid(place).contains(joined) ? 8 : nil
        }
    }

    /// The data this was built from.
    let source: ObjectIdentifier
    private let entries: [Entry]
    var count: Int { entries.count }

    init(data: GameData) {
        source = ObjectIdentifier(data)
        var entries: [Entry] = []
        for weapon in data.weapons {
            let group = data.weaponClass(of: weapon)
            entries.append(Entry(SearchHit(.weapons, id: weapon.id, title: weapon.name, detail: group.one, route: .weapon(weapon.id)), place: [group.name, group.short, group.one, "camos attachments stats"] + data.stages.filter { $0.group == "completionist" }.map(\.name), text: weapon.apex.map(\.name)))
            for camo in weapon.special {
                entries.append(Entry(SearchHit(.camos, id: "\(weapon.id).\(camo.id)", title: camo.name, detail: "\(weapon.name): \(camo.task.text)", route: .weapon(weapon.id)), place: [weapon.name, group.one], text: [camo.task.text]))
            }
            for apex in weapon.apex {
                entries.append(Entry(SearchHit(.attachments, id: "\(weapon.id).\(apex.id)", title: apex.name, detail: "Apex attachment for the \(weapon.name)", route: .weapon(weapon.id)), place: [weapon.name, "Apex"], text: [apex.text]))
            }
        }
        for stage in data.stages { entries.append(Entry(SearchHit(.camos, id: stage.id, title: stage.name, detail: stage.task?.text ?? stage.text, route: .camos), text: [stage.group, stage.text])) }
        // "30 Round Mag" exists six times: the weapon tells them apart.
        let names = Dictionary(grouping: data.attachments, by: \.name)
        for part in data.attachments {
            let weapons = data.weapons(with: part.id), kind = part.type ?? Self.slotName(part.slot)
            let detail = weapons.count == 1 || names[part.name]!.count > 1 && weapons.count < 4 ? "\(kind), \(weapons.map(\.name).joined(separator: ", "))" : "\(kind), fits \(weapons.count) weapons"
            entries.append(Entry(SearchHit(.attachments, id: part.id, title: part.name, detail: detail, route: .attachment(part.id)), place: [part.type, Self.slotName(part.slot)] + (weapons.count < 4 ? weapons.map(\.name) : []), text: part.traits ?? []))
        }
        for kind in data.kinds { entries.append(Entry(SearchHit(.tasks, id: kind.id, title: kind.name, detail: kind.counts.first, route: .kind(kind.id)), text: kind.counts + kind.not + kind.tips)) }
        for map in data.maps {
            // What is known about it can be searched by the mode that needs it.
            let modes = [map.hardpoint.isEmpty ? nil : "Hardpoint hills", map.flags == nil ? nil : "Domination flags", map.bombs == nil ? nil : "Search and Destroy bomb sites"]
            let places = modes.compactMap { $0 } + map.hardpoint + [map.bombs, map.flags].compactMap { $0 }.flatMap { [$0.a, $0.b, $0.c].compactMap { $0 } } + (map.names ?? [])
            entries.append(Entry(SearchHit(.maps, id: map.id, title: map.name, detail: map.hardpoint.isEmpty ? nil : "Hardpoint: \(map.hardpoint.joined(separator: ", "))", route: .map(map.id)), place: places, text: map.usable))
        }
        for mode in data.modes { entries.append(Entry(SearchHit(.modes, id: mode.id, title: mode.name, detail: mode.text, route: .mode(mode.id)), text: [mode.text])) }
        for event in data.events { entries.append(Entry(SearchHit(.events, id: event.id, title: event.name, detail: event.text, route: .event(event.id)), text: event.rewards)) }
        for set in data.cardSets {
            entries.append(Entry(SearchHit(.cards, id: set.id, title: set.name, detail: "\(set.count) cards", route: .cards(set.id)), place: [set.group, "Calling cards"]))
            for card in set.cards { entries.append(Entry(SearchHit(.cards, id: "\(set.id).\(card.name)", title: card.name, detail: card.text ?? set.name, route: .cards(set.id)), place: [set.name], text: [card.text])) }
        }
        for person in data.operators?.operators ?? [] { entries.append(Entry(SearchHit(.operators, id: person.id, title: person.name, detail: person.how, route: .operators), place: [person.faction, "Operator"], text: [person.how])) }
        self.entries = entries
    }

    /// Hits by kind, the kind with the best hit first.
    func search(_ query: String) -> [Group] {
        let phrase = Self.plain(query), words = phrase.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var hits = entries.compactMap { entry in entry.rank(phrase, words).map { (rank: $0, hit: entry.hit) } }
        if hits.isEmpty { hits = entries.compactMap { entry in entry.looseRank(words).map { (rank: $0, hit: entry.hit) } } }
        let found = Dictionary(grouping: hits, by: \.hit.kind)
        let groups = found.map { kind, hits -> (best: Int, group: Group) in
            let sorted = hits.enumerated().sorted { ($0.element.rank, $0.offset) < ($1.element.rank, $1.offset) }.map(\.element)
            return (sorted[0].rank, Group(kind: kind, hits: sorted.map(\.hit)))
        }
        return groups.sorted { ($0.best, $0.group.kind.rawValue) < ($1.best, $1.group.kind.rawValue) }.map(\.group)
    }

    /// "rear-grip" as "Rear grip".
    static func slotName(_ slot: String) -> String {
        let words = slot.map { $0 == "-" ? " " : String($0) }.joined()
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    private static func solid(_ text: String) -> String { text.filter { $0 != " " } }

    /// One letter wrong, missing, too many, or two swapped.
    static func isTypo(_ word: String, of other: Substring) -> Bool {
        guard abs(word.utf8.count - other.utf8.count) < 2 else { return false }
        var a = word[...], b = other
        while let letter = a.first, letter == b.first { a.removeFirst(); b.removeFirst() }
        while let letter = a.last, letter == b.last { a.removeLast(); b.removeLast() }
        return (a.count < 2 && b.count < 2) || (a.count == 2 && b.count == 2 && a.first == b.last && a.last == b.first)
    }

    /// "Wz.55 Striga, 9mm" as " wz 55 striga 9mm".
    static func plain(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US"))
        var result = "", gap = true
        for character in folded.unicodeScalars where !"'’‘`´\"".unicodeScalars.contains(character) {
            if CharacterSet.alphanumerics.contains(character) {
                if gap { result.append(" ") }
                gap = false
                result.unicodeScalars.append(character)
            } else {
                gap = true
            }
        }
        return result
    }
}
