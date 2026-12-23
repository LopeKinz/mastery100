import SwiftUI

/// The level of a weapon as a fader. On the left the Military camos, which come by themselves; on the right the tasks, each
/// where it opens. The knob is moved or tapped to set the level.
struct LevelFader: View {
    let data: GameData
    let weapon: Weapon
    let career: Career
    @Environment(ProgressStore.self) private var progress
    /// How far the finger has moved the knob. It goes back by itself, even if a call takes the finger away.
    @GestureState private var moved: CGFloat?
    /// A finger that only trembles means a tap.
    @State private var wasMoved = false
    @State private var isTyping = false
    @State private var draft = ""

    var body: some View {
        let own = career.state(weapon).level, level = moved.map { target(own, $0) } ?? own
        let rungs = career.ladder(weapon).filter { $0.level != nil }.sorted { $0.level ?? 0 > $1.level ?? 0 }
        FaderLayout(top: weapon.maxLevel) {
            Capsule().fill(.off).place(.tube)
            Capsule().fill(LinearGradient(colors: [Color(hex: 0x5A6FC4), .accent], startPoint: .bottom, endPoint: .top)).glow().opacity(level == nil ? 0 : 1).place(.light(level ?? 1))
            ForEach(rungs.filter { $0.challenge == nil }) { rung in Mark(rung: rung) { progress.setLevel(rung.level ?? 1, of: weapon) }.place(.mark(rung.level ?? 1)) }
            ForEach(rungs.filter { $0.challenge != nil }) { rung in
                Rectangle().fill(.track).place(.wire(rung.level ?? 1))
                CamoCard(data: data, weapon: weapon, rung: rung, career: career).place(.card(rung.level ?? 1))
            }
            knob(level, own: own).place(.knob(level ?? 1))
        }
        .animation(.snappy(duration: 0.35), value: own)
        .sensoryFeedback(.selection, trigger: moved == nil ? nil : level)
        .alert("Weapon level", isPresented: $isTyping) {
            TextField("1 to \(max(weapon.maxLevel, GameData.masterLevel))", text: $draft).keyboardType(.numberPad)
            Button("Save") { if let number = Int(draft.trimmingCharacters(in: .whitespaces)) { progress.setLevel(number, of: weapon) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Where the knob would stand after the finger has moved this far.
    private func target(_ own: Int?, _ way: CGFloat) -> Int { FaderLayout.level(at: FaderLayout.y(own ?? 1, top: weapon.maxLevel) + way, top: weapon.maxLevel) }

    /// After Weapon Prestige it goes on past the highest level.
    private var highest: Int { career.state(weapon).isPrestiged(weapon) ? GameData.masterLevel : weapon.maxLevel }

    private func knob(_ level: Int?, own: Int?) -> some View {
        HStack(spacing: 4) {
            Text(level.map(String.init) ?? "–").titleFont(28).foregroundStyle(.ink).monospacedDigit()
            // It can be moved up and down.
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(.inkSecondary)
        }
        .frame(width: 66, height: 40)
        .floatingGlass(in: Capsule())
        .contentShape(Rectangle().inset(by: -6))
        .highPriorityGesture(
            // In the space of the screen, because the knob itself moves along.
            DragGesture(minimumDistance: 0, coordinateSpace: .global)
                // Beyond the highest level there is nothing to move to.
                .updating($moved) { move, way, _ in if own ?? 0 <= weapon.maxLevel, way != nil || abs(move.translation.height) > 4 { way = move.translation.height } }
                .onChanged { move in wasMoved = move.translation != .zero && (wasMoved || abs(move.translation.height) > 4) }
                .onEnded { move in
                    let new = target(own, move.translation.height)
                    if !wasMoved || own ?? 0 > weapon.maxLevel { type() } else if new != own { progress.setLevel(new, of: weapon) }
                    wasMoved = false
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Weapon level")
        .accessibilityValue(level.map { "\($0) of \($0 > weapon.maxLevel ? highest : weapon.maxLevel)" } ?? "Not entered")
        .accessibilityAdjustableAction { progress.setLevel(min(max((own ?? 0) + ($0 == .increment ? 1 : -1), 1), highest), of: weapon) }
        .accessibilityAction { type() }
    }

    private func type() {
        draft = career.state(weapon).level.map(String.init) ?? ""
        isTyping = true
    }

    /// A Military camo beside its level.
    private struct Mark: View {
        let rung: Rung
        let set: () -> Void

        var body: some View {
            Menu {
                Section(rung.name) {
                    if rung.isDone { Text("Came at level \(rung.level ?? 1)") } else { Button(action: set) { Label("Set the weapon to level \(rung.level ?? 1)", systemImage: "arrow.up") } }
                }
            } label: {
                HStack(spacing: 8) {
                    PictureView(picture: rung.picture, width: 44).frame(width: 44, height: 24).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).opacity(rung.isDone ? 1 : 0.45)
                    Text("\(rung.level ?? 1)").titleFont(20).foregroundStyle(rung.isDone ? Color.ink : .inkSecondary)
                    Rectangle().fill(.track).frame(height: 2)
                }
                .frame(height: 28)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(rung.name), level \(rung.level ?? 1)")
                .accessibilityValue(rung.isDone ? "Done" : "Not yet")
            }
            .buttonStyle(.row)
        }
    }
}

/// Puts everything beside the level it belongs to. A card that has no room there moves down, and its wire with it.
private struct FaderLayout: Layout {
    enum Place { case tube, light(Int), mark(Int), wire(Int), card(Int), knob(Int) }
    struct Key: LayoutValueKey { static let defaultValue = Place.tube }

    /// The highest level of the weapon.
    let top: Int
    private static let marks: CGFloat = 112, tube: CGFloat = 18, wire: CGFloat = 16, length: CGFloat = 372, above: CGFloat = 18

    static func y(_ level: Int, top: Int) -> CGFloat {
        let share = CGFloat(min(level, top) - 1) / CGFloat(max(1, top - 1))
        return above + length * (1 - share)
    }

    static func level(at y: CGFloat, top: Int) -> Int {
        let share = 1 - (y - above) / length
        return min(max(1 + Int((share * CGFloat(top - 1)).rounded()), 1), top)
    }

    /// The cards from above, each where its level is or below the one before.
    private func cards(_ subviews: Subviews, in width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = [], end: CGFloat = 0
        let left = Self.marks + Self.tube + Self.wire, room = ProposedViewSize(width: max(0, width - left), height: nil)
        for view in subviews {
            guard case .card(let level) = view[Key.self] else { continue }
            let y = max(end, Self.y(level, top: top) - Self.above), height = view.sizeThatFits(room).height
            frames.append(CGRect(x: left, y: y, width: max(0, width - left), height: height))
            end = y + height + 8
        }
        return frames
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360, lowest = cards(subviews, in: width).map(\.maxY).max() ?? 0
        return CGSize(width: width, height: max(Self.above + Self.length + 14, lowest))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = cards(subviews, in: bounds.width), foot = Self.above + Self.length + 10
        var wires = frames[...], boxes = frames[...]
        func put(_ view: LayoutSubview, _ frame: CGRect) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
        for view in subviews {
            switch view[Key.self] {
            case .tube:
                put(view, CGRect(x: Self.marks, y: Self.above - 10, width: Self.tube, height: foot - Self.above + 10))
            case .light(let level):
                let y = Self.y(level, top: top) - 9
                put(view, CGRect(x: Self.marks, y: y, width: Self.tube, height: foot - y))
            case .mark(let level):
                put(view, CGRect(x: 0, y: Self.y(level, top: top) - 14, width: Self.marks, height: 28))
            case .wire(let level):
                let card = wires.popFirst() ?? .zero, y = min(max(Self.y(level, top: top), card.minY + 16), card.maxY - 16)
                put(view, CGRect(x: Self.marks + Self.tube, y: y - 1, width: Self.wire, height: 2))
            case .card:
                if let frame = boxes.popFirst() { put(view, frame) }
            case .knob(let level):
                view.place(at: CGPoint(x: bounds.minX + Self.marks + Self.tube / 2, y: bounds.minY + Self.y(level, top: top)), anchor: .center, proposal: .unspecified)
            }
        }
    }
}

private extension View {
    func place(_ place: FaderLayout.Place) -> some View { layoutValue(key: FaderLayout.Key.self, value: place) }
}

/// One camo with its task: how far it is, and what can be done with it.
struct CamoCard: View {
    let data: GameData
    let weapon: Weapon
    let rung: Rung
    let career: Career
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router

    private var count: Int? { if case .open(let count) = rung.state { return count } else { return nil } }

    /// In a few words, and for VoiceOver in full.
    private var state: (short: String, spoken: String) {
        switch rung.state {
        case .done: return ("Done", "Done")
        case .open(let count):
            guard let amount = rung.challenge?.amount, amount > 1 else { return ("Open", "Open") }
            return ("\(amount - count) to go", "\(count) of \(amount)")
        case .locked(.level(let level)): return ("Level \(level)", "Opens at level \(level)")
        case .locked(.steps(let done, let all)): return ("\(done) of \(all) camos", "Opens after \(all) camos, \(done) are done")
        case .locked(.gold(let have, let need)): return ("\(have) of \(need) gold", "Opens with \(need) gold weapons of its class, you have \(have)")
        case .locked(.platinum(let have, let need)): return ("\(have) of \(need) Platinum", "Opens with \(need) Platinum weapons, you have \(have)")
        case .locked(.unconfirmed): return ("Not confirmed", "Not confirmed yet")
        }
    }

    /// The last camos wait for others most of the time: then one line is enough, and what can be played now moves up.
    private var isWaiting: Bool { if case .locked = rung.state { return rung.level == nil && rung.challenge != nil } else { return false } }

    var body: some View {
        Menu { actions } label: {
            ViewThatFits(in: .horizontal) {
                if isWaiting { line }
                card
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 11)
            .padding(.vertical, isWaiting ? 6 : 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .card)
            .overlay { if count != nil { RoundedRectangle.card.strokeBorder(Color.accent, lineWidth: 1.5) } }
            .contentShape(.card)
            // On the label, not on the menu: that has to stay a button for VoiceOver.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([rung.name, rung.challenge?.text].compactMap { $0 }.joined(separator: ", "))
            .accessibilityValue(state.spoken)
        }
        .buttonStyle(.row)
    }

    private var line: some View {
        HStack(spacing: 8) {
            thumb
            Text(rung.name).nameFont().foregroundStyle(.ink)
            Spacer(minLength: 8)
            Text(rung.challenge?.whole ?? "").font(.footnote).foregroundStyle(.inkSecondary)
            Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.inkTertiary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .lineLimit(1)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 4) {
            heading
            if let task = rung.challenge { Text(task.whole).font(.footnote).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true) }
            if let count, let amount = rung.challenge?.amount, amount > 1 { Lamps(count, of: amount, height: 6).padding(.vertical, 4) }
        }
    }

    private var heading: some View {
        let name = Text(rung.name).nameFont().foregroundStyle(.ink)
        let place = Text(state.short).titleFont(20).foregroundStyle(rung.isDone ? Color.good : count == nil ? .inkSecondary : .accent)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                thumb
                name.fixedSize()
                Spacer(minLength: 0)
                place.fixedSize()
            }
            // On a small iPhone beside the fader, and with large letters, there is no room for both.
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) { thumb; name.lineLimit(2).minimumScaleFactor(0.75) }
                place
            }
        }
    }

    /// Of some camos nobody has published a picture.
    @ViewBuilder private var thumb: some View {
        if let picture = rung.picture {
            PictureView(picture: picture, width: 44).frame(width: 40, height: 26).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous)).opacity(rung.isDone || count != nil ? 1 : 0.45)
        }
    }

    @ViewBuilder private var actions: some View {
        if isWaiting { Text(state.spoken) }
        if let task = rung.challenge {
            if let kind = task.kind, data.kind(kind) != nil { Button { router.open(.kind(kind)) } label: { Label("What counts", systemImage: "questionmark.circle") } }
            if career.isImplied(rung.id, on: weapon) { Text("Done, because a later camo is done") } else {
                Button { progress.setDone(!rung.isDone, rung.id, task: task, on: weapon, name: rung.name) } label: { Label(rung.isDone ? "Open again" : "Done", systemImage: rung.isDone ? "arrow.uturn.backward" : "checkmark") }
            }
        } else if let level = rung.level {
            if rung.isDone { Text("Came at level \(level)") } else { Button { progress.setLevel(level, of: weapon) } label: { Label("Set the weapon to level \(level)", systemImage: "arrow.up") } }
        }
    }
}
