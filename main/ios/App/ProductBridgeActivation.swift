// Stage 10: Product App Activation — local data layer for Stage 9 bridge artifacts.
//
// Foundation-only. No SwiftUI, no UIKit, no Supabase.
// Reads bridge JSON from disk (or Bundle), validates, and exposes typed records.
//
// Invariants:
// - Never writes to disk, Supabase, or any external service.
// - Never changes recommendation, simulator, or Supabase lookup behavior.
// - Always returns empty + diagnostics on failure; never throws to callers.
// - Records decoded here are staged/local only. isLiveProduction is always false.
// - DEBUG-only paths are wrapped in #if DEBUG and never compile into release builds.
// - The hardcoded staging path below is a DEBUG-only constant; it does not ship.
//
// Compile for standalone headless validation (all platforms):
//   swiftc -D PRODUCT_BRIDGE_CLI ProductBridgeActivation.swift -o /tmp/bridgecli
//   /tmp/bridgecli /path/to/product_app_bridge/programs/university-of-texas-at-austin/latest.json

import Foundation

// MARK: — Bridge file Codable models

/// Mirrors `bridge_metadata` in the Stage 9 bridge JSON.
struct BridgeMetadata: Codable, Sendable {
    let stage: Int
    let recordCount: Int
    let institutionName: String
    let approvedForProduct: Bool
    let notYetInProductApp: Bool
    let bridgedButNotLive: Bool
    let liveInProduction: Bool

    enum CodingKeys: String, CodingKey {
        case stage
        case recordCount = "record_count"
        case institutionName = "institution_name"
        case approvedForProduct = "approved_for_product"
        case notYetInProductApp = "not_yet_in_product_app"
        case bridgedButNotLive = "bridged_but_not_live"
        case liveInProduction = "live_in_production"
    }
}

/// Mirrors `institution_metadata` in the Stage 9 bridge JSON.
struct BridgeInstitutionMetadata: Codable, Sendable {
    let institutionName: String
    let institutionSlug: String
    let unitId: String
    let catalogUrl: String
    let catalogYear: String

    enum CodingKeys: String, CodingKey {
        case institutionName = "institution_name"
        case institutionSlug = "institution_slug"
        case unitId = "unit_id"
        case catalogUrl = "catalog_url"
        case catalogYear = "catalog_year"
    }
}

/// Mirrors a single record in the Stage 9 bridge JSON.
/// Provenance and safety fields are preserved verbatim.
struct BridgedProgramRecord: Codable, Sendable {
    let programRecordId: String
    let institutionName: String
    let institutionSlug: String
    let unitId: String
    let catalogYear: String
    let programName: String
    let programType: String
    let degreeLevel: String
    let department: String
    let college: String
    let sourceUrl: String             // always non-empty (gate-checked)
    let evidenceText: String
    let approvalRecordPath: String
    let exportFilePath: String
    let importedAt: String
    let approvedForProduct: Bool      // always true (gate-checked)
    let notYetInProductApp: Bool      // always true at Stage 9

    enum CodingKeys: String, CodingKey {
        case programRecordId = "program_record_id"
        case institutionName = "institution_name"
        case institutionSlug = "institution_slug"
        case unitId = "unit_id"
        case catalogYear = "catalog_year"
        case programName = "program_name"
        case programType = "program_type"
        case degreeLevel = "degree_level"
        case department
        case college
        case sourceUrl = "source_url"
        case evidenceText = "evidence_text"
        case approvalRecordPath = "approval_record_path"
        case exportFilePath = "export_file_path"
        case importedAt = "imported_at"
        case approvedForProduct = "approved_for_product"
        case notYetInProductApp = "not_yet_in_product_app"
    }
}

/// Top-level bridge file structure.
struct ProductBridgeFile: Codable, Sendable {
    let bridgeMetadata: BridgeMetadata
    let institutionMetadata: BridgeInstitutionMetadata
    let records: [BridgedProgramRecord]

    enum CodingKeys: String, CodingKey {
        case bridgeMetadata = "bridge_metadata"
        case institutionMetadata = "institution_metadata"
        case records
    }
}

// MARK: — Load result

/// Returned by `ProductBridgeActivationService.loadBridge(slug:)`.
/// Never throws. Empty records + diagnostics on any failure.
struct ProductBridgeLoadResult: Sendable {
    /// The decoded records, or empty if validation failed or file missing.
    let records: [BridgedProgramRecord]
    /// Matches `bridge_metadata.record_count` on success; 0 on failure.
    let recordCount: Int
    /// Institution name from bridge_metadata, or "" on failure.
    let institutionName: String
    /// Human-readable diagnostics (non-empty only when something is wrong or gated).
    let diagnostics: [String]
    /// Always true — data is staged/local only.
    let isStagedLocal: Bool
    /// Always false — data is never production-live at Stage 9/10.
    let isLiveProduction: Bool

    static let empty = ProductBridgeLoadResult(
        records: [],
        recordCount: 0,
        institutionName: "",
        diagnostics: [],
        isStagedLocal: true,
        isLiveProduction: false
    )
}

