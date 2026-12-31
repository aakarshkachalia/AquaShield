//
//  UtilityContaminants.swift
//  AquaShield
//
//  For each contaminant a utility reports: its EPA legal limit, the stricter health-based number, and a plain
//  line on what it means. Builds the rows shown in the instant lookup and the readings for the score.
//
//  SOURCE: MCLGs, MCLs, MRDLs from EPA's National Primary Drinking Water Regulations table (checked 2026-12-31).
//  SOURCE: PFBS, PFBA, PFHxA, lithium reference values from EPA's UCMR 5 Data Summary, July 2026, Table 2.
//  SOURCE: chloride, sulfate, pH from EPA's Secondary Drinking Water Standards (checked 2026-12-31).
//

import Foundation

extension SourceRef {
    /// The date the utility-lookup values below were checked against the agency pages (2026-12-31).
    nonisolated static let utilityLimitsVerified = Date(timeIntervalSince1970: 1_798_675_200)

    nonisolated static func utilityVerified(_ name: String, url: String, additionalURL: String? = nil) -> SourceRef {
        SourceRef(name, url: url, lastVerified: utilityLimitsVerified, needsVerification: false, additionalURL: additionalURL)
    }

    nonisolated static let epaMCLG = utilityVerified("EPA National Primary Drinking Water Regulations (health goals)",
                                                     url: "https://www.epa.gov/ground-water-and-drinking-water/national-primary-drinking-water-regulations")
    nonisolated static let epaUCMR5Summary = utilityVerified("EPA UCMR 5 Data Summary, July 2026 (Table 2)",
                                                             url: "https://www.epa.gov/dwucmr/occurrence-data-unregulated-contaminant-monitoring-rule")
    nonisolated static let epaSecondary = utilityVerified("EPA Secondary Drinking Water Standards",
                                                          url: "https://www.epa.gov/sdwa/secondary-drinking-water-standards-guidance-nuisance-chemicals")
    nonisolated static let epaPFASRescission = utilityVerified("EPA PFAS rule, with the proposed rescission for PFHxS, PFNA, GenX and the hazard index",
                                                               url: "https://www.epa.gov/sdwa/and-polyfluoroalkyl-substances-pfas",
                                                               additionalURL: "https://www.epa.gov/sdwa/proposed-pfas-rescission-rule")
}

/// A number to compare against, with its source.
nonisolated struct UtilityBenchmark: Sendable, Hashable {
    enum Kind: Sendable, Hashable {
        /// Enforceable federal limit (MCL, action level, or maximum disinfectant level).
        case legal
        /// EPA's health goal (MCLG) or another health-based reference level. Not enforceable.
        case health
        /// Taste, odor or appearance guideline (secondary standard). Not enforceable.
        case aesthetic
    }
    let kind: Kind
    /// Nil when the benchmark is "zero" (a health goal of no exposure); see `isZero`.
    let value: Double
    /// pH-style ranges: the low end. Nil for "at most".
    var low: Double? = nil
    let label: String
    let source: SourceRef

    var isZero: Bool { value == 0 && low == nil }

    func isExceeded(by level: Double) -> Bool {
        if let low { return level < low || level > value }
        return isZero ? level > 0 : level > value
    }
}

nonisolated struct UtilityContaminantInfo: Sendable, Hashable {
    let id: String
    let name: String
    let unit: String
    let legal: UtilityBenchmark?
    let health: UtilityBenchmark?
    let aesthetic: UtilityBenchmark?
    /// Shown when no number to compare against exists, instead of the limit columns.
    let noLimitNote: String?
    /// One plain line on what it is and why it matters.
    let meaning: String
    /// Score target when the Water Health Score knows this contaminant.
    let target: ClaimTarget?
    /// A health-goal explanation shown when there is no single number to compare (TTHM, HAA5).
    var healthNote: String? = nil
}

