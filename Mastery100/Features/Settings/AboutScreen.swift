import Accessibility
import SwiftUI
import UIKit

/// Version of the game data and the way to a newer one.
struct GameDataSection: View {
    let data: GameData
    @Environment(DataStore.self) private var store

    var body: some View {
        Section {
            LabeledContent("Version", value: (try? Date(data.manifest.updated, strategy: .iso8601))?.formatted(.appDate) ?? data.manifest.updated)
            LabeledContent("Last check", value: store.lastCheck?.formatted(.appDate) ?? "Not since you opened the app")
            Button { Task { await store.refresh() } } label: {
                HStack {
                    Label(store.refreshing ? "Checking" : "Check now", systemImage: "arrow.clockwise")
                    Spacer()
                    if store.refreshing { ProgressView().tint(.inkSecondary) }
                }
            }
            .disabled(store.refreshing)
            .onChange(of: store.refreshing) { _, refreshing in
                guard !refreshing else { return }
                AccessibilityNotification.Announcement(store.problem ?? (store.needsNewerApp ? "New data needs a newer app" : "Game data is up to date")).post()
            }
            if store.needsNewerApp {
                note("New game data is out, but this version of the app cannot read it.")
                Link(destination: URL(string: Feedback.appRepo + "/releases")!) { Label("Get the new version of the app", systemImage: "arrow.down.circle") }
            } else if let problem = store.problem {
                note(problem)
            }
        } header: {
            SettingsHeader("Game data")
        } footer: {
            SettingsNote("The app looks for corrections when you open it. Your progress is never touched.")
        }
    }

    private func note(_ text: String) -> some View {
        Label { Text(text).font(.subheadline) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.caution) }
    }
}

/// What the app is, who made the data, and what it does with yours.
struct AboutScreen: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(DataStore.self) private var store
    @Environment(\.dynamicTypeSize) private var textSize
    /// The same servers as `Net.hosts`.
    private let hosts = [("raw.githubusercontent.com", "Game data"), ("clan.steamstatic.com", "Activision's pictures from its posts on Steam")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTitle(title: "Mastery 100%", text: "What to play in the next match of Call of Duty: Modern Warfare 4, and everything that is left to finish.")
                part("Unofficial fan project") {
                    Text("Made by a fan. It is not affiliated with, endorsed or sponsored by Activision or Infinity Ward. Call of Duty and Modern Warfare are trademarks of Activision Publishing, Inc. Names and pictures belong to their owners.")
                }
                part("How the 100 percent are counted") {
                    Text("The game has no such number, so this one is the app's own: camos count for half of it, weapon levels and your own level for 15 percent each, calling cards for 10, reticles and operators for 5 each. Of the weapons the \(GameData.needed) that are furthest along count, so a new season never lowers the number. Events, battle pass, DMZ and everything paid are left out.")
                }
                part("Sources") {
                    Text("Tasks, levels and values are put together from Activision's own posts and from sites by players. Every page says at its end who says so and how sure it is. What the attachments do is mostly calculated, and the page says that as well.")
                    AboutLink(title: "Game data on GitHub", symbol: "doc.text", url: URL(string: Feedback.dataRepo)!)
                }
                part("Privacy") {
                    Text("The app collects nothing. No account, no ads, no tracking. Your progress stays on this iPhone, in its own backup if you make one, and in the files you export.")
                    Text("It loads from two servers. Like every web server, they see your IP address and which file is requested, and nothing about your progress.")
                    ForEach(hosts, id: \.0) { host, what in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(what).font(.body.weight(.semibold))
                            Text(verbatim: host).font(.subheadline).foregroundStyle(.inkSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    AboutLink(title: "Full privacy policy", symbol: "hand.raised", url: Feedback.privacy)
                }
                part("Version") {
                    Text(diagnostics).font(.subheadline).foregroundStyle(.inkSecondary).textSelection(.enabled)
                    ShareLink(item: diagnostics) { Label("Share these details", systemImage: "square.and.arrow.up").font(.body.weight(.semibold)).frame(minHeight: 44) }
                    Text("Add them when you report a problem. They contain nothing but the lines above.").font(.footnote).foregroundStyle(.inkTertiary)
                }
            }
            .font(.body)
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 40)
        }
        .pageBackground()
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func part(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        PageSection(title) { VStack(alignment: .leading, spacing: 12) { content() }.fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin) }
    }

    private var diagnostics: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "unknown", build = info?["CFBundleVersion"] as? String ?? "unknown"
        var lines = ["App: \(version) (\(build))", "Game data: \(data.manifest.updated), format \(data.manifest.schemaVersion)", "Device: \(UIDevice.current.model), iOS \(UIDevice.current.systemVersion)", "Text size: \(textSize)", "Profiles: \(progress.profiles.count), weapons entered: \(progress.active.weapons.count)"]
        if let problem = store.problem { lines.append("Data problem: \(problem)") }
        if let error = progress.saveError { lines.append("Save problem: \(error)") }
        if progress.rescuedFile != nil { lines.append("Old progress file could not be read") }
        return lines.joined(separator: "\n")
    }
}

private struct AboutLink: View {
    let title: String
    let symbol: String
    let url: URL

    var body: some View { Link(destination: url) { Label(title, systemImage: symbol).font(.body.weight(.semibold)).frame(minHeight: 44) } }
}
