import Foundation

extension Challenge {
    /// What has to be done, without how often: "Kills with a suppressor", "2 kills within 5 seconds".
    var what: String {
        var words = text.hasPrefix("Get ") ? String(text.dropFirst(4)) : text
        if let amount, amount > 1 {
            if let times = words.range(of: ", \(amount) times") { words.removeSubrange(times) }
            else if words.hasPrefix("\(amount) ") { words = String(words.dropFirst("\(amount) ".count)) }
            else if let number = words.range(of: " \(amount) ") { words.replaceSubrange(number, with: " ") }
        }
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// The whole task without the order at the front: "50 headshots".
    var whole: String { rest(after: 0).prefix(1).uppercased() + rest(after: 0).dropFirst() }

    /// What stands below the number of what is left. One time can be more than one kill.
    func unit(after count: Int) -> String {
        guard let amount, text.hasSuffix(", \(amount) times") else { return "to go" }
        return amount - count == 1 ? "time to go" : "times to go"
    }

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
        case .closestOfOthers: return "The closest to Gold of the others"
        case .goal(let goal): return "Your goal: \(goal)"
        case .because(let text): return text
        case .dailies: return "It moves your dailies"
        case .mostAtOnce: return "It moves the most at once"
        case .leastWork: return "The least work of all that is open"
        }
    }
}

extension Career {
    /// "7 of 8 gold": how many open Platinum. More than that are just "9 gold".
    func goldText(_ group: WeaponClass) -> String {
        let count = goldCount(in: group)
        return count < group.goldNeeded ? "\(count) of \(group.goldNeeded) gold" : "\(count) gold"
    }
}

extension GameData {
    /// What has to be on the weapon for this step.
    func equipment(for challenge: Challenge?) -> String? { challenge?.equip ?? kind(challenge?.kind)?.equip }

    /// Where a kind of task goes well. A playlist is only named if somebody looked at the list in the last 8 days.
    func place(for id: String?, now: Date) -> String? {
        let isFresh = Moment(date: playlists.checked, time: nil, zone: nil, standing: .official, note: nil).moved(by: 8).latest.map { $0 > now } ?? false
        let lists = isFresh ? playlists.playlists : []
        // Its name alone tells nothing to somebody who does not know it, and one sentence is enough.
        func words(_ list: Playlist) -> String { [list.name, list.text?.components(separatedBy: ". ").first].compactMap { $0 }.joined(separator: ": ") }
        if let id, let special = lists.first(where: { $0.good.contains(id) }) { return words(special) }
        if let hint = kind(id)?.modes.first { return [mode(hint.mode)?.name, hint.text].compactMap { $0 }.joined(separator: ": ") }
        return lists.first { $0.good.contains("any") }.map(words)
    }
}
