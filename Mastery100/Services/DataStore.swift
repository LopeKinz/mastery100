import Foundation
import Observation

/// Loads the game data: the newer of the copy bundled with the app and the one saved from GitHub, then looks for
/// updates. A download is only saved after every file decoded, so a broken push can never break the app.
@MainActor @Observable
final class DataStore {
    /// The data/ folder of the data repository. Change this if the repository moves.
    nonisolated static let remoteBase = URL(string: "https://raw.githubusercontent.com/LopeKinz/mastery100-data/main/data/")!

    private(set) var data: GameData?
    private(set) var refreshing = false
    /// Why the data could not be loaded or updated, in the player's words.
    private(set) var problem: String?
    /// GitHub has data that only a newer version of the app can read.
    private(set) var needsNewerApp = false
    private(set) var lastCheck: Date?

    @ObservationIgnored private let saved = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("data", isDirectory: true)

    /// Local data, decoded off the main thread.
    func load() async {
        guard data == nil else { return }
        let folders = (saved, Bundle.main.url(forResource: "data", withExtension: nil))
        do {
            data = try await Task.detached(priority: .userInitiated) { try Self.newest(saved: folders.0, bundled: folders.1) }.value
            problem = nil
        } catch {
            Log.data.error("local data unreadable: \(String(describing: error), privacy: .public)")
            problem = "The game data in this app could not be read. Connect to the internet and try again."
        }
    }

    nonisolated private static func newest(saved: URL, bundled: URL?) throws -> GameData {
        func updated(_ folder: URL?) -> String? {
            guard let folder, let body = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")) else { return nil }
            return (try? JSONDecoder().decode(Manifest.self, from: body))?.updated
        }
        // On a tie the bundled copy wins: it was made for this version of the app.
        let savedFirst = (updated(saved) ?? "") > (updated(bundled) ?? "")
        var failure: Error = CocoaError(.fileNoSuchFile)
        for folder in savedFirst ? [saved, bundled] : [bundled, saved] {
            guard let folder else { continue }
            do { return try GameData { try Data(contentsOf: folder.appendingPathComponent($0)) } } catch { failure = error }
        }
        throw failure
    }

    /// Looks for updates if that has not happened in the last hours.
    func refreshIfStale() async {
        if let lastCheck, lastCheck.timeIntervalSinceNow > -6 * 3600 { return }
        await refresh()
    }

    func refresh() async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        do {
            let body = try await Self.fetch("manifest.json")
            let manifest = try JSONDecoder().decode(Manifest.self, from: body)
            needsNewerApp = manifest.schemaVersion > GameData.supportedSchema
            if needsNewerApp || (manifest.updated == data?.manifest.updated && manifest.files == data?.manifest.files) {
                lastCheck = Date()
                if data != nil { problem = nil }
                return
            }
            guard manifest.files.count <= 400, manifest.files.allSatisfy(Self.isSafe) else { throw URLError(.cannotParseResponse) }
            var files = ["manifest.json": body]
            try await withThrowingTaskGroup(of: (String, Data).self) { group in
                for name in manifest.files { group.addTask { (name, try await Self.fetch(name)) } }
                for try await (name, body) in group { files[name] = body }
            }
            let downloaded = files, folder = saved
            data = try await Task.detached(priority: .userInitiated) {
                let fresh = try GameData { name in
                    guard let body = downloaded[name] else { throw URLError(.fileDoesNotExist) }
                    return body
                }
                try Self.save(downloaded, to: folder)
                return fresh
            }.value
            lastCheck = Date()
            problem = nil
        } catch where error.isCancellation {
            return
        } catch {
            Log.data.error("refresh failed: \(String(describing: error), privacy: .public)")
            // A failed connection is tried again soon, broken data only after the usual hours.
            if !(error is URLError) { lastCheck = Date() }
            problem = data == nil ? "The game data could not be downloaded. Check your connection and try again." : error.plainMessage
        }
    }

    /// File names come from the download: nothing may point outside the data folder.
    nonisolated static func isSafe(_ name: String) -> Bool {
        name.hasSuffix(".json") && !name.hasPrefix("/") && !name.contains("..")
            && name.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || "-_./".unicodeScalars.contains($0)) }
    }

    nonisolated private static func fetch(_ name: String) async throws -> Data {
        try await Net.data(from: remoteBase.appendingPathComponent(name), limit: 5_000_000, policy: .reloadIgnoringLocalCacheData)
    }

    nonisolated private static func save(_ files: [String: Data], to folder: URL) throws {
        let fm = FileManager.default
        var new = folder.deletingLastPathComponent().appendingPathComponent("data-new", isDirectory: true)
        try? fm.removeItem(at: new)
        for (name, body) in files {
            let url = new.appendingPathComponent(name)
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try body.write(to: url)
        }
        // It can be downloaded again, so it does not belong in the device backup.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? new.setResourceValues(values)
        if fm.fileExists(atPath: folder.path) {
            _ = try fm.replaceItemAt(folder, withItemAt: new)
        } else {
            try fm.moveItem(at: new, to: folder)
        }
    }
}
