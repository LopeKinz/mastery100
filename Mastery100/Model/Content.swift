import Foundation

// Mirrors data/*.json. Unknown keys are ignored by Decodable, so new fields in the
// GitHub data never break older app builds; only renamed/removed required keys do.

struct Manifest: Codable, Sendable {
    let schemaVersion: Int
    let updated: String
    let files: [String]
}

// MARK: - Where a value comes from

struct Source: Decodable, Hashable, Sendable {
    let url: String
    /// When the page was published or last changed, "2026-12-22".
    let date: String
}

/// How sure a value is.
enum Standing: String, Decodable, Sendable {
    case official, inGame = "in-game", twoSources = "two-sources", oneSource = "one-source", conflict
    /// The end of an event, or values that were calculated.
    case estimated
    /// Only for the end of an event.
    case unknown

    /// A word that a later version of the data brings counts as unsure, not as an error.
    init(from decoder: Decoder) throws {
        self = Standing(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .oneSource
    }
}

/// The standing of a single value, where it differs from that of its entry.
struct ValueNote: Decodable, Sendable {
    let standing: Standing
    let note: String?
    let sources: [Source]?
    let checked: String?
}

/// Every entry says how sure it is, who says so and when somebody last looked.
protocol Fact {
    var standing: Standing { get }
    var checked: String { get }
    var sources: [Source] { get }
    var values: [String: ValueNote]? { get }
}

extension Fact {
    /// What is known about one value: its own note if it has one, else that of the entry.
    func evidence(_ field: String? = nil) -> Evidence {
        let own = field.flatMap { values?[$0] }
        return Evidence(standing: own?.standing ?? standing, note: own?.note, sources: own?.sources ?? sources, checked: own?.checked ?? checked)
    }
}

struct Evidence: Equatable, Sendable {
    let standing: Standing
    let note: String?
    let sources: [Source]
    let checked: String
}

/// Part of an official picture. The picture itself is loaded from its publisher.
struct Picture: Decodable, Hashable, Sendable {
    let url: String
    /// x, y, width and height in pixels.
    let crop: [Int]
}

// MARK: - Tasks

/// "Get 3 kills without dying, 15 times": amount 15, each 3.
struct Challenge: Decodable, Hashable, Sendable {
    /// Id of a `TaskKind`; a kind this app does not know is shown with its text.
    let kind: String?
    /// nil = not confirmed yet, so it is never suggested.
    let amount: Int?
    let each: Int?
    let text: String
    let equip: String?
    let bug: Bug?

    struct Bug: Decodable, Hashable, Sendable {
        let text: String
        let url: String
        let since: String
    }

    /// Kills that are still missing after `count` of `amount`.
    func killsLeft(after count: Int) -> Int? { amount.map { max(0, $0 - count) * (each ?? 1) } }
}

struct TaskKindsFile: Decodable, Sendable { let kinds: [TaskKind] }

/// What counts as a longshot, a point blank kill and so on.
struct TaskKind: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    /// Classes that can do it at all; nil = all of them.
    let classes: [String]?
    let counts: [String]
    let not: [String]
    let modes: [ModeHint]
    /// Experience, not facts.
    let tips: [String]
    let equip: String?
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct ModeHint: Decodable, Hashable, Sendable {
    /// Id of a mode, or "any".
    let mode: String
    let text: String
}

// MARK: - Weapons

struct ClassesFile: Decodable, Sendable { let classes: [WeaponClass] }

struct WeaponClass: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    let short: String
    let one: String
    /// Gold weapons of this class that open Platinum.
    let goldNeeded: Int
    let platinum: Challenge
    let harmonic: Challenge
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

extension WeaponClass {
    /// The name inside a sentence: "assault rifles", but "SMGs".
    var inSentence: String { name.dropFirst().first?.isLowercase == true ? name.prefix(1).lowercased() + name.dropFirst() : name }
}

struct WeaponsFile: Decodable, Sendable {
    let `class`: String
    let weapons: [Weapon]
}

struct Weapon: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    /// 0 = came with the game.
    let season: Int
    /// Player level that opens it; nil when it comes from a battle pass or an event.
    let unlockLevel: Int?
    let unlockText: String?
    let maxLevel: Int
    let rounds: Int?
    let reserve: Int?
    let fireRate: Int?
    let stats: Stats?
    let damage: Damage?
    let details: [Detail]?
    let slots: [String]
    let apex: [Apex]
    /// Weapon levels of Military 1 to 8, or empty.
    let military: [Int]
    let special: [Special]
    let picture: Picture?
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

/// Damage by distance as Infinity Ward prints it in the patch notes, without attachments.
struct Damage: Decodable, Hashable, Sendable {
    struct Step: Decodable, Hashable, Sendable {
        let amount: Int
        /// Metres up to which it counts; nil for the last step.
        let until: Double?
    }

