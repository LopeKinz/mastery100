import SwiftUI

/// Draws lamps: rounded boxes that are on, off or partly on, with a little light around those that are on.
private struct LampPainter {
    /// How far the light may reach beyond the frame of a view.
    static let halo: CGFloat = 8
    var glows = true

    struct Lamp {
        let box: CGRect
        /// How much of it is on, from the left or from below.
        var share: Double
        /// Where that part begins, if another lamp has already drawn what comes before.
        var start: Double = 0
        let tint: Color
        /// It was on and went out: only its edge has the colour.
        var isGone = false
    }

    func draw(_ lamps: [Lamp], in context: GraphicsContext, fromBelow: Bool = false, corner: CGFloat = 0.27) {
        func shape(_ lamp: Lamp) -> Path { Path(roundedRect: lamp.box, cornerRadius: min(lamp.box.width, lamp.box.height) * corner, style: .continuous) }
        if glows {
            context.drawLayer { light in
                light.addFilter(.blur(radius: Self.halo * 0.5))
                light.opacity = 0.5
                for lamp in lamps where lamp.share > 0.5 { light.fill(shape(lamp), with: .color(lamp.tint)) }
            }
        }
        for lamp in lamps {
            if lamp.share < 1, lamp.start == 0 { context.fill(shape(lamp), with: .color(.off)) }
            if lamp.isGone { context.stroke(Path(roundedRect: lamp.box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: min(lamp.box.width, lamp.box.height) * corner, style: .continuous), with: .color(lamp.tint), lineWidth: 1) }
            guard lamp.share > lamp.start else { continue }
            var part = context
            if lamp.share < 1 || lamp.start > 0 {
                let box = lamp.box, long = lamp.share - lamp.start
                part.clip(to: Path(fromBelow ? CGRect(x: box.minX, y: box.maxY - box.height * lamp.share, width: box.width, height: box.height * long) : CGRect(x: box.minX + box.width * lamp.start, y: box.minY, width: box.width * long, height: box.height)))
            }
            part.fill(shape(lamp), with: .color(lamp.tint))
        }
    }
}

/// A counter made of lamps, one for each, in one row or two and always from margin to margin. Above fifty every lamp stands for
/// several. The number stands next to it, so VoiceOver skips it.
struct Lamps: View, Animatable {
    var count: Double
    let total: Int
    /// Where it stood before the match: what came on top is green.
    var before: Int?
    var height: CGFloat = 11
    @Environment(\.colorSchemeContrast) private var contrast

    init(_ count: Int, of total: Int, before: Int? = nil, height: CGFloat = 11) {
        self.count = Double(count)
        self.total = max(1, total)
        self.before = before
        self.height = height
    }

    /// A share of something that is not counted one by one.
    init(share: Double, height: CGFloat = 7) {
        count = min(1, max(0, share)) * 25
        total = 25
        self.height = height
    }

    // They go on one after the other.
    var animatableData: Double {
        get { count }
        set { count = newValue }
    }

    private var number: Int { min(total, 50) }
    private var rows: Int { number > 25 ? 2 : 1 }
    private var gap: CGFloat { height * 0.42 }

    var body: some View {
        let halo = LampPainter.halo
        Canvas { context, size in
            // Step by step, because older compilers give up on long sums.
            let columns = (number + rows - 1) / rows, gaps: CGFloat = gap * CGFloat(columns - 1)
            let width: CGFloat = (size.width - halo - halo - gaps) / CGFloat(columns), each = Double(total) / Double(number)
            let lamps = (0..<number).flatMap { i -> [LampPainter.Lamp] in
                let x: CGFloat = halo + CGFloat(i % columns) * (width + gap), y: CGFloat = halo + CGFloat(i / columns) * (height + gap)
                let box = CGRect(x: x, y: y, width: width, height: height)
                func share(_ number: Double) -> Double { min(1, max(0, number / each - Double(i))) }
                let now = share(count), old = before.map { min(now, share(Double($0))) } ?? now
                return [LampPainter.Lamp(box: box, share: old, tint: .accent)] + (now > old ? [LampPainter.Lamp(box: box, share: now, start: old, tint: .good)] : [])
            }
            LampPainter(glows: contrast != .increased).draw(lamps, in: context)
        }
        .frame(height: CGFloat(rows) * height + CGFloat(rows - 1) * gap + 2 * halo)
        .padding(-halo)
        .accessibilityHidden(true)
    }
}

