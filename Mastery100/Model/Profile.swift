import Foundation

/// What the player has entered about one weapon.
struct WeaponState: Codable, Equatable, Sendable {
    /// nil = not entered yet: the weapon is never suggested.
    var level: Int?
    /// Highest level ever reached. Weapon Prestige sets the level back to 1, finished camos stay.
    var best = 0
    /// How far a task is, by the id of its camo.
    var counts: [String: Int] = [:]
    /// Camos that are finished (special ones, gold, platinum, harmonic-break).
    var done: Set<String> = []
    /// Said by hand: a token, a blueprint or an event opens a weapon early.
    var access: Access?
    /// 1 after Weapon Prestige; a weapon can do that once.
    var prestige = 0
    /// Attachments that are on the weapon right now.
    var build: [String]?

    enum Access: String, Codable, Sendable { case open, locked }

    /// A level past the highest one only comes after Weapon Prestige, so it says the same.
    func isPrestiged(_ weapon: Weapon) -> Bool { prestige > 0 || level ?? 0 > weapon.maxLevel }

    init() {}

    /// Every field may be missing, so files from older and newer builds stay readable. They can be
    /// edited by hand, too: absurd numbers would overflow in the arithmetic later.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        level = try c.decodeIfPresent(Int.self, forKey: .level).map { min(max($0, 1), 1_000) }
        best = max(min(max(try c.decodeIfPresent(Int.self, forKey: .best) ?? 0, 0), 1_000), level ?? 0)
        counts = (try c.decodeIfPresent([String: Int].self, forKey: .counts) ?? [:]).mapValues { min(max($0, 0), 1_000_000) }
        done = try c.decodeIfPresent(Set<String>.self, forKey: .done) ?? []
        access = (try c.decodeIfPresent(String.self, forKey: .access)).flatMap(Access.init)
        prestige = min(max(try c.decodeIfPresent(Int.self, forKey: .prestige) ?? 0, 0), 1)
        build = try c.decodeIfPresent([String].self, forKey: .build)
    }
}

/// What the player works towards.
enum Goal: Codable, Hashable, Sendable {
    /// The weapon that is closest to Gold.
    case closest
    case gold(weapon: String)
    case platinum(group: String)
    case divergence
    case mastery
    case level
}

/// One of the three daily challenges. There is no public list, so the player says what sort it is.
enum Daily: Codable, Hashable, Sendable {
    /// Kills of a certain kind, by the id of a `TaskKind`.
    case kind(String)
    /// Kills with a class of weapons.
    case group(String)
    case kills, wins
}

struct Profile: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var created = Date()
    /// 1 to 55, from Prestige Master on 56 to 1,000. nil = not entered yet.
    var level: Int?
    /// 0 to 10, as it was entered. A level above 55 is Prestige Master, whatever stands here: see `Career.prestige`.
    var prestige = 0
    /// The last prestige was a Classic one, which locks weapons again.
    var classic = false
    var weapons: [String: WeaponState] = [:]
    /// Account-wide counters: mastery camos, operators, sets of calling cards, reticles, events.
    var counts: [String: Int] = [:]
    var done: Set<String> = []
    /// What ended before it was finished. A tick wins over it.
    var missed: Set<String> = []
    var goal = Goal.closest
    var dailies: [Daily] = []
    /// The day the dailies were entered for, "2026-12-22".
    var dailiesDay = ""
    /// "Not today": weapon and the day it was said on.
    var later: [String: String] = [:]
    /// "Other gun": passed over until the next match, at most for that day. Kept, so the same card is there after a restart.
    var passed: [String: String] = [:]
    /// Weapons that came after the release count for Platinum and Harmonic Break. Nobody has confirmed it, so the player can say no.
    var countsSeasons = true

    static let firstName = "Player 1"
    /// The profile of a fresh installation, in which nothing was ever entered.
    var isUntouched: Bool { name == Self.firstName && level == nil && prestige == 0 && weapons.isEmpty && counts.isEmpty && done.isEmpty && missed.isEmpty && goal == .closest && dailies.isEmpty }

    init(name: String) { self.name = name }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        created = try c.decodeIfPresent(Date.self, forKey: .created) ?? Date()
        level = try c.decodeIfPresent(Int.self, forKey: .level).map { min(max($0, 1), 1_000) }
        prestige = min(max(try c.decodeIfPresent(Int.self, forKey: .prestige) ?? 0, 0), 10)
        classic = try c.decodeIfPresent(Bool.self, forKey: .classic) ?? false
        weapons = try c.decodeIfPresent([String: WeaponState].self, forKey: .weapons) ?? [:]
        counts = (try c.decodeIfPresent([String: Int].self, forKey: .counts) ?? [:]).mapValues { min(max($0, 0), 1_000_000_000) }
        done = try c.decodeIfPresent(Set<String>.self, forKey: .done) ?? []
        missed = (try c.decodeIfPresent(Set<String>.self, forKey: .missed) ?? []).subtracting(done)
        // A goal or a daily that only a newer version knows is dropped; the rest of the file stays readable.
        goal = (try? c.decodeIfPresent(Goal.self, forKey: .goal)) ?? .closest
        dailies = Array(((try? c.decodeIfPresent([Daily].self, forKey: .dailies)) ?? []).prefix(3))
        dailiesDay = try c.decodeIfPresent(String.self, forKey: .dailiesDay) ?? ""
        later = try c.decodeIfPresent([String: String].self, forKey: .later) ?? [:]
        passed = (try? c.decodeIfPresent([String: String].self, forKey: .passed)) ?? [:]
        countsSeasons = try c.decodeIfPresent(Bool.self, forKey: .countsSeasons) ?? true
    }
}

/// Everything the player owns, as written to Documents/progress.json and used for export and import.
struct ProgressFile: Codable, Sendable {
    static let currentVersion = 1
    var version = Self.currentVersion
    var activeID: UUID
    var profiles: [Profile]

    init(activeID: UUID, profiles: [Profile]) {
        self.activeID = activeID
        self.profiles = profiles
    }

    static func read(_ body: Data) throws -> ProgressFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let file = try decoder.decode(ProgressFile.self, from: body)
        guard file.version <= currentVersion, !file.profiles.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return file
    }

    func encoded(readable: Bool) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = readable ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }
}
