import SwiftUI

/// Three tabs: History · New Chat · Me (DESIGN.md §5). New Chat is the default
/// on launch and opens the chat screen.
struct RootTabView: View {
    @State private var selected: HovioTab = .newChat
    @State private var chat = ChatViewModel()
    @State private var history = HistoryViewModel()
    /// Set when a history row is tapped, so the chat tab reopens that session
    /// instead of starting a new one.
    @State private var reopened: ConversationSummary?
    /// True while the chat input holds focus.
    @State private var isTyping = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.surface.ignoresSafeArea()

            Group {
                switch selected {
                case .history:
                    HistoryView(model: history) { summary in
                        reopened = summary
                        selected = .newChat
                    }
                case .newChat:
                    ChatView(model: chat, onBack: nil, isTyping: $isTyping)
                case .me:
                    ProfileView()
                }
            }
            // The tab bar floats over content, so keep the last rows clear of
            // it — but reclaim that space while typing, or there's a dead gap
            // between the input and the keyboard.
            .padding(.bottom, isTyping ? 0 : Sizing.tabBarHeight + Sizing.tabBarBottomGap)

            if !isTyping {
                HovioTabBar(selected: $selected)
                    // Scoped to the bar alone: the chat content still needs to
                    // rise with the keyboard, it's only the bar that shouldn't
                    // get dragged up during the transition.
                    .ignoresSafeArea(.keyboard, edges: .bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .hovioAnimation(Motion.smooth, value: isTyping)
        .task(id: reopened?.id) {
            if let reopened {
                await chat.open(reopened)
            } else {
                await chat.startNewConversation()
            }
        }
    }
}
