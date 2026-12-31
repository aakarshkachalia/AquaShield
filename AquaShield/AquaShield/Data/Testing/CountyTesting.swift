//
//  CountyTesting.swift
//  AquaShield
//
//  Feature 2: where to test, what it costs, whether help exists. County programs live in CountyTesting.json
//  (Wake first); every number there is copied from the county's pages with a verified date. Pure and offline.
//

import CoreLocation
import Foundation

nonisolated struct CountyTestingData: Codable, Sendable {
    struct Contact: Codable, Sendable, Hashable {
        let name: String
        let phone: String?
        let email: String?
        let purpose: String
    }

    struct Location: Codable, Sendable, Hashable, Identifiable {
        enum Kind: String, Codable, Sendable { case dropOff, bottlePickup, notary }
        let id: String
        let name: String
        let address: String
        let room: String?
        let kinds: [Kind]
        let hours: String?
        let rules: [String]
        let phone: String?
        let tests: [String]
    }

    struct StaffCollected: Codable, Sendable, Hashable {
        let how: String
        let portalURL: String
        let tripFee: Double
        let selfCollectAllowed: [String]
    }

    struct Fee: Codable, Sendable, Hashable, Identifiable {
        enum Collection: String, Codable, Sendable { case either, staff, `self` }
        let id: String
        let name: String
        let price: Double
        let collection: Collection
        let includes: String
        let frequency: String
    }

    struct Subsidy: Codable, Sendable, Hashable {
        struct Tier: Codable, Sendable, Hashable {
            let multiplier: Double
            let price: Double
            let label: String
        }
        let name: String
        let covers: String
        let basis: String
        let tiers: [Tier]
        /// Poverty-level income by household size, 1 person first, as the county publishes it.
        let povertyLevels: [Double]
        /// Added per person beyond the table (the federal guideline's per-person step).
        let povertyIncrementPerPerson: Double
        let steps: [String]
        let formURLs: [String: String]
        let mailingAddress: String
        let notaryLocationIDs: [String]
    }

    struct County: Codable, Sendable, Hashable {
        let county: String
        let lastVerified: String
        let reverifyBy: String
        let sources: [String: String]
        let facts: [String: String]
        let contacts: [Contact]
        let locations: [Location]
        let staffCollected: StaffCollected?
        let fees: [Fee]
        let subsidy: Subsidy?

        func fee(_ id: String) -> Fee? { fees.first { $0.id == id } }
    }

    let certifiedLabSearchURL: String
    let ncdhhsFAQURL: String
    let counties: [County]

    func county(named name: String?) -> County? {
        guard let name else { return nil }
        let key = name.replacingOccurrences(of: " County", with: "").trimmingCharacters(in: .whitespaces).lowercased()
        return counties.first { $0.county.lowercased() == key }
    }
}

nonisolated enum CountyTesting {
    static let bundled: CountyTestingData? = load()

    static func load(bundle: Bundle = .main) -> CountyTestingData? {
        guard let url = bundle.url(forResource: "CountyTesting", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CountyTestingData.self, from: data)
    }

    /// True when the maintainer's re-verification date has passed (shown in Data Review and on cost labels).
    static func needsReverification(_ county: CountyTestingData.County, now: Date = .now) -> Bool {
        guard let due = UtilityDatesParse.date(county.reverifyBy) else { return true }
        return now > due
    }
}

// MARK: - Subsidy checker (generalized: any county with a poverty-level table and tiers)

nonisolated struct SubsidyResult: Sendable, Equatable {
    /// The tier the household qualifies for, or nil if income is above every tier.
    let tier: CountyTestingData.Subsidy.Tier?
    /// The income limit for that tier (or for the highest tier when not eligible).
    let limit: Double
    let householdSize: Int
}

nonisolated enum SubsidyChecker {
    /// Poverty-level income for a household size: the county's published table, then the per-person step.
    static func povertyLevel(householdSize: Int, subsidy: CountyTestingData.Subsidy) -> Double? {
        guard householdSize >= 1, let first = subsidy.povertyLevels.first else { return nil }
        if householdSize <= subsidy.povertyLevels.count { return subsidy.povertyLevels[householdSize - 1] }
        let last = subsidy.povertyLevels.last ?? first
        return last + Double(householdSize - subsidy.povertyLevels.count) * subsidy.povertyIncrementPerPerson
    }

    /// "At or below": an income equal to the limit qualifies. Lowest-price tier the household meets wins.
    static func check(householdSize: Int, annualIncome: Double, subsidy: CountyTestingData.Subsidy) -> SubsidyResult? {
        guard annualIncome >= 0, let poverty = povertyLevel(householdSize: householdSize, subsidy: subsidy) else { return nil }
        let tiers = subsidy.tiers.sorted { $0.multiplier < $1.multiplier }
        for tier in tiers {
            let limit = (poverty * tier.multiplier).rounded()
            if annualIncome <= limit { return SubsidyResult(tier: tier, limit: limit, householdSize: householdSize) }
        }
        let top = (poverty * (tiers.last?.multiplier ?? 1)).rounded()
        return SubsidyResult(tier: nil, limit: top, householdSize: householdSize)
    }
}

