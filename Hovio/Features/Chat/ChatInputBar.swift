import SwiftUI

/// DESIGN.md §8.0a — one of the most-touched interactions in the app.
///
/// The field grows from one line to roughly five, then scrolls internally. The
/// field, the send button and (via the measured height reported upward) the tab
/// bar and the list's bottom inset all move from a **single** value, because
/// animating them independently produces visible drift between them.
///
/// Keyboard-driven layout is deliberately *not* wrapped in a custom animation —
/// it has to use the system's own curve or it fights the keyboard and stutters.
struct ChatInputBar: View {
    @Binding var text: String
    let isSending: Bool
    /// Owned by `ChatView` so the tab bar can get out of the way while typing.
    @FocusState.Binding var isFocused: Bool
    let onSend: () -> Void

    @State private var measuredHeight: CGFloat = Sizing.fieldHeight

    private var canSend: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Interpolates 26 → 20 as the field grows: a capsule at one line, a
    /// rounded rect when tall. Same transaction as the height change.
    private var fieldRadius: CGFloat {
        let growth = (measuredHeight - Sizing.fieldHeight) / (120 - Sizing.fieldHeight)
        return 26 - 6 * min(max(growth, 0), 1)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.xs) {
            TextField("Send Message", text: $text, axis: .vertical)
                .font(.hovio.body)
                .foregroundStyle(Color.ink)
                .tint(Color.brand)
                .lineLimit(1...5)
                .focused($isFocused)
                .padding(.horizontal, Spacing.md)
                .padding(.vertical, 15)
                .frame(minHeight: Sizing.fieldHeight)
                .background(
                    RoundedRectangle(cornerRadius: fieldRadius, style: .continuous)
                        .fill(Color.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: fieldRadius, style: .continuous)
                        .stroke(Color.border, lineWidth: 1)
                )
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(
                            key: InputHeightKey.self,
                            value: proxy.size.height
                        )
                    }
                )

            Button(action: onSend) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color.onBrand)
                    .frame(width: Sizing.fieldHeight, height: Sizing.fieldHeight)
                    .background(Circle().fill(Color.brand))
                    .contentShape(Circle())
            }
            .buttonStyle(.pressable)
            .disabled(!canSend || isSending)
            .opacity(canSend && !isSending ? 1 : 0.4)
            .accessibilityLabel("Send message")
        }
        .onPreferenceChange(InputHeightKey.self) { measuredHeight = $0 }
        .hovioAnimation(Motion.smooth, value: measuredHeight)
    }
}

/// Reports the input bar's measured height so the message list's bottom inset
/// and the tab bar can move in the same transaction.
struct InputHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = Sizing.fieldHeight
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
