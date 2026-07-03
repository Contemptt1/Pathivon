import SwiftUI

// Shared feed interaction controls, extracted verbatim from HomeView.swift
// (2026-07-02 structure pass). Used by Home, Explore, post detail, and the
// public profiles.

struct FollowPillButton: View {
    let isFollowing: Bool
    let count: Int
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            HStack(spacing: 6) {
                Text(isFollowing ? "Following" : "Follow")
                    .font(.caption.weight(.semibold))
                Text("\(count)")
                    .font(.caption)
            }
            .foregroundStyle(isFollowing ? AppPalette.navy : AppPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isFollowing ? AppPalette.navy.opacity(0.12) : AppPalette.surfaceRaised)
            .clipShape(Capsule())
        }
    }
}

struct SaveIconButton: View {
    let isSaved: Bool
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isSaved ? AppPalette.navy : .secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
        }
    }
}

struct CommentsPillButton: View {
    let count: Int
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            HStack(spacing: 6) {
                Image(systemName: "bubble.right")
                    .font(.system(size: 12, weight: .semibold))
                Text("\(count)")
                    .font(.caption)
            }
            .foregroundStyle(AppPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppPalette.surfaceRaised)
            .clipShape(Capsule())
        }
    }
}

struct ReactionPillButton: View {
    let systemImage: String
    let count: Int
    let isSelected: Bool
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "\(systemImage).fill" : systemImage)
                    .font(.system(size: 12, weight: .semibold))
                Text("\(count)")
                    .font(.caption)
            }
            .foregroundStyle(isSelected ? AppPalette.navy : AppPalette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isSelected ? AppPalette.navy.opacity(0.12) : AppPalette.surfaceRaised)
            .clipShape(Capsule())
        }
    }
}

struct BlockIconButton: View {
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            Image(systemName: "hand.raised.slash")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
        }
    }
}

struct PreciseTapButton<Label: View>: View {
    let interactionLocked: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        label()
            .contentShape(Rectangle())
            .accessibilityAddTraits(.isButton)
            .onTapGesture {
                guard !interactionLocked else { return }
                action()
            }
    }
}

struct ReportIconButton: View {
    var interactionLocked: Bool = false
    let action: () -> Void

    var body: some View {
        PreciseTapButton(interactionLocked: interactionLocked, action: action) {
            Image(systemName: "flag")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(AppPalette.surfaceRaised)
                .clipShape(Circle())
        }
    }
}

struct DashboardDivider: View {
    var body: some View {
        Rectangle()
            .fill(AppPalette.line)
            .frame(height: 1)
            .padding(.leading, 36)
    }
}
