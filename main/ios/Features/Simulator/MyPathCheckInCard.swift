import SwiftUI

// MARK: - Check-in card + micro-interview (simulator remodel S4-D, plan §6·4, §8)
//
// MODULE 4 of the living dashboard: a quiet, CONTEXTUAL card that surfaces only
// inside an open milestone window that hasn't been answered yet, and a 2–3 step
// micro-interview it opens. This is the "living rhythm" (plan §8) — the one place
// the dashboard ever asks the user for something.
//
// HONEST-PSYCHOLOGY INVARIANTS (hard requirements):
//   • Skipping/dismissing is FREE. The dismiss affordance hides the card for THIS
//     app session only — there is no persisted "dismissed" flag, no badge, no
//     streak, no nag copy, no guilt. A window that passes simply stops being open.
//   • Completing a check-in shows a brief, quiet confirmation — never a
//     celebration or a streak — then the card resolves (the window now reads as
//     checked-in, so it won't return).
//   • Cancelling / swiping the sheet away discards silently and saves nothing.
//   • Storage is append-only (guaranteed by `AppSession.applyCheckIn` /
//     `MyPathLocalStore`); this view only ever appends through that seam.
struct MyPathCheckInCard: View {
    @ObservedObject var session: AppSession
    /// "Today", injected at the edge so window logic stays deterministic. The
    /// live dashboard passes `Date()`; debug passes a date inside a window.
    let today: Date
    /// The confidence scale — the SAME control config the interview's confidence
    /// question uses (resolved from the question pool by the dashboard, with a
    /// documented fallback), so trend points stay comparable.
    let confidenceScale: MyPathScaleConfig

    /// Session-only dismissal — intentionally NOT persisted (honest-psychology).
    @State private var dismissedThisSession = false
    /// Set the instant a check-in is applied, so we can show the quiet
    /// confirmation for the rest of this session even though the window now
    /// reads as answered.
    @State private var didJustCheckIn = false
    @State private var showingInterview = false

    private var openWindow: MyPathMilestoneWindow? {
        session.currentOpenMilestoneWindow(on: today)
    }

    var body: some View {
        if let window = openWindow, !dismissedThisSession {
            if didJustCheckIn {
                confirmationCard
            } else if !session.hasCheckedIn(in: window) {
                promptCard(window)
            }
            // Already answered in a prior session (and not just now) → nothing.
        }
    }

    // MARK: Prompt

