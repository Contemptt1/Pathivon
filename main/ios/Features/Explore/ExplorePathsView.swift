import SwiftUI

// Explore "Paths" mode (blueprint §3.7, Phase D10 — 2026-07-07).
// Exposes the Datacenter's approved occupation insights (bundled export,
// loaded fail-closed by OccupationInsightService) as browsable data rows.
// Hard rule from the blueprint risk list: every figure carries source +
// vintage, and a projection never renders without its caveat. If the
// artifact doesn't validate, this surface shows an honest empty state.

extension OccupationInsight: Identifiable, Hashable {
    var id: String { cipCode }

    // cipCode is unique per field in the export; hashing on it is consistent
    // with the synthesized Equatable (equal insights share a cipCode).
    func hash(into hasher: inout Hasher) {
        hasher.combine(cipCode)
    }
}

// MARK: — Pure catalog helpers (unit-tested in ExplorePathsCatalogTests)

enum ExplorePathsCatalog {
    static let searchResultLimit = 25
    static let relatedFieldLimit = 5
    static let anchorRowLimit = 3

    /// Search across field (CIP) titles and occupation titles. Empty or
    /// whitespace queries return nothing — Paths is search-first, not a
    /// 1,922-row scroll.
    static func search(
        _ query: String,
        in insights: [OccupationInsight],
        limit: Int = searchResultLimit
    ) -> [OccupationInsight] {
        let needle = OccupationInsightService.normalize(query)
        guard !needle.isEmpty else { return [] }
        var results: [OccupationInsight] = []
        for insight in insights {
            if OccupationInsightService.normalize(insight.cipTitle).contains(needle)
                || insight.occupations.contains(where: {
                    OccupationInsightService.normalize($0.title).contains(needle)
                }) {
                results.append(insight)
                if results.count == limit { break }
            }
        }
        return results
    }

    /// Fields in the same 2-digit CIP family as the anchor (e.g. 11.xxxx
    /// computing programs), excluding the anchor itself. Deterministic:
    /// sorted by title.
    static func related(
        to anchor: OccupationInsight,
        in insights: [OccupationInsight],
        limit: Int = relatedFieldLimit
    ) -> [OccupationInsight] {
        let family = familyKey(anchor.cipCode)
        guard !family.isEmpty else { return [] }
        return Array(
            insights
                .filter { familyKey($0.cipCode) == family && $0.cipCode != anchor.cipCode }
                .sorted { $0.cipTitle < $1.cipTitle }
                .prefix(limit)
        )
    }

    static func familyKey(_ cipCode: String) -> String {
        cipCode.split(separator: ".").first.map(String.init) ?? ""
    }

    /// Occupations worth a row: at least one cited figure. Sorted by
    /// employment (largest first, unknown last) so the biggest real labor
    /// markets lead.
    static func displayOccupations(for insight: OccupationInsight) -> [InsightOccupation] {
        insight.occupations
            .filter { $0.medianWage != nil || $0.projection?.growthPct != nil }
            .sorted { ($0.employment ?? -1) > ($1.employment ?? -1) }
    }

    /// "$48,690" — US-sourced dollars, so the format is fixed to en_US
    /// regardless of device locale.
    static func formattedWage(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "en_US")
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "$\(Int(value))"
    }

    /// "+3.1%" / "-14.6%" — explicit sign, one decimal.
    static func formattedGrowth(_ growthPct: Double?) -> String? {
        guard let growthPct else { return nil }
        return String(format: "%+.1f%%", growthPct)
    }

    /// One combined source + vintage line for a row, e.g.
    /// "BLS OEWS, May 2025 · BLS Employment Projections, 2024-34".
    static func sourceLine(for occupation: InsightOccupation) -> String {
        var parts: [String] = []
        if let wage = occupation.medianWage { parts.append(wage.sourceLabel) }
        if let projection = occupation.projection, projection.growthPct != nil {
            parts.append(projection.sourceLabel)
        }
        return parts.joined(separator: " · ")
    }

    /// Distinct projection caveats across a field's occupations (the export
    /// standardizes them, so this is normally one string — but never assume).
    static func caveats(for insight: OccupationInsight) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for occupation in insight.occupations {
            if let caveat = occupation.projection?.requiredCaveat,
               !caveat.isEmpty, seen.insert(caveat).inserted {
                result.append(caveat)
            }
        }
        return result
    }

    /// Distinct (label, url) source pairs for the detail view's Sources list.
    static func sourcePairs(for insight: OccupationInsight) -> [(label: String, url: String)] {
        var seen = Set<String>()
        var result: [(String, String)] = []
        for occupation in insight.occupations {
            if let wage = occupation.medianWage, seen.insert(wage.sourceLabel).inserted {
                result.append((wage.sourceLabel, wage.sourceUrl))
            }
            if let projection = occupation.projection, seen.insert(projection.sourceLabel).inserted {
                result.append((projection.sourceLabel, projection.sourceUrl))
            }
        }
        return result
    }
}

