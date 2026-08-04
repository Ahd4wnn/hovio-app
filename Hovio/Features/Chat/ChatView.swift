import SwiftUI

/// DESIGN.md §4.5.
///
/// The asymmetry between the two roles is deliberate and must be preserved:
/// the user gets a `brand` bubble, the companion gets **no bubble at all** —
/// plain `ink` text on the background under a serif speaker label. That's what
/// makes the companion read as a voice rather than a chat participant.
struct ChatView: View {
    @Bindable var model: ChatViewModel
    var onBack: (() -> Void)?
    /// Mirrors the input's focus upward so the tab bar can step aside.
    @Binding var isTyping: Bool

    @State private var draft = ""
    @State private var isUserScrolling = false
    @FocusState private var isInputFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Spacing.md) {
                        ForEach(model.messages) { message in
                            messageRow(message)
                                .id(message.id)
                        }

                        if model.isAwaitingReply {
                            // Positioned exactly where the first line will land,
                            // so the text doesn't jump when it replaces this.
                            VStack(alignment: .leading, spacing: 2) {
                                speakerLabel(model.persona?.name ?? "…")
                                TypingIndicator()
                            }
                            .id(Self.typingAnchor)
                        }

                        if let error = model.errorText {
                            Text(error)
                                .font(.hovio.caption)
                                .foregroundStyle(Color.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                    .padding(.horizontal, Spacing.screen)
                    .padding(.vertical, Spacing.md)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: model.messages.last?.text) { _, _ in follow(proxy) }
                .onChange(of: model.messages.count) { _, _ in follow(proxy) }
                .onChange(of: model.isAwaitingReply) { _, _ in follow(proxy) }
            }

            ChatInputBar(
                text: $draft,
                isSending: model.isAwaitingReply,
                isFocused: $isInputFocused,
                onSend: send
            )
            .padding(.horizontal, Spacing.screen)
            .padding(.bottom, Spacing.xs)
        }
        .background(Color.surface)
        .onChange(of: isInputFocused) { _, focused in isTyping = focused }
        .sensoryFeedback(.impact(weight: .light), trigger: model.sentCount)
        .sheet(isPresented: $model.showWaitlistSheet) {
            WaitlistSheet()
        }
    }

    private static let typingAnchor = "typing-indicator"

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 2) {
            Text(model.title ?? model.persona?.name ?? "Session")
                .font(.hovio.headingSmall)
                .foregroundStyle(Color.ink)
            Text(Self.dateFormatter.string(from: model.startedAt))
                .font(.hovio.caption)
                .foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: Sizing.minTapTarget)
        .overlay(alignment: .leading) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Color.ink)
                        .frame(width: Sizing.minTapTarget, height: Sizing.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel("Back")
            }
        }
        .padding(.horizontal, Spacing.screen)
        .padding(.top, Spacing.xs)
    }

    /// `3rd August 2026 - 10:15pm`, per the mockup.
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMMM yyyy - h:mma"
        formatter.amSymbol = "am"
        formatter.pmSymbol = "pm"
        return formatter
    }()

    // MARK: - Messages

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        switch message.role {
        case .user:
            VStack(alignment: .trailing, spacing: 2) {
                speakerLabel("You")
                Text(message.text)
                    .font(.hovio.body)
                    .foregroundStyle(Color.onBrand)
                    .padding(Spacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: Sizing.cardRadius, style: .continuous)
                            .fill(Color.brand)
                    )
                    .frame(maxWidth: UIScreen.main.bounds.width * 0.78, alignment: .trailing)

                if message.failed {
                    // The label is small but the target isn't — a bare
                    // `Button("...")` hits only on the glyphs (§7).
                    Button {
                        Task { await model.retry(message) }
                    } label: {
                        Text("Didn't send. Tap to retry.")
                            .font(.hovio.caption)
                            .foregroundStyle(Color.inkSecondary)
                            .frame(minHeight: Sizing.minTapTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel("Message didn't send. Tap to retry.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)

        case .assistant:
            VStack(alignment: .leading, spacing: 2) {
                speakerLabel(model.persona?.name ?? "Hovio")
                // No bubble. Plain text, full width minus padding (§4.5).
                StreamingText(message: message)
                    .font(.hovio.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)

                ForEach(message.cards) { card in
                    cardView(card).padding(.top, Spacing.xs)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func speakerLabel(_ name: String) -> some View {
        Text("\(name):")
            .font(.hovio.speakerLabel)
            .foregroundStyle(Color.inkSecondary)
    }

    @ViewBuilder
    private func cardView(_ card: ChatCard) -> some View {
        switch card {
        case .crisis(let line):
            CrisisCard(line: line)
        case .waitlist:
            WaitlistCard { model.showWaitlistSheet = true }
        case .grounding(let exercise):
            GroundingCard(exercise: exercise)
        }
    }

    // MARK: - Actions

    private func send() {
        let text = draft
        // Clear immediately — never wait for the network (§8.3).
        draft = ""
        // Put the keyboard away so the reply has the whole screen to arrive in.
        isInputFocused = false
        Task { await model.send(text) }
    }

    /// Follows the bottom of the stream. Stops the instant the user scrolls up,
    /// and never yanks them back down (§8.1).
    private func follow(_ proxy: ScrollViewProxy) {
        guard !isUserScrolling else { return }
        let anchor = model.isAwaitingReply ? Self.typingAnchor : model.messages.last?.id
        guard let anchor else { return }
        // Growth during streaming must not animate, or the whole list judders.
        withAnimation(nil) {
            proxy.scrollTo(anchor, anchor: .bottom)
        }
    }
}
