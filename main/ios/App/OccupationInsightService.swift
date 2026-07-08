import Foundation

// MARK: — Insight models (mirror the Datacenter export contract, schema v1)

struct InsightWageCitation: Codable, Equatable, Sendable {
    let value: Double
    let vintage: String
    let sourceId: String
    let sourceLabel: String
    let sourceUrl: String
    let recordId: String

    enum CodingKeys: String, CodingKey {
        case value
        case vintage
        case sourceId = "source_id"
        case sourceLabel = "source_label"
        case sourceUrl = "source_url"
        case recordId = "record_id"
    }
}

struct InsightProjection: Codable, Equatable, Sendable {
    let growthPct: Double?
    let period: String
    let vintage: String
    let sourceId: String
    let sourceLabel: String
    let sourceUrl: String
    let recordId: String
    let requiredCaveat: String

    enum CodingKeys: String, CodingKey {
        case growthPct = "growth_pct"
        case period
        case vintage
        case sourceId = "source_id"
        case sourceLabel = "source_label"
        case sourceUrl = "source_url"
        case recordId = "record_id"
        case requiredCaveat = "required_caveat"
    }
}

struct InsightOccupation: Codable, Equatable, Sendable {
    let socCode: String
    let title: String
    let employment: Double?
    let medianWage: InsightWageCitation?
    let projection: InsightProjection?

    enum CodingKeys: String, CodingKey {
        case socCode = "soc_code"
        case title
        case employment
        case medianWage = "median_wage"
        case projection
    }
}

struct OccupationInsight: Codable, Equatable, Sendable {
    let cipCode: String
    let cipTitle: String
    let occupations: [InsightOccupation]

    enum CodingKeys: String, CodingKey {
        case cipCode = "cip_code"
        case cipTitle = "cip_title"
        case occupations
    }
}

struct InsightExportMetadata: Codable, Sendable {
    let exportType: String
    let schemaVersion: Int
    let exportedAt: String
    let insightCount: Int
    let approvedForProduct: Bool
    let approvalRecord: String
    let stagedLocalOnly: Bool
    let liveInProduction: Bool

    enum CodingKeys: String, CodingKey {
        case exportType = "export_type"
        case schemaVersion = "schema_version"
        case exportedAt = "exported_at"
        case insightCount = "insight_count"
        case approvedForProduct = "approved_for_product"
        case approvalRecord = "approval_record"
        case stagedLocalOnly = "staged_local_only"
        case liveInProduction = "live_in_production"
    }
}

struct InsightExportFile: Codable, Sendable {
    let exportMetadata: InsightExportMetadata
    let insights: [OccupationInsight]

    enum CodingKeys: String, CodingKey {
        case exportMetadata = "export_metadata"
        case insights
    }
}

// MARK: — Load result

/// Never throws. Empty insights + diagnostics on any failure — the app renders
/// citation-less recommendations rather than uncited or unapproved numbers.
struct OccupationInsightLoadResult: Sendable {
    let insights: [OccupationInsight]
    let diagnostics: [String]

    static let empty = OccupationInsightLoadResult(insights: [], diagnostics: [])
}

// MARK: — Service

/// Loads the Datacenter insights bridge artifact. Read-only, Foundation-only,
/// no network. Follows the ProductBridgeActivation fail-closed pattern:
/// any gate failure rejects the WHOLE file — no partial data ever surfaces.
struct OccupationInsightService: Sendable {

    static let insightsRelPath = "data/product_app_bridge/insights/latest.json"

    #if DEBUG
    // DEBUG-only default: the staging file on this development machine.
    static let debugDefaultInsightsPath =
        "/Users/lukelemay/Documents/ProjectGrad/data/product_app_bridge/insights/latest.json"
    #endif

    /// The insights export bundled into the app.
    ///
    /// The Datacenter export (`data/product_app_bridge/insights/latest.json`)
    /// is added to the app target's Resources build phase by a *direct
    /// reference to the source of truth* — no copy is kept in the repo, so the
    /// bundled artifact can never silently drift from the export. Xcode copies
    /// it into the app bundle under its on-disk name, `latest.json`. The older
    /// `insights-latest.json` name is still accepted so an explicitly-renamed
    /// bundled copy also resolves. This is the path Release/device/TestFlight
    /// builds always take (no launch arg, no DEBUG path).
    static func bundledInsightsFileURL() -> URL? {
        Bundle.main.url(forResource: "latest", withExtension: "json")
            ?? Bundle.main.url(forResource: "insights-latest", withExtension: "json")
    }

    /// File resolution order (mirrors ProductBridgeActivation):
    ///   1. `-PathivonInsightsFile <abs-path>` launch argument (any build).
    ///   2. DEBUG-only: `debugDefaultInsightsPath`.
    ///   3. Bundle.main resource (`latest.json`, then `insights-latest.json`).
    static func resolveInsightsFileURL() -> URL? {
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-PathivonInsightsFile"), idx + 1 < args.count {
            let url = URL(fileURLWithPath: args[idx + 1])
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        #if DEBUG
        let debugURL = URL(fileURLWithPath: debugDefaultInsightsPath)
        if FileManager.default.fileExists(atPath: debugURL.path) { return debugURL }
        #endif
        return bundledInsightsFileURL()
    }

