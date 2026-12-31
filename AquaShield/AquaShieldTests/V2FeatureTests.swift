//
//  V2FeatureTests.swift
//  AquaShieldTests
//
//  Phases 1–4: utility lookup, subsidy checker, event cost split, strip reader, community minimum,
//  the health correlation engine (language and red-flag order), the filter engine and the household check.
//

import Foundation
import Testing
@testable import AquaShield

// MARK: - Phase 1: Wake County ZIP lookup

@Suite("Utility lookup: 10 Wake County ZIP codes")
struct WakeLookupTests {
    private func pwsids(_ zip: String) -> Set<String> {
        guard case .utilities(let list) = UtilityLookup.lookup(zip: zip) else { return [] }
        return Set(list.map(\.pwsid))
    }

    @Test("Cary ZIPs find the Town of Cary", arguments: ["27513", "27511", "27519", "27518"])
    func cary(zip: String) {
        #expect(pwsids(zip) == ["NC0392020"])
    }

    @Test("Raleigh ZIPs find the City of Raleigh", arguments: ["27606", "27609", "27587"])
    func raleigh(zip: String) {
        #expect(pwsids(zip) == ["NC0392010"])
    }

    @Test("Border ZIPs list every utility, so the user picks", arguments: [
        ("27603", Set(["NC0392010", "NC0351070"])),
        ("27597", Set(["NC0392010", "NC4051018"])),
        ("27526", Set(["NC0392055", "NC0343045"])),
    ])
    func border(zip: String, expected: Set<String>) {
        #expect(pwsids(zip) == expected)
    }

    @Test func cityNameIsReadable() throws {
        let entry = try #require(UtilityQuality.entry(pwsid: "NC0392020"))
        #expect(entry.displayName == "Town of Cary")
    }
}

// MARK: - Phase 2: subsidy checker and event costs

@Suite("Wake County subsidy checker")
struct SubsidyTests {
    private func subsidy() throws -> CountyTestingData.Subsidy {
        try #require(CountyTesting.bundled?.county(named: "Wake")?.subsidy)
    }

    @Test("Worked examples for a household of 4")
    func workedExamples() throws {
        let s = try subsidy()
        #expect(SubsidyChecker.check(householdSize: 4, annualIncome: 33_000, subsidy: s)?.tier?.price == 73)
        #expect(SubsidyChecker.check(householdSize: 4, annualIncome: 82_500, subsidy: s)?.tier?.price == 182.5)
        let over = SubsidyChecker.check(householdSize: 4, annualIncome: 82_501, subsidy: s)
        #expect(over != nil)
        #expect(over?.tier == nil)
    }

    @Test("Income exactly at the limit qualifies")
    func atLimit() throws {
        let s = try subsidy()
        let limit = try #require(SubsidyChecker.check(householdSize: 2, annualIncome: 0, subsidy: s)?.limit)
        #expect(SubsidyChecker.check(householdSize: 2, annualIncome: limit, subsidy: s)?.tier != nil)
    }

    @Test("Households larger than the table add the per-person step")
    func largeHousehold() throws {
        let s = try subsidy()
        let table = s.povertyLevels.count
        let last = try #require(s.povertyLevels.last)
        #expect(SubsidyChecker.povertyLevel(householdSize: table + 2, subsidy: s) == last + 2 * s.povertyIncrementPerPerson)
        #expect(SubsidyChecker.povertyLevel(householdSize: 0, subsidy: s) == nil)
    }
}

@Suite("Event mode cost split")
struct EventCostTests {
    private var wake: CountyTestingData.County? { CountyTesting.bundled?.county(named: "Wake") }