// MARK: — Service

/// Stage 10 local data layer. Read-only. Foundation-only. No network calls.
///
/// Use `loadBridge(slug:)` to load a Stage 9 bridge artifact and get typed records.
/// Returns empty + diagnostics on any failure — never throws.
///
/// Wire the DEBUG dump via `debugDumpIfRequested()` from AppSession init (DEBUG only).
struct ProductBridgeActivationService: Sendable {

    // MARK: Internal constants

    /// Relative path of the bridge programs dir inside the product app repo.
    static let bridgeProgramsRelPath = "data/product_app_bridge/programs"

    // DEBUG-only default: the staging dir on this development machine.
    // This constant is stripped from release builds by the #if DEBUG guard.
    #if DEBUG
    static let debugDefaultBridgeDir =
        "/Users/lukelemay/Documents/ProjectGrad/data/product_app_bridge/programs"
    #endif

    // MARK: Public API

    /// Load and validate the bridge artifact for a given institution slug.
    ///
    /// File resolution order:
    ///   1. `-PathivonBridgeDir <abs-path>` launch argument (any build).
    ///   2. DEBUG-only: `debugDefaultBridgeDir` constant.
    ///   3. Bundle.main resource (if a bridge JSON was added to the bundle).
    ///
    /// Returns empty result with diagnostics on any failure. Never throws.
    static func loadBridge(slug: String) -> ProductBridgeLoadResult {
        guard let fileURL = resolveBridgeFileURL(slug: slug) else {
            return ProductBridgeLoadResult(
                records: [],
                recordCount: 0,
                institutionName: "",
                diagnostics: ["Bridge file not found for slug '\(slug)'. " +
                    "Set -PathivonBridgeDir <path> launch arg or add to Bundle."],
                isStagedLocal: true,
                isLiveProduction: false
            )
        }

        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            return ProductBridgeLoadResult(
                records: [],
                recordCount: 0,
                institutionName: "",
                diagnostics: ["Failed to read bridge file at \(fileURL.path): \(error.localizedDescription)"],
                isStagedLocal: true,
                isLiveProduction: false
            )
        }

        let bridgeFile: ProductBridgeFile
        do {
            bridgeFile = try JSONDecoder().decode(ProductBridgeFile.self, from: data)
        } catch {
            return ProductBridgeLoadResult(
                records: [],
                recordCount: 0,
                institutionName: "",
                diagnostics: ["JSON decode failed for \(fileURL.lastPathComponent): \(error.localizedDescription)"],
                isStagedLocal: true,
                isLiveProduction: false
            )
        }

        // Run all validation gates.
        let diagnostics = validate(bridgeFile: bridgeFile)
        if !diagnostics.isEmpty {
            return ProductBridgeLoadResult(
                records: [],
                recordCount: 0,
                institutionName: bridgeFile.bridgeMetadata.institutionName,
                diagnostics: diagnostics,
                isStagedLocal: true,
                isLiveProduction: false
            )
        }

