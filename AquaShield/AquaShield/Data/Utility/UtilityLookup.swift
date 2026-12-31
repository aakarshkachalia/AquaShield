//
//  UtilityLookup.swift
//  AquaShield
//
//  Address or ZIP → the public water utility serving it → its bundled results. Pure and offline.
//

import Foundation

nonisolated enum UtilityLookupResult: Sendable, Equatable {
    /// One or more utilities serve this place, best match first.
    case utilities([UtilityEntry])
    /// Inside North Carolina but outside every public water system's area: a private well.
    case privateWell
    /// Outside the area the bundled data covers (North Carolina).
    case outsideCoverage
    /// A ZIP with no NC utility in EPA's ZIP table (rural or outside NC). Try the address instead.
    case zipNotFound
}

nonisolated enum UtilityLookup {
    /// The exact message for well homes.
    static var wellMessage: String {
        String(localized: "Your water is not in any public database — private wells are not tested by any utility. Only a lab test of your well can tell you what's in it.")
    }

    /// The exact label shown above every utility result.
    static var systemAverageLabel: String {
        String(localized: "This is your utility's system average, not a test of your tap. Lead from your own pipes and well water cannot be seen here.")
    }

    static func lookup(zip: String, data: UtilityQualityData? = UtilityQuality.bundled) -> UtilityLookupResult {
        let entries = UtilityQuality.entries(zip: zip, in: data)
        return entries.isEmpty ? .zipNotFound : .utilities(entries)
    }

    /// `insideNC`: whether the point is inside the census tracts the app covers. Nil if that couldn't be checked,
    /// in which case "no utility" is still read as a well (the onboarding estimate does the same).
    static func lookup(latitude: Double, longitude: Double, insideNC: Bool?, index: WaterSystemIndex?,
                       data: UtilityQualityData? = UtilityQuality.bundled) -> UtilityLookupResult {
        if insideNC == false { return .outsideCoverage }
        let areas = index?.systems(containingLatitude: latitude, longitude: longitude) ?? []
        if areas.isEmpty { return .privateWell }
        // A system with a boundary but no bundled record (new or inactive) still means city water: show its name.
        let entries = areas.map { area in
            UtilityQuality.entry(pwsid: area.pwsid, in: data) ?? UtilityEntry(pwsid: area.pwsid, system: .placeholder(name: area.name, population: area.population))
        }
        return .utilities(entries)
    }
}

extension UtilityQualityData.System {
    /// A utility the map knows but the bundled results don't.
    nonisolated static func placeholder(name: String, population: Int) -> Self {
        .init(name: name, population: population, sourceWater: nil, phone: nil, zips: [], lead90: nil, copper90: nil,
              ucmr5: [], violations: [], ccr: nil)
    }
}
