import Foundation

/// A line of text on a picture of the game, as text recognition reports it. Lengths are shares of the picture (0 to 1), y pointing down.
struct ScreenLine: Codable, Equatable, Sendable {
    let text: String
    let x: Double
    let y: Double
    let height: Double
}

/// Reads the values of weapons and attachments off pictures of the Gunsmith. It only understands what the game shows
/// to everybody in its menus; pictures come from the player's own console, PC or camera.
enum GunsmithReader {
    /// One value with the change that is printed behind it: "75 +18".
    struct Reading: Codable, Hashable, Sendable {
        let value: Int
        let change: Int?
        /// What the weapon has without it.
        var base: Int { value - (change ?? 0) }
    }

    /// The Gunsmith with the bars of a weapon, with or without an attachment in focus.
    struct Page: Equatable, Sendable {
        var weapon: String?
        /// From "SELECT OPTIC"; nil on the overview.
        var slot: String?
        /// The attachment in focus.
        var name: String?
        var isShared = false
        var pros: [String] = []
        var cons: [String] = []
        var bars: [Bar: Reading] = [:]
        var isComplete: Bool { bars.count == Bar.allCases.count }
    }

    /// The Progression tab: which attachment comes at which weapon level.
    struct Unlocks: Equatable, Sendable {
        struct Entry: Equatable, Hashable, Sendable {
            let level: Int
            let name: String
            let slot: String
        }
        var weapon: String?
        var entries: [Entry] = []
    }

    // MARK: - Words on the screen

    private static let bars: [Bar: [String]] = [
        .damage: ["DAMAGE", "SCHADEN"], .range: ["RANGE", "REICHWEITE"], .accuracy: ["ACCURACY", "GENAUIGKEIT", "PRÄZISION"],
        .mobility: ["MOBILITY", "MOBILITÄT", "BEWEGLICHKEIT"], .handling: ["HANDLING", "HANDHABUNG"]
    ]
    static let slots: [String: [String]] = [
        "optic": ["OPTIC", "OPTIK", "VISIER"], "muzzle": ["MUZZLE", "MÜNDUNG"], "barrel": ["BARREL", "LAUF"], "underbarrel": ["UNDERBARREL", "UNTERLAUF"], "magazine": ["MAGAZINE", "MAGAZIN"],
        "rear-grip": ["REAR GRIP", "HINTERER GRIFF", "GRIFF"], "comb": ["COMB", "SCHAFTRÜCKEN"], "stock": ["STOCK", "SCHAFT"], "laser": ["LASER"], "ammunition": ["AMMUNITION", "MUNITION"], "bolt": ["BOLT", "VERSCHLUSS"],
        "guard": ["GUARD", "HANDSCHUTZ"], "trigger-action": ["TRIGGER ACTION", "ABZUG"], "cylinder": ["CYLINDER", "TROMMEL"], "fire-mods": ["FIRE MODS", "FEUERMODI"], "apex": ["APEX"]
    ]

    /// Letters and digits that text recognition takes for each other become the same sign.
    static func key(_ text: String) -> String {
        let same: [Character: Character] = ["O": "0", "Q": "0", "D": "0", "I": "1", "L": "1", "J": "1", "|": "1", "!": "1", "S": "5", "B": "8", "Z": "2", "G": "6", "T": "7", "U": "V", "€": "E"]
        return String(text.uppercased().folding(options: .diacriticInsensitive, locale: nil).compactMap { c in
            let c = same[c] ?? c
            return c.isLetter || c.isNumber ? c : nil
        })
    }

