import SwiftUI

enum AppTab: String, Codable, CaseIterable { case now, weapons, maps, progress, search }

/// Every screen that can be pushed. Ids only, so a path survives data updates and relaunches.
enum Route: Hashable, Codable {
    case weapon(String)
    /// What counts as a longshot and so on.
    case kind(String)
    case map(String)
    case event(String)
    case cards(String)
    case attachment(String)
    /// The Gunsmith of a weapon: its attachments and the build maker.
    case builder(weapon: String)
    case camos
    case operators
    case reticles
    case levels
}

/// Every sheet, so that an open one comes back as well.
enum AppSheet: Hashable, Codable, Identifiable {
    /// Numbers to enter after a match with a weapon.
    case match(weapon: String)
    /// Level and finished camos of a weapon.
    case enter(weapon: String)
    case start
    case dailies
    case goal
    case settings

    var id: Self { self }
}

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
