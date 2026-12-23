import Foundation

extension Challenge {
    /// What is still missing, in words: "19 more kills with a suppressor", "3 kills without dying, 7 more times".
    func rest(after count: Int) -> String {
        let words = text.hasPrefix("Get ") ? String(text.dropFirst(4)) : text
        guard let amount, amount > 1, count > 0, count < amount else { return words }
        let left = amount - count
        if let times = words.range(of: ", \(amount) times") { return words.replacingCharacters(in: times, with: ", \(left) more \(left == 1 ? "time" : "times")") }
        guard let number = words.range(of: "\(amount) ") else { return words }
        let rest = words.replacingCharacters(in: number, with: "\(left) more ")
        guard left == 1, let (many, one) = [("killstreaks or vehicles", "killstreak or vehicle"), ("kills", "kill"), ("shots", "shot")].first(where: { rest.contains($0.0) }), let plural = rest.range(of: many) else { return rest }
        return rest.replacingCharacters(in: plural, with: one)
    }
}

extension Planner.Suggestion {
    var reasonText: String {
        switch reason {
        case .event(let name, let hours): return hours < 1 ? "\(name) ends within the hour" : "\(name) ends in \(hours) h"
        case .closestToGold: return "Your weapon closest to Gold"
        case .goal(let goal): return "Your goal: \(goal)"
        case .opens(let text): return text
        case .dailies: return "It moves your dailies"
        case .leastWork: return "The least work of all that is open"
        }
    }
}

extension GameData {
    /// What has to be on the weapon for this step.
    func equipment(for challenge: Challenge?) -> String? { challenge?.equip ?? kind(challenge?.kind)?.equip }

    /// Where a kind of task goes well. A playlist is only named if somebody looked at the list in the last 8 days.
    func place(for id: String?, now: Date) -> String? {
        let isFresh = Moment(date: playlists.checked, time: nil, zone: nil, standing: .official, note: nil).moved(by: 8).latest.map { $0 > now } ?? false
        let lists = isFresh ? playlists.playlists : []
        if let id, let special = lists.first(where: { $0.good.contains(id) }) { return special.name }
        if let hint = kind(id)?.modes.first { return [modes.first { $0.id == hint.mode }?.name, hint.text].compactMap { $0 }.joined(separator: ": ") }
        return lists.first { $0.good.contains("any") }?.name
    }
}
