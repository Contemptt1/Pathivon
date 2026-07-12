import SwiftUI

// RETIRED — onboarding remodel P5 (plan §4).
//
// The old post-signup "Account setup" step is gone. Its pieces were relocated:
//   • username        → collected on the signup screen (LoginView, P1)
//   • display name     → auto-generated at creation, edited in the dashboard
//   • profile photo    → the PhotosPicker + PDSAvatar path now lives in
//                        Features/Profile/AccountEditorView.swift (P5)
// Routing no longer reaches this view — RootView keys on the base-account gate
// (username + birthday) and hands straight to the feed. The five-chip
// PDSStageProgressRow ("Account/Identity/Academic/Decision/Profile") is retired
// with it: the new flow has no multi-step progress rail.
//
// The type is kept as a thin, unreferenced stub only so the compiled file in
// the (explicit-reference) Xcode target stays valid without pbxproj surgery.
// Do not reintroduce it into any flow.

@available(*, deprecated, message: "Retired in the onboarding remodel (P5). Username is collected at signup; photo + display-name editing live in AccountEditorView.")
struct AccountSetupView: View {
    @ObservedObject var session: AppSession

    init(session: AppSession) {
        self.session = session
    }

    var body: some View {
        VStack(spacing: PDS.Space.md) {
            PathivonLogoMark(size: 64)
            Text("This step has moved")
                .font(PDS.TypeScale.sectionTitle)
                .foregroundStyle(AppPalette.ink)
            Text("Your username is set at signup; your photo and display name live in your profile.")
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, PDS.Space.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
    }
}
