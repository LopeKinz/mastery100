import SwiftUI

extension Standing {
    var words: String {
        switch self {
        case .official: return "Official"
        case .inGame: return "Read in the game"
        case .twoSources: return "Two sources agree"
        case .oneSource: return "Only one source"
        case .conflict: return "Sources disagree"
        case .estimated: return "Calculated"
        case .unknown: return "Not known"
        }
    }

    var symbol: String {
        switch self {
        case .official, .inGame: return "checkmark.seal.fill"
        case .twoSources: return "checkmark"
        case .oneSource: return "person.fill"
        case .conflict: return "exclamationmark.triangle.fill"
        case .estimated: return "function"
        case .unknown: return "questionmark"
        }
    }

    var tint: Color { self == .conflict ? .caution : .inkSecondary }
}

extension Fact {
    /// Values that are more or less certain than the rest of the entry, in the words of its page.
    var exceptions: [NamedEvidence] { (values ?? [:]).keys.sorted().map { NamedEvidence(name: NamedEvidence.names[$0] ?? $0, evidence: evidence($0)) } }
}

struct NamedEvidence: Identifiable {
    let name: String
    let evidence: Evidence
    var id: String { name }
    var withoutNote: NamedEvidence { NamedEvidence(name: name, evidence: Evidence(standing: evidence.standing, note: nil, sources: evidence.sources, checked: evidence.checked)) }

    fileprivate static let names = [
        "unlockLevel": "Player level", "maxLevel": "Highest level", "military": "Levels of the Military camos", "stats": "Bars", "damage": "Damage by distance", "slots": "Slots", "platinum": "Platinum", "harmonic": "Harmonic Break",
        "end": "End", "text": "Description", "hardpoint": "Order of the hills", "bombs": "Bomb sites", "flags": "Flags", "starts": "Where you start", "usable": "Things to use", "minutes": "Time limit", "score": "Score limit",
        "unlocks": "What a level unlocks", "name": "Name", "count": "Number of cards", "dailies": "Daily challenges", "perStep": "Kills per reticle", "counts": "What counts", "not": "What does not", "modes": "Where it is easy"
    ]
}

/// "2026-12-22" as "22 December 2026".
func dayName(_ day: String) -> String {
    guard let date = try? Date(day + "T12:00:00Z", strategy: .iso8601) else { return day }
    return date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: "en_GB"), timeZone: .gmt))
}

/// End of every page with facts: who says so, how sure it is and when somebody last looked.
struct SourceSection: View {
    let evidence: Evidence
    var exceptions: [NamedEvidence] = []
    /// It came out after somebody last looked and changed something here.
    var patch: Patch?
    @State private var isOpen = false

    init(_ fact: some Fact, exceptions: [NamedEvidence] = [], patch: Patch? = nil) {
        evidence = fact.evidence()
        self.exceptions = fact.exceptions + exceptions
        self.patch = patch
    }

    init(evidence: Evidence, exceptions: [NamedEvidence] = [], patch: Patch? = nil) {
        self.evidence = evidence
        self.exceptions = exceptions
        self.patch = patch
    }

    var body: some View {
        PageSection("Where this comes from") {
            VStack(alignment: .leading, spacing: 18) {
                if let patch {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Checked before the patch of \(dayName(patch.date))", systemImage: "clock.badge.exclamationmark").font(.subheadline.weight(.semibold)).foregroundStyle(.caution)
                        if let url = webURL(patch.url) { Link(destination: url) { Text("Open the patch notes").font(.subheadline).frame(minHeight: 44).contentShape(Rectangle()) } }
                    }
                }
                EvidenceBlock(title: nil, evidence: evidence)
                // Where sources disagree nobody should have to look for it.
                let clear = exceptions.filter { $0.evidence.standing != .conflict }
                ForEach(exceptions.filter { $0.evidence.standing == .conflict }) { EvidenceBlock(title: $0.name, evidence: $0.evidence) }
                if isOpen { ForEach(clear) { EvidenceBlock(title: $0.name, evidence: $0.evidence) } }
                if !clear.isEmpty {
                    Button { withAnimation(.snappy(duration: 0.25)) { isOpen.toggle() } } label: {
                        Label(isOpen ? "Show less" : "Other sources for: \(clear.map(\.name).joined(separator: ", "))", systemImage: isOpen ? "chevron.up" : "chevron.down").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.row)
                    .foregroundStyle(.ink)
                }
            }
            .padding(.horizontal, Space.margin)
        }
    }
}

private struct EvidenceBlock: View {
    let title: String?
    let evidence: Evidence

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let title { Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.ink) }
            Label("\(evidence.standing.words), checked \(dayName(evidence.checked))", systemImage: evidence.standing.symbol).font(.subheadline).foregroundStyle(evidence.standing.tint)
            if let note = evidence.note { Text(note).font(.subheadline).foregroundStyle(.inkSecondary) }
            ForEach(evidence.sources, id: \.self) { source in
                if let url = webURL(source.url) {
                    Link(destination: url) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(url.host()?.replacingOccurrences(of: "www.", with: "") ?? source.url).underline()
                            Text(dayName(source.date)).foregroundStyle(.inkTertiary)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.ink)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Source: \(url.host() ?? source.url), \(dayName(source.date))")
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The only sign that lists show: sources disagree about this.
struct ConflictSign: View {
    var body: some View { Image(systemName: Standing.conflict.symbol).font(.footnote).foregroundStyle(.caution).accessibilityLabel("Sources disagree") }
}
