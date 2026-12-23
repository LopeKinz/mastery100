import SwiftUI

/// Puts a weapon together, in five ways. All of them end in the same wish and the same arithmetic, so every number comes from the data.
struct BuilderScreen: View {
    enum Way: String, CaseIterable {
        case words, goals, camo, improve, compare

        var name: String {
            switch self {
            case .words: return "In your words"
            case .goals: return "By what matters"
            case .camo: return "For a camo"
            case .improve: return "Improve mine"
            case .compare: return "Three to compare"
            }
        }
    }

    let data: GameData
    let weapon: Weapon
    // Everything that was chosen is kept: the player reads the finished list next to the game, and iOS may end the app meanwhile.
    // It holds for the next weapon as well.
    @AppStorage("builderWay") private var way = Way.words
    @AppStorage("builderSentence") private var sentence = ""
    /// What the player tapped because it was meant differently, one label a line.
    @AppStorage("builderTapped") private var tappedText = ""
    /// What Apple's model has added. It is not asked again after a restart, so the same weapon is there at once.
    @AppStorage("builderAdded") private var addedText = ""
    @AppStorage("builderWish") private var wishText = ""
    /// The camo whose task the build is for.
    @AppStorage("builderCamo") private var camo = ""
    @AppStorage("builderUnlocked") private var onlyUnlocked = true
    @AppStorage("builderApex") private var withApex = true
    @Environment(ProgressStore.self) private var progress
    @Environment(Router.self) private var router
    @State private var reading: WishReader.Reading?
    @State private var answer: Answer?
    /// "Also use locked ones" is meant for this one answer, not for every weapon from now on.
    @State private var isExploring = false

    private var tapped: Set<String> { Set(tappedText.split(separator: "\n").map(String.init)) }

    private var wish: Binding<BuildWish> {
        Binding(get: { (try? JSONDecoder().decode(BuildWish.self, from: Data(wishText.utf8))) ?? BuildWish() },
                set: { wishText = (try? JSONEncoder().encode($0)).map { String(decoding: $0, as: UTF8.self) } ?? "" })
    }

    /// Everything the answer depends on.
    private struct Request: Equatable {
        let wish: BuildWish?
        let way: Way
        let mine: [String]
        let level: Int?
    }

    private enum Answer {
        case builds([(name: String, build: Build)])
        case swaps(now: Build, [BuildMaker.Swap])
        case none
    }

    var body: some View {
        let career = Career(data: data, profile: progress.active), maker = BuildMaker(weapon: weapon, career: career), request = request(career)
        DetailPage(title: "Put together: \(weapon.name)", report: weapon.id) {
            PageTitle(title: weapon.name, text: "Up to five attachments and one Apex.")
        } content: {
            ScrollView(.horizontal) {
                HStack(spacing: 8) { ForEach(Way.allCases, id: \.self) { one in Chip(text: one.name, isOn: one == way) { way = one } } }.padding(.horizontal, Space.margin)
            }
            .scrollIndicators(.hidden)
            .padding(.top, 20)
            Group {
                switch way {
                case .words: WordsField(data: data, weapon: weapon, sentence: $sentence, tappedText: $tappedText, addedText: $addedText, reading: $reading)
                case .goals, .improve: GoalFields(wish: wish)
                case .camo: CamoChoice(career: career, weapon: weapon, chosen: $camo)
                case .compare: TraitFields(wish: wish)
                }
            }
            .padding(.top, 20)
            VStack(spacing: 0) {
                Toggle("Only what I have unlocked", isOn: Binding(get: { onlyUnlocked && !isExploring }, set: { (onlyUnlocked, isExploring) = ($0, false) })).frame(minHeight: 48)
                if !weapon.apex.isEmpty { Toggle("May use an Apex", isOn: $withApex).frame(minHeight: 48) }
            }
            .tint(.good)
            .padding(.horizontal, Space.margin)
            .padding(.top, 12)
            if let maker { result(maker, career, request) }
        }
        .task(id: request) { await work(maker, request) }
        // Loading it takes a moment, so it is there before the first sentence is.
        .task { await Task.detached { _ = WishNet.shared }.value }
    }

