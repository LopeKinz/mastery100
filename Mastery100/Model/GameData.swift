import Foundation

/// The whole content of the data folder, decoded once and never changed.
final class GameData: Sendable {
    /// The app can read data up to this version of the format.
    static let supportedSchema = 1

    enum LoadError: Error { case tooNew, incomplete(String) }

    let manifest: Manifest
    let classes: [WeaponClass]
    /// In the order of the classes, then as the game lists them.
    let weapons: [Weapon]
    let stages: [Stage]
    let kinds: [TaskKind]
    let events: [Event]
    let playlists: PlaylistsFile
    let patches: [Patch]
    let maps: [GameMap]
    let modes: [Mode]
    let cardSets: [CardSet]
    let operators: OperatorsFile?
    let reticles: ReticlesFile?
    let levels: LevelsFile?
    let attachments: [Attachment]
    let types: TypesFile?
    let news: [NewsItem]
    let issues: [NewsItem]

    private let weaponByID: [String: Weapon]
    private let classByWeapon: [String: String]
    private let kindByID: [String: TaskKind]
    private let attachmentByID: [String: Attachment]
    private let fitsByWeapon: [String: FitsFile]

    /// `read` returns the bytes of a file named in the manifest.
    init(read: (String) throws -> Data) throws {
        let decoder = JSONDecoder()
        let manifest = try decoder.decode(Manifest.self, from: read("manifest.json"))
        guard manifest.schemaVersion <= Self.supportedSchema else { throw LoadError.tooNew }
        let listed = Set(manifest.files)
        func file<T: Decodable>(_ name: String, _ type: T.Type) throws -> T {
            guard listed.contains(name) else { throw LoadError.incomplete(name) }
            return try decoder.decode(type, from: read(name))
        }
        /// A file that this version of the data does not have.
        func optional<T: Decodable>(_ name: String, _ type: T.Type) throws -> T? { listed.contains(name) ? try file(name, type) : nil }

        self.manifest = manifest
        classes = try file("classes.json", ClassesFile.self).classes
        stages = try file("camos.json", CamosFile.self).stages
        kinds = try file("tasks.json", TaskKindsFile.self).kinds
        events = try file("events.json", EventsFile.self).events
        playlists = try file("playlists.json", PlaylistsFile.self)
        patches = try file("patches.json", PatchesFile.self).patches
        maps = try optional("maps.json", MapsFile.self)?.maps ?? []
        modes = try optional("modes.json", ModesFile.self)?.modes ?? []
        cardSets = try optional("cards.json", CardsFile.self)?.sets ?? []
        operators = try optional("operators.json", OperatorsFile.self)
        reticles = try optional("reticles.json", ReticlesFile.self)
        levels = try optional("levels.json", LevelsFile.self)
        attachments = try optional("attachments.json", AttachmentsFile.self)?.attachments ?? []
        types = try optional("types.json", TypesFile.self)
        news = try optional("generated/news.json", NewsFile.self)?.items ?? []
        issues = try optional("generated/issues.json", NewsFile.self)?.items ?? []

        var weapons: [Weapon] = [], classByWeapon: [String: String] = [:]
        for group in classes where listed.contains("weapons/\(group.id).json") {
            let list = try file("weapons/\(group.id).json", WeaponsFile.self).weapons
            weapons += list
            for weapon in list { classByWeapon[weapon.id] = group.id }
        }
        guard !weapons.isEmpty else { throw LoadError.incomplete("weapons") }
        var fits: [String: FitsFile] = [:]
        for name in manifest.files where name.hasPrefix("attachments/") {
            let one = try file(name, FitsFile.self)
            fits[one.weapon] = one
        }
        self.weapons = weapons
        self.classByWeapon = classByWeapon
        fitsByWeapon = fits
        // The check of the data repository rejects ids that appear twice; should one slip through, the first wins.
        weaponByID = Dictionary(weapons.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        kindByID = Dictionary(kinds.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        attachmentByID = Dictionary(attachments.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func weapon(_ id: String) -> Weapon? { weaponByID[id] }
    func kind(_ id: String?) -> TaskKind? { id.flatMap { kindByID[$0] } }
    func attachment(_ id: String) -> Attachment? { attachmentByID[id] }
    func fits(_ weapon: Weapon) -> FitsFile? { fitsByWeapon[weapon.id] }
    /// What stands behind a part of a build: an attachment by its name, or its type.
    func partName(_ id: String) -> String? { attachmentByID[id]?.name ?? types?.types.first { $0.id == id }?.name }
    func stage(_ id: String) -> Stage? { stages.first { $0.id == id } }
    func mode(_ id: String) -> Mode? { modes.first { $0.id == id } }
    func weaponClass(_ id: String) -> WeaponClass? { classes.first { $0.id == id } }
    func weaponClass(of weapon: Weapon) -> WeaponClass { classes.first { $0.id == classByWeapon[weapon.id] } ?? classes[0] }
    func weapons(in group: WeaponClass) -> [Weapon] { weapons.filter { classByWeapon[$0.id] == group.id } }

    /// The newest patch that changed one of these entries after somebody last looked at them.
    func patch(after checked: String, affecting ids: Set<String>) -> Patch? {
        patches.first { $0.date > checked && !ids.union(["all"]).isDisjoint(with: $0.affects) }
    }

    /// What the tunings since the release changed about a weapon or its whole class, newest first.
    func tunings(of weapon: Weapon) -> [(patch: Patch, changes: [Patch.Change])] {
        patches.compactMap { patch in
            let mine = (patch.changes ?? []).filter { $0.id == weapon.id || $0.id == "class-\(classByWeapon[weapon.id] ?? "")" }
            return mine.isEmpty ? nil : (patch, mine)
        }
    }

    func patch(after checked: String, for weapon: Weapon) -> Patch? {
        patch(after: checked, affecting: [weapon.id, "class-\(classByWeapon[weapon.id] ?? "")"])
    }

    /// Weapons that count for Harmonic Break and Divergence. A new season adds weapons, not steps.
    static let needed = 33
    /// After Weapon Prestige the level goes on past the highest one of the weapon, up to here.
    static let masterLevel = 250
}