// MARK: — Paths mode content (lives under Explore's pinned header)

struct ExplorePathsSection: View {
    let insights: [OccupationInsight]
    let anchorSubject: String?
    let searchText: String
    @Binding var selectedField: OccupationInsight?

    var body: some View {
        if insights.isEmpty {
            PDSEmptyState(
                title: "Path data isn't available yet",
                message: "Sourced field data hasn't been loaded on this device. Nothing renders here without its citation.",
                systemImage: "chart.bar.doc.horizontal"
            )
        } else if !searchText.trimmingCharacters(in: .whitespaces).isEmpty {
            searchResults
        } else {
            browseHome
        }
    }

    private var anchorInsight: OccupationInsight? {
        guard let anchorSubject else { return nil }
        return OccupationInsightService.match(subject: anchorSubject, in: insights)
    }

    @ViewBuilder
    private var searchResults: some View {
        let results = ExplorePathsCatalog.search(searchText, in: insights)

        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: "Fields", eyebrow: "Results")

            if results.isEmpty {
                PDSEmptyState(
                    title: "No fields match yet",
                    message: "Try a broader field or occupation name — Paths covers \(insights.count) fields of study.",
                    systemImage: "magnifyingglass"
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, insight in
                        ExplorePathFieldRow(insight: insight) { selectedField = insight }
                        if index < results.count - 1 {
                            PDSDivider()
                        }
                    }
                }

