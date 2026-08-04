import SwiftUI

@MainActor
@Observable
final class HistoryViewModel {
    private(set) var conversations: [ConversationSummary] = []
    private(set) var hasLoaded = false

    func load() async {
        conversations = (try? await APIClient.get("conversations", as: [ConversationSummary].self)) ?? []
        hasLoaded = true
    }
}

/// DESIGN.md §4.6.
struct HistoryView: View {
    @Bindable var model: HistoryViewModel
    let onOpen: (ConversationSummary) -> Void

    /// Stagger runs on first appearance only, never on returning to the tab
    /// (§8.7).
    @State private var hasAnimatedIn = false

    var body: some View {
        ScrollView {
            if model.conversations.isEmpty && model.hasLoaded {
                // Static empty state — no skeleton loaders (§8.9).
                Text("Your conversations will appear here.")
                    .font(.hovio.caption)
                    .foregroundStyle(Color.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 120)
            } else {
                LazyVStack(spacing: Spacing.lg) {
                    ForEach(Array(model.conversations.enumerated()), id: \.element.id) { index, item in
                        row(item)
                            .opacity(hasAnimatedIn ? 1 : 0)
                            .animation(
                                hasAnimatedIn ? nil : Motion.fade.delay(Double(index) * 0.04),
                                value: hasAnimatedIn
                            )
                    }
                }
                .padding(.horizontal, Spacing.screen)
                .padding(.vertical, Spacing.md)
            }
        }
        .background(Color.surface)
        .safeAreaInset(edge: .top) {
            ScreenHeader(title: "Recent Sessions")
                .padding(.top, Spacing.xs)
                .background(Color.surface)
        }
        // Refetches whenever the tab is shown. Titles are written by a
        // background task after the first exchange, so a list loaded once at
        // launch would keep showing "New conversation" for the current session.
        .task {
            await model.load()
            hasAnimatedIn = true
        }
    }

    private func row(_ item: ConversationSummary) -> some View {
        // The whole row is one tap target, not the title (§7.6).
        Button {
            onOpen(item)
        } label: {
            HStack(spacing: Spacing.md) {
                GradientMesh(
                    // Seeded from the conversation id so a session always shows
                    // the same thumbnail.
                    palette: .seeded(item.id),
                    shape: AnyShape(RoundedRectangle(cornerRadius: Sizing.cardRadius, style: .continuous))
                )
                .frame(width: 72, height: 72)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title ?? "New conversation")
                        .font(.hovio.titleSerif)
                        .foregroundStyle(Color.ink)
                        .multilineTextAlignment(.leading)
                    Text(Self.relative(item.startedAt))
                        .font(.hovio.caption)
                        .foregroundStyle(Color.inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    private static func relative(_ date: Date) -> String {
        relativeFormatter.localizedString(for: date, relativeTo: Date())
    }
}
