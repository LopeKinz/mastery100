import SwiftUI

/// Heading of a section on a scrolling page.
struct SectionHeader: View {
    let title: String
    var detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).headingFont().foregroundStyle(.ink)
            Spacer(minLength: 12)
            if let detail { Text(detail).font(.subheadline).foregroundStyle(.inkTertiary).monospacedDigit() }
        }
        .padding(.horizontal, Space.margin)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Heading plus content with the standard distance above it.
struct PageSection<Content: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder let content: Content

    init(_ title: String, detail: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title, detail: detail)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Space.section)
    }
}

/// First page of a tab: back to the top when the tab is tapped again. The content sits in a lazy stack, so long lists can go straight into it.
struct RootPage<Content: View>: View {
    let tab: AppTab
    @ViewBuilder let content: Content
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id("top")
                    content
                }
                .padding(.bottom, 40)
            }
            .pageBackground()
            .calmMotion()
            // Without a navigation bar the text would scroll through the clock.
            .overlay(alignment: .top) {
                if tab != .search {
                    Color.clear.frame(height: 0).background(Color.page, ignoresSafeAreaEdges: .top).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onChange(of: router.scrollToTop[tab]) { withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo("top", anchor: .top) } }
        }
    }
}

/// Pushed screen: its name moves into the bar once the header has scrolled away.
struct DetailPage<Header: View, Content: View>: View {
    let title: String
    /// Id for "Report a mistake"; nil where there is nothing to report.
    var report: String?
    /// The header starts with a picture that runs up behind the bar.
    var hasHero = false
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content
    @State private var headerIsGone = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                header
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < 100 } action: { headerIsGone = $0 }
                content
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: hasHero ? .top : [])
        .pageBackground()
        .calmMotion()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(title).font(.headline).foregroundStyle(.ink).lineLimit(1)
                    .opacity(headerIsGone ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: headerIsGone)
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let report {
                    Menu {
                        Link(destination: Feedback.wrongData(title, id: report)) { Label("Report a mistake", systemImage: "exclamationmark.bubble") }
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                }
            }
        }
        .modifier(ClearBar(isClear: hasHero && !headerIsGone))
    }
}

/// The plain header of a page without a picture.
struct PageTitle: View {
    let title: String
    var text: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).titleFont(42).foregroundStyle(.ink).lineLimit(2).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
            if let text { Text(text).font(.body).foregroundStyle(.inkSecondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.margin)
        .padding(.top, 12)
    }
}

/// With Reduce Motion every animated change on a page becomes a short fade: rows close up at once instead of sliding.
private struct CalmMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.transaction { if reduceMotion, $0.animation != nil { $0.animation = .easeInOut(duration: 0.15) } }
    }
}

private extension View {
    func calmMotion() -> some View { modifier(CalmMotion()) }
}

/// iOS 26 bars are clear by themselves; before that the background is switched off over a picture.
private struct ClearBar: ViewModifier {
    let isClear: Bool

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
        } else {
            content
                .toolbarBackground(Color.page, for: .navigationBar)
                .toolbarBackground(isClear ? .hidden : .visible, for: .navigationBar)
        }
    }
}

/// Frame of every sheet: a title, a way out, and content that scrolls.
struct SheetPage<Content: View>: View {
    let title: String
    var close = "Done"
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 40)
            }
            .pageBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(close) { dismiss() } } }
        }
    }
}

/// Pages on GitHub where players report mistakes and suggest features.
enum Feedback {
    static let appRepo = "https://github.com/LopeKinz/mastery100"
    static let dataRepo = "https://github.com/LopeKinz/mastery100-data"
    static let feature = URL(string: appRepo + "/issues/new?template=feature_request.yml")!
    static let missingData = URL(string: dataRepo + "/issues/new?template=missing_data.yml")!
    static let privacy = URL(string: appRepo + "/blob/main/PRIVACY.md")!

    /// Form for a mistake in one entry, already filled in with what it is about.
    static func wrongData(_ name: String, id: String) -> URL {
        var parts = URLComponents(string: dataRepo + "/issues/new")!
        parts.queryItems = [URLQueryItem(name: "template", value: "wrong_data.yml"), URLQueryItem(name: "title", value: "Wrong: \(name)"), URLQueryItem(name: "entry", value: "\(name) (\(id))")]
        return parts.url ?? URL(string: dataRepo)!
    }
}