    private func request(_ career: Career) -> Request {
        var asked: BuildWish?
        let wish = wish.wrappedValue
        switch way {
        case .words: asked = reading.flatMap { one in one.items.contains { one.isOn($0, tapped: tapped) } ? one.wish(tapped: tapped) : nil }
        case .goals: asked = wish == BuildWish() ? nil : wish
        case .compare: asked = wish
        case .improve: asked = career.state(weapon).build == nil ? nil : wish
        case .camo: asked = career.challenge(camo, on: weapon).map { WishReader.wish(for: $0.kind) }
        }
        asked?.onlyUnlocked = onlyUnlocked && !isExploring
        if !withApex { asked?.apex = false }
        return Request(wish: asked, way: way, mine: career.state(weapon).build ?? [], level: career.state(weapon).level)
    }

    /// At most some hundredths of a second, but not while somebody types or scrolls.
    private func work(_ maker: BuildMaker?, _ request: Request) async {
        guard let maker, let wish = request.wish else { answer = nil; return }
        let found = await Task.detached(priority: .userInitiated) { () -> Answer in
            // At the start nothing is unlocked: a weapon with nothing on it is no answer.
            func answer(_ builds: [(name: String, build: Build)]) -> Answer {
                let real = builds.filter { !$0.build.attachments.isEmpty || $0.build.apex != nil }
                return real.isEmpty ? .none : .builds(real)
            }
            switch request.way {
            case .words, .goals, .camo: return answer(maker.best(wish).map { [("", $0)] } ?? [])
            case .compare: return answer(maker.three(wish).map { ($0.style.name, $0.build) })
            case .improve: return maker.own(request.mine, for: wish).map { now in .swaps(now: now, maker.improvements(of: now.attachments, apex: now.apex, for: wish)) } ?? .none
            }
        }.value
        if !Task.isCancelled { withAnimation(.snappy(duration: 0.25)) { answer = found } }
    }

    @ViewBuilder private func result(_ maker: BuildMaker, _ career: Career, _ request: Request) -> some View {
        switch answer {
        case .builds(let builds)?:
            ForEach(builds, id: \.name) { name, build in
                PageSection(name.isEmpty ? "Your \(weapon.name)" : name) { BuildCard(data: data, weapon: weapon, maker: maker, career: career, build: build) }
            }
            if way == .compare, builds.count < BuildMaker.Style.allCases.count {
                Text("With what is allowed here, the other aims end in the same weapon or in nothing.").font(.subheadline).foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, 20)
            }
            BasisSection(data: data, weapon: weapon, maker: maker)
        case .swaps(let now, let swaps)?:
            let asked = request.wish ?? BuildWish(), missing = maker.lacks(now, asked).filter { trait in !swaps.contains { !maker.lacks($0.result, asked).contains(trait) } }
            PageSection(swaps.isEmpty ? "Nothing better found" : "The best single changes") {
                VStack(alignment: .leading, spacing: 20) {
                    if !missing.isEmpty { VStack(alignment: .leading, spacing: 8) { ForEach(missing.sorted(), id: \.self) { MissingPart(trait: $0, data: data, weapon: weapon, maker: maker, career: career, wish: asked) } }.padding(.horizontal, Space.margin) }
                    if swaps.isEmpty { Text("Nothing else \(asked.onlyUnlocked ? "you have unlocked" : "that fits") makes this build better by a single change.").foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin) }
                    ForEach(swaps, id: \.result.id) { SwapCard(data: data, weapon: weapon, career: career, now: now, swap: $0) }
                    let unknown = ([now] + swaps.map(\.result)).flatMap(\.unknown).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
                    if !unknown.isEmpty { UnknownNote(data: data, parts: unknown).padding(.horizontal, Space.margin) }
                }
            }
            BasisSection(data: data, weapon: weapon, maker: maker)
        case Answer.none?: NoAnswer(data: data, weapon: weapon, maker: maker, career: career, wish: request.wish ?? BuildWish()) { isExploring = true }
        case nil:
            if way == .improve, career.state(weapon).build == nil {
                Text("First say what is on it: tap your attachments on the page of the weapon.").foregroundStyle(.inkSecondary).padding(.horizontal, Space.margin).padding(.top, 24)
            }
        }
    }
}