    @Test("Fifty people share one trip fee and it adds up to the cent")
    func fiftyPeople() throws {
        let county = try #require(wake)
        var event = TestEvent(name: "Library day", venue: "Library", date: .now, staffCollect: true)
        event.participants = (1...50).map { EventParticipant(sampleID: TestEvent.sampleID($0), name: "P\($0)") }
        let split = EventCosts.split(event, county: county)
        let trip = try #require(county.staffCollected?.tripFee)
        let shares = split.lines.map { Int(($0.tripShare * 100).rounded()) }
        #expect(shares.reduce(0, +) == Int((trip * 100).rounded()))
        #expect((shares.max() ?? 0) - (shares.min() ?? 0) <= 1)
        let bacteria = try #require(county.fee("bacteria")?.price)
        #expect(abs(split.testsTotal - bacteria * 50) < 0.001)
        #expect(abs(split.grandTotal - (bacteria * 50 + trip)) < 0.001)
    }

    @Test("No trip fee when people collect their own samples")
    func selfCollect() throws {
        var event = TestEvent(name: "E", venue: "V", date: .now, staffCollect: false)
        event.participants = [EventParticipant(sampleID: "TYT-001", name: "A")]
        #expect(EventCosts.split(event, county: wake).tripFee == 0)
    }

    @Test func sampleIDsSkipUsedNumbers() {
        var event = TestEvent(name: "E", venue: "V", date: .now)
        event.participants = [EventParticipant(sampleID: "TYT-002", name: "A")]
        #expect(event.nextSampleID() == "TYT-003")
    }
}

// MARK: - Phase 2: strip reader and community map

@Suite("Strip reader")
struct StripReaderTests {
    private let chart = [
        ChartSwatch(value: 0, color: RGBColor(r: 1, g: 1, b: 0.6)),
        ChartSwatch(value: 10, color: RGBColor(r: 1, g: 0.6, b: 0.6)),
        ChartSwatch(value: 50, color: RGBColor(r: 0.8, g: 0.1, b: 0.4)),
    ]

    @Test func exactSquareReadsItsValue() throws {
        let reading = try #require(StripReader.read(pad: chart[1].color, chart: chart, parameter: .nitrate))
        #expect(reading.nearestValue == 10)
        #expect(reading.estimate == 10)
        #expect(!reading.isUnclear)
    }

    @Test func farColorIsUnclear() throws {
        let reading = try #require(StripReader.read(pad: RGBColor(r: 0, g: 0, b: 1), chart: chart, parameter: .nitrate))
        #expect(reading.isUnclear)
    }

    @Test func needsTwoSquares() {
        #expect(StripReader.read(pad: chart[0].color, chart: [chart[0]], parameter: .nitrate) == nil)
    }
}

@Suite("Community map privacy minimum")
struct CommunityAggregateTests {
    private func result(_ zip: String) -> SharedResult {
        SharedResult(zip: zip, month: "2026-11", source: "well", method: "certifiedLab", bands: ["nitrate": .below])
    }

    @Test("Areas with fewer than 3 shared results are hidden")
    func minimum() {
        let areas = CommunityAggregate.areas([result("27513"), result("27513"), result("27606"), result("27606"), result("27606")])
        #expect(areas.map(\.zip) == ["27606"])
        #expect(areas.first?.tests == 3)
    }
}

// MARK: - Phase 3: correlation engine

@Suite("Health correlation engine")
struct CorrelationEngineTests {
    private let adult = FamilyProfile(nickname: "Sam", ageBand: .adult, role: .adult)
    private let baby = FamilyProfile(nickname: "Mia", ageBand: .infant, role: .infant, guardianConfirmed: true)

    private func entry(_ kind: SymptomKind, _ p: FamilyProfile, severity: Severity = .mild, away: AwayFromHome = .notSure) -> SymptomEntry {
        SymptomEntry(memberID: p.id, kind: kind, started: .now, severity: severity, awayFromHome: away)
    }

    private func evidence(_ readings: [Reading], city: Bool = false, disinfectant: String? = nil) -> [WaterFactor: WaterEvidence] {
        WaterEvidence.gather(readings: readings, isCity: city, disinfectant: disinfectant)
    }