                if results.count == ExplorePathsCatalog.searchResultLimit {
                    Text("Showing the first \(ExplorePathsCatalog.searchResultLimit) matches — keep typing to narrow.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var browseHome: some View {
        if let anchor = anchorInsight {
            VStack(alignment: .leading, spacing: PDS.Space.md) {
                PDSSectionHeader(title: anchor.cipTitle, eyebrow: "Your anchor")
                ExplorePathAnchorCard(insight: anchor) { selectedField = anchor }
            }

            let related = ExplorePathsCatalog.related(to: anchor, in: insights)
            if !related.isEmpty {
                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Related fields", eyebrow: "Same family")
                    VStack(spacing: 0) {
                        ForEach(Array(related.enumerated()), id: \.element.id) { index, insight in
                            ExplorePathFieldRow(insight: insight) { selectedField = insight }
                            if index < related.count - 1 {
                                PDSDivider()
                            }
                        }
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: PDS.Space.md) {
            PDSSectionHeader(title: "Browse", eyebrow: "All fields")
            Text(anchorInsight != nil
                ? "The field above is already matched to what you told us you're studying. Search all \(insights.count) fields to compare anything else — every figure cited to its source."
                : "Search \(insights.count) fields of study to see national wage and outlook data — every figure cited to its source.")
                .font(PDS.TypeScale.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: — Rows and cards

private struct ExplorePathFieldRow: View {
    let insight: OccupationInsight
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            PDSDataRow(
                title: insight.cipTitle,
                subtitle: occupationCountLabel(ExplorePathsCatalog.displayOccupations(for: insight).count),
                showsChevron: true
            )
        }
        .buttonStyle(.plain)
    }

    private func occupationCountLabel(_ count: Int) -> String {
        count == 1 ? "1 linked occupation · sourced" : "\(count) linked occupations · sourced"
    }
}

/// The anchor field as a quiet card: top occupations by employment, each a
/// two-line figure row, with the projection caveat note pinned under them.
private struct ExplorePathAnchorCard: View {
    let insight: OccupationInsight
    let onOpen: () -> Void

    var body: some View {
        let rows = Array(
            ExplorePathsCatalog.displayOccupations(for: insight)
                .prefix(ExplorePathsCatalog.anchorRowLimit)
        )
        let totalCount = ExplorePathsCatalog.displayOccupations(for: insight).count

        Button(action: onOpen) {
            PDSCard {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.socCode) { index, occupation in
                        ExplorePathOccupationRow(occupation: occupation)
                        if index < rows.count - 1 {
                            PDSDivider()
                        }
                    }

                    if rows.contains(where: { $0.projection?.growthPct != nil }) {
                        Text("Projections are BLS national trends, not guarantees of individual outcomes.")
                            .font(PDS.TypeScale.monoSmall)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, PDS.Space.md)
                    }

                    if totalCount > rows.count {
                        HStack(spacing: 2) {
                            Text("All \(totalCount) occupations")
                                .font(PDS.TypeScale.label)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(AppPalette.navy)
                        .padding(.top, PDS.Space.md)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// Two-line data row (X-Explore schedule-row pattern, de-branded): occupation
/// + source/vintage line on the left; right-aligned median wage and signed
/// growth. Only cited figures render — a missing citation means no number.
struct ExplorePathOccupationRow: View {
    let occupation: InsightOccupation

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: PDS.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(occupation.title)
                    .font(PDS.TypeScale.bodyStrong)
                    .foregroundStyle(AppPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)

                Text(ExplorePathsCatalog.sourceLine(for: occupation))
                    .font(PDS.TypeScale.monoSmall)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: PDS.Space.sm)

            VStack(alignment: .trailing, spacing: 2) {
                if let wage = occupation.medianWage {
                    Text(ExplorePathsCatalog.formattedWage(wage.value))
                        .font(PDS.TypeScale.mono)
                        .foregroundStyle(AppPalette.ink)
                }

                if let projection = occupation.projection,
                   let growth = ExplorePathsCatalog.formattedGrowth(projection.growthPct) {
                    Text("\(growth) · \(projection.period)")
                        .font(PDS.TypeScale.monoSmall)
                        .foregroundStyle(
                            (projection.growthPct ?? 0) < 0
                                ? PDS.Semantic.negative
                                : PDS.Semantic.positive
                        )
                }
            }
        }
        .padding(.vertical, 12)
    }
}

// MARK: — Field detail (pushed)

struct ExplorePathDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let insight: OccupationInsight

    var body: some View {
        let occupations = ExplorePathsCatalog.displayOccupations(for: insight)
        let caveats = ExplorePathsCatalog.caveats(for: insight)
        let sources = ExplorePathsCatalog.sourcePairs(for: insight)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: PDS.Space.xxl) {
                VStack(alignment: .leading, spacing: PDS.Space.sm) {
                    Text("Field of study".uppercased())
                        .font(PDS.TypeScale.label)
                        .tracking(PDS.TypeScale.eyebrowTracking)
                        .foregroundStyle(.secondary)

                    Text(insight.cipTitle)
                        .font(PDS.TypeScale.screenTitle)
                        .foregroundStyle(AppPalette.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("National wage and outlook data for occupations linked to this field.")
                        .font(PDS.TypeScale.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: PDS.Space.md) {
                    PDSSectionHeader(title: "Linked occupations", eyebrow: "Sourced data")

                    if occupations.isEmpty {
                        PDSEmptyState(
                            title: "No sourced figures",
                            message: "This field's linked occupations have no cited wage or outlook data in the current export.",
                            systemImage: "chart.bar.doc.horizontal"
                        )
                    } else {
                        PDSCard {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(occupations.enumerated()), id: \.element.socCode) { index, occupation in
                                    ExplorePathOccupationRow(occupation: occupation)
                                    if index < occupations.count - 1 {
                                        PDSDivider()
                                    }
                                }
                            }
                        }
                    }
                }

                if !caveats.isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        PDSSectionHeader(title: "About these projections", eyebrow: "Caveat")
                        ForEach(caveats, id: \.self) { caveat in
                            Text(caveat)
                                .font(PDS.TypeScale.monoSmall)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                if !sources.isEmpty {
                    VStack(alignment: .leading, spacing: PDS.Space.md) {
                        PDSSectionHeader(title: "Sources", eyebrow: "Provenance")
                        VStack(spacing: 0) {
                            ForEach(Array(sources.enumerated()), id: \.element.label) { index, source in
                                if let url = URL(string: source.url) {
                                    Link(destination: url) {
                                        PDSDataRow(
                                            title: source.label,
                                            subtitle: source.url,
                                            systemImage: "doc.text.magnifyingglass",
                                            showsChevron: true
                                        )
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    PDSDataRow(
                                        title: source.label,
                                        subtitle: source.url,
                                        systemImage: "doc.text.magnifyingglass"
                                    )
                                }
                                if index < sources.count - 1 {
                                    PDSDivider(inset: 40)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PDS.Space.screenH)
            .padding(.top, PDS.Space.lg)
            .padding(.bottom, PDS.Space.xxxl)
        }
        .navigationBarBackButtonHidden()
        .enablesInteractivePopGesture()
        .directoryBackButton(color: AppPalette.ink) { dismiss() }
        .screenBackground()
    }
}