/// A sentence, and what was understood of it. On iPhones with Apple Intelligence Apple's own model may add to it; the numbers never come from it.
private struct WordsField: View {
    let data: GameData
    let weapon: Weapon
    @Binding var sentence: String
    @Binding var tappedText: String
    @Binding var addedText: String
    @Binding var reading: WishReader.Reading?
    /// Apple's model, while it reads.
    @State private var asking: Task<Void, Never>?
    @FocusState private var isTyping: Bool
    @Environment(Router.self) private var router

    private static let examples = ["Fast for small maps, no laser", "Little recoil, long range, suppressor", "Quick to aim, with a big magazine"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("What should it be good at?", text: $sentence, axis: .vertical)
                .lineLimit(1...4)
                .focused($isTyping)
                .submitLabel(.go)
                .onSubmit(start)
                .onChange(of: sentence) {
                    if sentence.isEmpty { (reading, tappedText, addedText) = (nil, "", "") } else if sentence.contains("\n") { sentence = sentence.replacingOccurrences(of: "\n", with: " "); start() }
                }
                .padding(14)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            if reading == nil {
                FlowRow(spacing: 8) { ForEach(Self.examples, id: \.self) { text in Chip(text: text, isOn: false) { sentence = text; start() } } }
            } else if let reading {
                let own = reading.items.filter { !$0.isFromModel }, added = reading.items.filter(\.isFromModel)
                if !own.isEmpty || added.isEmpty {
                    Text(own.isEmpty ? "None of it was understood. Say what matters to you: fast, steady, long range, no laser." : "Understood. Tap what you meant differently.").font(.subheadline).foregroundStyle(.inkSecondary)
                    chips(own, of: reading)
                }
                if asking != nil { Label("Apple's model on this iPhone is reading it", systemImage: "ellipsis").font(.footnote).foregroundStyle(.inkTertiary) }
                if !added.isEmpty {
                    Text(own.isEmpty ? "Apple's model on this iPhone understands this. Tap what you meant differently." : "Apple's model on this iPhone would add this. Tap what you want.").font(.subheadline).foregroundStyle(.inkSecondary)
                    chips(added, of: reading)
                }
                if let other = reading.weapon.flatMap(data.weapon), other.id != weapon.id, !other.slots.isEmpty {
                    Button("Do it for the \(other.name)") { router.open(.builder(weapon: other.id)) }.buttonStyle(.secondary)
                }
            }
            Button("Put it together", action: start).buttonStyle(.primary).disabled(sentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.margin)
        // Another page of the build maker may have changed the sentence meanwhile.
        .onAppear {
            if reading?.sentence != sentence.trimmingCharacters(in: .whitespacesAndNewlines) { read() }
            if #available(iOS 26.0, *), asking == nil { WishModel.prepare() }
        }
        // The app has long put a weapon together itself, so nobody waits for the model for longer than this.
        .task(id: asking) {
            guard let slow = asking, (try? await Task.sleep(for: .seconds(20))) != nil else { return }
            slow.cancel()
            asking = nil
        }
    }

    private var tapped: [String] { tappedText.split(separator: "\n").map(String.init) }