/// One bar of the Gunsmith, 0 to 100, as twenty lamps on top of or next to each other. What is lit is what there is: of that,
/// green is what a change has added. What it has taken away stands above, gone out with a red edge.
struct Meter: View, Animatable {
    var value: Double
    let delta: Int
    var isUpright = true
    @Environment(\.colorSchemeContrast) private var contrast

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        // One lamp for every five points that were started, so a larger change never looks smaller.
        let halo = LampPainter.halo, lit = min(20, max(0, Int((value / 5).rounded()))), changed = delta == 0 ? 0 : max(1, Int((Double(abs(delta)) / 5).rounded(.up)))
        Canvas { context, size in
            let count = 20, gap: CGFloat = isUpright ? 2.5 : 3
            let length: CGFloat = (isUpright ? size.height : size.width) - halo - halo, thick: CGFloat = (isUpright ? size.width : size.height) - halo - halo
            let step: CGFloat = (length + gap) / CGFloat(count), long: CGFloat = step - gap
            let gained = delta > 0 ? max(0, lit - changed)..<lit : 0..<0, lost = delta < 0 ? lit..<min(count, lit + changed) : 0..<0
            let lamps = (0..<count).map { i -> LampPainter.Lamp in
                let box: CGRect
                if isUpright {
                    let top: CGFloat = size.height - halo - CGFloat(i + 1) * step + gap
                    box = CGRect(x: halo, y: top, width: thick, height: long)
                } else {
                    box = CGRect(x: halo + CGFloat(i) * step, y: halo, width: long, height: thick)
                }
                return LampPainter.Lamp(box: box, share: i < lit ? 1 : 0, tint: gained.contains(i) ? .good : lost.contains(i) ? .bad : .lit, isGone: lost.contains(i))
            }
            var painter = LampPainter()
            painter.glows = false
            painter.draw(lamps, in: context, corner: 0.4)
            if contrast != .increased, delta > 0 {
                painter.glows = true
                painter.draw(gained.map { lamps[$0] }, in: context, corner: 0.4)
            }
        }
        .padding(-halo)
        .accessibilityHidden(true)
    }
}

/// The ladder of one weapon as fourteen lamps in the colours of their camos.
struct LadderLamps: View {
    let shares: [Double]
    var height: CGFloat = 7

    static let tints: [Color] = Array(repeating: .military, count: 8) + Array(repeating: .accent, count: 3) + [.gold, .platinum, .harmonic]

