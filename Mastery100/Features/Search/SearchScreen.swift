import SwiftUI

/// One search over weapons, camos, attachments, kinds of tasks, maps, events, cards and operators.
struct SearchScreen: View {
    let data: GameData
    @Environment(Router.self) private var router
    @AppStorage("recentSearches") private var recentText = ""
    /// Kept, so that the same results are there after a restart.
    @AppStorage("searchText") private var query = ""
    @State private var index: SearchIndex?
    @State private var results: Results?
    @State private var expanded: Set<SearchKind> = []

    private struct Results {
        let query: String
        let groups: [SearchIndex.Group]
    }

    /// A new search is due when the words change or the index is (re)built.
    private struct Request: Equatable {
        let query: String
        let source: ObjectIdentifier?
    }

    private static let cap = 5

    private var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var recent: [String] { recentText.split(separator: "\n").map(String.init) }

    private var placement: SearchFieldPlacement {
        // iOS 26 puts the field into the tab bar, in thumb reach.
        if #available(iOS 26.0, *) { return .automatic }
        return .navigationBarDrawer(displayMode: .always)
    }

    var body: some View {
        ScrollViewReader { proxy in
            RootPage(tab: .search) {
                if words.isEmpty {
                    SearchStart(data: data, recent: recent) { query = $0 } clear: { recentText = "" }
                } else if let results {
                    if results.groups.isEmpty { NothingFound(query: results.query) } else { list(results.groups) }
                } else {
                    ProgressView().tint(.inkSecondary).frame(maxWidth: .infinity).padding(.top, 80).accessibilityLabel("Searching")
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .onChange(of: results?.query) { proxy.scrollTo("top", anchor: .top) }
        }
        .navigationTitle("Search")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.page, for: .navigationBar)
        .searchable(text: $query, placement: placement, prompt: "Weapons, camos, maps")
        .autocorrectionDisabled()
        .onSubmit(of: .search) { remember() }
        .onChange(of: router.paths[.search]?.isEmpty) { _, isEmpty in if isEmpty == false { remember() } }
        .task(id: ObjectIdentifier(data)) {
            guard index?.source != ObjectIdentifier(data) else { return }
            index = await Task.detached(priority: .userInitiated) { [data] in SearchIndex(data: data) }.value
        }
        .task(id: Request(query: words, source: index?.source)) { await search() }
    }

    private func search() async {
        let query = words
        guard !query.isEmpty else { results = nil; expanded = []; return }
        guard let index else { return }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let groups = await Task.detached(priority: .userInitiated) { index.search(query) }.value
        guard !Task.isCancelled else { return }
        if results?.query != query { expanded = [] }
        results = Results(query: query, groups: groups)
    }

    /// Keeps the last six searches that led somewhere.
    private func remember() {
        guard !words.isEmpty, results?.query != words || results?.groups.isEmpty == false else { return }
        recentText = ([words] + recent.filter { $0.caseInsensitiveCompare(words) != .orderedSame }).prefix(6).joined(separator: "\n")
    }

    /// A camo and an Apex are on the page of their weapon, each on a part of its own.
    private func open(_ hit: SearchHit) {
        switch (hit.route, hit.kind) {
        case (.weapon(let id), .camos): router.open(weapon: id, part: .camos)
        case (.weapon(let id), .attachments): router.open(weapon: id, part: .attachments, slot: "apex")
        default: router.open(hit.route)
        }
    }

    private func list(_ groups: [SearchIndex.Group]) -> some View {
        ForEach(groups) { group in
            let isOpen = expanded.contains(group.kind)
            SectionHeader(group.kind.name, detail: "\(group.hits.count)").padding(.top, 26).padding(.bottom, 4)
            ForEach(isOpen ? group.hits : Array(group.hits.prefix(Self.cap))) { hit in LinkRow(title: hit.title, detail: hit.detail) { open(hit) } }
            if !isOpen, group.hits.count > Self.cap {
                Button { expanded.insert(group.kind) } label: {
                    Text("Show all \(group.hits.count)").font(.body.weight(.semibold)).foregroundStyle(.accent).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                }
                .buttonStyle(.row)
                .padding(.horizontal, Space.margin)
                .accessibilityHint(group.kind.name)
            }
        }
    }
}

/// Before anything is typed: earlier searches, then every kind of task, because that is what people look up between two matches.
private struct SearchStart: View {
    let data: GameData
    let recent: [String]
    let search: (String) -> Void
    let clear: () -> Void
    @Environment(Router.self) private var router

    var body: some View {
        if !recent.isEmpty {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader("Recent")
                Button(action: clear) { Text("Clear").font(.subheadline.weight(.semibold)).foregroundStyle(.inkSecondary).frame(minWidth: 44, minHeight: 44) }
                    .buttonStyle(.row)
                    .padding(.trailing, Space.margin)
                    .accessibilityLabel("Clear recent searches")
            }
            .padding(.top, 14)
            ForEach(recent, id: \.self) { text in
                Button { search(text) } label: { Label(text, systemImage: "clock.arrow.circlepath").foregroundStyle(.ink).frame(maxWidth: .infinity, minHeight: 48, alignment: .leading) }
                    .buttonStyle(.row)
                    .padding(.horizontal, Space.margin)
                    .overlay(alignment: .bottom) { Hairline().padding(.leading, Space.margin) }
            }
        }
        PageSection("What counts as what", detail: "\(data.kinds.count)") {
            VStack(spacing: 0) { ForEach(data.kinds) { kind in LinkRow(title: kind.name, detail: kind.counts.first) { router.open(.kind(kind.id)) } } }
        }
    }
}

private struct NothingFound: View {
    let query: String

    var body: some View {
        VStack(spacing: 8) {
            EmptyHint(title: "Nothing found for “\(query)”", text: "Check the spelling or use fewer words. If the game has it and the app does not, report it.", symbol: "magnifyingglass").fixedSize(horizontal: false, vertical: true)
            Link(destination: Feedback.missingData) { Label("Report missing data", systemImage: "exclamationmark.bubble") }.buttonStyle(.secondary).frame(maxWidth: 280)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Space.margin)
        .padding(.top, 40)
    }
}