nonisolated enum UtilityContaminants {
    static func info(_ id: String) -> UtilityContaminantInfo? { catalog[id] }

    private static func legal(_ v: Double, _ label: String, _ src: SourceRef = .epaNPDWR) -> UtilityBenchmark {
        UtilityBenchmark(kind: .legal, value: v, label: label, source: src)
    }
    private static func goal(_ v: Double, _ label: String, _ src: SourceRef = .epaMCLG) -> UtilityBenchmark {
        UtilityBenchmark(kind: .health, value: v, label: label, source: src)
    }

    // Every limit and guideline in one table so a reviewer can check them in one place.
    static let catalog: [String: UtilityContaminantInfo] = {
        let ppt = "ppt", ppb = "ppb", mgL = "mg/L"
        let pfasLegal = legal(4, String(localized: "4 ppt EPA limit (yearly average)"), .epaPFAS)
        let pfas10 = legal(10, String(localized: "10 ppt EPA limit (proposed to be removed)"), .epaPFASRescission)
        let items: [UtilityContaminantInfo] = [
            .init(id: "lead", name: String(localized: "Lead (90th percentile)"), unit: ppb,
                  legal: legal(10, String(localized: "10 ppb action level"), .epaLeadCopperImprovements),
                  health: goal(0, String(localized: "Health goal: zero")), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "No amount of lead is safe. This number comes from homes the utility sampled, not yours; lead usually comes from a home's own pipes."),
                  target: .lead),
            .init(id: "copper", name: String(localized: "Copper (90th percentile)"), unit: mgL,
                  legal: legal(1.3, String(localized: "1.3 mg/L action level"), .epaLeadCopper),
                  health: goal(1.3, String(localized: "Health goal: 1.3 mg/L")), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "Copper comes from home plumbing. Too much can upset the stomach."),
                  target: .copper),
            .init(id: "nitrate", name: String(localized: "Nitrate"), unit: mgL,
                  legal: legal(10, String(localized: "10 mg/L EPA limit")),
                  health: goal(10, String(localized: "Health goal: 10 mg/L")), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "Nitrate comes from fertilizer and wastewater. It is most dangerous for babies under 6 months."),
                  target: .nitrate),
            .init(id: "fluoride", name: String(localized: "Fluoride"), unit: mgL,
                  legal: legal(4, String(localized: "4 mg/L EPA limit")),
                  health: goal(4, String(localized: "Health goal: 4 mg/L")),
                  aesthetic: UtilityBenchmark(kind: .aesthetic, value: 2, label: String(localized: "2 mg/L can spot children's teeth"), source: .epaSecondary),
                  noLimitNote: nil,
                  meaning: String(localized: "Many utilities add a small amount to prevent cavities. Above 2 mg/L it can spot children's teeth."),
                  target: .fluoride),
            .init(id: "tthm", name: String(localized: "Trihalomethanes (TTHM)"), unit: ppb,
                  legal: legal(80, String(localized: "80 ppb EPA limit (yearly average)"), .epaDBP),
                  health: nil, aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "Formed when chlorine meets natural matter in water. Long-term exposure above the limit raises cancer risk."),
                  target: .tthm,
                  healthNote: String(localized: "No single health goal; two of the four chemicals have a goal of zero")),
            .init(id: "haa5", name: String(localized: "Haloacetic acids (HAA5)"), unit: ppb,
                  legal: legal(60, String(localized: "60 ppb EPA limit (yearly average)"), .epaDBP),
                  health: nil, aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "Another byproduct of disinfecting water. Long-term exposure above the limit raises cancer risk."),
                  target: .haa5,
                  healthNote: String(localized: "No single health goal; dichloroacetic acid's goal is zero")),
            .init(id: "pfoa", name: String(localized: "PFOA"), unit: ppt,
                  legal: pfasLegal, health: goal(0, String(localized: "Health goal: zero")), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A \"forever chemical\" from industry and consumer products. Linked to cancer and other effects; it builds up in the body."),
                  target: .pfoa),
            .init(id: "pfos", name: String(localized: "PFOS"), unit: ppt,
                  legal: pfasLegal, health: goal(0, String(localized: "Health goal: zero")), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A \"forever chemical\" once used in stain repellents and firefighting foam. It builds up in the body."),
                  target: .pfos),
            .init(id: "genx", name: String(localized: "GenX (HFPO-DA)"), unit: ppt,
                  legal: pfas10, health: goal(10, String(localized: "Health goal: 10 ppt"), .epaPFASRescission), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A PFAS made on the Cape Fear River. EPA has proposed removing its limit; the health concern hasn't changed."),
                  target: .genx),
            .init(id: "pfhxs", name: String(localized: "PFHxS"), unit: ppt,
                  legal: pfas10, health: goal(10, String(localized: "Health goal: 10 ppt"), .epaPFASRescission), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A PFAS used in firefighting foam. EPA has proposed removing its limit."),
                  target: nil),
            .init(id: "pfna", name: String(localized: "PFNA"), unit: ppt,
                  legal: pfas10, health: goal(10, String(localized: "Health goal: 10 ppt"), .epaPFASRescission), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A PFAS used in making plastics. EPA has proposed removing its limit."),
                  target: nil),
            .init(id: "pfbs", name: String(localized: "PFBS"), unit: ppt, legal: nil,
                  health: goal(2000, String(localized: "Health-based value: 2,000 ppt"), .epaUCMR5Summary), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A shorter-chain PFAS that leaves the body faster than PFOA or PFOS."),
                  target: nil),
            .init(id: "pfba", name: String(localized: "PFBA"), unit: ppt, legal: nil,
                  health: goal(6000, String(localized: "Health screening level: 6,000 ppt"), .epaUCMR5Summary), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A short-chain PFAS. No federal limit; the screening level is from USGS."),
                  target: nil),
            .init(id: "pfhxa", name: String(localized: "PFHxA"), unit: ppt, legal: nil,
                  health: goal(3000, String(localized: "Health screening level: 3,000 ppt"), .epaUCMR5Summary), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A short-chain PFAS. No federal limit; the screening level is from USGS."),
                  target: nil),
            .init(id: "pfhpa", name: String(localized: "PFHpA"), unit: ppt, legal: nil, health: nil, aesthetic: nil,
                  noLimitNote: String(localized: "No federal limit or health value yet"),
                  meaning: String(localized: "A PFAS without enough research yet for EPA to set a number."), target: nil),
            .init(id: "pfpea", name: String(localized: "PFPeA"), unit: ppt, legal: nil, health: nil, aesthetic: nil,
                  noLimitNote: String(localized: "No federal limit or health value yet"),
                  meaning: String(localized: "A PFAS without enough research yet for EPA to set a number."), target: nil),
            .init(id: "pfda", name: String(localized: "PFDA"), unit: ppt, legal: nil, health: nil, aesthetic: nil,
                  noLimitNote: String(localized: "No federal limit yet"),
                  meaning: String(localized: "A longer-chain PFAS. EPA has a toxicity assessment but no drinking water number."), target: nil),
            .init(id: "lithium", name: String(localized: "Lithium"), unit: ppb, legal: nil,
                  health: goal(10, String(localized: "Health reference level: 10 ppb"), .epaUCMR5Summary), aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "A natural metal in some rock. EPA is studying it; the reference level is for screening, not a limit."),
                  target: nil),
            .init(id: "chlorate", name: String(localized: "Chlorate"), unit: ppb, legal: nil, health: nil, aesthetic: nil,
                  noLimitNote: String(localized: "No federal limit"),
                  meaning: String(localized: "A byproduct of some disinfectants. Your utility's report lists a health reference level beside it."),
                  target: nil),
            .init(id: "hardness", name: String(localized: "Hardness"), unit: "mg/L as CaCO₃", legal: nil, health: nil, aesthetic: nil,
                  noLimitNote: String(localized: "No limit: a taste and scale issue"),
                  meaning: String(localized: "Calcium and magnesium. Under 60 mg/L is soft; hard water leaves scale and can dry skin and hair."),
                  target: .hardness),
            .init(id: "pH", name: String(localized: "pH"), unit: "", legal: nil, health: nil,
                  aesthetic: UtilityBenchmark(kind: .aesthetic, value: 8.5, low: 6.5, label: String(localized: "6.5–8.5 recommended"), source: .epaSecondary),
                  noLimitNote: nil,
                  meaning: String(localized: "How acidic the water is. Utilities keep it slightly high so it doesn't corrode pipes."),
                  target: nil),
            .init(id: "sodium", name: String(localized: "Sodium"), unit: mgL, legal: nil, health: nil, aesthetic: nil,
                  noLimitNote: String(localized: "No federal limit"),
                  meaning: String(localized: "If you're on a low-sodium diet, ask your doctor whether this amount matters for you."),
                  target: nil),
            .init(id: "chloride", name: String(localized: "Chloride"), unit: mgL, legal: nil, health: nil,
                  aesthetic: UtilityBenchmark(kind: .aesthetic, value: 250, label: String(localized: "250 mg/L taste guideline"), source: .epaSecondary),
                  noLimitNote: nil, meaning: String(localized: "A salt. High levels taste salty and can corrode pipes."), target: nil),
            .init(id: "sulfate", name: String(localized: "Sulfate"), unit: mgL, legal: nil, health: nil,
                  aesthetic: UtilityBenchmark(kind: .aesthetic, value: 250, label: String(localized: "250 mg/L taste guideline"), source: .epaSecondary),
                  noLimitNote: nil, meaning: String(localized: "A natural mineral. High levels taste bitter and can loosen the stomach."), target: nil),
            .init(id: "turbidity", name: String(localized: "Turbidity (cloudiness)"), unit: "NTU",
                  legal: legal(1, String(localized: "1 NTU treatment limit"), .epaSWTR), health: nil, aesthetic: nil, noLimitNote: nil,
                  meaning: String(localized: "How cloudy treated water is. Clear water means the filters are working."), target: nil),
        ]
        return Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    }()

    /// Plain names for contaminants a report lists as not detected.
    static func displayName(_ id: String) -> String {
        if let info = catalog[id] { return info.name.replacingOccurrences(of: " (90th percentile)", with: "") }
        return switch id {
        case "arsenic": String(localized: "Arsenic")
        case "bromate": String(localized: "Bromate")
        case "nitrite": String(localized: "Nitrite")
        case "iron": String(localized: "Iron")
        case "manganese": String(localized: "Manganese")
        case "antimony": String(localized: "Antimony")
        case "barium": String(localized: "Barium")
        case "cadmium": String(localized: "Cadmium")
        case "mercury": String(localized: "Mercury")
        case "selenium": String(localized: "Selenium")
        case "benzene": String(localized: "Benzene")
        case "atrazine": String(localized: "Atrazine")
        case "cryptosporidium": String(localized: "Cryptosporidium")
        case "giardia": String(localized: "Giardia")
        default: id
        }
    }
}

