import SwiftUI

struct RootView: View {
    @ObservedObject var session: AppSession

    var body: some View {
        if !session.isAuthenticated {
            LoginView(session: session)
        } else {
            ZStack {
                AppBackdrop()

                if !session.isOnboarded {
                    OnboardingView(session: session)
                } else {
                    MainTabView(session: session)
                }
            }
        }
    }
}

struct RootView_Previews: PreviewProvider {
    static var previews: some View {
        RootView(session: AppSession())
    }
}
