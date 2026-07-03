import SwiftUI

// Settings hub building blocks, extracted from ProfileView.swift
// (2026-07-02 structure pass, blueprint §3.12) and moved onto PDS in the
// same-day visual pass: rows render through PDSSettingsRow, search through
// PDSSearchBar, and the status banner uses the PDS warning semantic.

struct SettingsItem: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let value: String?
    let systemImage: String
    /// When set, the trailing value renders as a PDSStatusBadge in this tone.
    var badgeTone: PDSStatusBadge.Tone? = nil
    var isDestructive = false
    var action: (() -> Void)? = nil
}

struct SettingsStatusBanner: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: PDS.Space.xs + 2) {
            HStack(spacing: PDS.Space.xs + 2) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(PDS.Semantic.warning)
                Text(title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
            }

            Text(detail)
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 14)
        .padding(.leading, 14)
        .padding(.trailing, PDS.Space.xs)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(PDS.Semantic.warning)
                .frame(width: 3)
        }
        .overlay(alignment: .bottom) {
            PDSDivider()
        }
        .accessibilityElement(children: .combine)
    }
}

struct SettingsSearchBar: View {
    @Binding var text: String

    var body: some View {
        PDSSearchBar(text: $text, placeholder: "Search settings")
    }
}

struct SettingsGroup: View {
    let title: String
    let items: [SettingsItem]

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: PDS.Space.sm + 2) {
                Text(title.uppercased())
                    .font(PDS.TypeScale.label)
                    .tracking(PDS.TypeScale.eyebrowTracking)
                    .foregroundStyle(.secondary)

                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        SettingsRow(item: item)

                        if index < items.count - 1 {
                            PDSDivider(inset: 36)
                        }
                    }
                }
            }
        }
    }
}

struct SettingsRow: View {
    let item: SettingsItem

    var body: some View {
        PDSSettingsRow(
            title: item.title,
            subtitle: item.subtitle,
            value: item.value,
            badgeTone: item.badgeTone,
            systemImage: item.systemImage,
            isDestructive: item.isDestructive,
            action: item.action
        )
    }
}
