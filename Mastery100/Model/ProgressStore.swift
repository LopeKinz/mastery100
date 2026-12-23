import Foundation
import Observation

/// All profiles, persisted as a JSON file in the app's Documents folder (visible in the Files app, so it survives as a
/// backup and can be copied between devices). Every change can be taken back, one after the other.
@MainActor @Observable
final class ProgressStore {
    private(set) var profiles: [Profile]
    private(set) var activeID: UUID
    private(set) var saveError: String?
    /// Name of the copy when the progress file could not be read at launch.
    private(set) var rescuedFile: String?
    /// What can be taken back, newest last.
    private(set) var history: [Step] = []

    struct Step: Identifiable {
        let id = UUID()
        let message: String
        /// Changes with the same mark are one step: everything that was entered after one match.
        fileprivate let mark: String?
        fileprivate let before: Profile

        func isPart(of mark: String) -> Bool { self.mark == mark }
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
        if let body = try? Data(contentsOf: fileURL), let file = try? ProgressFile.read(body) {
            profiles = file.profiles
            activeID = file.profiles.contains { $0.id == file.activeID } ? file.activeID : file.profiles[0].id
        } else {
            let first = Profile(name: "Player 1")
            profiles = [first]
            activeID = first.id
            // A file that exists but cannot be read is kept aside instead of being overwritten.
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let name = fileURL.deletingPathExtension().lastPathComponent + ".unreadable-\(Int(Date().timeIntervalSince1970)).json"
                if (try? FileManager.default.moveItem(at: fileURL, to: fileURL.deletingLastPathComponent().appendingPathComponent(name))) != nil { rescuedFile = name }
            }
            save()
        }
    }

    // MARK: - Changes

    private var index: Int { profiles.firstIndex { $0.id == activeID } ?? 0 }
    var active: Profile { profiles[index] }

    /// Changes the active profile and remembers how it was. Nothing is remembered if nothing changed.
    func change(_ message: String, mark: String? = nil, _ edit: (inout Profile) -> Void) {
        let i = index, before = profiles[i]
        var after = before
        edit(&after)
        after.missed.subtract(after.done)
        guard after != before else { return }
        if mark == nil || history.last?.mark != mark {
            history.append(Step(message: message, mark: mark, before: before))
            if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        }
        profiles[i] = after
        save()
    }

    /// For what is not worth an "Undo": a gun passed over, or one put off for today.
    func note(_ edit: (inout Profile) -> Void) {
        edit(&profiles[index])
        save()
    }

    func undo() {
        guard let step = history.popLast(), let i = profiles.firstIndex(where: { $0.id == step.before.id }) else { return }
        profiles[i] = step.before
        save()
    }

    // MARK: - Weapons

    func edit(_ weapon: Weapon, _ message: String, mark: String? = nil, _ edit: (inout WeaponState) -> Void) {
        change(message, mark: mark) { profile in
            var state = profile.weapons[weapon.id] ?? WeaponState()
            edit(&state)
            profile.weapons[weapon.id] = state
        }
    }

    func setLevel(_ level: Int, of weapon: Weapon, mark: String? = nil) {
        let level = min(max(level, 1), max(weapon.maxLevel, 1))
        edit(weapon, "\(weapon.name) level \(level)", mark: mark) {
            // A number typed too high and corrected is no level that was ever reached. Only Weapon Prestige sets it back.
            if $0.prestige == 0 || level > $0.best { $0.best = level }
            $0.level = level
        }
    }

    /// The counter of a task. Once it is full the camo is done; a lower number takes that back.
    func setCount(_ value: Int, of id: String, task: Challenge, on weapon: Weapon, name: String, mark: String? = nil) {
        let value = max(0, min(value, task.amount ?? .max))
        edit(weapon, "\(name) \(value)\(task.amount.map { " of \($0)" } ?? "")", mark: mark) {
            $0.counts[id] = value
            if let amount = task.amount, value >= amount { $0.done.insert(id) } else { $0.done.remove(id) }
        }
    }

    func setDone(_ isDone: Bool, _ id: String, task: Challenge?, on weapon: Weapon, name: String, mark: String? = nil) {
        edit(weapon, isDone ? "\(name) done" : "\(name) open again", mark: mark) {
            if isDone { $0.done.insert(id) } else { $0.done.remove(id) }
            if let amount = task?.amount { $0.counts[id] = isDone ? amount : 0 }
        }
    }

    /// Weapon Prestige: the level starts over, finished camos stay.
    func prestige(_ weapon: Weapon) {
        edit(weapon, "\(weapon.name) prestiged") {
            $0.best = max($0.best, $0.level ?? 0)
            $0.level = 1
            $0.prestige = min($0.prestige + 1, 2)
        }
    }

    /// Attachments and Apex that are on the weapon right now.
    func setBuild(_ ids: [String], of weapon: Weapon, _ message: String) {
        edit(weapon, "\(weapon.name): \(message)") { $0.build = ids.isEmpty ? nil : ids }
    }

    // MARK: - Counters of the account

    /// Mastery camos, operators, events, sets of cards, reticles.
    func setCount(_ value: Int, of id: String, total: Int?, name: String, mark: String? = nil) {
        let value = max(0, min(value, total ?? .max))
        change("\(name) \(value)\(total.map { " of \($0)" } ?? "")", mark: mark) {
            $0.counts[id] = value
            if let total, value >= total { $0.done.insert(id) } else { $0.done.remove(id) }
        }
    }

    func setDone(_ isDone: Bool, _ id: String, name: String) {
        change(isDone ? "\(name) done" : "\(name) open again") { if isDone { $0.done.insert(id) } else { $0.done.remove(id) } }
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
        for profile in incoming.profiles {
            if let i = profiles.firstIndex(where: { $0.id == profile.id }) { profiles[i] = profile } else { profiles.append(profile) }
        }
        if profiles.contains(where: { $0.id == incoming.activeID }) { activeID = incoming.activeID }
        save()
        return incoming.profiles.count
    }
}