/// One row in the lookup: a detected contaminant with its level, limits and meaning.
nonisolated struct UtilityRow: Sendable, Hashable, Identifiable {
    enum Basis: Sendable, Hashable {
        /// From the utility's own report: each plant's yearly average.
        case reportAverage(plants: [String], values: [Double], year: Int)
        /// EPA UCMR 5 samples: average over all samples (non-detects as zero) and the highest single sample.
        case ucmr5(average: Double, highest: Double, samples: Int, detects: Int, lastSample: String)
        /// Lead and Copper Rule: the 90th percentile of the utility's home samples for a monitoring period.
        case ninetieth(periodEnd: String?)
    }

    enum Status: Int, Sendable, Comparable {
        case belowAll, aboveAesthetic, aboveHealthGoal, aboveLegal
        static func < (a: Status, b: Status) -> Bool { a.rawValue < b.rawValue }
    }

    let info: UtilityContaminantInfo
    /// The level compared against limits: highest plant average, UCMR average, or the 90th percentile.
    let level: Double
    let basis: Basis
    var id: String { info.id }

    var status: Status {
        if let legal = info.legal, legal.isExceeded(by: level) { return .aboveLegal }
        if let health = info.health, health.isExceeded(by: level) { return .aboveHealthGoal }
        if let aesthetic = info.aesthetic, aesthetic.isExceeded(by: level) { return .aboveAesthetic }
        return .belowAll
    }

    /// "Below the reporting level" for 90th-percentile zeros, which mean "too low to measure", not "none".
    var isBelowReporting: Bool {
        if case .ninetieth = basis { return level == 0 }
        return false
    }

    /// The one-line meaning, adjusted for this level.
    var meaningLine: String {
        switch status {
        case .aboveLegal:
            String(localized: "Above the EPA limit. \(info.meaning)")
        case .aboveHealthGoal:
            String(localized: "Within the legal limit but above the health goal. \(info.meaning)")
        case .aboveAesthetic:
            String(localized: "Above the taste and appearance guideline. \(info.meaning)")
        case .belowAll:
            info.meaning
        }
    }
}

