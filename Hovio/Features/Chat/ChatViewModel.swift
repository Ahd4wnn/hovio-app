import Foundation

@MainActor
@Observable
final class ChatViewModel {
    private(set) var messages: [ChatMessage] = []
    private(set) var conversationId: String?
    private(set) var personaSlug: String?
    private(set) var isAwaitingReply = false
    private(set) var title: String?
    private(set) var startedAt = Date()
    /// Inline, never an alert mid-conversation (§6).
    private(set) var errorText: String?
    var showWaitlistSheet = false
    /// Bumped on each send, for haptics.
    private(set) var sentCount = 0

    private let profiles = ProfileStore.shared
    private let personas = PersonaStore.shared

    var persona: Persona? { personas.persona(slug: personaSlug) }

    // MARK: - Lifecycle

    /// Starts a fresh conversation with the user's default companion.
    func startNewConversation() async {
        guard conversationId == nil else { return }
        await personas.loadIfNeeded()
        let slug = profiles.profile?.defaultPersona ?? personas.personas.first?.slug ?? "maya"
        do {
            let ref = try await APIClient.post(
                "chat/conversations",
                body: ["persona_slug": slug],
                as: ConversationRef.self
            )
            conversationId = ref.id
            personaSlug = ref.personaSlug
            startedAt = Date()
            seedOpeningLine()
        } catch {
            errorText = Self.friendly(error)
        }
    }

    /// Reopens an existing conversation from History.
    func open(_ summary: ConversationSummary) async {
        await personas.loadIfNeeded()
        conversationId = summary.id
        personaSlug = summary.personaSlug
        title = summary.title
        startedAt = summary.startedAt
        do {
            let stored = try await APIClient.get(
                "conversations/\(summary.id)/messages",
                as: [StoredMessage].self
            )
            messages = stored.map {
                ChatMessage(
                    id: $0.id,
                    role: $0.role == "user" ? .user : .assistant,
                    text: $0.content
                )
            }
        } catch {
            errorText = Self.friendly(error)
        }
    }

    /// KNOWN GAP: HOVIO.md §9a calls for five hand-written opening messages in
    /// the seed data, but `personas` has no such column and no endpoint returns
    /// one. The sample line stands in until a migration adds `opening_line`.
    private func seedOpeningLine() {
        guard messages.isEmpty, let persona else { return }
        messages = [ChatMessage(role: .assistant, text: persona.sampleLine)]
    }

    // MARK: - Sending

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if conversationId == nil { await startNewConversation() }
        guard let conversationId else { return }

        errorText = nil
        sentCount += 1
        let outgoing = ChatMessage(role: .user, text: trimmed)
        messages.append(outgoing)
        await stream(conversationId: conversationId, message: trimmed, outgoing: outgoing)
    }

    /// Re-sends a message whose first attempt failed. The original bubble is
    /// reused rather than duplicated.
    func retry(_ message: ChatMessage) async {
        guard let conversationId else { return }
        message.failed = false
        await stream(conversationId: conversationId, message: message.text, outgoing: message)
    }

    private func stream(conversationId: String, message: String, outgoing: ChatMessage) async {
        isAwaitingReply = true
        let reply = ChatMessage(role: .assistant, text: "", isStreaming: true)

        do {
            let events = try await SSEClient.sendMessage(
                conversationId: conversationId,
                message: message
            )
            var appended = false
            for try await event in events {
                switch event {
                case .delta(let delta):
                    if !appended {
                        // Only swap the typing indicator for the bubble once the
                        // first token is actually here.
                        isAwaitingReply = false
                        messages.append(reply)
                        appended = true
                    }
                    reply.append(delta)

                case .done(let done):
                    var cards: [ChatCard] = []
                    if done.crisis, let line = done.crisisLine { cards.append(.crisis(line)) }
                    if done.offerTherapist { cards.append(.waitlist) }
                    if let grounding = done.grounding { cards.append(.grounding(grounding)) }
                    reply.cards = cards
                }
            }
            isAwaitingReply = false
            if !appended { messages.append(reply) }
            // The socket closing doesn't mean the reveal is done — characters
            // are scheduled slightly ahead of the stream. Let the tail finish
            // rather than snapping it to full opacity.
            let remaining = reply.remainingRevealTime
            if remaining > 0 {
                try? await Task.sleep(for: .seconds(remaining))
            }
            reply.isStreaming = false
        } catch {
            isAwaitingReply = false
            reply.isStreaming = false
            if reply.text.isEmpty {
                // Nothing arrived — mark the user's message so it can be resent.
                // It must not disappear; losing what someone typed is the worst
                // possible failure in this app (§8.3).
                outgoing.failed = true
                errorText = Self.friendly(error)
            } else {
                // Partial reply survives. Keep what they already read.
                if !messages.contains(where: { $0 === reply }) { messages.append(reply) }
                errorText = "That reply got cut off."
            }
        }
    }

    func endConversation() async {
        guard let conversationId else { return }
        _ = try? await APIClient.post("chat/conversations/\(conversationId)/end", as: [String: Bool].self)
    }

    func switchPersona(to slug: String) async {
        guard let conversationId else {
            personaSlug = slug
            return
        }
        if let ref = try? await APIClient.patch(
            "chat/conversations/\(conversationId)/persona",
            body: ["persona_slug": slug],
            as: ConversationRef.self
        ) {
            personaSlug = ref.personaSlug
        }
    }

    /// Never surface a raw error to someone mid-conversation (HOVIO.md §12).
    private static func friendly(_ error: Error) -> String {
        switch error {
        case APIClient.APIError.rateLimited(let message): message
        case APIClient.APIError.offline: "You're offline. Your message is still here."
        default: "Something went wrong on my end — try sending that again."
        }
    }
}