        return ProductBridgeLoadResult(
            records: bridgeFile.records,
            recordCount: bridgeFile.records.count,
            institutionName: bridgeFile.bridgeMetadata.institutionName,
            diagnostics: [],
            isStagedLocal: true,
            isLiveProduction: false
        )
    }

    // MARK: DEBUG surface

    /// Prints a decode summary to the console when `-PathivonBridgeDump` is in launch args.
    /// Compiled into DEBUG builds only. Safe to call from AppSession init.
    /// Consistent with existing -PathivonDebug* hook convention.
    #if DEBUG
    static func debugDumpIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("-PathivonBridgeDump") else { return }
        let slug = "university-of-texas-at-austin"
        let result = loadBridge(slug: slug)
        print("[Stage10] ProductBridgeActivation — slug: \(slug)")
        print("[Stage10]   institution: \(result.institutionName.isEmpty ? "(none)" : result.institutionName)")
        print("[Stage10]   decoded records: \(result.records.count)")
        print("[Stage10]   isStagedLocal: \(result.isStagedLocal)")
        print("[Stage10]   isLiveProduction: \(result.isLiveProduction)")
        if result.diagnostics.isEmpty {
            print("[Stage10]   ✓ all gates passed")
        } else {
            for d in result.diagnostics {
                print("[Stage10]   ✗ \(d)")
            }
        }
    }
    #endif

    // MARK: Private helpers

    private static func resolveBridgeFileURL(slug: String) -> URL? {
        // 1. Launch arg override: -PathivonBridgeDir /abs/path
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-PathivonBridgeDir"), args.indices.contains(idx + 1) {
            let dir = args[idx + 1]
            let url = URL(fileURLWithPath: dir).appendingPathComponent(slug).appendingPathComponent("latest.json")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }

        // 2. DEBUG-only default staging dir.
        #if DEBUG
        let debugURL = URL(fileURLWithPath: debugDefaultBridgeDir)
            .appendingPathComponent(slug)
            .appendingPathComponent("latest.json")
        if FileManager.default.fileExists(atPath: debugURL.path) { return debugURL }
        #endif

        // 3. Bundle resource (fallback; we don't bundle a copy by default).
        if let bundleURL = Bundle.main.url(forResource: "bridge-\(slug)", withExtension: "json") {
            return bundleURL
        }

        return nil
    }

    /// Runs all Stage 10 validation gates on a decoded bridge file.
    /// Returns an array of diagnostic strings; empty array = all gates passed.
    static func validate(bridgeFile: ProductBridgeFile) -> [String] {
        var diagnostics: [String] = []
        let meta = bridgeFile.bridgeMetadata

        // Gate 1: stage must be 9
        if meta.stage != 9 {
            diagnostics.append("bridge_metadata.stage is \(meta.stage), expected 9")
        }

        // Gate 2: institution name must be present
        if meta.institutionName.trimmingCharacters(in: .whitespaces).isEmpty {
            diagnostics.append("bridge_metadata.institution_name is empty")
        }

        // Gate 3: records must be present
        if bridgeFile.records.isEmpty {
            diagnostics.append("records array is empty")
            return diagnostics          // cannot validate individual records
        }

        // Gate 4: record count must match metadata
        if bridgeFile.records.count != meta.recordCount {
            diagnostics.append(
                "record count mismatch: metadata says \(meta.recordCount), " +
                "found \(bridgeFile.records.count)"
            )
        }

        // Gate 5: live_in_production must be false (never treat staged data as live)
        if meta.liveInProduction {
            diagnostics.append(
                "live_in_production is true — bridge data may not be treated as " +
                "production-live at Stage 10. Separate promotion required."
            )
        }

        // Gate 6 & 7: every record must be approved and have a source_url
        var unapproved = 0
        var missingSourceUrl = 0
        for record in bridgeFile.records {
            if !record.approvedForProduct { unapproved += 1 }
            if record.sourceUrl.trimmingCharacters(in: .whitespaces).isEmpty { missingSourceUrl += 1 }
        }
        if unapproved > 0 {
            diagnostics.append("\(unapproved) record(s) missing approved_for_product: true")
        }
        if missingSourceUrl > 0 {
            diagnostics.append("\(missingSourceUrl) record(s) missing source_url")
        }

        return diagnostics
    }
}

// MARK: — CLI entry (swiftc -D PRODUCT_BRIDGE_CLI only)
// Compile with: swiftc -parse-as-library -D PRODUCT_BRIDGE_CLI ProductBridgeActivation.swift -o /tmp/bridgecli
// Usage: /tmp/bridgecli /path/to/latest.json
//
// -parse-as-library is required when using @main with swiftc (without it, swiftc treats
// the file as a top-level script which conflicts with @main). Xcode always passes this
// flag implicitly for app-target source files, which is why the Xcode build is unaffected.
//
// Wrapped in @main struct so code is inside a function body (required for module builds;
// avoids "Expressions are not allowed at the top level" in Xcode). When compiled standalone
// by swiftc with -parse-as-library -D PRODUCT_BRIDGE_CLI, the struct's @main drives execution.

#if PRODUCT_BRIDGE_CLI
@main
struct BridgeCLI {
    static func main() {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            fputs("Usage: bridgecli <path-to-bridge-latest.json>\n", stderr)
            exit(1)
        }

        let path = args[1]
        let url = URL(fileURLWithPath: path)

        let rawData: Data
        do {
            rawData = try Data(contentsOf: url)
        } catch {
            fputs("Error reading \(path): \(error.localizedDescription)\n", stderr)
            exit(2)
        }

        let bridgeFile: ProductBridgeFile
        do {
            bridgeFile = try JSONDecoder().decode(ProductBridgeFile.self, from: rawData)
        } catch {
            fputs("JSON decode error: \(error.localizedDescription)\n", stderr)
            exit(3)
        }

        let diagnostics = ProductBridgeActivationService.validate(bridgeFile: bridgeFile)

        print("=== Stage 10 Bridge Activation — Decode Result ===")
        print("  institution:     \(bridgeFile.bridgeMetadata.institutionName)")
        print("  stage:           \(bridgeFile.bridgeMetadata.stage)")
        print("  record_count:    \(bridgeFile.bridgeMetadata.recordCount)")
        print("  decoded records: \(bridgeFile.records.count)")
        print("  approved:        \(bridgeFile.bridgeMetadata.approvedForProduct)")
        print("  live_in_prod:    \(bridgeFile.bridgeMetadata.liveInProduction)")
        print("  staged/local:    true")

        if diagnostics.isEmpty {
            print("  validation:      ✓ all gates passed")
        } else {
            print("  validation:      ✗ FAILED")
            for d in diagnostics {
                print("    - \(d)")
            }
            exit(4)
        }

        if let first = bridgeFile.records.first {
            print("  sample record:   \(first.programName) (\(first.programType), \(first.degreeLevel))")
            print("  source_url:      \(first.sourceUrl)")
        }
    }
}
#endif