    private func chips(_ items: [WishReader.Item], of reading: WishReader.Reading) -> some View {
        FlowRow(spacing: 8) {
            ForEach(items) { item in
                Chip(text: item.label.prefix(1).uppercased() + item.label.dropFirst(), isOn: reading.isOn(item, tapped: Set(tapped))) {
                    tappedText = (tapped.contains(item.label) ? tapped.filter { $0 != item.label } : tapped + [item.label]).joined(separator: "\n")
                }
                .accessibilityHint("Leaves it out or takes it in again")
            }
        }
    }

    private func start() {
        (tappedText, addedText) = ("", "")
        read()
    }

    private func read() {
        let text = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        isTyping = false
        asking?.cancel()
        asking = nil
        let known = WishReader.read(text, data: data)
        reading = known
        if let added = try? JSONDecoder().decode([WishReader.Item].self, from: Data(addedText.utf8)) {
            // The app may have learnt to read it itself meanwhile.
            reading?.items += added.filter { new in !known.items.contains { $0.label == new.label } }
            return
        }
        guard #available(iOS 26.0, *), WishModel.isAvailable else { return }
        asking = Task {
            let draft = try? await WishModel.read(text)
            guard !Task.isCancelled else { return }
            asking = nil
            guard let draft, reading == known else { return }
            let added = WishReader.added(by: draft, to: known)
            reading?.items += added
            addedText = (try? JSONEncoder().encode(added)).map { String(decoding: $0, as: UTF8.self) } ?? ""
        }
    }
}

/// How much each bar matters.
private struct GoalFields: View {
    @Binding var wish: BuildWish

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Bar.allCases, id: \.self) { bar in
                VStack(alignment: .leading, spacing: 6) {
                    Text(bar.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                    FlowRow(spacing: 8) {
                        ForEach([(BuildWish.Weight.some, "Any"), (.important, "More"), (.most, "Most of all")], id: \.0) { weight, name in
                            Chip(text: name, isOn: (wish.weights[bar] ?? .some) == weight) { wish.weights[bar] = weight == .some ? nil : weight }.accessibilityLabel("\(bar.name): \(name)")
                        }
                    }
                }
            }
        }
        .padding(.horizontal, Space.margin)
        TraitFields(wish: $wish).padding(.top, 20)
    }
}

/// With it, without it, or whatever is better.
private struct TraitFields: View {
    @Binding var wish: BuildWish
    private static let traits = [("suppressor", "Suppressor"), ("scope", "Scope"), ("bipod", "Bipod"), ("large-magazine", "Large magazine"), ("visible-laser", "Visible laser")]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Parts").font(.body.weight(.semibold)).foregroundStyle(.ink)
            FlowRow(spacing: 8) {
                ForEach(Self.traits, id: \.0) { id, name in
                    let isWanted = wish.must.contains(id), isOut = wish.never.contains(id)
                    Chip(text: isWanted ? "With \(name.lowercased())" : isOut ? "No \(name.lowercased())" : name, isOn: isWanted || isOut) {
                        // Whatever, with, without, whatever.
                        if isWanted { wish.must.remove(id); wish.never.insert(id) } else if isOut { wish.never.remove(id) } else { wish.must.insert(id) }
                    }
                    .accessibilityHint("Changes between with, without and whatever is better")
                }
            }
        }
        .padding(.horizontal, Space.margin)
    }
}

private struct CamoChoice: View {
    let career: Career
    let weapon: Weapon
    @Binding var chosen: String

