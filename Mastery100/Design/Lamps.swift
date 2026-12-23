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
        let tint: Color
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
            if lamp.share < 1 { context.fill(shape(lamp), with: .color(.off)) }
            guard lamp.share > 0 else { continue }
            var part = context
            if lamp.share < 1 {
                let box = lamp.box, size = fromBelow ? CGSize(width: box.width, height: box.height * lamp.share) : CGSize(width: box.width * lamp.share, height: box.height)
                part.clip(to: Path(CGRect(origin: CGPoint(x: box.minX, y: fromBelow ? box.maxY - size.height : box.minY), size: size)))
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
            let columns = (number + rows - 1) / rows, across = size.width - 2 * halo
            let width = (across - gap * CGFloat(columns - 1)) / CGFloat(columns), each = Double(total) / Double(number)
            let lamps = (0..<number).map { i in
                let origin = CGPoint(x: halo + CGFloat(i % columns) * (width + gap), y: halo + CGFloat(i / columns) * (height + gap))
                let isNew = before.map { Double(i) * each >= Double($0) } ?? false
                return LampPainter.Lamp(box: CGRect(origin: origin, size: CGSize(width: width, height: height)), share: min(1, max(0, count / each - Double(i))), tint: isNew ? .good : .accent)
            }
            LampPainter(glows: contrast != .increased).draw(lamps, in: context)
        }
        .frame(height: CGFloat(rows) * height + CGFloat(rows - 1) * gap + 2 * halo)
        .padding(-halo)
        .accessibilityHidden(true)
    }
}

/// One bar of the Gunsmith, 0 to 100, as twenty lamps on top of or next to each other. What a change adds is green, what it takes away is red.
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
        let halo = LampPainter.halo, low = min(value, value - Double(delta)), high = max(value, value - Double(delta))
        Canvas { context, size in
            let count = 20, length = (isUpright ? size.height : size.width) - 2 * halo, thick = (isUpright ? size.width : size.height) - 2 * halo, gap: CGFloat = isUpright ? 2.5 : 3
            let step = (length + gap) / CGFloat(count)
            // The smallest change still turns one lamp over.
            let turned = (0..<count).filter { let middle = (Double($0) + 0.5) * 5; return middle >= low && middle < high }
            let changed = delta == 0 ? [] : turned.isEmpty ? [min(count - 1, Int(low / 5))] : turned
            let lamps = (0..<count).map { i in
                let box = isUpright ? CGRect(x: halo, y: size.height - halo - CGFloat(i + 1) * step + gap, width: thick, height: step - gap) : CGRect(x: halo + CGFloat(i) * step, y: halo, width: step - gap, height: thick)
                let isOn = (Double(i) + 0.5) * 5 < low || changed.contains(i)
                return LampPainter.Lamp(box: box, share: isOn ? 1 : 0, tint: changed.contains(i) ? (delta > 0 ? .good : .bad) : .lit)
            }
            var painter = LampPainter()
            painter.glows = false
            painter.draw(lamps, in: context, corner: 0.4)
            if contrast != .increased, delta > 0 {
                painter.glows = true
                painter.draw(changed.map { lamps[$0] }, in: context, corner: 0.4)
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
            let gap: CGFloat = 3, extra: CGFloat = 4, breaks = [8, 11], width = min(13, (size.width - gap * CGFloat(shares.count - 1) - extra * CGFloat(breaks.count)) / CGFloat(shares.count))
            let lamps = shares.enumerated().map { i, share in
                LampPainter.Lamp(box: CGRect(x: CGFloat(i) * (width + gap) + extra * CGFloat(breaks.filter { $0 <= i }.count), y: 0, width: width, height: height), share: share, tint: Self.tints[min(i, Self.tints.count - 1)])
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
        let columns = columns, halo = LampPainter.halo, gold = columns.filter { $0.shares.count > 11 && $0.shares[11] >= 1 }.count
        Canvas { context, size in
            guard !columns.isEmpty else { return }
            let gap: CGFloat = 2.1, wide: CGFloat = 5, down: CGFloat = 2
            let breaks = zip(columns, columns.dropFirst()).filter { $0.group.id != $1.group.id }.count
            let width = (size.width - 2 * halo - gap * CGFloat(columns.count - 1) - wide * CGFloat(breaks)) / CGFloat(columns.count), height = (lamp + down) * 14 - down
            var x = halo, start = halo, dim: [LampPainter.Lamp] = [], bright: [LampPainter.Lamp] = []
            let mine = columns.first { $0.id == current }?.group.id
            for (n, column) in columns.enumerated() {
                let lamps = column.shares.enumerated().map { i, share in
                    LampPainter.Lamp(box: CGRect(x: x, y: halo + height - CGFloat(i) * (lamp + down) - lamp, width: width, height: lamp), share: share, tint: LadderLamps.tints[min(i, LadderLamps.tints.count - 1)])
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
        .frame(height: (lamp + 2) * 14 - 2 + 8 + min(letters, 20) + 2 * halo)
        .padding(-halo)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("All \(columns.count) weapons")
        .accessibilityValue("\(gold) gold")
    }

    /// The short name of a class, as many letters of it as fit below its columns.
    private func name(_ group: WeaponClass, isMine: Bool, from start: CGFloat, to end: CGFloat, y: CGFloat, in context: GraphicsContext) {
        var text = group.short
        func resolved() -> GraphicsContext.ResolvedText { context.resolve(Text(text).font(.system(size: min(letters, 20), weight: .semibold).width(.compressed)).foregroundStyle(isMine ? Color.accent : .inkSecondary)) }
        while text.count > 1, resolved().measure(in: CGSize(width: 200, height: 40)).width > end - start { text.removeLast() }
        context.draw(resolved(), at: CGPoint(x: start, y: y), anchor: .topLeading)
    }
}