    @Test("Never says 'caused by'; uses 'consistent with' or 'worth testing for'")
    func language() throws {
        let nitrate = try #require(Reading.amount(.nitrate, 12))
        let result = CorrelationEngine.screen(
            symptoms: SymptomKind.allCases.map { entry($0, adult) }, profile: adult,
            evidence: evidence([nitrate, .presence(.bacteria, present: true)], city: true, disinfectant: "Chloramine"))
        for m in result.matches + result.lessLikely {
            #expect(!m.phrase.localizedCaseInsensitiveContains("caused by"))
            #expect(!m.reasoning.joined().localizedCaseInsensitiveContains("caused by"))
            #expect(m.phrase.hasPrefix("Consistent with") || m.phrase.hasPrefix("Worth testing for") || m.phrase.hasPrefix("Less likely"))
            #expect(!m.reasoning.isEmpty)
        }
        #expect(result.disclaimer == HealthJournal.disclaimer)
    }

    @Test("Reasoning shows the level, the limit and the source")
    func reasoningShowsEvidence() throws {
        let bacteria = Reading.presence(.bacteria, present: true)
        let result = CorrelationEngine.screen(symptoms: [entry(.diarrhea, adult)], profile: adult, evidence: evidence([bacteria]))
        let match = try #require(result.matches.first { $0.factor == .bacteria })
        #expect(match.status == .aboveLimit)
        #expect(match.reasoning.contains { $0.contains("Present") })
        #expect(match.reasoning.contains { $0.hasPrefix("Limit:") })
        #expect(match.source.sourceURL != nil)
        #expect(match.reviewed)
    }

    @Test("A baby with blue skin gets an emergency prompt first, before any recommendation")
    func redFlagFirst() throws {
        let nitrate = try #require(Reading.amount(.nitrate, 15))
        let result = CorrelationEngine.screen(symptoms: [entry(.drySkin, baby), entry(.blueSkinOrLips, baby)],
                                              profile: baby, evidence: evidence([nitrate]))
        #expect(result.needsCareFirst)
        #expect(result.care.first?.symptom == .blueSkinOrLips)
        #expect(result.care.first?.urgency == .emergency)
        #expect(result.care.first?.message.contains("911") == true)
        #expect(result.care.first?.message.localizedCaseInsensitiveContains("Don't wait for a water test") == true)
        #expect(result.matches.contains { $0.symptom == .blueSkinOrLips && $0.factor == .nitrate })
    }

    @Test("Every red flag produces a care prompt", arguments: SymptomKind.redFlags)
    func everyRedFlag(kind: SymptomKind) {
        #expect(!CorrelationEngine.care(for: [entry(kind, adult)], profile: adult).isEmpty)
    }

    @Test("Severe symptoms say see a doctor today")
    func severe() {
        let care = CorrelationEngine.care(for: [entry(.rash, adult, severity: .severe)], profile: adult)
        #expect(care.first?.urgency == .today)
    }

    @Test("Untested factors are 'worth testing for'; tested-fine factors are less likely")
    func strength() throws {
        let iron = try #require(Reading.amount(.iron, 20))  // ppb, far under the guideline
        let result = CorrelationEngine.screen(symptoms: [entry(.metallicTaste, adult)], profile: adult, evidence: evidence([iron]))
        #expect(result.lessLikely.contains { $0.factor == .iron })
        #expect(result.matches.contains { $0.factor == .copper && $0.status == .notTested })
    }

    @Test("Chlorine and chloramine don't apply to an untreated well")
    func wellHasNoChlorine() {
        let ev = evidence([])
        #expect(ev[.chlorine] == nil)
        #expect(ev[.chloramine] == nil)
        let city = evidence([], city: true, disinfectant: "chloramine")
        #expect(city[.chloramine]?.status == .present)
    }