    var body: some View {
        let open = career.ladder(weapon).filter { !$0.isDone && $0.challenge != nil }
        VStack(alignment: .leading, spacing: 8) {
            if open.isEmpty { Text("Every camo of this weapon is done.").foregroundStyle(.inkSecondary) }
            ForEach(open) { rung in
                Button { chosen = rung.id } label: {
                    HStack(spacing: 14) {
                        Image(systemName: chosen == rung.id ? "largecircle.fill.circle" : "circle").font(.title3).foregroundStyle(chosen == rung.id ? Color.accent : .track)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rung.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                            Text(rung.challenge?.text ?? "").font(.subheadline).foregroundStyle(.inkSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 48)
                }
                .buttonStyle(.row)
                .accessibilityAddTraits(chosen == rung.id ? .isSelected : [])
            }
        }
        .padding(.horizontal, Space.margin)
        // Another weapon has other camos.
        .onAppear { if !open.contains(where: { $0.id == chosen }) { chosen = open.first { if case .open = $0.state { return true } else { return false } }?.id ?? open.first?.id ?? "" } }
    }
}

/// A finished weapon: what it does, what is on it, and the way to keep it.
struct BuildCard: View {
    let data: GameData
    let weapon: Weapon
    let maker: BuildMaker
    let career: Career
    let build: Build
    @Environment(ProgressStore.self) private var progress

    private var ids: [String] { build.attachments + (build.apex.map { [$0] } ?? []) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            BarsView(bars: maker.knowsBars ? build.bars : [nil, nil, nil, nil, nil], change: build.change)
            VStack(spacing: 0) {
                ForEach(ids, id: \.self) { id in
                    let name = weapon.apex.contains { $0.id == id } ? "Apex" : data.attachment(id).map { SearchIndex.slotName($0.slot) } ?? "Part"
                    ValueRow(name: name, value: [career.partName(id, on: weapon), career.lock(on: id, of: weapon)].compactMap { $0 }.joined(separator: "\n"))
                }
            }
            if !build.unknown.isEmpty { UnknownNote(data: data, parts: build.unknown).padding(.horizontal, Space.margin) }
            if build.apex != nil { note("An Apex can shut out single attachments that nobody has listed. The Gunsmith tells you.") }
            let isMine = Set(ids) == Set(career.state(weapon).build ?? [])
            Button(isMine ? "This is on your \(weapon.name)" : "I put this on") { progress.setBuild(ids, of: weapon, "new build") }.buttonStyle(.secondary).disabled(isMine).padding(.horizontal, Space.margin)
        }
    }

    private func note(_ text: String) -> some View { Text(text).font(.footnote).foregroundStyle(.inkTertiary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, Space.margin) }
}

private extension Career {
    func partName(_ id: String, on weapon: Weapon) -> String { weapon.apex.first { $0.id == id }?.name ?? data.partName(id) ?? id }

    /// What opens a part that is still locked; nil if it is there.
    func lock(on id: String, of weapon: Weapon) -> String? {
        if let apex = weapon.apex.first(where: { $0.id == id }) { return has(apex, on: weapon) ? nil : apex.how ?? "Opens at level \(weapon.maxLevel)" }
        guard let part = data.attachment(id), !isUnlocked(id, on: weapon) else { return nil }
        return part.how ?? data.fits(weapon)?.attachments.first { $0.id == id }?.level.map { "Opens at level \($0)" } ?? "Still locked"
    }
}

private struct UnknownNote: View {
    let data: GameData
    let parts: [String]

