import SwiftUI

/// Profiles, backups and everything about the app itself.
struct SettingsSheet: View {
    let data: GameData
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router
    @Environment(ProgressStore.self) private var progress
    @AppStorage("keepAwake") private var keepAwake = false
    /// The name being typed.
    @State private var draft = ""
    @State private var renaming: Profile?
    @State private var deleting: Profile?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    SaveProblems()
                    ProfilesSection(data: data, draft: $draft, renaming: $renaming, deleting: $deleting)
                    Section {
                        if let step = progress.history.last { Button { progress.undo() } label: { Label("Undo: \(step.message)", systemImage: "arrow.uturn.backward") } }
                        Button { router.sheet = .start(weapon: nil) } label: { Label("Level, prestige and a weapon", systemImage: "person.crop.circle") }
                        Button { router.sheet = .goal } label: { Label("Your goal", systemImage: "scope") }
                        Toggle("Keep the screen on", isOn: $keepAwake).tint(.good)
                    } footer: {
                        SettingsNote("The phone stays awake next to your TV while the app is open.")
                    }
                    BackupSection()
                    GameDataSection(data: data)
                    Section {
                        Link(destination: Feedback.feature) { Label("Suggest a feature", systemImage: "lightbulb") }
                        Link(destination: Feedback.missingData) { Label("Report missing data", systemImage: "exclamationmark.bubble") }
                    } header: {
                        SettingsHeader("Feedback")
                    } footer: {
                        SettingsNote("Opens a form on GitHub. You need a free GitHub account to send it.")
                    }
                    Section { NavigationLink { AboutScreen(data: data) } label: { Label("About, sources and privacy", systemImage: "info.circle") } }
                    ResetSection()
                }
                .listRowBackground(Color.surface)
                .listRowSeparatorTint(.hairline)
            }
            .foregroundStyle(.ink)
            .pageBackground()
            // Not on a row: rows outside the screen do not exist and could not show a dialog.
            .background { ProfileDialogs(draft: $draft, renaming: $renaming, deleting: $deleting) }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct SettingsHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View { Text(title).headingFont(17).foregroundStyle(.ink).textCase(nil).accessibilityAddTraits(.isHeader) }
}

struct SettingsNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View { Text(text).font(.footnote).foregroundStyle(.inkTertiary) }
}

/// Something is wrong with the progress file: first thing on the page.
private struct SaveProblems: View {
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        if let error = progress.saveError { warning("Your progress is not being saved", text: "\(error) Free some space on the iPhone, then change something to save again.") }
        if progress.isClosed { warning("Your progress cannot be opened right now", text: "Nothing you enter is saved until it can be. Close the app completely and open it again.") }
        if let file = progress.rescuedFile {
            warning("Your old progress could not be read", text: "The app started with an empty profile. The old file is kept in this app's folder in the Files app as “\(file)”. If there is an automatic backup below, restore it.")
        }
    }

    private func warning(_ title: String, text: String) -> some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(.caution)
                    Text(text).font(.subheadline).foregroundStyle(.ink)
                }
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.caution)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct ProfilesSection: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @State private var isAdding = false
    @Binding var draft: String
    @Binding var renaming: Profile?
    @Binding var deleting: Profile?

    var body: some View {
        Section {
            ForEach(progress.profiles) { profile in
                ProfileRow(data: data, profile: profile, isActive: profile.id == progress.activeID, canDelete: progress.profiles.count > 1) {
                    progress.select(profile.id)
                } rename: {
                    draft = profile.name
                    renaming = profile
                } delete: {
                    deleting = profile
                }
            }
            Button {
                draft = ""
                isAdding = true
            } label: {
                Label("New profile", systemImage: "plus")
            }
            .sensoryFeedback(.selection, trigger: progress.activeID)
            .alert("New profile", isPresented: $isAdding) {
                TextField("Name", text: $draft)
                Button("Create") { progress.addProfile(named: draft) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("It starts empty. Good for a second account or somebody else in the house.")
            }
        } header: {
            SettingsHeader("Profiles")
        }
    }
}

private struct ProfileRow: View {
    let data: GameData
    let profile: Profile
    let isActive: Bool
    let canDelete: Bool
    let select: () -> Void
    let rename: () -> Void
    let delete: () -> Void

    var body: some View {
        let career = Career(data: data, profile: profile), share = career.overall.formatted(.percent.precision(.fractionLength(1)).locale(Locale(identifier: "en_US")))
        let level = profile.level.map { "Level \($0)\(career.prestige > 0 ? ", prestige \(career.prestige)" : "")" } ?? "Level not entered yet"
        HStack(spacing: 8) {
            Button(action: select) {
                HStack(spacing: 12) {
                    Image(systemName: isActive ? "checkmark.circle.fill" : "circle").font(.title3.weight(.semibold)).foregroundStyle(isActive ? Color.accent : .track)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                        Text("\(level), \(share)").font(.subheadline).foregroundStyle(.inkSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isActive ? .isSelected : [])
            Menu {
                Button(action: rename) { Label("Rename", systemImage: "pencil") }
                if canDelete { Button(role: .destructive, action: delete) { Label("Delete", systemImage: "trash") } }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(.inkSecondary).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Options for \(profile.name)")
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 6))
    }
}

/// One view can present one alert, so each hangs on a view of its own.
private struct ProfileDialogs: View {
    @Binding var draft: String
    @Binding var renaming: Profile?
    @Binding var deleting: Profile?
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        ZStack {
            Color.clear.alert("Rename profile", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { profile in
                TextField("Name", text: $draft)
                Button("Save") { progress.rename(profile.id, to: draft) }
                Button("Cancel", role: .cancel) {}
            }
            Color.clear.alert("Delete “\(deleting?.name ?? "")”?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { profile in
                Button("Delete", role: .destructive) { progress.delete(profile.id) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("A copy is kept under Automatic backups.")
            }
        }
    }
}

private struct ResetSection: View {
    @Environment(ProgressStore.self) private var progress
    @State private var isAsking = false

    var body: some View {
        let profile = progress.active
        Section {
            Button("Reset this profile", role: .destructive) { isAsking = true }
                .foregroundStyle(.bad)
                .alert("Reset “\(profile.name)”?", isPresented: $isAsking) {
                    Button("Reset", role: .destructive) { progress.reset() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("This clears its levels, camos and counters. A copy is kept under Automatic backups.")
                }
        } footer: {
            SettingsNote("Only “\(profile.name)” is cleared. Other profiles stay as they are.")
        }
    }
}
