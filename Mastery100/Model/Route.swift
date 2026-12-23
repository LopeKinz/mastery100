import Foundation

enum AppTab: String, Codable, CaseIterable { case now, weapons, maps, progress, search }

/// Every screen that can be pushed. Ids only, so a path survives data updates and relaunches.
enum Route: Hashable, Codable {
    case weapon(String)
    /// What counts as a longshot and so on.
    case kind(String)
    case map(String)
    case mode(String)
    case event(String)
    case cardSets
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
    /// Numbers to enter after a match, with those from before it.
    case match(PlayedMatch)
    /// Level and finished camos of a weapon.
    case enter(weapon: String)
    /// Where the player is, and a weapon if one was chosen there.
    case start(weapon: String?)
    case dailies
    case goal
    case settings

    /// Choosing a weapon in the start sheet does not open the sheet anew.
    var id: Self { if case .start = self { return .start(weapon: nil) } else { return self } }
}