    var body: some View {
        Text("Nobody knows the values of \(parts.map { data.partName($0) ?? $0 }.joined(separator: ", ")) yet. They count as no change here.").font(.footnote).foregroundStyle(.inkTertiary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct SwapCard: View {
    let data: GameData
    let weapon: Weapon
    let career: Career
    let now: Build
    let swap: BuildMaker.Swap
    @Environment(ProgressStore.self) private var progress

    private func names(_ ids: [String]) -> String { ids.map { career.partName($0, on: weapon) }.joined(separator: " and ") }

    var body: some View {
        let change = zip(swap.result.bars, now.bars).map { $0 - $1 }, words = zip(Stats.names, change).filter { $0.1 != 0 }.map { "\($0.0) \(signed($0.1))" }.joined(separator: ", ")
        VStack(alignment: .leading, spacing: 6) {
            if !swap.out.isEmpty { Text("Take off \(names(swap.out))").foregroundStyle(.inkSecondary) }
            if let into = swap.into {
                Text("Put on \(names([into] + swap.came))").font(.body.weight(.bold)).foregroundStyle(.ink)
                ForEach([into] + swap.came, id: \.self) { id in if let lock = career.lock(on: id, of: weapon) { Text(swap.came.isEmpty ? lock : "\(names([id])): \(lock)").font(.subheadline).foregroundStyle(.inkSecondary) } }
            }
            Text(words.isEmpty ? "The bars stay the same" : words).font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
            Button(swap.into == nil ? "Done, it is off" : "Done, it is on") { progress.setBuild(swap.result.attachments + (swap.result.apex.map { [$0] } ?? []), of: weapon, "one part changed") }.buttonStyle(.secondary).padding(.top, 4)
        }
        .padding(.horizontal, Space.margin)
    }
}

/// Why a part that was asked for is not there, and what would help.
private struct MissingPart: View {
    let trait: String
    let data: GameData
    let weapon: Weapon
    let maker: BuildMaker
    let career: Career
    let wish: BuildWish

    private var text: String {
        let name = SearchIndex.slotName(trait).lowercased(), parts = maker.options.filter { $0.traits.contains(trait) }
        if parts.isEmpty { return "There is no \(name) for the \(weapon.name)." }
        if !wish.onlyUnlocked || parts.contains(where: \.isUnlocked) { return "The \(weapon.name) can take a \(name), but not together with the rest." }
        if let way = career.quickest(trait, for: weapon) { return "No \(name) is unlocked for it. The first one: \(way.part.name), with the \(way.on.name) at level \(way.level)." }
        if career.state(weapon).isPrestiged(weapon) { return "Weapon Prestige has locked every \(name) for it, and nobody knows at which level the \(weapon.name) opens the first one again." }
        if career.profile.level == nil { return "No \(name) is unlocked for it. Enter your player level, and you see which weapon opens the first one." }
        return "No \(name) is unlocked for it, and none of the weapons that are open for you brings one."
    }

    var body: some View { Text(text).foregroundStyle(.inkSecondary).fixedSize(horizontal: false, vertical: true) }
}

/// The wish cannot be met: it says why, and what would help.
private struct NoAnswer: View {
    let data: GameData
    let weapon: Weapon
    let maker: BuildMaker
    let career: Career
    let wish: BuildWish
    let unlock: () -> Void
    @Environment(Router.self) private var router

    var body: some View {
        let isEntered = career.isEntered(weapon)
        // A part that is there already is not what is missing, unless nothing else is.
        let locked = wish.must.filter { trait in !maker.options.contains { $0.traits.contains(trait) && ($0.isUnlocked || !wish.onlyUnlocked) } }
        VStack(alignment: .leading, spacing: 12) {
            Text(isEntered || !wish.onlyUnlocked ? "That does not work yet" : "How far is your \(weapon.name)?").font(.title3.weight(.bold)).foregroundStyle(.ink)
            if wish.onlyUnlocked, !isEntered {
                Text("Its level has not been entered, so only what your other weapons have opened counts as unlocked.").foregroundStyle(.inkSecondary)
                Button("Enter its level") { router.sheet = .enter(weapon: weapon.id) }.buttonStyle(.primary)
            }
            if wish.must.isEmpty {
                if isEntered || !wish.onlyUnlocked { Text(wish.onlyUnlocked ? "Nothing you have unlocked for the \(weapon.name) would help with that." : "Nothing that fits on the \(weapon.name) would help with that.").foregroundStyle(.inkSecondary) }
            } else {
                ForEach((locked.isEmpty ? wish.must : locked).sorted(), id: \.self) { MissingPart(trait: $0, data: data, weapon: weapon, maker: maker, career: career, wish: wish) }
            }
            if wish.onlyUnlocked { Button("Also use locked ones", action: unlock).buttonStyle(.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.margin)
        .padding(.top, 28)
    }
}
