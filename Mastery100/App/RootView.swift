import Accessibility
import SwiftUI

struct RootView: View {
    @Environment(DataStore.self) private var store

    var body: some View {
        ZStack {
            Color.page.ignoresSafeArea()
            if let data = store.data {
                MainTabs(data: data)
            } else if let problem = store.problem {
                VStack(spacing: 20) {
                    EmptyHint(title: "No game data", text: problem, symbol: "exclamationmark.triangle.fill").fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await store.refresh() } }
                        .buttonStyle(.primary)
                        .disabled(store.refreshing)
                        .frame(maxWidth: 240)
                }
                .padding(Space.margin)
            } else {
                ProgressView().tint(.inkSecondary).accessibilityLabel("Loading")
            }
        }
    }
}

private struct MainTabs: View {
    let data: GameData
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        tabs
            .overlay(alignment: .bottom) { UndoNotice().padding(.bottom, 92) }
            .sheet(item: $router.sheet) { sheet in
                switch sheet {
                case .match(let match): MatchSheet(data: data, match: match)
                case .enter(let id): if let weapon = data.weapon(id) { EnterSheet(data: data, weapon: weapon) }
                case .start(let id): StartSheet(data: data, weapon: id.flatMap(data.weapon))
                case .dailies: DailiesSheet(data: data)
                case .goal: GoalSheet(data: data)
                case .settings: SettingsSheet(data: data)
                }
            }
            .sensoryFeedback(.selection, trigger: router.tab)
            .modifier(DoneFeedback())
    }

    @ViewBuilder private var tabs: some View {
        let selection = Binding(get: { router.tab }, set: { router.select($0) })
        if #available(iOS 18.0, *) {
            TabView(selection: selection) {
                Tab(AppTab.now.name, systemImage: AppTab.now.symbol, value: AppTab.now) { page(.now) }
                Tab(AppTab.weapons.name, systemImage: AppTab.weapons.symbol, value: AppTab.weapons) { page(.weapons) }
                Tab(AppTab.maps.name, systemImage: AppTab.maps.symbol, value: AppTab.maps) { page(.maps) }
                Tab(AppTab.progress.name, systemImage: AppTab.progress.symbol, value: AppTab.progress) { page(.progress) }
                Tab(AppTab.search.name, systemImage: AppTab.search.symbol, value: AppTab.search, role: .search) { page(.search) }
            }
            .shrinkingTabBar()
        } else {
            TabView(selection: selection) {
                ForEach(AppTab.allCases, id: \.self) { tab in page(tab).tabItem { Label(tab.name, systemImage: tab.symbol) }.tag(tab) }
            }
        }
    }

    private func page(_ tab: AppTab) -> some View {
        NavigationStack(path: router.path(tab)) {
            Group {
                switch tab {
                case .now: NowScreen(data: data)
                case .weapons: WeaponsScreen(data: data)
                case .maps: MapsScreen(data: data)
                case .progress: ProgressScreen(data: data)
                case .search: SearchScreen(data: data)
                }
            }
            .navigationDestination(for: Route.self) { RouteScreen(route: $0, data: data) }
        }
    }
}

private extension AppTab {
    var name: String {
        switch self {
        case .now: return "Now"
        case .weapons: return "Weapons"
        case .maps: return "Maps"
        case .progress: return "Progress"
        case .search: return "Search"
        }
    }

    var symbol: String {
        switch self {
        case .now: return "play.fill"
        case .weapons: return "square.stack.3d.up.fill"
        case .maps: return "map.fill"
        case .progress: return "chart.pie.fill"
        case .search: return "magnifyingglass"
        }
    }
}

/// The screen behind a route; entries that a data update removed say so instead of crashing.
private struct RouteScreen: View {
    let route: Route
    let data: GameData

    var body: some View {
        switch route {
        case .weapon(let id): if let weapon = data.weapon(id) { WeaponScreen(data: data, weapon: weapon) } else { gone }
        case .kind(let id): if let kind = data.kind(id) { KindScreen(data: data, kind: kind) } else { gone }
        case .map(let id): if let map = data.maps.first(where: { $0.id == id }) { MapScreen(data: data, map: map) } else { gone }
        case .mode(let id): if let mode = data.mode(id) { ModeScreen(data: data, mode: mode) } else { gone }
        case .event(let id): if let event = data.events.first(where: { $0.id == id }) { EventScreen(data: data, event: event) } else { gone }
        case .cardSets: CardSetsScreen(data: data)
        case .cards(let id): if let set = data.cardSets.first(where: { $0.id == id }) { CardsScreen(data: data, set: set) } else { gone }
        case .attachment(let id): if let part = data.attachment(id) { AttachmentScreen(data: data, part: part) } else { gone }
        case .builder(let id): if let weapon = data.weapon(id) { BuilderScreen(data: data, weapon: weapon) } else { gone }
        case .camos: CamosScreen(data: data)
        case .operators: if let file = data.operators { OperatorsScreen(data: data, file: file) } else { gone }
        case .reticles: if let file = data.reticles { ReticlesScreen(data: data, file: file) } else { gone }
        case .levels: if let file = data.levels { LevelsScreen(data: data, file: file) } else { gone }
        }
    }

    private var gone: some View {
        EmptyHint(title: "Not in the data any more", text: "This entry was removed or renamed in an update.", symbol: "questionmark.folder.fill")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.page.ignoresSafeArea())
    }
}

/// A tap in the hand for every camo that is finished, wherever it happens.
private struct DoneFeedback: ViewModifier {
    @Environment(ProgressStore.self) private var progress

    private struct Done: Equatable {
        let player: UUID
        let count: Int
    }

    func body(content: Content) -> some View {
        let profile = progress.active
        content.sensoryFeedback(trigger: Done(player: profile.id, count: profile.done.count + profile.weapons.values.reduce(0) { $0 + $1.done.count })) { old, new -> SensoryFeedback? in
            old.player == new.player && new.count > old.count ? .success : nil
        }
    }
}

/// "Stormwave 31 of 50", with a way back for a few seconds. Tapping "Undo" again goes one step further back.
private struct UndoNotice: View {
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isSpeaking
    @Environment(\.accessibilitySwitchControlEnabled) private var isSwitching
    @State private var isShown = false

    var body: some View {
        ZStack {
            if isShown, let step = progress.history.last {
                HStack(spacing: 4) {
                    Text(step.message).font(.subheadline.weight(.medium)).foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
                    Button { progress.undo() } label: { Text("Undo").font(.subheadline.weight(.bold)).foregroundStyle(.accent).padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                }
                .padding(.leading, 18)
                .padding(.trailing, 6)
                .floatingGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, Space.margin)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                // The time runs while the notice can be seen, not behind a sheet.
                .task(id: "\(step.id) \(step.message) \(router.sheet == nil)") {
                    guard router.sheet == nil else { return }
                    AccessibilityNotification.Announcement(step.message).post()
                    try? await Task.sleep(for: .seconds(isSpeaking || isSwitching ? 30 : 8))
                    if !Task.isCancelled { isShown = false }
                }
            }
        }
        .animation(.snappy(duration: 0.3), value: isShown ? progress.history.last?.id : nil)
        .onChange(of: progress.history.last?.id) { isShown = !progress.history.isEmpty }
    }
}

private extension View {
    /// The bar shrinks while scrolling down (iOS 26).
    @ViewBuilder func shrinkingTabBar() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { tabBarMinimizeBehavior(.onScrollDown) } else { self }
        #else
        self
        #endif
    }
}
