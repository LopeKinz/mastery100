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
        "No recoil" is a wish for accuracy. List a part only if it is named. Never explain anything.
        """

    func prepare() {
        guard warm == nil, Self.isAvailable else { return }
        let session = LanguageModelSession(instructions: Self.instructions)
        session.prewarm()
        warm = session
    }

    /// The words the app knows for certain win over the model: a part that was ruled out in plain words never comes back.
    /// nil if the model cannot answer; the caller then goes on with what `WishReader` found.
    func read(_ sentence: String, known: WishReader.Reading) async -> BuildWish? {
        guard Self.isAvailable, !isThinking else { return nil }
        isThinking = true
        defer { isThinking = false }
        let session = warm ?? LanguageModelSession(instructions: Self.instructions)
        warm = nil
        let text = String(sentence.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        guard let draft = try? await session.respond(to: "PLAYER: \(text)", generating: WishDraft.self, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 200)).content else { return nil }
        var wish = known.wish
        let levels: [BuildWish.Weight] = [.some, .some, .important, .most]
        for (bar, value) in zip(Bar.allCases, [draft.damage, draft.range, draft.accuracy, draft.mobility, draft.handling]) {
            let weight = levels[min(max(value, 0), 3)]
            if weight.rawValue > (wish.weights[bar] ?? .some).rawValue { wish.weights[bar] = weight }
        }
        wish.never.formUnion(draft.unwanted.map(\.trait).filter { !wish.must.contains($0) })
        wish.must.formUnion(draft.wanted.map(\.trait).filter { !wish.never.contains($0) && $0 != "visible-laser" })
        return wish
    }
}
