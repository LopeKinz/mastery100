import SwiftUI

/// One event: what it brings, what moves it and how sure its end is.
struct EventScreen: View {
    let data: GameData
    let event: Event
    @Environment(ProgressStore.self) private var progress

    private var id: String { "event-\(event.id)" }
    private static let movers = ["xp": "XP from every match", "kills": "Every kill", "tasks": "Its own tasks in the game", "leaderboard": "Your place on a leaderboard"]

    var body: some View {
        let now = Date(), time = event.time(at: now), profile = progress.active
        DetailPage(title: event.name, report: id) {
            PageTitle(title: event.name, text: event.text)
        } content: {
            VStack(spacing: 0) {
                ValueRow(name: "When", value: time.text(now: now))
                if let repeats = event.repeats { ValueRow(name: "Comes back", value: repeats) }
                if let mover = event.counts.flatMap({ Self.movers[$0] }) { ValueRow(name: "What counts", value: mover) }
            }
            .padding(.top, 16)
            ForEach([event.start?.note, event.end.note].compactMap { $0 }, id: \.self) { note in Text(note).font(.subheadline).foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, 12) }
            if !event.rewards.isEmpty { PageSection("Rewards") { PointList(points: event.rewards, symbol: "gift.fill") } }
            if event.every == nil {
                HStack(spacing: 12) {
                    let isDone = profile.done.contains(id), isMissed = profile.missed.contains(id)
                    Button(isDone ? "Open again" : "Done") { progress.setDone(!isDone, id, name: event.name) }.buttonStyle(.secondary)
                    if !isDone { Button(isMissed ? "Open again" : "Missed") { progress.setMissed(!isMissed, id, name: event.name) }.buttonStyle(.secondary) }
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, Space.section)
            }
            SourceSection(event)
        }
    }
}