// MARK: - Nearest locations

nonisolated struct RankedLocation: Sendable, Identifiable, Equatable {
    let location: CountyTestingData.Location
    /// Miles from home; nil when either point isn't known yet.
    let miles: Double?
    var id: String { location.id }
}

nonisolated enum NearestLocations {
    /// Great-circle distance in miles.
    static func miles(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let r = 3958.8
        let dLat = (b.latitude - a.latitude) * .pi / 180, dLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(dLat / 2) * sin(dLat / 2)
            + cos(a.latitude * .pi / 180) * cos(b.latitude * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, sqrt(h)))
    }

    /// Locations nearest first. Places without coordinates go last, in the county's order.
    static func rank(_ locations: [CountyTestingData.Location], from home: CLLocationCoordinate2D?,
                     coordinates: [String: CLLocationCoordinate2D],
                     kind: CountyTestingData.Location.Kind? = nil) -> [RankedLocation] {
        let filtered = locations.filter { kind == nil || $0.kinds.contains(kind!) }
        let ranked = filtered.enumerated().map { index, location in
            (index, RankedLocation(location: location,
                                   miles: home.flatMap { h in coordinates[location.id].map { miles(h, $0) } }))
        }
        return ranked.sorted { a, b in
            switch (a.1.miles, b.1.miles) {
            case let (x?, y?): x < y
            case (_?, nil): true
            case (nil, _?): false
            case (nil, nil): a.0 < b.0
            }
        }.map(\.1)
    }
}

// MARK: - "What should I test?" wizard

nonisolated enum TestingSituation: String, CaseIterable, Sendable, Identifiable, Codable {
    case firstTime, notInFiveYears, buyingHome, babyOrPregnancy, tasteSmellColor, afterFlood
    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstTime: String(localized: "First time testing this well")
        case .notInFiveYears: String(localized: "Not tested in 5+ years")
        case .buyingHome: String(localized: "Buying a home")
        case .babyOrPregnancy: String(localized: "New baby or pregnancy")
        case .tasteSmellColor: String(localized: "Strange taste, smell or color")
        case .afterFlood: String(localized: "After a flood or storm")
        }
    }

    var symbol: String {
        switch self {
        case .firstTime: "sparkles"
        case .notInFiveYears: "calendar.badge.clock"
        case .buyingHome: "house.fill"
        case .babyOrPregnancy: "figure.and.child.holdinghands"
        case .tasteSmellColor: "nose"
        case .afterFlood: "cloud.heavyrain.fill"
        }
    }
}

nonisolated enum OddWater: String, CaseIterable, Sendable, Identifiable, Codable {
    case rottenEgg, orangeBrown, metallic, cloudy, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rottenEgg: String(localized: "Rotten-egg smell")
        case .orangeBrown: String(localized: "Orange, brown or rusty")
        case .metallic: String(localized: "Metallic or bitter taste")
        case .cloudy: String(localized: "Cloudy or gritty")
        case .other: String(localized: "Something else")
        }
    }
}

nonisolated struct TestRecommendation: Sendable, Equatable, Identifiable {
    let feeID: String
    let why: String
    var id: String { feeID }
}