    private func promptCard(_ window: MyPathMilestoneWindow) -> some View {
        PDSCard {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                HStack(alignment: .top) {
                    Text("MILESTONE CHECK-IN")
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)
                        // S6-A: wrap instead of shoving the dismiss button off
                        // the card at accessibility text sizes.
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: PDS.Space.sm)
                    Button {
                        dismissedThisSession = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            // S6-A (hit target): 12pt glyph + 6pt padding was a
                            // ~24pt target. 44×44pt minimum — and this is the
                            // affordance the honest-psychology invariant depends
                            // on (skipping must be genuinely easy), so it is the
                            // last control that should be hard to hit.
                            // Glyph pinned to the top of its 44pt box so it still
                            // sits on the eyebrow's line rather than dropping
                            // half a row below it.
                            .frame(minWidth: 44, minHeight: 44, alignment: .top)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss check-in")
                    .accessibilityHint("Hides this card until your next visit. Skipping costs you nothing.")
                }
                // The 44pt button is taller than the eyebrow it sits beside;
                // pull the extra height back out so the card doesn't gain a
                // visible gap under the header.
                .padding(.bottom, -18)

                Text(window.displayName)
                    .font(PDS.TypeScale.sectionTitle)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text("A quick pulse on where you stand — under a minute, and only if you feel like it. Skipping is completely fine.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    showingInterview = true
                } label: {
                    Text("Check in")
                }
                .pdsButton(.primary)
            }
        }
        .sheet(isPresented: $showingInterview) {
            MyPathCheckInInterviewView(
                window: window,
                confidenceScale: confidenceScale,
                onSubmit: { checkIn in
                    session.applyCheckIn(checkIn)
                    showingInterview = false
                    didJustCheckIn = true
                },
                onCancel: {
                    showingInterview = false
                }
            )
        }
    }

    // MARK: Quiet confirmation (no celebration, no streak)

    private var confirmationCard: some View {
        PDSCard {
            HStack(spacing: PDS.Space.md) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(AppPalette.navy)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Checked in")
                        .font(PDS.TypeScale.bodyStrong)
                        .foregroundStyle(AppPalette.ink)
                    Text("Added to your trend. That's all — see you next window.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// The confidence scale to fall back to when the question pool is unavailable.
    /// Mirrors `confidence_level` in `mypath_question_pool.json` (0–100, step 25)
    /// so a pool-less path still uses the interview's scale.
    static let defaultConfidenceScale = MyPathScaleConfig(
        min: 0, max: 100, step: 25,
        lowLabel: "Not sure yet", highLabel: "Very sure"
    )
}

// MARK: - Micro-interview (plan §8: 2–3 questions, under a minute)
//
// Reuses the interview's structured controls (`MyPathScaleControl`,
// `MyPathSelectableRow` — plan §5) so the idiom matches, but wears a lighter,
// check-in-specific chrome (step dots + a plain Cancel) rather than the
// interview's "Building your read" progress dial, which is semantically wrong
// for a return-visit pulse. Confidence and concern are required to submit;
// "anything changed?" is optional/skippable (plan §8). Cancel or swipe-away
// discards everything — nothing is written until the final submit.
struct MyPathCheckInInterviewView: View {
    let window: MyPathMilestoneWindow
    let confidenceScale: MyPathScaleConfig
    let onSubmit: (MyPathCheckIn) -> Void
    let onCancel: () -> Void

    @State private var step: Int
    @State private var confidence: Int?
    @State private var concern: MyPathConcern?
    @State private var change: MyPathCheckInChange?

    private let totalSteps = 3

    init(
        window: MyPathMilestoneWindow,
        confidenceScale: MyPathScaleConfig,
        onSubmit: @escaping (MyPathCheckIn) -> Void,
        onCancel: @escaping () -> Void,
        debugStartStep: Int = 0,
        debugConfidence: Int? = nil,
        debugConcern: MyPathConcern? = nil
    ) {
        self.window = window
        self.confidenceScale = confidenceScale
        self.onSubmit = onSubmit
        self.onCancel = onCancel
        _step = State(initialValue: debugStartStep)
        _confidence = State(initialValue: debugConfidence)
        _concern = State(initialValue: debugConcern)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            ScrollView {
                VStack(alignment: .leading, spacing: PDS.Space.xl) {
                    VStack(alignment: .leading, spacing: PDS.Space.sm) {
                        Text(prompt)
                            .font(PDS.TypeScale.screenTitle)
                            .foregroundStyle(AppPalette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle)
                            .font(PDS.TypeScale.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    stepContent
                }
                .padding(.horizontal, PDS.Space.screenH)
                .padding(.top, PDS.Space.lg)
                .padding(.bottom, PDS.Space.xxxl)
            }

            footer
        }
        .screenBackground()
    }

    // MARK: Chrome

    private var headerBar: some View {
        HStack(spacing: PDS.Space.md) {
            Button(action: onCancel) {
                Text("Cancel")
                    .font(PDS.TypeScale.body)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 6) {
                ForEach(0..<totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? AppPalette.navy : AppPalette.line)
                        .frame(width: index == step ? 18 : 6, height: 6)
                }
            }
            // Fixed-size dots are a pure progress graphic, not text — they
            // intentionally don't scale; the step count is spoken instead.
            .accessibilityElement()
            .accessibilityLabel("Step \(step + 1) of \(totalSteps)")

            Spacer()

            // Balances the leading Cancel so the dots stay centered.
            Text("Cancel")
                .font(PDS.TypeScale.body)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, PDS.Space.screenH)
        .padding(.top, PDS.Space.lg)
        .padding(.bottom, PDS.Space.md)
    }

    @ViewBuilder private var stepContent: some View {
        switch step {
        case 0:
            MyPathScaleControl(config: confidenceScale, value: $confidence)
        case 1:
            VStack(spacing: PDS.Space.sm) {
                ForEach(MyPathConcern.allCases) { option in
                    MyPathSelectableRow(
                        label: option.checkInTitle,
                        isSelected: concern == option,
                        isMulti: false,
                        action: { concern = option }
                    )
                }
            }
        default:
            VStack(spacing: PDS.Space.sm) {
                ForEach(MyPathCheckInChange.allCases) { option in
                    MyPathSelectableRow(
                        label: option.checkInTitle,
                        isSelected: change == option,
                        isMulti: false,
                        action: { change = option }
                    )
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: PDS.Space.sm) {
            Button(action: advance) {
                Text(step == totalSteps - 1 ? "Done" : "Continue")
            }
            .pdsButton(.primary)
            .disabled(!canContinue)

            if step == totalSteps - 1 {
                // The optional "anything changed?" step — skipping submits with
                // no change recorded, which is a normal, free answer (plan §8).
                Button {
                    change = nil
                    submit()
                } label: {
                    Text("Skip")
                }
                .pdsButton(.ghost)
            }
        }
        .padding(.horizontal, PDS.Space.screenH)
        .padding(.top, PDS.Space.md)
        .padding(.bottom, PDS.Space.lg)
        .background(AppPalette.pageBackground)
    }

    // MARK: Copy

    private var prompt: String {
        switch step {
        case 0: return "How sure do you feel about this path today?"
        case 1: return "What's weighing on you most right now?"
        default: return "Anything changed since last time?"
        }
    }

    private var subtitle: String {
        switch step {
        case 0: return "However you feel right now is fine — this isn't scored against you."
        case 1: return "Pick the one that fits best. Feeling settled is a perfectly good answer."
        default: return "Optional — skip this if nothing stands out."
        }
    }

    private var canContinue: Bool {
        switch step {
        case 0: return confidence != nil
        case 1: return concern != nil
        default: return true   // change is optional
        }
    }

    // MARK: Flow

    private func advance() {
        if step < totalSteps - 1 {
            step += 1
        } else {
            submit()
        }
    }

    private func submit() {
        let checkIn = MyPathCheckIn(
            windowID: window.windowID,
            takenAt: Date(),
            confidence: confidence,
            concern: concern,
            change: change
        )
        onSubmit(checkIn)
    }
}

// MARK: - Check-in display copy (UI layer)
//
// The concern / change vocabularies are pure model enums (`MyPathModels.swift`);
// their user-facing wording lives here in the view layer. Honest, calm, never
// alarmist — "nothing pressing" and "nothing major" are first-class answers.
extension MyPathConcern {
    var checkInTitle: String {
        switch self {
        case .jobOutlook:      return "Whether the field keeps hiring"
        case .costAndDebt:     return "Cost and debt"
        case .rightFit:        return "Whether it's the right fit for me"
        case .workload:        return "The workload"
        case .competition:     return "Standing out from peers"
        case .fallingBehind:   return "Staying on track"
        case .outsidePressure: return "Outside pressure"
        case .noneRightNow:    return "Nothing pressing right now"
        }
    }
}

extension MyPathCheckInChange {
    var checkInTitle: String {
        switch self {
        case .nothingMajor:          return "Nothing major"
        case .gradesOrPerformance:   return "My grades or performance"
        case .newInterest:           return "A new interest"
        case .financialSituation:    return "My financial situation"
        case .advisorOrMentorInput:  return "Advice from an advisor or mentor"
        case .fieldOrJobNews:        return "News about the field"
        case .personalCircumstances: return "Personal circumstances"
        }
    }
}
