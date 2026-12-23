import Foundation
import Observation

/// All profiles, persisted as a JSON file in the app's Documents folder (visible in the Files app, so it survives as a
/// backup and can be copied between devices). Every change can be taken back, one after the other.
@MainActor @Observable
final class ProgressStore {
    private(set) var profiles: [Profile]
    private(set) var activeID: UUID
    private(set) var saveError: String?
    /// Name of the copy when the progress file was damaged at launch.
    private(set) var rescuedFile: String?
    /// The progress file is there but cannot be opened, as before the first unlock after a restart of the iPhone.
    /// Until it can be, nothing is written: that would replace it with an empty profile.
    private(set) var isClosed = false
    /// What is entered now may be lost, or something was lost before.
    var hasProblem: Bool { saveError != nil || rescuedFile != nil || isClosed }
    /// What can be taken back, newest last.
    private(set) var history: [Step] = []

    struct Step: Identifiable {
        let id = UUID()
        fileprivate(set) var message: String
        fileprivate let mark: Mark?
        fileprivate let before: Profile
        fileprivate var changed = Date()

        func isPart(of mark: Mark) -> Bool { self.mark == mark }
        /// A held button is one step, but not the same counter a minute later.
        fileprivate var isRunning: Bool {
            switch mark {
            case .match: return true
            case .counter: return Date().timeIntervalSince(changed) < 3
            case .tick, nil: return false
            }
        }
    }

    /// Changes with the same mark are one step to take back.
    enum Mark: Equatable {
        /// Everything that is entered after one match.
        case match(String)
        /// The plus and minus of one counter, tapped quickly or held down.
        case counter(String)
        /// A tick. Never one step with the next: a second tap on it takes the first one back.
        case tick(String)
    }

    static let historyLimit = 40

    @ObservationIgnored private let fileURL: URL
    /// Encoding and writing happen here, in order, so a tap never waits for the disk.
    @ObservationIgnored private let disk = DispatchQueue(label: "progress.save", qos: .userInitiated)
    /// A write is on its way; changes made meanwhile go out together afterwards.
    @ObservationIgnored private var isWriting = false
    @ObservationIgnored private var isDirty = false

