import SwiftUI

private enum AppTab: Hashable {
    case home
    case compare
    case plan
    case profile

    var iconName: String {
        switch self {
        case .home:
            return "house"
        case .compare:
            return "arrow.left.arrow.right"
        case .plan:
            return "list.bullet.rectangle"
        case .profile:
            return "person"
        }
    }
}

struct MainTabView: View {
    @ObservedObject var session: AppSession
    @State private var selectedTab: AppTab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    NavigationStack {
                        HomeView(
                            session: session,
                            onOpenCompare: { selectedTab = .compare },
                            onOpenPlan: { selectedTab = .plan },
                            onOpenProfile: { selectedTab = .profile }
                        )
                    }
                case .compare:
                    NavigationStack {
                        CompareView(session: session)
                    }
                case .plan:
                    NavigationStack {
                        PlanView(session: session)
                    }
                case .profile:
                    NavigationStack {
                        ProfileView(session: session)
                    }
                }
            }

            BottomNavigationBar(selectedTab: $selectedTab)
        }
        .ignoresSafeArea(edges: .bottom)
    }
}

private struct BottomNavigationBar: View {
    @Binding var selectedTab: AppTab
    @Environment(\.colorScheme) private var colorScheme

    private let tabs: [AppTab] = [.home, .compare, .plan, .profile]

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(AppPalette.line)

            HStack(spacing: 0) {
                ForEach(tabs, id: \.self) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 20, weight: selectedTab == tab ? .semibold : .medium))
                            .foregroundStyle(selectedTab == tab ? AppPalette.navy : .secondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 54)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(accessibilityLabel(for: tab))
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 4)
            .padding(.bottom, bottomPadding)
            .background(barBackground)
        }
    }

    private var bottomPadding: CGFloat {
        colorScheme == .dark ? 18 : 14
    }

    private var barBackground: some View {
        AppPalette.surfaceRaised
            .ignoresSafeArea(edges: .bottom)
    }

    private func accessibilityLabel(for tab: AppTab) -> String {
        switch tab {
        case .home:
            return "Home"
        case .compare:
            return "Compare"
        case .plan:
            return "Plan"
        case .profile:
            return "Profile"
        }
    }
}
