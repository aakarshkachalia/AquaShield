//
//  DataSources.swift
//  AquaShield
//
//  The datasets behind AquaShield, each with when it was downloaded or checked and a link to the source.
//  Shown on Settings > Data & Sources.
//

import Foundation

nonisolated struct Dataset: Identifiable, Sendable, Equatable {
    let id: String
    let name: String
    /// What the app uses it for.
    let detail: String
    /// When it was downloaded, published or last checked, already worded ("Downloaded Oct 24, 2026").
    let dateText: String
    let url: URL
}

nonisolated enum DataSources {
    /// One line shown at the top of the screen.
    static var disclaimer: String {
        String(localized: "\(AppName.display) is for information only. It is not a substitute for a test by a certified lab.")
    }

    static let ncwellURL = URL(string: "https://doi.org/10.15139/S3/BDQG9O")!
    static let nsfListingsURL = URL(string: "https://info.nsf.org/Certified/DWTU/")!
    static let epaServiceAreasURL =
        URL(string: "https://www.epa.gov/ground-water-and-drinking-water/community-water-system-service-area-boundaries")!

    /// Every dataset, from the bundled files' own metadata.
    static func all(waterSystems: WaterSystemDataInfo? = WaterSystemIndex.info,
                    limitSources: [SourceRef] = ReferenceLimits.table.values.map(\.source),
                    filterProducts: [FilterProduct]) -> [Dataset] {
        var list: [Dataset] = []

        let systemsDate = waterSystems.flatMap { isoDay($0.downloaded) }
        list.append(Dataset(
            id: "epa-service-areas",
            name: String(localized: "EPA water system service areas"),
            detail: waterSystems.map {
                String(localized: "Finds which public water system serves an address. \($0.systems) NC systems, checked on your phone.")
            } ?? String(localized: "Finds which public water system serves an address, checked on your phone."),
            dateText: systemsDate.map { String(localized: "Downloaded \(dayText($0))") } ?? String(localized: "Download date unknown"),
            url: waterSystems.flatMap { URL(string: $0.sourceURL) } ?? epaServiceAreasURL))

        list.append(Dataset(
            id: "ncwell",
            name: String(localized: "NCWELL private well tests"),
            detail: String(localized: "117,960 NC private well tests (UNC Superfund Research Program, Eaves et al.). Used for the area risk map."),
            dateText: String(localized: "Tests from 1998–2019, published 2021"),
            url: ncwellURL))

        let limitsChecked = limitSources.filter { !$0.needsVerification }.compactMap(\.lastVerified).min()
        list.append(Dataset(
            id: "epa-limits",
            name: String(localized: "EPA drinking water limits"),
            detail: String(localized: "Legal limits (MCLs), action levels and health advisories each result is compared with."),
            dateText: limitsChecked.map { String(localized: "Checked \(dayText($0))") } ?? String(localized: "Not yet checked"),
            url: SourceRef.epaNPDWR.sourceURL ?? URL(string: "https://www.epa.gov/sdwa")!))

        let bundled = filterProducts.filter { !$0.isUserEntered }
        let filtersChecked = bundled.compactMap(\.source.lastVerified).min()
        list.append(Dataset(
            id: "nsf-listings",
            name: String(localized: "NSF certified filter listings"),
            detail: String(localized: "Which filters are certified, and for what. \(bundled.count) products included."),
            dateText: filtersChecked.map { String(localized: "Checked \(dayText($0))") } ?? String(localized: "Not yet checked"),
            url: nsfListingsURL))

        return list
    }

    // MARK: Dates

    /// "2026-10-24" → that day (UTC).
    static func isoDay(_ text: String) -> Date? {
        try? Date(text, strategy: Date.ISO8601FormatStyle().year().month().day())
    }

    /// Dates are stored as UTC midnight; show that same calendar day everywhere.
    static func dayText(_ date: Date) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .omitted)
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return date.formatted(style)
    }
}
