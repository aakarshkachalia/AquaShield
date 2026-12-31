//
//  UtilityQuality.swift
//  AquaShield
//
//  What's publicly known about each North Carolina community water system, bundled in the app
//  (UtilityQuality.json, built by DataPipeline/build_utility_quality.py from EPA SDWIS and UCMR 5, plus values
//  copied by hand from a utility's own report). Lookups are instant, work offline and send nothing anywhere.
//

import Foundation

nonisolated struct UtilityQualityData: Codable, Sendable {
    struct Source: Codable, Sendable, Hashable {
        let name: String
        let url: String
    }

    /// Lead or copper 90th percentile from the utility's home sampling.
    struct NinetiethPercentile: Codable, Sendable, Hashable {
        let value: Double
        let unit: String
        let periodStart: String?
        let periodEnd: String?
    }

    /// One UCMR 5 contaminant: samples taken 2023–2025 at the utility's entry points.
    struct UCMRResult: Codable, Sendable, Hashable {
        let id: String
        let unit: String
        let samples: Int
        let detects: Int
        let max: Double?
        let averageDetected: Double?
        /// Average over every sample, non-detects as zero.
        let average: Double?
        let lastSample: String
    }

    struct Violation: Codable, Sendable, Hashable, Identifiable {
        let id: String
        let rule: String
        let contaminant: String?
        let category: String
        let begin: String
        let end: String?
        let resolved: String?
        /// Tier 1 public notice: the utility had to tell customers within 24 hours.
        let tier1: Bool
    }

    /// Values copied by hand from the utility's own Consumer Confidence Report.
    struct CCR: Codable, Sendable, Hashable {
        struct Row: Codable, Sendable, Hashable {
            let id: String
            let unit: String
            /// One average per treatment plant, in `plants` order.
            let values: [Double]
        }
        let title: String
        let dataYear: Int
        let url: String
        let lastVerified: String
        let plants: [String]
        let disinfectant: String?
        let rows: [Row]
        let notDetected: [String]
    }

    struct System: Codable, Sendable, Hashable {
        let name: String
        let population: Int
        let sourceWater: String?
        let phone: String?
        let zips: [String]
        let lead90: NinetiethPercentile?
        let copper90: NinetiethPercentile?
        let ucmr5: [UCMRResult]
        let violations: [Violation]
        let ccr: CCR?
    }

    let built: String
    let violationsSince: String
    let sources: [Source]
    let systems: [String: System]
}

/// One utility, ready to show.
nonisolated struct UtilityEntry: Sendable, Hashable, Identifiable {
    let pwsid: String
    let system: UtilityQualityData.System
    var id: String { pwsid }

    /// "CARY, TOWN OF" → "Town of Cary"; "RALEIGH, CITY OF" → "City of Raleigh".
    var displayName: String {
        let raw = system.name.trimmingCharacters(in: .whitespaces)
        let parts = raw.components(separatedBy: ", ")
        if parts.count == 2, ["TOWN OF", "CITY OF", "VILLAGE OF", "COUNTY OF"].contains(parts[1].uppercased()) {
            return "\(parts[1].capitalized.replacingOccurrences(of: " Of", with: " of")) \(parts[0].capitalized)"
        }
        return raw.capitalized
    }

    var hasResults: Bool {
        system.lead90 != nil || system.copper90 != nil || !system.ucmr5.isEmpty || system.ccr != nil
    }
}

nonisolated enum UtilityQuality {
    /// Parsed once on first use. Nil only if the bundled file is missing (a build problem).
    static let bundled: UtilityQualityData? = load()

    static func load(bundle: Bundle = .main) -> UtilityQualityData? {
        guard let url = bundle.url(forResource: "UtilityQuality", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(UtilityQualityData.self, from: data)
    }

    static func entry(pwsid: String, in data: UtilityQualityData? = bundled) -> UtilityEntry? {
        data?.systems[pwsid].map { UtilityEntry(pwsid: pwsid, system: $0) }
    }

    /// Utilities that serve a 5-digit ZIP (from EPA's UCMR 5 ZIP table), largest first.
    static func entries(zip: String, in data: UtilityQualityData? = bundled) -> [UtilityEntry] {
        let zip = zip.trimmingCharacters(in: .whitespaces)
        guard isZIP(zip), let data else { return [] }
        return data.systems.filter { $0.value.zips.contains(zip) }
            .map { UtilityEntry(pwsid: $0.key, system: $0.value) }
            .sorted { $0.system.population > $1.system.population }
    }

    /// Utilities whose service area contains a point, best match first (boundaries drawn by the utility, then size).
    static func entries(latitude: Double, longitude: Double, index: WaterSystemIndex?,
                        in data: UtilityQualityData? = bundled) -> [UtilityEntry] {
        guard let index else { return [] }
        return index.systems(containingLatitude: latitude, longitude: longitude).compactMap { area in
            entry(pwsid: area.pwsid, in: data)
        }
    }

    /// Search by name, for typing the utility from a water bill.
    static func entries(nameContaining text: String, in data: UtilityQualityData? = bundled) -> [UtilityEntry] {
        let query = text.trimmingCharacters(in: .whitespaces)
        guard query.count >= 3, let data else { return [] }
        return data.systems.filter { $0.value.name.localizedCaseInsensitiveContains(query) }
            .map { UtilityEntry(pwsid: $0.key, system: $0.value) }
            .sorted { $0.system.population > $1.system.population }
            .prefix(20).map { $0 }
    }

    static func isZIP(_ text: String) -> Bool {
        text.count == 5 && text.allSatisfy(\.isASCII) && text.allSatisfy(\.isNumber)
    }

    /// EWG's own page for a ZIP. EWG has no public API and its terms limit reuse, so the app only links to it.
    static func ewgURL(zip: String?) -> URL? {
        guard let zip, isZIP(zip) else { return URL(string: "https://www.ewg.org/tapwater/") }
        return URL(string: "https://www.ewg.org/tapwater/search-results.php?zip5=\(zip)&searchtype=zip")
    }

    /// EPA's public page for one system's violations and details.
    static func epaURL(pwsid: String) -> URL? {
        URL(string: "https://echo.epa.gov/detailed-facility-report?fid=\(pwsid)&sys=SDWIS")
    }
}
