import SwiftUI

/// The five bars of the Gunsmith. With a change, what it adds is green and what it takes away is red; the numbers say it as well.
struct BarsView: View {
    let bars: [Int?]
    var change: [Int]?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .subheadline) private var column: CGFloat = 92

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(zip(Stats.names, bars).enumerated()), id: \.offset) { index, bar in
                let (name, value) = bar, delta = change?[index] ?? 0
                Group {
                    if typeSize.isAccessibilitySize {
                        // Beside large words no room is left for the bar.
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                label(name)
                                Spacer(minLength: 0)
                                numbers(value, delta)
                            }
                            track(value, delta)
                        }
                    } else {
                        HStack(spacing: 12) {
                            label(name).frame(width: column, alignment: .leading)
                            track(value, delta)
                            numbers(value, delta)
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name)
                .accessibilityValue("\(value.map(String.init) ?? "Not known")\(delta == 0 ? "" : ", \(delta > 0 ? "plus" : "minus") \(abs(delta))")")
            }
        }
        .padding(.horizontal, Space.margin)
    }

    private func label(_ name: String) -> some View { Text(name).font(.subheadline.weight(.semibold)).foregroundStyle(.ink) }

    private func track(_ value: Int?, _ delta: Int) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width / 100, base = CGFloat((value ?? 0) - max(0, delta))
            ZStack(alignment: .leading) {
                Rectangle().fill(.track.opacity(0.5))
                Rectangle().fill(.ink).frame(width: max(0, base) * width)
                if delta != 0 { Rectangle().fill(delta > 0 ? Color.good : .bad).frame(width: CGFloat(abs(delta)) * width).offset(x: max(0, base) * width) }
            }
        }
        .frame(height: 8)
        .clipped()
    }

    @ViewBuilder private func numbers(_ value: Int?, _ delta: Int) -> some View {
        Text(value.map(String.init) ?? "–").font(.subheadline.weight(.bold)).foregroundStyle(.ink).monospacedDigit().fixedSize().frame(minWidth: 28, alignment: .trailing)
        if change != nil { Text(delta == 0 ? "" : signed(delta)).font(.subheadline.weight(.bold)).foregroundStyle(delta > 0 ? Color.good : .bad).monospacedDigit().fixedSize().frame(minWidth: 34, alignment: .trailing) }
    }
}

/// Everything about the weapon itself, and what the last tunings did to it.
struct StatsPart: View {
    let data: GameData
    let weapon: Weapon

    var body: some View {
        if let stats = weapon.stats { BarsView(bars: stats.list).padding(.top, 24) } else { Text("Its five bars have not been confirmed yet.").foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, 24) }
        VStack(spacing: 0) {
            if let rate = weapon.fireRate { ValueRow(name: "Fire rate", value: "\(rate) a minute") }
            if let rounds = weapon.rounds { ValueRow(name: "Magazine", value: "\(rounds)\(weapon.reserve.map { ", \($0) in reserve" } ?? "")") }
            ValueRow(name: "Highest level", value: "\(weapon.maxLevel)")
            ForEach(weapon.details ?? [], id: \.self) { ValueRow(name: $0.name, value: $0.value) }
        }
        .padding(.top, 20)
        if let damage = weapon.damage { DamageSection(title: "Damage by distance", damage: damage) }
        ForEach(weapon.apex) { apex in ApexSection(apex: apex) }
        let tunings = data.tunings(of: weapon)
        if !tunings.isEmpty {
            PageSection("Tunings") {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(tunings, id: \.patch.date) { patch, changes in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(dayName(patch.date)).font(.body.weight(.semibold)).foregroundStyle(.ink)
                            ForEach(Array(changes.enumerated()), id: \.offset) { _, change in ChangeLine(change: change, apex: weapon.apex.first { $0.id == change.apex }?.name) }
                        }
                    }
                    // Several days share one page.
                    ForEach(tunings.map(\.patch.url).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }, id: \.self) { address in
                        if let url = webURL(address) { Link(destination: url) { Text("Activision's patch notes").font(.subheadline.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle()) } }
                    }
                }
                .padding(.horizontal, Space.margin)
            }
        }
        SourceSection(weapon, patch: data.patch(after: weapon.checked, for: weapon))
    }
}

private struct ChangeLine: View {
    let change: Patch.Change
    let apex: String?

    var body: some View {
        let what = [apex ?? change.part, change.name].compactMap { $0 }.joined(separator: ": ")
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: change.better == nil ? "minus" : change.better! ? "arrow.up" : "arrow.down").font(.caption.weight(.bold)).foregroundStyle(change.better == nil ? Color.inkTertiary : change.better! ? .good : .bad).frame(width: 14)
            Text(what).foregroundStyle(.inkSecondary)
            Spacer(minLength: 8)
            Text(change.before.map { "\($0) to \(change.after)" } ?? change.after.replacingOccurrences(of: "-", with: "\u{2212}")).foregroundStyle(.ink).monospacedDigit().multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(what), \(change.before.map { "from \($0) to \(change.after)" } ?? change.after)\(change.better.map { $0 ? ", better" : ", worse" } ?? "")")
    }
}

/// "23 up to 32 m": how the damage falls, and what a hit counts where.
struct DamageSection: View {
    let title: String
    let damage: Damage

    private static let places = ["head": "Head", "neck": "Neck", "chest": "Chest", "stomach": "Stomach", "arms": "Arms", "legs": "Legs"], order = ["head", "neck", "chest", "stomach", "arms", "legs"]
    private func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US"))) }

    var body: some View {
        PageSection(title) {
            VStack(spacing: 0) {
                ForEach(Array(damage.steps.enumerated()), id: \.offset) { index, step in
                    ValueRow(name: step.until.map { "Up to \(number($0)) m" } ?? (index == 0 ? "At any distance" : "Farther away"), value: "\(step.amount)")
                }
                ForEach(Self.order.filter { damage.times?[$0] != nil && damage.times?[$0] != 1 }, id: \.self) { place in ValueRow(name: "\(Self.places[place] ?? place) counts", value: "\(number(damage.times?[place] ?? 1)) times") }
            }
        }
    }
}

private struct ApexSection: View {
    let apex: Apex

    var body: some View {
        PageSection("Apex: \(apex.name)") {
            VStack(alignment: .leading, spacing: 8) {
                WeaponPicture(picture: apex.picture)
                Text(apex.text).foregroundStyle(.ink)
                Text(apex.how ?? "Opens at the highest weapon level.").foregroundStyle(.inkSecondary)
                if let change = changeText(apex.change) { Text(change).fontWeight(.semibold).foregroundStyle(.ink) }
                if !apex.blocks.isEmpty { Text("Takes no \(apex.blocks.map { SearchIndex.slotName($0).lowercased() }.formatted(.list(type: .or).locale(Locale(identifier: "en_US")))).").foregroundStyle(.inkSecondary) }
                if let note = apex.note { Text(note).foregroundStyle(.inkSecondary) }
            }
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.margin)
        }
        if let damage = apex.damage { DamageSection(title: "\(apex.name): damage", damage: damage) }
    }
}
