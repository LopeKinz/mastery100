import Foundation

/// What can honestly be said about when something starts or ends.
enum EventTime: Equatable, Sendable {
    /// Day and time are official or were read in the game: only then the app counts down.
    case endsAt(Date)
    /// Only the day is known, or the time only from other sites.
    case ends(Date, sure: Bool)
    /// It is on, and nobody has named an end.
    case open
    case starts(Date)
    /// It starts today, nobody has published the hour.
    case today(Date)
    case over

    init(start: Moment?, end: Moment, now: Date, calendar: Calendar = .current) {
        if let latest = end.latest, latest <= now { self = .over; return }
        if let start, let begins = start.latest, begins > now {
            let isToday = start.exact == nil && start.date == Planner.day(now, calendar: calendar)
            self = isToday ? .today(begins) : .starts(begins)
            return
        }
        if let exact = end.exact { self = .endsAt(exact); return }
        guard let latest = end.latest, end.standing != .unknown else { self = .open; return }
        self = .ends(latest, sure: end.standing == .official || end.standing == .inGame)
    }

    var isRunning: Bool {
        switch self {
        case .endsAt, .ends, .open: return true
        case .starts, .today, .over: return false
        }
    }

    /// "Ends in 3 h", "Ends 5 January", "Ends around 5 January", "Starts 25 December", "No end announced".
    func text(now: Date) -> String {
        switch self {
        case .endsAt(let date):
            let minutes = max(1, Int(date.timeIntervalSince(now) / 60))
            if minutes < 60 { return "Ends in \(minutes) min" }
            return minutes < 48 * 60 ? "Ends in \(minutes / 60) h" : "Ends in \(minutes / 60 / 24) days"
        case .ends(let date, let sure): return "Ends \(sure ? "" : "around ")\(Self.name(date))"
        case .open: return "No end announced"
        case .starts(let date): return "Starts \(Self.name(date))"
        case .today: return "Today"
        case .over: return "Over"
        }
    }

    /// What comes first in a list; what nobody knows comes last.
    var order: Date {
        switch self {
        case .endsAt(let date), .ends(let date, _), .starts(let date), .today(let date): return date
        case .open: return .distantFuture
        case .over: return .distantPast
        }
    }

    /// The day as it is published, whatever time zone the player is in.
    private static func name(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.timeZone = Moment.zone
        formatter.dateFormat = "d MMMM"
        return formatter.string(from: date)
    }
}

extension Event {
    func time(at now: Date) -> EventTime {
        // One that comes back every few days is looked at in its present or next turn. Nobody promises turns long
        // after somebody last looked, so it ends after two weeks.
        var days = 0
        if let every, every > 0 { while days < 14, let last = end.moved(by: days).latest, last <= now { days += every } }
        return EventTime(start: start?.moved(by: days), end: end.moved(by: days), now: now)
    }
}

extension GameData {
    /// What is on now or comes next, the nearest date first.
    func current(at now: Date) -> [(event: Event, time: EventTime)] {
        events.map { ($0, $0.time(at: now)) }.filter { $0.1 != .over }.enumerated().sorted { ($0.element.1.order, $0.offset) < ($1.element.1.order, $1.offset) }.map(\.element)
    }

    /// Weapons an attachment fits on.
    func weapons(with attachment: String) -> [Weapon] { weapons.filter { fits($0)?.attachments.contains { $0.id == attachment } ?? false } }
}