    /// How many signs have to change to get from one text to the other.
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty || b.isEmpty { return max(a.count, b.count) }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var last = row[0]
            row[0] = i
            for j in 1...b.count {
                let next = min(row[j] + 1, row[j - 1] + 1, last + (a[i - 1] == b[j - 1] ? 0 : 1))
                last = row[j]
                row[j] = next
            }
        }
        return row[b.count]
    }

    /// Same word, read with at most one wrong sign in five.
    static func isSame(_ a: String, _ b: String) -> Bool {
        let a = key(a), b = key(b)
        return !a.isEmpty && distance(a, b) <= max(a.count, b.count) / 5
    }

    /// The known name that was meant. Barrels often differ in nothing but their length (413 or 465 mm), so a wrong
    /// digit is only forgiven if it is the single mistake and no other name comes near.
    static func match(_ name: String, in known: [String]) -> String? {
        let ranked = known.map { ($0, distance(key($0), key(name))) }.sorted { $0.1 < $1.1 }
        guard let (best, wrong) = ranked.first, wrong <= max(key(best).count, key(name).count) / 5 else { return nil }
        if wrong == 0 { return best }
        let isAlone = ranked.count < 2 || ranked[1].1 >= wrong + 2
        return isAlone && (wrong == 1 || digits(best) == digits(name)) ? best : nil
    }

    private static func digits(_ text: String) -> [String] { key(text).split { !$0.isNumber }.map(String.init).filter { $0.count > 1 } }

    private static func slot(_ text: String) -> String? {
        slots.filter { $0.value.contains { isSame($0, text) } }.keys.min()
    }

    // MARK: - Numbers

    /// "75 +18", "54", "-4", "63 +1 4": text recognition likes to tear the last digit off.
    private static func numbers(_ text: String) -> (value: Int?, change: Int?)? {
        let clean = text.replacingOccurrences(of: "[−–—]", with: "-", options: .regularExpression).replacingOccurrences(of: "[OoQ]", with: "0", options: .regularExpression).replacingOccurrences(of: "[Il|]", with: "1", options: .regularExpression)
        guard let match = clean.range(of: #"^\s*(\d{1,3})?\s*([+-]\s*\d[\d ]*)?\s*$"#, options: .regularExpression), !clean[match].allSatisfy(\.isWhitespace) else { return nil }
        let signed = clean.range(of: #"[+-]\s*\d[\d ]*"#, options: .regularExpression)
        let change = signed.flatMap { Int(clean[$0].filter { $0 != " " }) }
        let value = Int(clean[..<(signed?.lowerBound ?? clean.endIndex)].filter(\.isNumber))
        return value == nil && change == nil ? nil : (value, change)
    }

    /// The number behind a label: the nearest one in the same row, with a change close behind it.
    private static func reading(_ label: ScreenLine, _ lines: [ScreenLine]) -> Reading? {
        let row = lines.filter { $0.x > label.x && abs($0.y - label.y) < label.height * 0.75 }.sorted { $0.x < $1.x }
        for (n, line) in row.enumerated() {
            guard let found = numbers(line.text), let value = found.value else { continue }
            if let change = found.change { return Reading(value: value, change: change) }
            // The change may be a line of its own. The next column starts further away and has no sign.
            if row.indices.contains(n + 1), row[n + 1].x - line.x < 0.05, let next = numbers(row[n + 1].text), next.value == nil, let change = next.change { return Reading(value: value, change: change) }
            return Reading(value: value, change: nil)
        }
        return nil
    }

    // MARK: - Pages

    static func page(_ lines: [ScreenLine]) -> Page? {
        var page = Page()
        for (bar, names) in bars {
            // "RANGE" is also part of "FIRING RANGE" and of "Short - Range": only a line that is nothing but the label counts.
            let labels = lines.filter { line in names.contains { isSame($0, line.text) } }
            page.bars[bar] = labels.compactMap { reading($0, lines) }.first
        }
        guard page.bars.count >= 3 else { return nil }
        let header = lines.filter { $0.y < 0.09 && $0.x < 0.35 }.max { $0.height < $1.height }
        if let header {
            if let range = header.text.range(of: "SELECT ") ?? header.text.range(of: "AUSWÄHLEN") {
                page.slot = slot(header.text.replacingCharacters(in: range, with: ""))
                // "CREATE A CLASS / EDIT CUSTOM CLASS / HAN 86 /"
                page.weapon = lines.first { $0.y < 0.05 && $0.text.contains("/") }.flatMap { $0.text.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.last { !$0.isEmpty } }
            } else {
                page.weapon = header.text
            }
        }
        if page.slot != nil { focus(lines, &page) }
        return page
    }

    /// Name, pros and cons of the attachment in focus: the large text right of the list and what stands below it.
    private static func focus(_ lines: [ScreenLine], _ page: inout Page) {
        let body = lines.filter { $0.y > 0.12 && $0.y < 0.65 && $0.x > 0.25 && $0.x < 0.8 }
        guard let largest = body.map(\.height).max(), let first = body.filter({ $0.height > largest * 0.8 }).min(by: { $0.y < $1.y }) else { return }
        let title = body.filter { $0.height > largest * 0.8 && abs($0.x - first.x) < 0.03 }.sorted { $0.y < $1.y }
        page.name = title.map(\.text).joined(separator: " ")
        page.isShared = body.contains { isSame("SHARED ATTACHMENT", $0.text) }
        guard let bottom = title.last else { return }
        let columns = [("PROS", \Page.pros), ("CONS", \Page.cons)]
        let heads = columns.compactMap { word, path in body.filter { $0.y > bottom.y && isSame(word, $0.text) }.min { $0.y < $1.y }.map { ($0, path) } }
        for (n, (head, path)) in heads.enumerated() {
            let end = heads.indices.contains(n + 1) ? heads[n + 1].0.x - 0.01 : 1
            page[keyPath: path] = body.filter { $0.y > head.y + head.height && $0.x >= head.x - 0.02 && $0.x < end }.sorted { $0.y < $1.y }.map { sentence($0.text) }.filter { $0.count > 3 }
        }
    }

    /// Bullets in front of a line are read as letters or arrows.
    private static func sentence(_ text: String) -> String {
        text.replacingOccurrences(of: #"^[^\p{L}\d+-]*(?:[D>»] )?"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    static func unlocks(_ lines: [ScreenLine]) -> Unlocks? {
        // Below the weapon: a row of levels, a row of names, a row of slots.
        let low = lines.filter { $0.y > 0.6 }
        let kinds = low.compactMap { line in slot(line.text).map { (line, $0) } }
        guard kinds.count >= 2, let row = kinds.map(\.0.y).sorted().dropFirst(kinds.count / 2).first else { return nil }
        let levels = low.filter { $0.y < row - 0.06 }.compactMap { line in Int(line.text.filter(\.isNumber)).map { (line, $0) } }.filter { (1...100).contains($0.1) }
        guard let levelRow = levels.map(\.0.y).sorted().dropFirst(levels.count / 2).first else { return nil }
        // The number stands at the right end of its card, the name at the left: a level belongs to the next card on its left.
        let cards = kinds.filter { abs($0.0.y - row) < 0.012 }.sorted { $0.0.x < $1.0.x }
        var found = Unlocks(weapon: lines.filter { $0.y < 0.09 && $0.x < 0.35 }.max { $0.height < $1.height }?.text)
        for (n, (card, kind)) in cards.enumerated() {
            let end = cards.indices.contains(n + 1) ? cards[n + 1].0.x : card.x + 0.12
            let name = low.filter { $0.y < card.y - 0.005 && $0.y > card.y - 0.04 && $0.x > card.x - 0.015 && $0.x < end - 0.01 }.sorted { $0.x < $1.x }.map(\.text).joined(separator: " ")
            guard let level = levels.first(where: { abs($0.0.y - levelRow) < 0.012 && $0.0.x > card.x && $0.0.x < end + 0.004 })?.1, name.count > 2 else { continue }
            found.entries.append(.init(level: level, name: name.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")), slot: kind))
        }
        return found.entries.isEmpty ? nil : found
    }
}

/// Collects what many pictures of one weapon say. A value counts once two of them agree and the sum is right,
/// so a digit that was read wrong in one picture never gets through.
struct ScanCollector: Sendable {
    struct Result: Equatable, Sendable {
        let name: String
        let slot: String?
        let change: [Int]
        let pros: [String]
        let cons: [String]
        let isShared: Bool
    }

    /// The five bars of the weapon without anything on it.
    let base: [Int]
    /// Names the data already knows. A new one is kept as it was read.
    let known: [String]
    private var seen: [String: [GunsmithReader.Page]] = [:]
    private(set) var pictures = 0
    private(set) var rejected = 0

    init(base: [Int], known: [String]) {
        self.base = base
        self.known = known
    }

    mutating func add(_ page: GunsmithReader.Page) {
        pictures += 1
        guard let name = page.name, page.isComplete else { return }
        // Base value plus change has to give the value on the screen. If not, a digit is wrong.
        guard Bar.allCases.allSatisfy({ page.bars[$0]!.base == base[$0.rawValue] || Self.isAtLimit(page.bars[$0]!) }) else { rejected += 1; return }
        // A name nobody knew yet is compared with the other new ones, or each misreading would become an attachment.
        let id = GunsmithReader.match(name, in: known) ?? GunsmithReader.match(name, in: seen.keys.filter { !known.contains($0) }) ?? name
        seen[id, default: []].append(page)
    }

    private static func isAtLimit(_ reading: GunsmithReader.Reading) -> Bool { reading.value == 0 || reading.value == 100 }

    /// Attachments that two pictures agree on.
    var results: [Result] {
        seen.compactMap { name, pages in
            let groups = Dictionary(grouping: pages) { page in Bar.allCases.map { page.bars[$0]!.change ?? 0 } }
            guard let (change, best) = groups.max(by: { $0.value.count < $1.value.count }), best.count >= 2 else { return nil }
            let longest = best.max { $0.pros.count + $0.cons.count < $1.pros.count + $1.cons.count }!
            return Result(name: name, slot: best.compactMap(\.slot).first, change: change, pros: longest.pros, cons: longest.cons, isShared: best.contains(where: \.isShared))
        }
        .sorted { $0.name < $1.name }
    }

    /// Seen, but not surely read: worth a second look.
    var unsure: [String] { seen.keys.filter { name in !results.contains { $0.name == name } }.sorted() }
}
