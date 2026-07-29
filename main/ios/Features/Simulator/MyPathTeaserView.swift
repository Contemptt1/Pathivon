import SwiftUI

// MARK: - Free-tier sample teaser (simulator remodel S5-B, plan §7·a)
//
// What a free user sees when they open Path Finder without access: a FULLY
// WORKED example dashboard for a clearly labeled fictional student in their own
// interest area, then a plain ledger of what Plus unlocks and the Plus entry
// point.
//
// HONESTY INVARIANTS (do not relax without a claims review):
//   • NOTHING IS BLURRED, redacted, or fake-locked. There is no padlock, no
//     "unlock to reveal", no obscured number. The sample is shown in full,
//     because showing the real thing IS the pitch.
//   • THE SAMPLE IS NEVER PRESENTED AS THE VIEWER'S RESULT. The banner is
//     pinned above the scroll, so the "Sample · {name} · {field} · {standing}"
//     frame stays on screen for every inch of the dashboard — it cannot scroll
//     out from under the match meter. A second, explicit line under the read's
//     ledger heading repeats it in words.
//   • THE MATCH % BELONGS TO THE SAMPLE STUDENT. It is computed by the real
//     engine from her answers (`MyPathSamplePersona.read`), and the banner says
//     whose it is.
//   • NOTHING IS PROMISED THAT CAN'T HAPPEN. While `PaywallConfig.
//     purchasesEnabled` is false there is nothing to buy, so the entry point is
//     worded as "see what Plus includes", not "upgrade" / "subscribe", and the
//     ledger says plainly that Plus isn't for sale yet. The destination is the
//     existing `PaywallView`, which renders its own honest pricing-not-final
//     state — no purchase is ever initiated from here.
//   • The engine is a deterministic, cited scoring model. Copy here never calls
//     it AI, never predicts an outcome, and never guarantees anything.
struct MyPathTeaserView: View {
    @ObservedObject var session: AppSession
    var topContentInset: CGFloat = 56

    /// The Plus entry point. Pushed, never purchased — `PaywallView` owns the
    /// (currently dark) purchase state machine and renders its own honest
    /// "pricing not final" card. Uses the `isPresented:` push idiom the
    /// dashboard's drill-down already uses.
    @State private var showingPaywall = false

    /// The fictional student shown, resolved from the viewer's own interest
    /// capture (default persona when unknown) — plan §7·a.
    private var persona: MyPathSamplePersona {
        MyPathSampleCast.persona(
            for: MyPathSampleCast.cluster(
                forSeed: session.feedInterestSeed,
                profile: session.profile,
                insights: session.explorePathInsights
            )
        )
    }

    /// The sample read, computed live by the real engine on the persona's
    /// inputs. No fixture, no cached numbers.
    private var read: MyPathRead {
        persona.read(engine: session.myPathEngine, insights: session.explorePathInsights)
    }

    var body: some View {
        let persona = self.persona
        VStack(spacing: 0) {
            sampleBanner(persona)
            MyPathDashboardView(
                session: session,
                read: read,
                firstName: persona.name,
                anchorType: .major,
                isReveal: false,
                debugScrollTarget: debugLedgerScrollTarget,
                sampleStudentName: persona.name,
                footer: AnyView(plusSection(persona))
            )
        }
        .padding(.top, topContentInset)
        .screenBackground()
        .navigationDestination(isPresented: $showingPaywall) {
            PaywallView()
        }
        #if DEBUG
        // Screenshot-only: `xcrun simctl` can't drive a tap, so this triggers
        // the SAME state change the button does, verifying the entry point
        // actually lands on the paywall. Never compiled into release.
        .task {
            if ProcessInfo.processInfo.arguments.contains("-PathivonDebugMyPathTeaserPaywall") {
                showingPaywall = true
            }
        }
        #endif
    }

