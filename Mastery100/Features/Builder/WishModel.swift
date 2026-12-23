import FoundationModels
import Observation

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
@MainActor @Observable
final class WishModel {
    private(set) var isThinking = false
    @ObservationIgnored private var warm: LanguageModelSession?

    static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    // Fixed text only: instructions outrank the prompt, so the player's sentence never belongs in here.
    private static let instructions = """
        You turn one sentence of a Call of Duty player into settings for a weapon. The sentence can be in any language. \
        Rate only what the sentence asks for. Small maps and rushing mean mobility and handling. Big maps, distance and sniping mean range and accuracy. \
        "No recoil" is a wish for accuracy. What the player says does not matter gets 0. List a part only if it is named: \
        under wanted if it should be on the weapon, under unwanted if it should not, nowhere if either will do. Never explain anything.
        """

    func prepare() {
        guard warm == nil, Self.isAvailable else { return }
        let session = LanguageModelSession(instructions: Self.instructions)
        session.prewarm()
        warm = session
    }

    /// What the model reads otherwise than `WishReader`, which goes by single words.
    struct Opinion: Sendable {
        let added: [WishReader.Item]
        /// Labels of what it takes for a misunderstanding.
        let denied: Set<String>
    }

    /// Where the model says nothing about a word that the app knows, the word counts. Where it says the opposite, it has read
    /// the sentence as a whole. nil if it cannot answer.
    func read(_ sentence: String, known: WishReader.Reading) async -> Opinion? {
        guard Self.isAvailable, !isThinking else { return nil }
        isThinking = true
        defer { isThinking = false }
        let session = warm ?? LanguageModelSession(instructions: Self.instructions)
        warm = nil
        let text = String(sentence.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        guard let draft = try? await session.respond(to: "PLAYER: \(text)", generating: WishDraft.self, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 200)).content else { return nil }
        let levels = Dictionary(uniqueKeysWithValues: zip(Bar.allCases, [draft.damage, draft.range, draft.accuracy, draft.mobility, draft.handling].map { min(max($0, 0), 3) }))
        let wanted = Set(draft.wanted.map(\.trait)), unwanted = Set(draft.unwanted.map(\.trait)).subtracting(wanted)
        let denied = Set(known.items.filter { item in
            switch item.effect {
            case .more(let weights): return weights.filter { $0.value == .most }.keys.allSatisfy { levels[$0] == 0 }
            case .with(let trait): return unwanted.contains(trait)
            case .without(let trait): return wanted.contains(trait)
            case .empty, .bonus, .noApex: return false
            }
        }.map(\.label))
        let kept = known.wish(without: denied)
        var wish = BuildWish()
        wish.weights = levels.filter { $0.value > 1 }.mapValues { $0 == 2 ? .important : .most }
        wish.must = wanted.subtracting(kept.never).subtracting(kept.without.contains("laser") ? ["visible-laser"] : [])
        wish.never = unwanted.subtracting(kept.must)
        return Opinion(added: WishReader.Item.added(by: wish, to: kept), denied: denied)
    }
}
