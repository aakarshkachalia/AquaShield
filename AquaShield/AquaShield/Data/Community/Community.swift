//
//  Community.swift
//  AquaShield
//
//  Feature 3: the opt-in community water map. A shared result is deliberately coarse: a 5-digit ZIP, the month,
//  well or city, and a below/near/above band per contaminant. Never an address, name, exact value, exact date
//  or anything from the health screens. Areas with fewer than `minimumTests` results stay hidden, so no single
//  household can be picked out.
//

import Foundation

nonisolated enum ResultBand: String, Codable, Sendable, CaseIterable {
    /// Under half the limit, in range, absent, or not detected.
    case below
    /// Half the limit or more, but under it.
    case near
    /// At or above a health limit, or germs found.
    case above
}

/// What one household chooses to share. Pure value; built on the phone, then sent only after the user taps Share.
nonisolated struct SharedResult: Codable, Sendable, Equatable {
    var zip: String
    /// "2026-11": month only.
    var month: String
    /// "well" or "city".
    var source: String
    /// "certifiedLab" or "homeKit".
    var method: String
    var bands: [String: ResultBand]

    static let minimumTests = 3

    /// Builds the payload from a lab result. Returns nil without a valid 5-digit ZIP or any shareable value.
    static func make(from result: LabResult, zip: String?, source: WaterSource, calendar: Calendar = .current) -> SharedResult? {
        guard let zip, UtilityQuality.isZIP(zip) else { return nil }
        var bands: [String: ResultBand] = [:]
        for analyte in Analyte.allCases {
            guard let value = result.value(for: analyte) else { continue }
            let tier = Interpretation.interpret(analyte.contaminant, value: value).tier
            bands[analyte.rawValue] = band(tier)
        }
        if let coliform = result.totalColiform {
            bands["totalColiform"] = coliform == .present ? .above : .below
        }
        if let eColi = result.eColi {
            bands["eColi"] = eColi == .present ? .above : .below
        }
        guard !bands.isEmpty else { return nil }
        let parts = calendar.dateComponents([.year, .month], from: result.date)
        let month = String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
        return SharedResult(zip: zip, month: month, source: source.hasWell && !source.hasUtility ? "well" : "city",
                            method: result.testMethod == .homeKit ? "homeKit" : "certifiedLab", bands: bands)
    }

    static func band(_ tier: Interpretation.Tier) -> ResultBand {
        switch tier {
        case .safe, .info: .below
        case .watch, .nuisance: .near
        case .above: .above
        }
    }

    /// The ZIP in an address like "123 Main St, Cary, NC 27513".
    static func zip(in address: String?) -> String? {
        guard let address else { return nil }
        let candidates = address.split(whereSeparator: { !$0.isNumber }).map(String.init).filter { $0.count == 5 }
        return candidates.last
    }
}

/// One ZIP on the map.
nonisolated struct CommunityArea: Sendable, Identifiable, Equatable {
    let zip: String
    let tests: Int
    let latestMonth: String
    /// Per contaminant: how many results were above, and how many were tested.
    let above: [String: (above: Int, tested: Int)]
    var id: String { zip }

    static func == (a: CommunityArea, b: CommunityArea) -> Bool {
        a.zip == b.zip && a.tests == b.tests && a.latestMonth == b.latestMonth
            && a.above.mapValues { [$0.above, $0.tested] } == b.above.mapValues { [$0.above, $0.tested] }
    }

    /// Contaminants found above a limit in at least one shared result, most often first.
    var patterns: [(id: String, above: Int, tested: Int)] {
        above.filter { $0.value.above > 0 }
            .map { (id: $0.key, above: $0.value.above, tested: $0.value.tested) }
            .sorted { $0.above * $1.tested > $1.above * $0.tested }
    }
}

nonisolated enum CommunityAggregate {
    /// Groups shared results by ZIP. Areas under the minimum are left out entirely.
    static func areas(_ results: [SharedResult], minimum: Int = SharedResult.minimumTests) -> [CommunityArea] {
        Dictionary(grouping: results, by: \.zip).compactMap { zip, list in
            guard list.count >= minimum else { return nil }
            var above: [String: (above: Int, tested: Int)] = [:]
            for r in list {
                for (id, band) in r.bands {
                    let current = above[id] ?? (0, 0)
                    above[id] = (current.above + (band == .above ? 1 : 0), current.tested + 1)
                }
            }
            return CommunityArea(zip: zip, tests: list.count, latestMonth: list.map(\.month).max() ?? "", above: above)
        }
        .sorted { $0.zip < $1.zip }
    }

    static var guideLabel: String {
        String(localized: "Neighbor results are a guide, not a guarantee — water can differ house to house.")
    }
}

/// Sponsor-a-Test: only an aggregate count published by the partner. No donor or recipient is ever recorded.
nonisolated struct SponsorTally: Sendable, Equatable {
    let county: String
    let testsSponsored: Int
    let partnerName: String
    let donateURL: URL?
    let updated: Date?

    /// "312 tests sponsored in Wake County"
    var headline: String {
        String(localized: "\(testsSponsored) tests sponsored in \(county) County")
    }
}