    nonisolated static var defaultURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("progress.json")
    }

    init(fileURL: URL = ProgressStore.defaultURL) {
        self.fileURL = fileURL
        let first = Profile(name: Profile.firstName)
        profiles = [first]
        activeID = first.id
        open()
    }

    /// Reads the file. A damaged one is put aside instead of being overwritten, one that cannot be opened is left alone.
    private func open() {
        isClosed = false
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return save() }
        guard let body = try? Data(contentsOf: fileURL) else { isClosed = true; return }
        if let file = try? ProgressFile.read(body) {
            profiles = file.profiles
            activeID = file.profiles.contains { $0.id == file.activeID } ? file.activeID : file.profiles[0].id
            return
        }
        let name = fileURL.deletingPathExtension().lastPathComponent + ".unreadable-\(Int(Date().timeIntervalSince1970)).json"
        guard (try? FileManager.default.moveItem(at: fileURL, to: fileURL.deletingLastPathComponent().appendingPathComponent(name))) != nil else { isClosed = true; return }
        rescuedFile = name
        save()
    }

    /// The app is in front, so the iPhone is unlocked: once more, if the file could not be opened before.
    func reopen() { if isClosed { history = []; open() } }

    // MARK: - Changes

    private var index: Int { profiles.firstIndex { $0.id == activeID } ?? 0 }
    var active: Profile { profiles[index] }

    /// Changes the active profile and remembers how it was. Nothing is remembered if nothing changed.
    func change(_ message: String, mark: Mark? = nil, _ edit: (inout Profile) -> Void) {
        let i = index, before = profiles[i]
        var after = before
        edit(&after)
        after.missed.subtract(after.done)
        guard after != before else { return }
        if let last = history.last, last.mark == mark, last.isRunning {
            history[history.count - 1].message = message
            history[history.count - 1].changed = Date()
        } else {
            history.append(Step(message: message, mark: mark, before: before))
            if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        }
        profiles[i] = after
        save()
    }

    /// For what is not worth an "Undo".
    func note(_ edit: (inout Profile) -> Void) {
        edit(&profiles[index])
        save()
    }

    func undo() {
        guard let step = history.popLast(), let i = profiles.firstIndex(where: { $0.id == step.before.id }) else { return }
        profiles[i] = step.before
        save()
    }

    /// Whoever taps the same tick again right away gets back exactly what was there, with everything the first tap had changed.
    /// That is a step of its own, so the notice speaks of this tap and not of an older one.
    private func takesBack(_ mark: Mark, _ message: String) -> Bool {
        guard let last = history.last, last.mark == mark else { return false }
        change(message) { $0 = last.before }
        return true
    }

    // MARK: - Weapons

    func edit(_ weapon: Weapon, _ message: String, mark: Mark? = nil, _ edit: (inout WeaponState) -> Void) {
        change(message, mark: mark) { profile in
            var state = profile.weapons[weapon.id] ?? WeaponState()
            edit(&state)
            profile.weapons[weapon.id] = state
        }
    }

    func setLevel(_ level: Int, of weapon: Weapon, mark: Mark? = nil) {
        let level = min(max(level, 1), max(weapon.maxLevel, GameData.masterLevel))
        edit(weapon, "\(weapon.name) level \(level)", mark: mark ?? .counter("level-\(weapon.id)")) {
            // A number typed too high and corrected is no level that was ever reached. Only Weapon Prestige sets it back.
            if $0.prestige == 0 || level > $0.best { $0.best = min(level, weapon.maxLevel) }
            $0.level = level
        }
    }

    /// As if the weapon had never been entered.
    func forget(_ weapon: Weapon) { change("\(weapon.name) taken out") { $0.weapons[weapon.id] = nil } }

    /// The counter of a task. Once it is full the camo is done; a lower number takes that back.
    func setCount(_ value: Int, of id: String, task: Challenge, on weapon: Weapon, name: String, mark: Mark? = nil) {
        let value = max(0, min(value, task.amount ?? .max))
        edit(weapon, "\(name) \(value)\(task.amount.map { " of \($0)" } ?? "")", mark: mark ?? .counter("\(weapon.id)-\(id)")) {
            $0.counts[id] = value
            if let amount = task.amount, value >= amount { $0.done.insert(id) } else { $0.done.remove(id) }
        }
    }

    /// A tick leaves the counter alone, so a wrong one can be taken back without losing the number.
    func setDone(_ isDone: Bool, _ id: String, task: Challenge?, on weapon: Weapon, name: String) {
        let mark = Mark.tick("\(weapon.id)-\(id)"), message = isDone ? "\(name) done" : "\(name) open again"
        if takesBack(mark, message) { return }
        edit(weapon, message, mark: mark) {
            if isDone { $0.done.insert(id) } else { $0.done.remove(id) }
            // A full counter would finish it again at once.
            if !isDone, let amount = task?.amount, $0.counts[id] ?? 0 >= amount { $0.counts[id] = 0 }
        }
    }

    /// Weapon Prestige: the level starts over, finished camos stay. Also for a weapon that did it before it was entered here:
    /// then its level is that of now, unless it is the highest one, from which it starts.
    /// `isTick`: a row that was tapped, and not the player who confirms that he does it now.
    func setPrestiged(_ isPrestiged: Bool, _ weapon: Weapon, isTick: Bool = true) {
        let mark = Mark.tick("prestige-\(weapon.id)"), message = "\(weapon.name) \(isPrestiged ? "prestiged" : "not prestiged")"
        if isTick, takesBack(mark, message) { return }
        edit(weapon, message, mark: isTick ? mark : nil) {
            $0.prestige = isPrestiged ? 1 : 0
            if isPrestiged, $0.level == weapon.maxLevel { $0.level = 1 }
            // Without a prestige it still stands where it would have started from.
            if !isPrestiged { $0.level = $0.level.map { $0 == 1 ? weapon.maxLevel : min($0, weapon.maxLevel) } }
            // Nobody gets there below the highest level.
            $0.best = isPrestiged ? weapon.maxLevel : $0.level ?? 0
        }
    }

    /// Open or locked by hand. If the player level says the same, it decides again from now on.
    func setAccess(_ access: WeaponState.Access, of weapon: Weapon, in data: GameData) {
        let own = Career(data: data, profile: active).ownAccess(weapon)
        let isSame = access == .open ? own == .open : { if case .locked = own { return true } else { return false } }()
        edit(weapon, "\(weapon.name) \(access.rawValue)") { $0.access = isSame ? nil : access }
    }

    /// Attachments and Apex that are on the weapon right now.
    func setBuild(_ ids: [String], of weapon: Weapon, _ message: String) {
        edit(weapon, "\(weapon.name): \(message)") { $0.build = ids.isEmpty ? nil : ids }
    }

    // MARK: - Counters of the account

    /// Mastery camos, operators, events, sets of cards, reticles.
    func setCount(_ value: Int, of id: String, total: Int?, name: String, mark: Mark? = nil) {
        let value = max(0, min(value, total ?? .max))
        change("\(name) \(value)\(total.map { " of \($0)" } ?? "")", mark: mark ?? .counter(id)) {
            $0.counts[id] = value
            if let total, value >= total { $0.done.insert(id) } else { $0.done.remove(id) }
        }
    }

    func setDone(_ isDone: Bool, _ id: String, name: String) {
        let message = isDone ? "\(name) done" : "\(name) open again"
        if takesBack(.tick(id), message) { return }
        change(message, mark: .tick(id)) { if isDone { $0.done.insert(id) } else { $0.done.remove(id) } }
    }

    func setMissed(_ isMissed: Bool, _ id: String, name: String) {
        change(isMissed ? "\(name) missed" : "\(name) open again") { if isMissed { $0.missed.insert(id) } else { $0.missed.remove(id) } }
    }

    func reset() {
        backUp("before-reset")
        change("Everything reset") { profile in
            var fresh = Profile(name: profile.name)
            fresh.id = profile.id
            fresh.created = profile.created
            profile = fresh
        }
    }

    // MARK: - Profiles

    func select(_ id: UUID) {
        guard id != activeID, profiles.contains(where: { $0.id == id }) else { return }
        history = []
        activeID = id
        save()
    }

    func addProfile(named name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let profile = Profile(name: name.isEmpty ? "Player \(profiles.count + 1)" : String(name.prefix(40)))
        history = []
        profiles.append(profile)
        activeID = profile.id
        save()
    }

    func rename(_ id: UUID, to name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let i = profiles.firstIndex(where: { $0.id == id }), !name.isEmpty else { return }
        // Going back further would bring the old name back as well.
        history = []
        profiles[i].name = String(name.prefix(40))
        save()
    }

    func delete(_ id: UUID) {
        guard profiles.count > 1 else { return }
        backUp("before-delete")
        history = []
        profiles.removeAll { $0.id == id }
        if activeID == id { activeID = profiles[0].id }
        save()
    }

    // MARK: - Persistence

    private var file: ProgressFile { ProgressFile(activeID: activeID, profiles: profiles) }

    private func save() {
        guard !isClosed else { return }
        guard !isWriting else { isDirty = true; return }
        isWriting = true
        let file = file, url = fileURL
        disk.async { [weak self] in
            var message: String?
            do { try file.encoded(readable: false).write(to: url, options: .atomic) } catch { message = "Could not save your progress: \(error.localizedDescription)" }
            Task { @MainActor [weak self, message] in self?.didWrite(error: message) }
        }
    }

    private func didWrite(error: String?) {
        isWriting = false
        if saveError != error { saveError = error }
        if isDirty { isDirty = false; save() }
    }

    /// Everything is on disk when this returns (the app is about to be suspended).
    func flush() {
        guard !isClosed else { return }
        let file = file, url = fileURL
        disk.sync { try? file.encoded(readable: false).write(to: url, options: .atomic) }
        isDirty = false
    }

    // MARK: - Backups

    struct Backup: Identifiable {
        var id: URL { url }
        let url: URL
        let date: Date
        let reason: String
    }

    private var backupFolder: URL { fileURL.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true) }

    /// Copy of everything before something that cannot be undone; the newest eight are kept.
    private func backUp(_ reason: String) {
        let file = file, folder = backupFolder
        disk.async {
            let fm = FileManager.default
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let name = "\(Int(Date().timeIntervalSince1970 * 1000))-\(reason).json"
            try? file.encoded(readable: true).write(to: folder.appendingPathComponent(name), options: .atomic)
            let all = ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).sorted { $0.lastPathComponent > $1.lastPathComponent }
            for old in all.dropFirst(8) { try? fm.removeItem(at: old) }
        }
    }

    func backups() -> [Backup] {
        disk.sync {}
        let all = (try? FileManager.default.contentsOfDirectory(at: backupFolder, includingPropertiesForKeys: nil)) ?? []
        return all.compactMap { url in
            let parts = url.deletingPathExtension().lastPathComponent.split(separator: "-", maxSplits: 1)
            guard parts.count == 2, let stamp = Double(parts[0]) else { return nil }
            return Backup(url: url, date: Date(timeIntervalSince1970: stamp / 1000), reason: parts[1].map { $0 == "-" ? " " : String($0) }.joined())
        }
        .sorted { $0.date > $1.date }
    }

    /// Writes a dated copy for the share sheet.
    func exportFile() throws -> URL {
        let stamp = ISO8601DateFormatter().string(from: Date()).prefix(10)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Mastery100-progress-\(stamp).json")
        try file.encoded(readable: true).write(to: url, options: .atomic)
        return url
    }

    /// Imports a backup: profiles with the same id are replaced, new ones are added. Returns how many there were.
    @discardableResult
    func importFile(_ url: URL) throws -> Int {
        #if canImport(Darwin)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        #endif
        let body = try Data(contentsOf: url, options: .mappedIfSafe)
        guard body.count <= 5_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let incoming = try ProgressFile.read(body)
        backUp("before-import")
        history = []
        // The empty profile that every fresh installation starts with is in nobody's way afterwards.
        let fresh = profiles.count == 1 && profiles[0].isUntouched ? profiles[0].id : nil
        for profile in incoming.profiles {
            if let i = profiles.firstIndex(where: { $0.id == profile.id }) { profiles[i] = profile } else { profiles.append(profile) }
        }
        if profiles.contains(where: { $0.id == incoming.activeID }) { activeID = incoming.activeID }
        if let fresh, !incoming.profiles.contains(where: { $0.id == fresh }) { profiles.removeAll { $0.id == fresh } }
        save()
        return incoming.profiles.count
    }
}