    var body: some View {
        Canvas { context, size in
            // A little more room between the four kinds.
            let gap: CGFloat = 3, extra: CGFloat = 4, breaks = [8, 11], number = CGFloat(max(1, shares.count))
            let room: CGFloat = size.width - gap * (number - 1) - extra * CGFloat(breaks.count), width: CGFloat = room / number
            let lamps = shares.enumerated().map { i, share -> LampPainter.Lamp in
                let before = CGFloat(breaks.filter { $0 <= i }.count), x: CGFloat = CGFloat(i) * (width + gap) + extra * before
                return LampPainter.Lamp(box: CGRect(x: x, y: 0, width: width, height: height), share: share, tint: Self.tints[min(i, Self.tints.count - 1)])
            }
            var painter = LampPainter()
            painter.glows = false
            painter.draw(lamps, in: context)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Every weapon at a glance: each is a column, each of its camos a lamp in it, from Military 1 at the bottom to Harmonic Break at the top.
struct Board: View {
    let career: Career
    /// This one shines, the others step back.
    var current: String?
    var lamp: CGFloat = 6.5
    @ScaledMetric(relativeTo: .caption) private var letters: CGFloat = 13
    @Environment(\.colorSchemeContrast) private var contrast

    private struct Column {
        let id: String
        let group: WeaponClass
        let shares: [Double]
    }

    private var columns: [Column] { career.data.classes.flatMap { group in career.data.weapons(in: group).map { Column(id: $0.id, group: group, shares: career.lamps($0)) } } }

    var body: some View {
        let columns = columns, halo = LampPainter.halo
        Canvas { context, size in
            guard !columns.isEmpty else { return }
            let gap: CGFloat = 2.1, wide: CGFloat = 5, down: CGFloat = 2
            let breaks = zip(columns, columns.dropFirst()).filter { $0.group.id != $1.group.id }.count
            let gaps: CGFloat = gap * CGFloat(columns.count - 1) + wide * CGFloat(breaks)
            let width: CGFloat = (size.width - halo - halo - gaps) / CGFloat(columns.count), height: CGFloat = (lamp + down) * 14 - down
            var x = halo, start = halo, dim: [LampPainter.Lamp] = [], bright: [LampPainter.Lamp] = []
            let mine = columns.first { $0.id == current }?.group.id
            for (n, column) in columns.enumerated() {
                let left = x
                let lamps = column.shares.enumerated().map { i, share -> LampPainter.Lamp in
                    let y: CGFloat = halo + height - lamp - CGFloat(i) * (lamp + down)
                    return LampPainter.Lamp(box: CGRect(x: left, y: y, width: width, height: lamp), share: share, tint: LadderLamps.tints[min(i, LadderLamps.tints.count - 1)])
                }
                if column.id == current { bright += lamps } else { dim += lamps }
                x += width + gap
                if n + 1 == columns.count || columns[n + 1].group.id != column.group.id {
                    name(column.group, isMine: column.group.id == mine, from: start, to: x + wide - gap, y: halo + height + 6, in: context)
                    x += wide
                    start = x
                }
            }
            var quiet = context
            quiet.opacity = current == nil ? 1 : 0.8
            LampPainter(glows: false).draw(dim, in: quiet, fromBelow: true)
            LampPainter(glows: contrast != .increased).draw(bright, in: context, fromBelow: true)
        }
        .frame(height: (lamp + 2) * 14 + 6 + min(letters, 20) + 2 * halo)
        .padding(-halo)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("All \(columns.count) weapons")
        .accessibilityValue(spoken(columns))
    }

    /// "43 of 518 camos, 2 gold, 1 Platinum"
    private func spoken(_ columns: [Column]) -> String {
        let done = columns.reduce(0) { $0 + $1.shares.filter { $0 >= 1 }.count }, last = [(11, "gold"), (12, "Platinum"), (13, "Harmonic Break")]
        let counts = last.map { place, name in (columns.filter { $0.shares.count > place && $0.shares[place] >= 1 }.count, name) }
        return (["\(done) of \(columns.count * 14) camos"] + counts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }).joined(separator: ", ")
    }

    /// The short name of a class, as many letters of it as fit below its columns.
    private func name(_ group: WeaponClass, isMine: Bool, from start: CGFloat, to end: CGFloat, y: CGFloat, in context: GraphicsContext) {
        var text = group.short
        func resolved() -> GraphicsContext.ResolvedText { context.resolve(Text(text).font(.system(size: min(letters, 20), weight: .semibold).width(.compressed)).foregroundStyle(isMine ? Color.accent : .inkSecondary)) }
        while text.count > 1, resolved().measure(in: CGSize(width: 200, height: 40)).width > end - start { text.removeLast() }
        context.draw(resolved(), at: CGPoint(x: start, y: y), anchor: .topLeading)
    }
}