nonisolated enum TestWizard {
    /// Recommended county tests for a situation, most important first, without duplicates already covered by a
    /// package (the First Timer's Package already includes bacteria and the inorganic panel).
    static func recommend(_ situations: Set<TestingSituation>, odd: OddWater? = nil, easternWake: Bool = false) -> [TestRecommendation] {
        var list: [TestRecommendation] = []
        func add(_ id: String, _ why: String) {
            if !list.contains(where: { $0.feeID == id }) { list.append(TestRecommendation(feeID: id, why: why)) }
        }
        let fullPanel = situations.contains(.firstTime) || situations.contains(.notInFiveYears) || situations.contains(.buyingHome)
        if fullPanel {
            add(easternWake || situations.contains(.buyingHome) ? "firstTimerRads" : "firstTimer",
                String(localized: "The county recommends a full first test if a well has never been tested or it's been more than 5 years: germs, metals like arsenic and lead, nitrate, solvents and pesticides."))
        }
        if situations.contains(.babyOrPregnancy) {
            if !fullPanel {
                add("nitrate", String(localized: "Nitrate is most dangerous for babies under 6 months, including formula made with well water."))
                add("inorganic", String(localized: "Lead and arsenic matter most during pregnancy and early childhood."))
                add("bacteria", String(localized: "Germs make babies sick fastest."))
            }
        }
        if situations.contains(.afterFlood) {
            add(fullPanel ? "nitrate" : "bacteria",
                fullPanel ? String(localized: "Floodwater can carry fertilizer and septic waste into a well.")
                          : String(localized: "Floodwater can carry germs into a well. Test after the well is disinfected, and again later."))
            if !fullPanel { add("nitrate", String(localized: "Floodwater can carry fertilizer and septic waste into a well.")) }
        }
        if situations.contains(.tasteSmellColor) {
            switch odd ?? .other {
            case .rottenEgg: add("sulfurBacteria", String(localized: "A rotten-egg smell usually means sulfur bacteria or hydrogen sulfide."))
            case .orangeBrown:
                add("ironSediment", String(localized: "Orange or brown water usually means iron or sediment."))
                add("ironBacteria", String(localized: "Slimy orange growth in the toilet tank points to iron bacteria."))
            case .metallic: if !fullPanel { add("inorganic", String(localized: "A metallic taste can mean lead, copper, iron or low pH.")) }
            case .cloudy, .other:
                if !fullPanel {
                    add("bacteria", String(localized: "A sudden change can mean surface water is getting in."))
                    add("inorganic", String(localized: "Checks common metals and minerals at once."))
                }
            }
        }
        if list.isEmpty || (!fullPanel && !list.contains(where: { $0.feeID == "bacteria" })) {
            add("bacteria", String(localized: "Every well should be tested for germs once a year."))
        }
        return list
    }

    static func total(_ recs: [TestRecommendation], county: CountyTestingData.County, staffCollect: Bool) -> Double {
        let prices = recs.compactMap { county.fee($0.feeID)?.price }.reduce(0, +)
        let needsStaff = staffCollect || recs.contains { county.fee($0.feeID)?.collection == .staff }
        return prices + (needsStaff ? (county.staffCollected?.tripFee ?? 0) : 0)
    }
}

// MARK: - Bottle & sample guide

nonisolated struct SampleGuide: Sendable, Identifiable {
    let id: String
    let title: String
    let bottle: String
    let steps: [String]
    let validFor: String
    let returnTo: String
    /// Hours to remind the user after they collect, or nil.
    let reminderHours: Int?

    /// General guidance. The bottle and instructions that come with the kit always come first.
    static func guides() -> [SampleGuide] {
        [
            SampleGuide(id: "bacteria", title: String(localized: "Bacteria (coliform)"),
                        bottle: String(localized: "Small sterile bottle, often with a white tablet or powder inside. Don't rinse it out."),
                        steps: [
                            String(localized: "Take the sample on a weekday morning so it reaches the lab the same day."),
                            String(localized: "Remove the aerator. Use a cold tap with no filter or softener before it."),
                            String(localized: "Wipe the faucet with rubbing alcohol, then run cold water 3–5 minutes."),
                            String(localized: "Open the bottle without touching the inside or the cap's rim. Fill to the line."),
                            String(localized: "Cap it, label it, and keep it cool (not frozen) on the way."),
                        ],
                        validFor: String(localized: "Must reach the lab within about a day. Check your lab's limit."),
                        returnTo: String(localized: "Wake County Water Quality Lab, Mon–Fri 9–4. Not the day before a holiday."),
                        reminderHours: 4),
            SampleGuide(id: "inorganic", title: String(localized: "Metals and minerals (inorganics)"),
                        bottle: String(localized: "Plastic bottle from the lab, sometimes with a small amount of preservative. Don't rinse it."),
                        steps: [
                            String(localized: "For lead, use water that sat in the pipes at least 6 hours: first draw in the morning, before anyone runs water."),
                            String(localized: "Use the kitchen cold tap, no filter. Fill to the line."),
                            String(localized: "Cap, label with the date and time, and return it with payment."),
                        ],
                        validFor: String(localized: "Usually several days, but nitrate should reach the lab within 2 days."),
                        returnTo: String(localized: "Wake County Water Quality Lab, Mon–Fri 9–4."),
                        reminderHours: 24),
            SampleGuide(id: "staff", title: String(localized: "Everything else (staff collect)"),
                        bottle: String(localized: "County staff bring the bottles for solvents, pesticides and radioactivity."),
                        steps: [
                            String(localized: "Order \"Well Water Sampling – Existing Well\" on the Wake County Permit Portal."),
                            String(localized: "Pay the invoice. Staff call to schedule a visit."),
                            String(localized: "Make sure someone can let them reach an outdoor tap or the well."),
                        ],
                        validFor: String(localized: "Staff handle the timing."),
                        returnTo: String(localized: "Nothing to return."),
                        reminderHours: nil),
        ]
    }

    static let source = SourceRef("EPA and NC DHHS sampling guidance; follow your lab's kit instructions",
                                  url: "https://epi.dph.ncdhhs.gov/oee/wellwater/faqs.html")
}

nonisolated enum UtilityDatesParse {
    static func date(_ iso: String) -> Date? {
        var f = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
        f.timeZone = .gmt
        return try? f.parse(String(iso.prefix(10)))
    }
}