    let steps: [Step]
    /// What a hit counts there: head, neck, chest, stomach, arms, legs. Only what the notes have named.
    let times: [String: Double]?

    func amount(at distance: Double) -> Int { steps.first { $0.until.map { distance <= $0 } ?? true }?.amount ?? 0 }
}

/// The five bars of the Gunsmith, 0 to 100, or how an attachment changes them.
struct Stats: Decodable, Hashable, Sendable {
    let damage: Int?
    let range: Int?
    let accuracy: Int?
    let mobility: Int?
    let handling: Int?

    static let names = ["Damage", "Range", "Accuracy", "Mobility", "Handling"]
    var list: [Int?] { [damage, range, accuracy, mobility, handling] }
}

struct Detail: Decodable, Hashable, Sendable {
    let name: String
    let value: String
}

struct Special: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    /// Weapon level that opens the task.
    let level: Int?
    let task: Challenge
    let tint: String?
    let picture: Picture?
    let standing: Standing
    let note: String?
    let sources: [Source]?
}

struct Apex: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let text: String
    let blocks: [String]
    let fireRate: Int?
    let rounds: Int?
    let reserve: Int?
    let change: Stats?
    let damage: Damage?
    /// How to get it; nil = highest weapon level.
    let how: String?
    let note: String?
    let picture: Picture?
}

// MARK: - Attachments

struct AttachmentsFile: Decodable, Sendable { let attachments: [Attachment] }

struct Attachment: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    let slot: String
    let type: String?
    /// What a wish can ask for by name: "suppressor", "scope" and so on.
    let traits: [String]?
    /// Slots that stay empty with it, or a trait that others must not have ("bipod").
    let blocks: [String]?
    /// It only fits together with one of these attachments.
    let needs: [String]?
    /// How to get it if no weapon level opens it.
    let how: String?
    let text: String?
    let pros: [String]
    let cons: [String]
    let picture: Picture?
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

/// What the attachments do on one weapon.
struct FitsFile: Decodable, Sendable {
    let weapon: String
    /// The day whose patch the values belong to.
    let asOf: String
    /// `estimated` = calculated, and `note` says how.
    let standing: Standing
    let note: String?
    let sources: [Source]
    let attachments: [Fit]
}

/// What an attachment of a certain type does as a rule. The game prints the type under every name ("Long Barrel"), and
/// a long barrel is much the same on every weapon. Used until the values of a weapon itself are known.
struct TypesFile: Decodable, Fact, Sendable {
    /// The weapon whose values these are.
    let measuredOn: String
    let types: [AttachmentType]
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct AttachmentType: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let slot: String
    let text: String
    /// nil = not known.
    let change: Stats?
    let traits: [String]?
}

struct Fit: Decodable, Identifiable, Sendable {
    let id: String
    let level: Int?
    /// nil = not known. Without any value in it: it changes nothing.
    let change: Stats?
    let fireRate: Int?
    let rounds: Int?
    let reserve: Int?
    let details: [Detail]?
    /// On this weapon it only fits together with one of these: attachments or an Apex.
    let needs: [String]?
    /// This weapon never opens it itself.
    let elsewhere: Bool?
}

// MARK: - Camos that all weapons share

struct CamosFile: Decodable, Sendable { let stages: [Stage] }

struct Stage: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    /// military, completionist, account, mastery, prestige or hidden
    let group: String
    let tint: String
    let task: Challenge?
    let text: String?
    let picture: Picture?
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

// MARK: - What changes every week

struct EventsFile: Decodable, Sendable { let events: [Event] }

struct Event: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    let start: Moment?
    let end: Moment
    let text: String
    /// Only events with a countable task of their own can move a suggestion forward.
    let task: Challenge?
    /// What moves it anyway: xp, kills, tasks or leaderboard.
    let counts: String?
    let rewards: [String]
    /// "Every Friday", for one that comes back, and after how many days.
    let repeats: String?
    let every: Int?
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

/// A day, with a time only if somebody really knows it.
struct Moment: Decodable, Hashable, Sendable {
    let date: String?
    let time: String?
    let zone: String?
    let standing: Standing
    let note: String?

