import Foundation

/// `POST /chat/conversations` and the persona switch both return this.
struct ConversationRef: Decodable {
    let id: String
    let personaSlug: String

    enum CodingKeys: String, CodingKey {
        case id
        case personaSlug = "persona_slug"
    }
}

/// A row from `GET /conversations`.
struct ConversationSummary: Decodable, Identifiable, Equatable {
    let id: String
    let personaSlug: String
    let title: String?
    let startedAt: Date
    let endedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, title
        case personaSlug = "persona_slug"
        case startedAt = "started_at"
        case endedAt = "ended_at"
    }
}

/// A persisted message from `GET /conversations/{id}/messages`, decrypted
/// server-side. Ciphertext never leaves the API.
struct StoredMessage: Decodable {
    let id: String
    let role: String
    let content: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, role, content
        case createdAt = "created_at"
    }
}

/// A breathing or 5-4-3-2-1 exercise the model asked the app to render.
struct GroundingExercise: Decodable, Equatable {
    let type: String
    let title: String
    let steps: [String]
}

/// One frame of the SSE stream. The wire format carries no `event:` line —
/// everything is a `data:` line discriminated by this `type` key.
enum StreamEvent {
    case delta(String)
    case done(Done)

    struct Done: Decodable, Equatable {
        let crisis: Bool
        let crisisLine: CrisisLine?
        let offerTherapist: Bool
        let grounding: GroundingExercise?

        enum CodingKeys: String, CodingKey {
            case crisis, grounding
            case crisisLine = "crisis_line"
            case offerTherapist = "offer_therapist"
        }
    }
}

// MARK: - View model types

/// A message as the chat screen holds it. Distinct from `StoredMessage` because
/// a streaming assistant reply needs per-character arrival times and a stored
/// one doesn't.
@Observable
final class ChatMessage: Identifiable {
    enum Role { case user, assistant }

    let id: String
    let role: Role
    var text: String
    /// Wall-clock time each character arrived, used by the trailing-fade
    /// renderer (§8.1). Empty for messages loaded from history, which are
    /// simply opaque.
    var characterArrivals: [Date]
    var isStreaming: Bool
    /// Set when a send fails. The bubble stays and gains a retry affordance —
    /// losing what someone typed is the worst possible failure in this app.
    var failed: Bool
    /// Crisis / waitlist / grounding cards, rendered inline beneath this reply.
    var cards: [ChatCard] = []

    init(
        id: String = UUID().uuidString,
        role: Role,
        text: String,
        characterArrivals: [Date] = [],
        isStreaming: Bool = false,
        failed: Bool = false
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.characterArrivals = characterArrivals
        self.isStreaming = isStreaming
        self.failed = failed
    }

    /// Schedules each character its own reveal time instead of giving a whole
    /// SSE chunk one timestamp — a shared timestamp makes a chunk pop in as a
    /// block, which reads as stuttering rather than typing.
    ///
    /// Times may land slightly in the future; the renderer simply hasn't
    /// revealed those characters yet. `text` still grows immediately, so the
    /// bubble reaches its final height in one step rather than nudging the
    /// layout per character.
    ///
    /// The lead is bounded: if the model outruns the reveal, the per-character
    /// gap compresses so the backlog always drains within `maxLead`. That keeps
    /// it feeling like typing without ever falling behind the stream.
    func append(_ delta: String) {
        let characters = Array(delta)
        guard !characters.isEmpty else { return }

        let now = Date()
        let maxLead: TimeInterval = 0.45
        var cursor = max(now, characterArrivals.last ?? now)
        let budget = max(0.001, now.addingTimeInterval(maxLead).timeIntervalSince(cursor))
        let perCharacter = min(0.018, budget / Double(characters.count))

        for _ in characters {
            cursor = cursor.addingTimeInterval(perCharacter)
            characterArrivals.append(cursor)
        }
        text += delta
    }

    /// How long until every scheduled character has been revealed. The view
    /// model waits this out before clearing `isStreaming`, so the tail doesn't
    /// snap to full opacity when the socket closes.
    var remainingRevealTime: TimeInterval {
        guard let last = characterArrivals.last else { return 0 }
        return max(0, last.timeIntervalSinceNow)
    }
}

/// A card rendered inline in the message list (§6).
enum ChatCard: Identifiable, Equatable {
    case crisis(CrisisLine)
    case waitlist
    case grounding(GroundingExercise)

    var id: String {
        switch self {
        case .crisis: "crisis"
        case .waitlist: "waitlist"
        case .grounding(let exercise): "grounding-\(exercise.type)"
        }
    }
}
