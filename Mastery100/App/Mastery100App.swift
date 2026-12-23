import SwiftUI
import UIKit

@main
struct Mastery100App: App {
    @State private var store = DataStore()
    @State private var progress = Self.openProgress()
    @State private var router = Router()
    @AppStorage("keepAwake") private var keepAwake = false
    @Environment(\.scenePhase) private var phase

    init() {
        // SwiftUI has no words for the colours of a segmented control.
        let bar = UISegmentedControl.appearance()
        bar.selectedSegmentTintColor = UIColor(Color.ink)
        bar.setTitleTextAttributes([.foregroundColor: UIColor(Color.inkSecondary)], for: .normal)
        bar.setTitleTextAttributes([.foregroundColor: UIColor(Color.page)], for: .selected)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(progress)
                .environment(router)
                // The app is in English, so its numbers are as well, whatever the region of the iPhone.
                .environment(\.locale, Locale(identifier: "en_US"))
                .preferredColorScheme(.dark)
                .tint(.accent)
                .task {
                    router.restore()
                    await store.load()
                    // The first screen comes first. Once it has been up for a moment it is known to work.
                    try? await Task.sleep(for: .seconds(2))
                    router.didSettle()
                    await store.refreshIfStale()
                }
                .onChange(of: keepAwake, initial: true) { UIApplication.shared.isIdleTimerDisabled = keepAwake }
        }
        .onChange(of: phase) {
            switch phase {
            case .active:
                progress.reopen()
                if store.data != nil { Task { await store.refreshIfStale() } }
            case .background:
                progress.flush()
                // Whoever leaves this quickly has seen a screen that works; iOS may end the app before it comes back.
                router.didSettle()
            default: break
            }
        }
    }

    private static func openProgress() -> ProgressStore {
        #if DEBUG
        // The preview run in the simulator (tools/preview) starts with a prepared profile and without earlier choices.
        if ProcessInfo.processInfo.environment["PREVIEW_FRESH"] != nil, let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        if let path = ProcessInfo.processInfo.environment["PREVIEW_PROGRESS"] { return ProgressStore(fileURL: URL(fileURLWithPath: path)) }
        #endif
        return ProgressStore()
    }
}