    /// The exact moment, for a countdown: only with day, time and zone, and only if official or seen in the game.
    var exact: Date? {
        guard isSure, let date, let time, let zone, let zone = TimeZone(identifier: zone) else { return nil }
        return Moment.parse("\(date) \(time)", "yyyy-MM-dd HH:mm", zone)
    }

    var isSure: Bool { standing == .official || standing == .inGame }

    /// Where a day ends last.
    static let zone = TimeZone(identifier: "America/Los_Angeles")!

    /// The last moment of that day anywhere in America, for sorting and for "is it over".
    var latest: Date? {
        if let exact { return exact }
        return date.flatMap { Moment.parse("\($0) 23:59", "yyyy-MM-dd HH:mm", Self.zone) }
    }

    func moved(by days: Int) -> Moment {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.zone
        guard days != 0, let day = date.flatMap({ Moment.parse("\($0) 12:00", "yyyy-MM-dd HH:mm", Self.zone) }), let other = calendar.date(byAdding: .day, value: days, to: day) else { return self }
        return Moment(date: Planner.day(other, zone: Self.zone), time: time, zone: zone, standing: standing, note: note)
    }

    private static func parse(_ text: String, _ format: String, _ zone: TimeZone) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.date(from: text)
    }
}

struct PlaylistsFile: Decodable, Sendable {
    let checked: String
    let standing: Standing
    let sources: [Source]
    let playlists: [Playlist]
}

struct Playlist: Decodable, Identifiable, Sendable {
    var id: String { name }
    let name: String
    let text: String?
    let maps: [String]
    /// Kinds of tasks it is good for, or "any".
    let good: [String]
}

struct PatchesFile: Decodable, Sendable { let patches: [Patch] }

struct Patch: Decodable, Sendable {
    let date: String
    let title: String
    let url: String
    let affects: [String]
    /// What a weapon tuning changed, old and new value.
    let changes: [Change]?

    struct Change: Decodable, Hashable, Sendable {
        /// A weapon, a class ("class-ar") or "attachments".
        let id: String
        /// Set if it is about an Apex attachment or an ordinary one of that weapon.
        let apex: String?
        let part: String?
        let name: String
        let before: String?
        let after: String
        /// nil if it is neither better nor worse by itself.
        let better: Bool?
    }
}

struct NewsFile: Decodable, Sendable { let items: [NewsItem] }

struct NewsItem: Decodable, Identifiable, Sendable {
    let id: String
    let title: String
    let date: String
    let url: String
}

// MARK: - Maps and modes

struct MapsFile: Decodable, Sendable { let maps: [GameMap] }

struct GameMap: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    /// 6v6, small, ground-war, gunfight or kill-block
    let kind: String
    let added: String
    /// The official map, opened in the browser.
    let page: String?
    /// Hills in their order; empty if nobody has confirmed it.
    let hardpoint: [String]
    let bombs: Spots?
    let flags: Spots?
    let starts: [String]?
    let usable: [String]
    /// Other names of places: "Repair Shop is Garage under the compass".
    let names: [String]?
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct Spots: Decodable, Hashable, Sendable {
    let a: String?
    let b: String?
    let c: String?
}

struct ModesFile: Decodable, Sendable { let modes: [Mode] }

struct Mode: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    let minutes: Double?
    let score: Int?
    /// The score counts rounds.
    let rounds: Bool?
    let text: String
    let added: String
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

// MARK: - Everything else that can be finished

struct CardsFile: Decodable, Sendable { let sets: [CardSet] }

struct CardSet: Decodable, Identifiable, Fact, Sendable {
    let id: String
    let name: String
    let group: String
    let count: Int
    let cards: [Card]
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct Card: Decodable, Identifiable, Sendable {
    var id: String { name }
    let name: String
    let text: String?
    let tiers: [Int]?
    let standing: Standing
    let note: String?
}

struct OperatorsFile: Decodable, Fact, Sendable {
    let operators: [Operator]
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct Operator: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let faction: String?
    /// How to get this operator, in words.
    let how: String
    /// free, multiplayer, campaign, dmz, paid or level
    let way: String
    let task: Challenge?
}

struct ReticlesFile: Decodable, Fact, Sendable {
    let perStep: Int
    let groups: [ReticleGroup]
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct ReticleGroup: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let optics: Int
    let each: Int
}

struct LevelsFile: Decodable, Fact, Sendable {
    let levels: Int
    let prestiges: Int
    let masterMax: Int
    let dailies: String
    let unlocks: [Unlock]
    let standing: Standing
    let checked: String
    let sources: [Source]
    let values: [String: ValueNote]?
}

struct Unlock: Decodable, Sendable {
    let level: Int
    let name: String
    let kind: String
}
