import Foundation
import FoundationModels

/// What Apple's on-device model makes of a sentence. It only fills in this form; the weapon is put together by
/// `BuildMaker`, so the model can neither invent an attachment nor a number.
@available(iOS 26.0, *)
@Generable(description: "What a player wants from a weapon in a shooter")
struct WishDraft {
    @Guide(description: "How much hard hitting rounds matter: 0 not asked for, 1 a little, 2 important, 3 most of all", .range(0...3))
    var damage: Int
    @Guide(description: "How much range and long distances matter, 0 to 3", .range(0...3))
    var range: Int
    @Guide(description: "How much low recoil and precision matter, 0 to 3", .range(0...3))
    var accuracy: Int
    @Guide(description: "How much running and moving fast matter, 0 to 3", .range(0...3))
    var mobility: Int
    @Guide(description: "How much aiming quickly and shooting quickly after a sprint matter, 0 to 3", .range(0...3))
    var handling: Int
    @Guide(description: "Parts the player asks for by name. Empty if none.", .maximumCount(3))
    var wanted: [WishPart]
    @Guide(description: "Parts the player does not want. Empty if none.", .maximumCount(3))
    var unwanted: [WishPart]
}

@available(iOS 26.0, *)
@Generable
enum WishPart {
    case suppressor, scope, bipod, largeMagazine, launcher, visibleLaser

    /// The same thing in the words of the data.
    var trait: String {
        switch self {
        case .suppressor: return "suppressor"
        case .scope: return "scope"
        case .bipod: return "bipod"
        case .largeMagazine: return "large-magazine"
        case .launcher: return "launcher"
        case .visibleLaser: return "visible-laser"
        }
    }
}

@available(iOS 26.0, *)
@MainActor
enum WishModel {
    #if DEBUG
    /// An answer for the preview run: the simulator says it has the model, but GitHub's Macs lack its files and every request fails.
    private static let played = ProcessInfo.processInfo.environment["PREVIEW_MODEL"], pause = ProcessInfo.processInfo.environment["PREVIEW_MODEL_SECONDS"].flatMap(Double.init) ?? 3
    static var isAvailable: Bool { played != nil || SystemLanguageModel.default.isAvailable }
    #else
    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }
    #endif

    // Fixed text only: instructions outrank the prompt, so the player's sentence never belongs in here.
    private static let instructions = """
        You turn one sentence of a Call of Duty player into settings for a weapon. The sentence can be in any language. \
        Rate only what the sentence asks for. Small maps and rushing mean mobility and handling. Big maps, distance and sniping mean range and accuracy. \
        "No recoil" is a wish for accuracy. What the player says does not matter gets 0. List a part only if it is named: \
        under wanted if it should be on the weapon, under unwanted if it should not, nowhere if either will do. Never explain anything.
        """

    /// Loading the model takes a while, so one session is made ready before there is a sentence. Every sentence gets its own.
    private static var ready: LanguageModelSession?

    static func prepare() {
        guard ready == nil, isAvailable else { return }
        let session = LanguageModelSession(instructions: instructions)
        session.prewarm()
        ready = session
    }

    static func read(_ sentence: String) async throws -> WishReader.Draft {
        #if DEBUG
        if let played {
            try await Task.sleep(for: .seconds(pause))
            return plain(try WishDraft(GeneratedContent(json: played)))
        }
        #endif
        let session = ready ?? LanguageModelSession(instructions: instructions)
        ready = nil
        let text = String(sentence.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        return plain(try await session.respond(to: "PLAYER: \(text)", generating: WishDraft.self, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 200)).content)
    }

    private static func plain(_ draft: WishDraft) -> WishReader.Draft {
        let levels = zip(Bar.allCases, [draft.damage, draft.range, draft.accuracy, draft.mobility, draft.handling].map { min(max($0, 0), 3) })
        return WishReader.Draft(levels: Dictionary(uniqueKeysWithValues: levels), wanted: Set(draft.wanted.map(\.trait)), unwanted: Set(draft.unwanted.map(\.trait)))
    }
}
