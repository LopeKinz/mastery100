import Foundation

/// A small network that reads a sentence as a whole, where `WishReader` goes by single words: "my shots go everywhere",
/// "cut the suppressor, keep the big mag". It has learnt from thousands of sentences in English and German (tools/wish),
/// needs about a millisecond and no connection, and runs on every iPhone.
///
/// Every word is a sum of learnt vectors: one for the word, one for what the app knows about it, and one for every three and
/// four letters in a row, so a typing mistake changes little. Two layers with a memory (GRU) go over them, one from each end.
struct WishNet: Sendable {
    /// How the file is laid out: five numbers, then the vectors of the buckets as bytes with a scale each, then the rest.
    private let width: Int, memory: Int, hints: Int, outputs: Int
    private let scales: [Float], vectors: [Int8]
    private let forward: Layer, backward: Layer
    private let weights: [Float], offsets: [Float]

    private struct Layer: Sendable {
        let input: [Float], state: [Float], inputOffset: [Float], stateOffset: [Float]
    }

    static let buckets = 8_192

    static let shared: WishNet? = {
        let url = Bundle.main.url(forResource: "wish", withExtension: "bin") ?? URL(fileURLWithPath: "Mastery100/Resources/wish.bin")
        return (try? Data(contentsOf: url)).flatMap(WishNet.init)
    }()

    init?(_ data: Data) {
        var place = 0
        func numbers(_ count: Int) -> [Float]? {
            guard count >= 0, place + count * 4 <= data.count else { return nil }
            defer { place += count * 4 }
            return data.withUnsafeBytes { bytes in (0..<count).map { bytes.loadUnaligned(fromByteOffset: place + $0 * 4, as: Float.self) } }
        }
        guard let head = numbers(5)?.map({ Int($0) }), head[0] == Self.buckets, head[1...].allSatisfy({ (1...512).contains($0) }) else { return nil }
        (width, memory, hints, outputs) = (head[1], head[2], head[3], head[4])
        guard let scales = numbers(Self.buckets), place + Self.buckets * width <= data.count else { return nil }
        self.scales = scales
        vectors = data[(data.startIndex + place)..<(data.startIndex + place + Self.buckets * width)].map { Int8(bitPattern: $0) }
        place += Self.buckets * width
        let gates = 3 * memory
        func layer() -> Layer? {
            guard let input = numbers(gates * head[1]), let state = numbers(gates * head[2]), let inputOffset = numbers(gates), let stateOffset = numbers(gates) else { return nil }
            return Layer(input: input, state: state, inputOffset: inputOffset, stateOffset: stateOffset)
        }
        guard let forward = layer(), let backward = layer(), let weights = numbers(outputs * (4 * memory + hints)), let offsets = numbers(outputs), place == data.count else { return nil }
        (self.forward, self.backward, self.weights, self.offsets) = (forward, backward, weights, offsets)
    }

    /// `words`: the buckets of every word. `hints`: what the single words say. Above 0 is a yes for the first five numbers, the bars;
    /// after them every part has three: neither, wanted, ruled out, and the largest wins.
    func callAsFunction(_ words: [[Int]], hints: [Float]) -> [Float]? {
        guard hints.count == self.hints, !words.isEmpty else { return nil }
        let rows = words.map { buckets -> [Float] in
            var sum = [Float](repeating: 0, count: width)
            for bucket in buckets where bucket > 0 && bucket < Self.buckets {
                let scale = scales[bucket]
                for i in 0..<width { sum[i] += Float(vectors[bucket * width + i]) * scale }
            }
            return sum
        }
        let there = run(forward, rows), back = run(backward, rows.reversed()).reversed() as [[Float]]
        var most = [Float](repeating: -.infinity, count: 2 * memory), mean = [Float](repeating: 0, count: 2 * memory)
        for (a, b) in zip(there, back) {
            for i in 0..<memory {
                most[i] = max(most[i], a[i]); mean[i] += a[i]
                most[memory + i] = max(most[memory + i], b[i]); mean[memory + i] += b[i]
            }
        }
        let all = most + mean.map { $0 / Float(rows.count) } + hints
        return (0..<outputs).map { row in
            var sum = offsets[row]
            for i in all.indices { sum += weights[row * all.count + i] * all[i] }
            return sum
        }
    }

    private func run(_ layer: Layer, _ rows: [[Float]]) -> [[Float]] {
        var state = [Float](repeating: 0, count: memory)
        return rows.map { row in
            // Three gates below each other: what to forget, how much to keep, and what is new.
            let fromInput = times(layer.input, row, layer.inputOffset), fromState = times(layer.state, state, layer.stateOffset)
            for i in 0..<memory {
                let forget = sigmoid(fromInput[i] + fromState[i]), keep = sigmoid(fromInput[memory + i] + fromState[memory + i])
                let new = tanh(fromInput[2 * memory + i] + forget * fromState[2 * memory + i])
                state[i] = (1 - keep) * new + keep * state[i]
            }
            return state
        }
    }

    private func times(_ matrix: [Float], _ vector: [Float], _ offset: [Float]) -> [Float] {
        let count = vector.count
        return matrix.withUnsafeBufferPointer { matrix in
            vector.withUnsafeBufferPointer { vector in
                offset.indices.map { row in
                    var sum = offset[row]
                    for i in 0..<count { sum += matrix[row * count + i] * vector[i] }
                    return sum
                }
            }
        }
    }

    private func sigmoid(_ x: Float) -> Float { 1 / (1 + exp(-x)) }
}

extension WishReader {
    /// FNV-1a, which gives the same number on every device. 0 stands for nothing.
    private static func bucket(_ text: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in text.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return Int(hash % UInt32(WishNet.buckets - 1)) + 1
    }

    /// A sentence as the network sees it: for every word its own name, what the app knows it as, and its letters in threes and fours.
    static func signals(_ list: [String]) -> [[Int]] {
        var known = [String?](repeating: nil, count: list.count), i = 0
        while i < list.count {
            guard let hit = longest(at: i, in: list) else { i += 1; continue }
            for j in i..<i + hit.count { known[j] = hit.word.label }
            i += hit.count
        }
        return list.indices.map { i in
            let word = list[i], letters = Array("<" + word + ">")
            var names = ["w" + word]
            if let label = known[i] { names.append("k" + label) }
            if let number = Int(word) { names.append(number < 20 ? "n1" : number < 40 ? "n2" : number < 70 ? "n3" : "n4") }
            for size in 3...4 where letters.count > size { for start in 0...letters.count - size { names.append("g" + String(letters[start..<start + size])) } }
            return names.map(bucket)
        }
    }

    /// The parts in the order of the network.
    static let parts = ["suppressor", "scope", "bipod", "large-magazine", "launcher", "visible-laser", "laser", "optic"]

    /// What the single words say, as numbers.
    static func hints(_ wish: BuildWish) -> [Float] {
        let most = Bar.allCases.map { wish.weight($0) > BuildWish.Weight.important.rawValue }, some = Bar.allCases.map { wish.weight($0) == BuildWish.Weight.important.rawValue }
        let wanted = parts.map { wish.must.contains($0) }, out = parts.map { wish.never.contains($0) || wish.without.contains($0) }
        return (most + some + wanted + out).map { $0 ? 1 : 0 }
    }
}
