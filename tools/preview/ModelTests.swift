import FoundationModels
import XCTest
@testable import Mastery100

/// Asks Apple's model what it makes of sentences that players write (tools/wish/sentences/test) and notes the answers in
/// /tmp/preview/apple-model.txt. Not part of the preview run: the simulator only has the model if the Mac has it, and GitHub's do not.
@available(iOS 26.0, *)
@MainActor
final class ModelTests: XCTestCase {
    func testSentences() async throws {
        let output = URL(fileURLWithPath: "/tmp/preview/apple-model.txt"), start = Date()
        try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        var lines = ["# \(SystemLanguageModel.default.availability)"]
        /// After every sentence, because a run can be cut off.
        func note(_ line: String) throws {
            lines.append(line)
            try lines.joined(separator: "\n").write(to: output, atomically: true, encoding: .utf8)
        }
        guard WishModel.isAvailable else { return try note("# This Mac has no model.") }

        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("wish/sentences/test")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "txt" }.sorted { $0.path < $1.path }
        let sentences = try files.map { try String(contentsOf: $0, encoding: .utf8).split(separator: "\n").map(String.init) }
        var failures = 0
        // One of each kind in turn, so that every kind has its share whenever the time is up.
        for i in 0..<(sentences.map(\.count).max() ?? 0) {
            for list in sentences where i < list.count {
                guard Date().timeIntervalSince(start) < 25 * 60, failures < 10 else { return }
                let sentence = list[i].components(separatedBy: "||")[0], begin = Date()
                do {
                    let draft = try await WishModel.read(sentence)
                    let took = Int(Date().timeIntervalSince(begin) * 1_000), levels = Bar.allCases.map { "\(draft.levels[$0] ?? 0)" }.joined()
                    try note("\(list[i]) || \(levels) \((draft.wanted.map { "+" + $0 } + draft.unwanted.map { "-" + $0 }).sorted().joined(separator: " ")) || \(took)")
                    failures = 0
                } catch {
                    failures += 1
                    try note("# \(sentence): \(error)")
                }
            }
        }
    }
}