    /// Validation gates — every failure is a reason the whole file is refused.
    static func validate(file: InsightExportFile) -> [String] {
        var diagnostics: [String] = []
        let meta = file.exportMetadata

        if meta.exportType != "occupation-insights" {
            diagnostics.append("export_type is \(meta.exportType), expected occupation-insights")
        }
        if meta.schemaVersion != 1 {
            diagnostics.append("schema_version \(meta.schemaVersion) is not supported (expected 1)")
        }
        if meta.liveInProduction {
            diagnostics.append("live_in_production is true — staged insights may never claim production status")
        }
        if !meta.stagedLocalOnly {
            diagnostics.append("staged_local_only is false — unexpected for a bridge artifact")
        }

        // Founder gate: unapproved exports never surface. DEBUG builds may
        // bypass ONLY via an explicit launch argument, for visual verification.
        if !meta.approvedForProduct {
            var allowUnapproved = false
            #if DEBUG
            allowUnapproved = ProcessInfo.processInfo.arguments.contains("-PathivonAllowUnapprovedInsights")
            #endif
            if !allowUnapproved {
                diagnostics.append(
                    "approved_for_product is false — awaiting founder approval (see operations/approvals/). No number renders."
                )
            }
        }

        if file.insights.count != meta.insightCount {
            diagnostics.append("insight count mismatch: metadata says \(meta.insightCount), found \(file.insights.count)")
        }
        if file.insights.isEmpty {
            diagnostics.append("insights array is empty")
            return diagnostics
        }

        // Citation completeness: every number must arrive fully cited.
        var incomplete = 0
        for insight in file.insights {
            for occupation in insight.occupations {
                if let wage = occupation.medianWage,
                   wage.sourceLabel.isEmpty || wage.sourceUrl.isEmpty || wage.recordId.isEmpty || wage.vintage.isEmpty {
                    incomplete += 1
                }
                if let projection = occupation.projection,
                   projection.sourceLabel.isEmpty || projection.sourceUrl.isEmpty || projection.recordId.isEmpty
                    || projection.requiredCaveat.isEmpty {
                    incomplete += 1
                }
            }
        }
        if incomplete > 0 {
            diagnostics.append("\(incomplete) citation(s) missing source label/url/record id/caveat — file refused")
        }

        return diagnostics
    }

    /// Load and gate-check the insights artifact. All-or-nothing.
    static func loadInsights() -> OccupationInsightLoadResult {
        guard let fileURL = resolveInsightsFileURL() else {
            return OccupationInsightLoadResult(
                insights: [],
                diagnostics: ["Insights file not found. Set -PathivonInsightsFile <path> or add insights-latest.json to the bundle."]
            )
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            return OccupationInsightLoadResult(insights: [], diagnostics: ["Failed to read \(fileURL.path): \(error.localizedDescription)"])
        }
        let file: InsightExportFile
        do {
            file = try JSONDecoder().decode(InsightExportFile.self, from: data)
        } catch {
            return OccupationInsightLoadResult(insights: [], diagnostics: ["JSON decode failed: \(error.localizedDescription)"])
        }
        let diagnostics = validate(file: file)
        if !diagnostics.isEmpty {
            return OccupationInsightLoadResult(insights: [], diagnostics: diagnostics)
        }
        return OccupationInsightLoadResult(insights: file.insights, diagnostics: [])
    }

    // MARK: Matching

    /// Deterministic subject → insight match. Exact normalized title first,
    /// then prefix matches (shortest CIP title wins = the most general
    /// program). No fuzzy scoring — an ambiguous subject simply gets no
    /// citation rather than a guessed one.
    static func match(subject: String, in insights: [OccupationInsight]) -> OccupationInsight? {
        let needle = normalize(subject)
        guard !needle.isEmpty else { return nil }

        if let exact = insights.first(where: { normalize($0.cipTitle) == needle }) {
            return exact
        }
        let prefixMatches = insights
            .filter { normalize($0.cipTitle).hasPrefix(needle + " ") || normalize($0.cipTitle) == needle }
        return prefixMatches.min { $0.cipTitle.count < $1.cipTitle.count }
    }

    static func normalize(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "[^a-z0-9 ]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " +", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: DEBUG surface

    #if DEBUG
    /// Prints a load summary when `-PathivonInsightsDump` is in launch args.
    static func debugDumpIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-PathivonInsightsDump") else { return }
        let result = loadInsights()
        print("── OccupationInsightService dump ──")
        print("insights loaded: \(result.insights.count)")
        for diagnostic in result.diagnostics { print("diagnostic: \(diagnostic)") }
        if let cs = match(subject: "Computer Science", in: result.insights),
           let top = cs.occupations.first {
            print("sample: \(cs.cipTitle) → \(top.title) median \(top.medianWage?.value ?? 0) [\(top.medianWage?.sourceLabel ?? "-")]")
        }
        print("───────────────────────────────────")
    }
    #endif
}
