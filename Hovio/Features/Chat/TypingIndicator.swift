import SwiftUI

/// DESIGN.md §8.2 — three dots where the companion's first line will appear, so
/// the text doesn't jump when it replaces them.
///
/// **Not a bounce.** Bouncing dots read chirpy and chatbot-like. This is a slow
/// opacity breath with no vertical movement at all: 1.6s per cycle, staggered
/// 0.2s apart. The slowness is the point — it reads as considering rather than
/// typing.
struct TypingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(Color.inkSecondary)
                    .frame(width: 6, height: 6)
                    .opacity(opacity(for: index))
                    .animation(animation(for: index), value: breathing)
            }
        }
        .onAppear { breathing = true }
        .accessibilityLabel("Thinking")
    }

    private func opacity(for index: Int) -> Double {
        guard !reduceMotion else { return 0.5 }
        return breathing ? 1.0 : 0.25
    }

    private func animation(for index: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        return .easeInOut(duration: 0.8)
            .repeatForever(autoreverses: true)
            .delay(Double(index) * 0.2)
    }
}