    @Test("Better away from home is mentioned in the reasoning")
    func awayFromHome() {
        let result = CorrelationEngine.screen(symptoms: [entry(.eczemaFlare, adult, away: .better)], profile: adult,
                                              evidence: evidence([], city: true, disinfectant: "chlorine"))
        let match = result.matches.first { $0.factor == .chlorine }
        #expect(match?.betterAway == true)
        #expect(match?.reasoning.last?.contains("away from home") == true)
    }

    @Test("Skin discoloration always carries the clinician note")
    func arsenicNote() {
        let result = CorrelationEngine.screen(symptoms: [entry(.discoloration, adult)], profile: adult, evidence: evidence([]))
        #expect(result.matches.first { $0.factor == .arsenic }?.clinicianNote != nil)
    }
}

// MARK: - Phase 3/4: filter engine and household check

@Suite("Filter recommendation engine")
struct FilterEngineTests {
    @Test("Each contaminant maps to the right NSF/ANSI standards", arguments: [
        (TreatmentNeed.lead, ["NSF/ANSI 53", "NSF/ANSI 58"]),
        (.chlorine, ["NSF/ANSI 42"]),
        (.arsenic, ["NSF/ANSI 58", "NSF/ANSI 53"]),
        (.nitrate, ["NSF/ANSI 58"]),
        (.pfas, ["NSF/ANSI 53", "NSF/ANSI 58"]),
        (.fluoride, ["NSF/ANSI 58"]),
        (.bacteria, ["NSF/ANSI 55 Class A"]),
    ])
    func standards(need: TreatmentNeed, expected: [String]) {
        #expect(FilterEngine.plan(for: need).standards == expected)
    }

    @Test("Softener carries the sodium warning for diets and plants")
    func softenerSodium() {
        let cautions = FilterEngine.plan(for: .hardness).cautions.joined()
        #expect(cautions.contains("sodium"))
        #expect(cautions.contains("plants"))
    }

    @Test("Never suggests boiling for lead or nitrate")
    func noBoiling() {
        #expect(FilterEngine.plan(for: .lead).interim.contains("Don't boil"))
        #expect(FilterEngine.plan(for: .nitrate).interim.contains("Never boil"))
    }

    @Test("Household plan puts health first")
    func order() {
        let plan = FilterEngine.householdPlan([.hardness, .bacteria, .lead])
        #expect(plan.map(\.need) == [.bacteria, .lead, .hardness])
    }
}

@Suite("Household ecosystem check")
struct EcosystemTests {
    @Test("Fish on city water always get the chlorine warning")
    func fishOnCityWater() {
        let advice = EcosystemEngine.advice(kinds: [.fish], evidence: [:], isCity: true, hasSoftener: false)
        #expect(advice.first?.level == .important)
        #expect(advice.first?.kind == .fish)
    }

    @Test("Chloramine homes are told it doesn't go away by sitting")
    func chloramine() {
        let ev = WaterEvidence.gather(readings: [], isCity: true, disinfectant: "Chloramine")
        let advice = EcosystemEngine.advice(kinds: [.amphibianOrReptile], evidence: ev, isCity: true, hasSoftener: false)
        #expect(advice.contains { $0.detail.contains("doesn't go away") })
    }

    @Test("A softener means don't water plants with softened water")
    func softenerPlants() {
        let advice = EcosystemEngine.advice(kinds: [.houseplants, .vegetableGarden], evidence: [:], isCity: false, hasSoftener: true)
        #expect(advice.filter { $0.title.contains("softened") }.count == 2)
    }

    @Test("Pets get safe water when the water is above a health limit")
    func pets() throws {
        let ev = WaterEvidence.gather(readings: [.presence(.bacteria, present: true)], isCity: false, disinfectant: nil)
        let advice = EcosystemEngine.advice(kinds: [.dogOrCat], evidence: ev, isCity: false, hasSoftener: false)
        #expect(advice.contains { $0.level == .important })
    }
}
