import SwiftUI

// D12 — school email OTP verification (blueprint §3.2, Image 3 anatomy).
// Presented as a non-blocking full-screen cover immediately after student
// sign-up. Dismissing, skipping, or a failed send/verify never prevents
// onboarding from continuing — see AppSession's "D12 email OTP verification"
// section for the full non-blocking contract.
private let authCanvasScheme: ColorScheme = .dark

struct EmailVerificationView: View {
    @ObservedObject var session: AppSession
    @State private var code = ""
    @State private var hasVisibleError = false

    private var canSubmit: Bool {
        code.count == 6 && !session.isVerifyingEmailVerificationCode
    }

    private var canResend: Bool {
        guard let resendAvailableAt = session.emailVerificationResendAvailableAt else { return true }
        return Date() >= resendAvailableAt && !session.isSendingEmailVerificationCode
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: PDS.Space.xxl) {
                Spacer(minLength: PDS.Space.xxxl)

                PDSSecureFlowHeader(
                    systemImage: "envelope.badge.shield.half.filled",
                    title: "Verify your school email",
                    message: "Enter the 6-digit code we sent to \(session.profile.schoolEmail)."
                )

                PDSStatusBadge(label: "Domain already verified", tone: .positive)

                PDSCodeEntry(code: $code, hasError: hasVisibleError)
                    .onChange(of: code) { _, newValue in
                        hasVisibleError = false
                        if newValue.count == 6 {
                            submit()
                        }
                    }

                if let errorMessage = session.emailVerificationErrorMessage {
                    PDSInlineNote(text: errorMessage, tone: .error)
                }

                VStack(spacing: PDS.Space.md) {
                    Button(session.isVerifyingEmailVerificationCode ? "Verifying…" : "Verify") {
                        submit()
                    }
                    .pdsButton(.primary)
                    .disabled(!canSubmit)

                    Button(session.isSendingEmailVerificationCode ? "Sending…" : "Resend code") {
                        code = ""
                        Task { await session.resendEmailVerificationCode() }
                    }
                    .pdsButton(.ghost, fullWidth: false)
                    .disabled(!canResend)

                    Button("Skip for now") {
                        session.skipEmailVerification()
                    }
                    .pdsButton(.ghost, fullWidth: false)
                }

                Text("We check your school email domain either way — this code just confirms you can read this inbox.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PDS.Space.xl)

                Spacer(minLength: PDS.Space.xxxl)
            }
            .padding(.horizontal, PDS.Space.screenH)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AppPalette.authHeroNavy.ignoresSafeArea())
        .environment(\.colorScheme, authCanvasScheme)
        .onChange(of: session.emailVerificationErrorMessage) { _, newValue in
            if newValue != nil {
                hasVisibleError = true
            }
        }
    }

    private func submit() {
        guard code.count == 6, !session.isVerifyingEmailVerificationCode else { return }
        Task {
            await session.submitEmailVerificationCode(code)
        }
    }
}

struct EmailVerificationView_Previews: PreviewProvider {
    static var previews: some View {
        EmailVerificationView(session: AppSession())
    }
}