nonisolated enum UtilityRows {
    /// Every detected contaminant for a utility, worst first. A hand-checked report value wins over UCMR 5 for
    /// the same contaminant (it is newer and covers a full year); lead and copper come from EPA SDWIS.
    static func rows(for entry: UtilityEntry) -> [UtilityRow] {
        var rows: [String: UtilityRow] = [:]
        let s = entry.system
        if let lead = s.lead90, let info = UtilityContaminants.info("lead") {
            rows["lead"] = UtilityRow(info: info, level: lead.value, basis: .ninetieth(periodEnd: lead.periodEnd))
        }
        if let copper = s.copper90, let info = UtilityContaminants.info("copper") {
            rows["copper"] = UtilityRow(info: info, level: copper.value, basis: .ninetieth(periodEnd: copper.periodEnd))
        }
        for u in s.ucmr5 where u.detects > 0 {
            guard let info = UtilityContaminants.info(u.id), let average = u.average, let highest = u.max else { continue }
            rows[u.id] = UtilityRow(info: info, level: average,
                                    basis: .ucmr5(average: average, highest: highest, samples: u.samples,
                                                  detects: u.detects, lastSample: u.lastSample))
        }
        if let ccr = s.ccr {
            for row in ccr.rows {
                guard let info = UtilityContaminants.info(row.id), let worst = row.values.max() else { continue }
                // For pH, the value furthest outside 6.5–8.5 matters; report both plants either way.
                rows[row.id] = UtilityRow(info: info, level: worst,
                                          basis: .reportAverage(plants: ccr.plants, values: row.values, year: ccr.dataYear))
            }
        }
        return rows.values.sorted {
            if $0.status != $1.status { return $0.status > $1.status }
            return $0.info.name.localizedStandardCompare($1.info.name) == .orderedAscending
        }
    }

    /// Readings for the Water Health Score, used only when the household has no lab result for that contaminant.
    /// UCMR 5 averages stand in for the yearly average the PFAS limits use.
    static func readings(for entry: UtilityEntry) -> [Reading] {
        rows(for: entry).compactMap { row in
            guard let target = row.info.target else { return nil }
            return Reading.amount(target, row.level, method: .utilityReport, nonDetect: row.isBelowReporting)
        }
    }
}
