import SwiftUI

// Messages tab — launch-presentable placeholder (blueprint §3.13), extracted
// from App/MainTabView.swift and restyled with PDS on 2026-07-03.
//
// HONESTY CONSTRAINT: real conversations are not live. Nothing here may imply
// otherwise — the composer affordance is disabled and labeled, creator rows
// carry a "Soon" badge and no tap action, and no messaging backend exists.
// The shell search field still filters the creators you follow so the surface
// stays useful as a preview of who you'll be able to message.

struct StudentDMView: View {
    @ObservedObject var session: AppSession
    let topContentInset: CGFloat
    @Binding var searchQuery: String
    @State private var followedCreators: [FollowListEntry] = []

    private var filteredCreators: [FollowListEntry] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return followedCreators }
        return followedCreators.filter { creator in
            creator.displayName.localizedCaseInsensitiveContains(query) ||
            (creator.handle?.localizedCaseInsensitiveContains(query) ?? false) ||
            creator.subtitle.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        Text("Direct messages")
                            .font(PDS.TypeScale.screenTitle)
                            .foregroundStyle(AppPalette.ink)

                        PDSInlineNote(
                            text: "Private messaging isn't live yet. When it launches, conversations with trusted voices will start here.",
                            tone: .info
                        )

                        Button("New message") {}
                            .pdsButton(.secondary, fullWidth: false)
                            .disabled(true)
                            .accessibilityHint("Messaging is not available yet")
                    }

                    PDSEmptyState(
                        title: "No messages yet",
                        message: "Conversations with trusted voices will appear here.",
                        systemImage: "bubble.left.and.bubble.right"
                    )

                    if !followedCreators.isEmpty {
                        creatorList(
                            title: "People you follow",
                            eyebrow: "Ready when messaging launches",
                            entries: Array(followedCreators.prefix(5))
                        )
                    }
                } else if filteredCreators.isEmpty {
                    PDSEmptyState(
                        title: "No matches",
                        message: "No followed creators matched \u{201C}\(searchQuery)\u{201D}.",
                        systemImage: "magnifyingglass"
                    )
                } else {
                    creatorList(
                        title: "People you follow",
                        eyebrow: "Messaging coming soon",
                        entries: filteredCreators
                    )
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, topContentInset)
            .padding(.bottom, 120)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AppPalette.pageBackground)
        .task {
            guard let authUserID = session.currentAuthUserID else { return }
            let following = await session.fetchFollowingList(for: authUserID)
            followedCreators = following.filter { $0.kind == .creator }
        }
    }

    @ViewBuilder
    private func creatorList(title: String, eyebrow: String, entries: [FollowListEntry]) -> some View {
        VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
            PDSSectionHeader(title: title, eyebrow: eyebrow)

            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, creator in
                    PDSPersonRow(
                        displayName: creator.displayName,
                        handle: creator.handle,
                        subtitle: creator.subtitle,
                        isVerified: creator.isVerified
                    ) {
                        PDSStatusBadge(label: "Soon", tone: .neutral)
                    }

                    if index < entries.count - 1 {
                        PDSDivider(inset: 56)
                    }
                }
            }
        }
    }
}