    // MARK: Persistent sample framing
    //
    // Pinned OUTSIDE the dashboard's ScrollView on purpose: the frame has to
    // stay visible the whole time the sample is on screen, not scroll away
    // above the match meter.
    private func sampleBanner(_ persona: MyPathSamplePersona) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs) {
            // S6-A (Dynamic Type): the badge and the "who" line shared one row
            // with `lineLimit(1)`, so at accessibility sizes the student's name,
            // field and standing truncated to an ellipsis — the exact words that
            // make the sample framing legible were the first thing to go. They
            // now stack and wrap rather than truncate. `ViewThatFits` leaves the
            // shipped single-row layout untouched at ordinary sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PDS.Space.sm) {
                    sampleBadge
                    sampleWhoLine(persona)
                    Spacer(minLength: 0)
                }
                VStack(alignment: .leading, spacing: PDS.Space.xs) {
                    sampleBadge
                    sampleWhoLine(persona)
                }
            }
            // Pronoun-free on purpose — the cast isn't all one gender, and the
            // name doing the work is what makes the framing unmistakable.
            Text("A made-up student, not you. Every number below is \(persona.name)'s, scored on \(persona.name)'s answers.")
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PDS.Space.screenH)
        .padding(.vertical, PDS.Space.md)
        .background(AppPalette.surfaceSolid)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(AppPalette.line)
                .frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Sample read for \(persona.name), a fictional \(persona.standing.lowercased()) studying \(persona.fieldLabel). Not your result.")
        // S6-A: mark it a header so it also appears in VoiceOver's heading
        // rotor, and pin it to the front of the traversal order. It is the first
        // child of the outer VStack already, but sort priority makes that
        // explicit rather than incidental — the framing has to be the first
        // thing announced on this screen, ahead of any number below it.
        .accessibilityAddTraits(.isHeader)
        .accessibilitySortPriority(1)
    }

    private var sampleBadge: some View {
        Text("SAMPLE")
            .font(PDS.TypeScale.label)
            .tracking(PDS.TypeScale.eyebrowTracking)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(AppPalette.navy)
            )
    }

    private func sampleWhoLine(_ persona: MyPathSamplePersona) -> some View {
        Text("\(persona.name) · \(persona.fieldLabel) · \(persona.standing)")
            .font(PDS.TypeScale.bodyStrong)
            .foregroundStyle(AppPalette.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The Plus ledger + entry point (below the sample)

    private func plusSection(_ persona: MyPathSamplePersona) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.lg) {
            PDSDivider()

            VStack(alignment: .leading, spacing: PDS.Space.sm) {
                PDSSectionHeader(title: "What Plus unlocks", eyebrow: "Pathivon Plus")
                Text("That was \(persona.name)'s read — a sample, start to finish. Plus runs the same interview and the same engine on your answers.")
                    .font(PDS.TypeScale.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                PDSDataRow(
                    title: "Your own read",
                    subtitle: "A guided interview about your path, scored by the same engine on the same cited data.",
                    systemImage: "person.crop.circle"
                )
                PDSDivider(inset: 40)
                PDSDataRow(
                    title: "A dashboard that stays",
                    subtitle: "Your read lives on this tab and updates as your field's data and your answers change.",
                    systemImage: "square.stack"
                )
                PDSDivider(inset: 40)
                PDSDataRow(
                    title: "Milestone check-ins",
                    subtitle: "A short check-in at the few points in the year when plans actually shift. Skipping one costs you nothing.",
                    systemImage: "calendar"
                )
                PDSDivider(inset: 40)
                PDSDataRow(
                    title: "Your confidence trend",
                    // Claims review 2026-07-29: "confidence," not "read" — a
                    // check-in never moves the match %, and the trend module's
                    // own caption ("your words, not the match number") says so.
                    subtitle: "Each check-in adds a point, so you can see how your confidence has moved over time.",
                    systemImage: "chart.line.uptrend.xyaxis"
                )
            }

            entryPoint
        }
        .id("plus")
    }

    /// DEBUG screenshot aid only: `xcrun simctl` can't drive a scroll gesture,
    /// so this scrolls the below-the-fold Plus ledger into a headless capture.
    /// Inert in release; never affects a real user's scroll position.
    private var debugLedgerScrollTarget: String? {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-PathivonDebugMyPathTeaserLedger") ? "plus" : nil
        #else
        return nil
        #endif
    }

    @ViewBuilder private var entryPoint: some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm) {
            Button {
                showingPaywall = true
            } label: {
                Text(PaywallConfig.purchasesEnabled ? "See Plus plans" : "See what Plus includes")
            }
            .pdsButton(.primary)

            Text(PaywallConfig.purchasesEnabled
                 ? "Plus never changes what the engine tells you — only how much of it you get."
                 : "Plus isn't on sale yet — pricing hasn't been announced. This is what's planned, so you can judge it early.")
                .font(PDS.TypeScale.label)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
