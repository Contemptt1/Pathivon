import SwiftUI

private enum AppTab: Hashable {
    case home
    case compare
    case plan
    case profile
}

struct MainTabView: View {
    @ObservedObject var session: AppSession
    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack {
                HomeView(
                    session: session,
                    onOpenCompare: { selectedTab = .compare },
                    onOpenPlan: { selectedTab = .plan },
                    onOpenProfile: { selectedTab = .profile }
                )
            }
            .tabItem {
                Label("Home", systemImage: "house")
            }
            .tag(AppTab.home)

            NavigationStack {
                CompareView(session: session)
            }
            .tabItem {
                Label("Compare", systemImage: "arrow.left.arrow.right")
            }
            .tag(AppTab.compare)

            NavigationStack {
                PlanView(session: session)
            }
            .tabItem {
                Label("Plan", systemImage: "list.bullet.rectangle")
            }
            .tag(AppTab.plan)

            NavigationStack {
                ProfileView(session: session)
            }
            .tabItem {
                Label("Profile", systemImage: "person")
            }
            .tag(AppTab.profile)
        }
        .tint(AppPalette.navy)
    }
}
