import SwiftUI

/// Where the player is in the app. One stack per tab, one sheet at a time. Everything is written down at once: iOS may
/// end the app at any time while the game is running next to it, and people come back hours later.
@MainActor @Observable
final class Router {
    private(set) var tab: AppTab = .now
    var paths: [AppTab: [Route]] = [:] { didSet { if paths != oldValue { save() } } }
    var sheet: AppSheet? { didSet { if sheet != oldValue { save() } } }
    /// Goes up when the selected tab is tapped again on its first page.
    private(set) var scrollToTop: [AppTab: Int] = [:]

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    /// Pushes a screen onto the current tab.
    func open(_ route: Route) { paths[tab, default: []].append(route) }

    /// Goes to a screen in another tab.
    func open(_ route: Route, in tab: AppTab) {
        sheet = nil
        self.tab = tab
        paths[tab] = [route]
        // The path may be the same as before, and the tab alone is not watched.
        save()
    }

    /// The first page of another tab, wherever that tab was before.
    func home(_ tab: AppTab) {
        self.tab = tab
        paths[tab] = []
        save()
    }

    /// Opens a weapon on the part where the thing is that was tapped.
    func open(weapon: String, part: WeaponScreen.Part, slot: String? = nil) {
        UserDefaults.standard.set(part.rawValue, forKey: WeaponScreen.partKey)
        if let slot { UserDefaults.standard.set(slot, forKey: AttachmentsPart.slotKey) }
        open(.weapon(weapon))
    }

    /// Tapping the current tab again goes back to its first page, then to the top of it.
    func select(_ new: AppTab) {
        if new != tab {
            tab = new
            save()
        } else if paths[new]?.isEmpty == false {
            paths[new] = []
        } else {
            scrollToTop[new, default: 0] += 1
        }
    }

    func path(_ tab: AppTab) -> Binding<[Route]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    // MARK: - Relaunch

    private struct Saved: Codable {
        let tab: AppTab
        let paths: [AppTab: [Route]]
        let sheet: AppSheet?
    }

    private static let key = "lastPlace", tryingKey = "lastPlaceTrying"
    @ObservationIgnored private var isRestoring = false

    func save() {
        guard !isRestoring else { return }
        defaults.set(try? JSONEncoder().encode(Saved(tab: tab, paths: paths, sheet: sheet)), forKey: Self.key)
    }

    /// Back to where the player was, however long ago. Should that screen ever crash the app, the next start is on Now.
    func restore() {
        guard let body = defaults.data(forKey: Self.key), let saved = try? JSONDecoder().decode(Saved.self, from: body) else { return }
        guard !defaults.bool(forKey: Self.tryingKey) else {
            defaults.removeObject(forKey: Self.key)
            defaults.set(false, forKey: Self.tryingKey)
            return
        }
        defaults.set(true, forKey: Self.tryingKey)
        isRestoring = true
        tab = saved.tab
        paths = saved.paths
        sheet = saved.sheet
        isRestoring = false
    }

    /// The restored screen has been up for a moment: it works.
    func didSettle() { defaults.set(false, forKey: Self.tryingKey) }
}
