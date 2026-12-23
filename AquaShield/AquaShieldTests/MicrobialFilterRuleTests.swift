//
//  MicrobialFilterRuleTests.swift
//  AquaShieldTests
//
//  Which certifications can clear germs:
//   - NSF/ANSI 55 Class A counts for bacteria and viruses; Class B (or class not stated) never does.
//   - NSF/ANSI 244 never clears germs in well water; it only counts on treated public water.
//   - NSF/ANSI 53/58 cyst claims count for cysts only, never for bacteria or viruses.
//

import XCTest
@testable import AquaShield

final class MicrobialFilterRuleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let ref = SourceRef("Test")

    private func claim(_ target: ClaimTarget, _ standard: CertificationStandard, reduction: Double = 99.9999,
                       uvClass: NSF55Class? = nil) -> CertificationClaim {
        CertificationClaim(standard: standard, certifier: .nsf, target: target, reductionPercent: reduction,
                           influentChallengeConcentration: nil, source: ref, nsf55Class: uvClass)
    }

    private func filter(_ type: FilterType, _ claims: [CertificationClaim]) -> InstalledFilter {
        let product = FilterProduct(id: UUID().uuidString, brand: "Test", model: "Unit", type: type, claims: claims,
                                    ratedLifeMonths: 12, source: ref)
        return InstalledFilter(id: UUID().uuidString, name: "Unit", type: type, location: .wholeHouse, product: product,
                               installedAt: now.addingTimeInterval(-86_400), intervalMonths: 12)
    }

    private func effect(_ f: InstalledFilter, _ target: ClaimTarget, source: WaterSource = .privateWell) -> FilterEffect {
        FilterRules.effect(of: f, on: target, influent: nil, at: now, source: source)
    }

    /// The kitchen result for a well with coliform at the source, after `filters`.
    private func germsAtKitchen(_ filters: [InstalledFilter], source: WaterSource = .privateWell) -> Bool? {
        let result = WellHealthScore.waterHealthScore(tap: .kitchen, source: source,
                                                      readings: [.presence(.bacteria, present: true)],
                                                      filters: filters, now: now)
        return result.items.first { $0.target == .bacteria }?.present
    }

    // MARK: NSF/ANSI 55

    func testClassACountsForBacteriaAndViruses() {
        let uv = filter(.uv, [claim(.bacteria, .nsf55, uvClass: .classA), claim(.viruses, .nsf55, uvClass: .classA)])
        XCTAssertNil(effect(uv, .bacteria).flag)
        XCTAssertNil(effect(uv, .viruses).flag)
        XCTAssertEqual(germsAtKitchen([uv]), false)
    }

    func testClassBNeverClearsGerms() {
        let uv = filter(.uv, [claim(.bacteria, .nsf55, uvClass: .classB)])
        XCTAssertEqual(effect(uv, .bacteria).reductionPercent, 0)
        XCTAssertEqual(effect(uv, .bacteria).flag, .uvClassBSupplemental)
        XCTAssertEqual(germsAtKitchen([uv]), true)
        // Not even on city water: Class B is supplemental everywhere.
        XCTAssertEqual(effect(uv, .bacteria, source: .publicWater).flag, .uvClassBSupplemental)
    }

    func testUnstatedClassIsTreatedLikeClassB() {
        let uv = filter(.uv, [claim(.bacteria, .nsf55)])
        XCTAssertEqual(effect(uv, .bacteria).flag, .uvClassBSupplemental)
        XCTAssertEqual(germsAtKitchen([uv]), true)
    }

    func testClassADoesNotCoverCysts() {
        let uv = filter(.uv, [claim(.cysts, .nsf55, uvClass: .classA)])
        XCTAssertEqual(effect(uv, .cysts).flag, .notCovered)
    }

    func testAClassBClaimDoesNotHideAUsableClaimOnTheSameProduct() {
        let unit = filter(.uv, [claim(.bacteria, .nsf55, uvClass: .classB), claim(.bacteria, .p231)])
        XCTAssertNil(effect(unit, .bacteria).flag)
        XCTAssertEqual(germsAtKitchen([unit]), false)
    }

    func testClassBFirstThenClassAUsesTheClassAReduction() {
        // The Class B claim is listed first and claims more; it must still be skipped.
        let uv = filter(.uv, [claim(.viruses, .nsf55, reduction: 99.9999, uvClass: .classB),
                              claim(.viruses, .nsf55, reduction: 99.99, uvClass: .classA)])
        let result = effect(uv, .viruses)
        XCTAssertNil(result.flag)
        XCTAssertEqual(result.reductionPercent, 99.99, accuracy: 1e-9)
    }

    func testOnlyRestrictedClaimsReportTheFirstRestriction() {
        let unit = filter(.uv, [claim(.bacteria, .nsf55, uvClass: .classB), claim(.bacteria, .nsf244)])
        XCTAssertEqual(effect(unit, .bacteria).flag, .uvClassBSupplemental)
        XCTAssertEqual(effect(unit, .bacteria).reductionPercent, 0)
        // On city water the NSF 244 claim is usable, so it wins over the Class B one.
        XCTAssertNil(effect(unit, .bacteria, source: .publicWater).flag)
    }

    // MARK: NSF/ANSI 244

    func testNSF244NeverClearsGermsInWellWater() {
        let unit = filter(.underSinkCarbon, [claim(.bacteria, .nsf244)])
        for source in [WaterSource.privateWell, .both, .notSure] {
            XCTAssertEqual(effect(unit, .bacteria, source: source).flag, .treatedWaterOnly, "\(source)")
            XCTAssertEqual(germsAtKitchen([unit], source: source), true, "\(source)")
        }
    }

    func testNSF244CountsOnPublicWater() {
        let unit = filter(.underSinkCarbon, [claim(.bacteria, .nsf244)])
        XCTAssertNil(effect(unit, .bacteria, source: .publicWater).flag)
        XCTAssertEqual(germsAtKitchen([unit], source: .publicWater), false)
    }

    // MARK: Cyst claims (NSF/ANSI 53 or 58)

    func testCystClaimCountsForCystsOnly() {
        for standard in [CertificationStandard.nsf53, .nsf58] {
            let unit = filter(.reverseOsmosis, [claim(.cysts, standard, reduction: 99.95)])
            XCTAssertNil(effect(unit, .cysts).flag, standard.name)
            XCTAssertGreaterThanOrEqual(effect(unit, .cysts).reductionPercent, ClaimTarget.cysts.requiredMicrobialReduction)
            XCTAssertEqual(effect(unit, .bacteria).flag, .notCovered, standard.name)
            XCTAssertEqual(effect(unit, .viruses).flag, .notCovered, standard.name)
            XCTAssertEqual(germsAtKitchen([unit]), true, "a cyst claim must not clear bacteria (\(standard.name))")
        }
    }

    func testRequiredReductions() {
        XCTAssertEqual(ClaimTarget.cysts.requiredMicrobialReduction, 99.9)
        XCTAssertEqual(ClaimTarget.bacteria.requiredMicrobialReduction, 99.99)
        XCTAssertEqual(ClaimTarget.viruses.requiredMicrobialReduction, 99.99)
    }

    // MARK: Bundled catalog

    /// A bundled NSF 55 claim without a class would silently stop counting for germs.
    @MainActor
    func testEveryBundledNSF55ClaimStatesItsClass() {
        let claims = ReferenceDataStore().sampleFilters.flatMap(\.claims).filter { $0.standard == .nsf55 }
        XCTAssertFalse(claims.isEmpty)
        for claim in claims {
            XCTAssertNotNil(claim.nsf55Class, claim.id)
        }
    }

    // MARK: Non-germ claims are unaffected

    func testSourceDoesNotChangeChemicalClaims() {
        let unit = filter(.reverseOsmosis, [CertificationClaim(standard: .nsf58, certifier: .nsf, target: .arsenic,
                                                               reductionPercent: 95, influentChallengeConcentration: 300,
                                                               source: ref)])
        for source in WaterSource.allCases {
            XCTAssertEqual(FilterRules.effect(of: unit, on: .arsenic, influent: 20, at: now, source: source).reductionPercent, 95)
        }
    }
}
