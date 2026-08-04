import SwiftUI

enum HovioTab: String, CaseIterable, Identifiable {
    case history, newChat, me

    var id: String { rawValue }

    var label: String {
        switch self {
        case .history: "History"
        case .newChat: "New Chat"
        case .me: "Me"
        }
    }

    var icon: String {
        switch self {
        case .history: "clock.arrow.circlepath"
        case .newChat: "bubble.left.and.text.bubble.right"
        case .me: "person.crop.circle"
        }
    }
}

/// DESIGN.md §3 — a floating glass pill, not a system `TabView` bar.
///
/// The active pill is a **solid** `brand` fill sliding via `matchedGeometryEffect`.
/// It must never carry its own `.glassEffect()`: glass cannot sample glass, and
/// layering the two produces mud. Colours crossfade separately from the pill's
/// spring, or they visibly lag behind it.
struct HovioTabBar: View {
    @Binding var selected: HovioTab
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HovioTab.allCases) { tab in
                item(tab)
            }
        }
        .frame(height: Sizing.tabBarHeight)
        .glassSurface()
        .padding(.horizontal, Sizing.tabBarInset)
        .padding(.bottom, Sizing.tabBarBottomGap)
    }

    private func item(_ tab: HovioTab) -> some View {
        let isActive = tab == selected
        return Button {
            // The pill slides rather than cuts; Reduce Motion cuts it to
            // position while the colours still crossfade (§8.4).
            withAnimation(reduceMotion ? nil : Motion.snappy) { selected = tab }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.icon)
                    .font(.system(size: 18, weight: .regular))
                Text(tab.label)
                    .font(.hovio.caption)
            }
            .foregroundStyle(isActive ? Color.onBrand : Color.ink)
            .hovioAnimation(Motion.fade, value: isActive)
            .frame(maxWidth: .infinity)
            .frame(height: Sizing.tabBarHeight - 10)
            .background {
                if isActive {
                    Capsule()
                        .fill(Color.brand)
                        .matchedGeometryEffect(id: "activePill", in: pill)
                }
            }
            // The whole equal-width column is the target, not the glyph (§3).
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 5)
        .accessibilityLabel(tab.label)
        .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : .isButton)
    }
}
