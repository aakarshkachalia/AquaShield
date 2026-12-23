//
//  SourceRef.swift
//  AquaShield
//
//  Where a regulatory value, certification note or fact comes from. Every such value carries one, so the
//  Data Review screen can list what still needs checking against the source.
//

import Foundation

nonisolated struct SourceRef: Codable, Sendable, Hashable {
    let sourceName: String
    let sourceURL: URL?
    /// When someone last checked the value against the source. Nil until a person verifies it.
    let lastVerified: Date?
    /// True until a person has checked the value against `sourceURL`.
    let needsVerification: Bool
    /// A second agency page, when the main page doesn't state everything (GenX's rescission proposal).
    var additionalURL: URL?

    init(_ sourceName: String, url: String? = nil, lastVerified: Date? = nil, needsVerification: Bool = true,
         additionalURL: String? = nil) {
        self.sourceName = sourceName
        self.sourceURL = url.flatMap(URL.init(string:))
        self.lastVerified = lastVerified
        self.needsVerification = needsVerification
        self.additionalURL = additionalURL.flatMap(URL.init(string:))
    }
}

/// A number with its unit and source.
nonisolated struct SourcedValue: Codable, Sendable, Hashable {
    let value: Double
    let unit: String
    let source: SourceRef
}

extension SourceRef {
    /// The date the limit sources below were last checked against the agency pages (2026-12-23).
    nonisolated static let limitsLastVerified = Date(timeIntervalSince1970: 1_797_984_000)

    /// A limit source checked on `limitsLastVerified`.
    nonisolated static func verified(_ name: String, url: String) -> SourceRef {
        SourceRef(name, url: url, lastVerified: limitsLastVerified, needsVerification: false)
    }

    // Common sources. URLs point at the agency page that states the value.
    nonisolated static let epaNPDWR = verified("EPA National Primary Drinking Water Regulations",
                                               url: "https://www.epa.gov/ground-water-and-drinking-water/national-primary-drinking-water-regulations")
    nonisolated static let epaLeadCopper = verified("EPA Lead and Copper Rule",
                                                    url: "https://www.epa.gov/dwreginfo/lead-and-copper-rule")
    nonisolated static let epaLeadCopperImprovements = verified(
        "EPA action level (10 ppb under the Lead and Copper Rule Improvements, effective Nov 2027; previously 15)",
        url: "https://www.epa.gov/ground-water-and-drinking-water/lead-and-copper-rule-improvements")
    nonisolated static let epaPFAS = verified("EPA PFAS National Primary Drinking Water Regulation",
                                              url: "https://www.epa.gov/sdwa/and-polyfluoroalkyl-substances-pfas")
    /// TTHM and HAA5 MCLs, and the chlorine/chloramine maximum residual disinfectant level (Stage 1).
    nonisolated static let epaDBP = verified("EPA Stage 1 and Stage 2 Disinfectants and Disinfection Byproducts Rules",
                                             url: "https://www.epa.gov/dwreginfo/stage-1-and-stage-2-disinfectants-and-disinfection-byproducts-rules")
    /// Total coliform and E. coli.
    nonisolated static let epaRTCR = verified("EPA Revised Total Coliform Rule",
                                              url: "https://www.epa.gov/dwreginfo/revised-total-coliform-rule-and-total-coliform-rule")
    /// Viruses (4-log) and Giardia/Cryptosporidium (3-log/2-log) treatment requirements.
    nonisolated static let epaSWTR = verified("EPA Surface Water Treatment Rules",
                                              url: "https://www.epa.gov/dwreginfo/surface-water-treatment-rules")
    nonisolated static let epaCCR = SourceRef("EPA Consumer Confidence Reports",
                                  url: "https://www.epa.gov/ccr")
    nonisolated static let nsfStandards = SourceRef("NSF drinking water treatment standards",
                                        url: "https://www.nsf.org/consumer-resources/articles/standards-water-treatment-systems")
    nonisolated static let cdcBoilWater = SourceRef("CDC: boil water advisories",
                                        url: "https://www.cdc.gov/healthywater/emergency/drinking/drinking-water-advisories/boil-water-advisory.html")
    nonisolated static let ncdhhsWells = SourceRef("NC DHHS private well program",
                                       url: "https://epi.dph.ncdhhs.gov/oee/wellwater/")
}
