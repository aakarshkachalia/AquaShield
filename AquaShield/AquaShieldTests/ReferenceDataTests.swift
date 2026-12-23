//
//  ReferenceDataTests.swift
//  AquaShieldTests
//
//  The JSON reference tables load, are versioned, and match the compiled fallback values, so moving
//  data to JSON changes nothing about scoring or interpretation.
//

import XCTest
@testable import AquaShield

final class ReferenceDataTests: XCTestCase {

    private func describe(_ limit: RegulatoryLimit) -> String {
        switch limit {
        case .maximum(let v): "max \(v)"
        case .range(let low, let high): "range \(low)-\(high)"
        case .mustBeAbsent: "absent"
        case .none: "none"
        }
    }

    func testLimitsJSONMatchesCompiledValues() {
        XCTAssertGreaterThanOrEqual(ReferenceLimits.version, 1)
        for id in ContaminantID.allCases {
            let record = ReferenceLimits.table[id]
            XCTAssertNotNil(record, "\(id) missing from ContaminantLimits.json")
            let compiled = ContaminantInfo.compiledInfo(for: id)
            let live = ContaminantInfo.info(for: id)
            XCTAssertEqual(describe(live.limit), describe(compiled.limit), "\(id)")
            XCTAssertEqual(live.healthAdvisory?.value, compiled.healthAdvisory?.value, "\(id)")
            // Each limit either cites an allowed agency page with the date it was checked, or still needs checking.
            if let source = record?.source, !source.needsVerification {
                let host = source.sourceURL?.host() ?? ""
                XCTAssertTrue(Self.allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }, "\(id): \(host)")
                XCTAssertNotNil(source.lastVerified, "\(id)")
                if let extra = source.additionalURL?.host() {
                    XCTAssertTrue(Self.allowedHosts.contains { extra == $0 || extra.hasSuffix("." + $0) }, "\(id): \(extra)")
                }
            } else {
                XCTAssertNil(record?.source.lastVerified, "\(id) is unverified but has a date")
            }
        }
    }

    /// Agency hosts approved for limit sources (usgs.gov only for the hardness scale).
    static let allowedHosts = ["epa.gov", "ncdhhs.gov", "deq.nc.gov", "nsf.org", "usgs.gov"]

    func testLimitSourcesAndDates() throws {
        let verified = try XCTUnwrap(ReferenceLimits.table[.arsenic]?.source.lastVerified)
        XCTAssertEqual(verified, SourceRef.limitsLastVerified)
        XCTAssertEqual(ReferenceLimits.table[.lead]?.limit.value, 10)
        // Every limit is now checked against an agency page.
        for (id, record) in ReferenceLimits.table {
            XCTAssertFalse(record.source.needsVerification, "\(id)")
            XCTAssertEqual(record.source.lastVerified, SourceRef.limitsLastVerified, "\(id)")
        }
        // Radon: EPA's archived fact sheet on the 1999 proposal (300 and 4,000 pCi/L).
        XCTAssertEqual(ReferenceLimits.table[.radon]?.source.sourceURL?.host(), "archive.epa.gov")
        // Hardness: the USGS soft / moderately hard / hard / very hard scale.
        XCTAssertEqual(ReferenceLimits.table[.hardness]?.source.sourceURL?.host(), "www.usgs.gov")
        // GenX: the PFAS rule page plus the rescission proposal, which the main page doesn't mention.
        let genx = try XCTUnwrap(ReferenceLimits.table[.genx]?.source)
        XCTAssertEqual(genx.sourceURL?.absoluteString, "https://www.epa.gov/sdwa/and-polyfluoroalkyl-substances-pfas")
        XCTAssertEqual(genx.additionalURL?.absoluteString, "https://www.epa.gov/sdwa/proposed-pfas-rescission-rule")
        XCTAssertNil(ReferenceLimits.table[.arsenic]?.source.additionalURL)
        XCTAssertEqual(TargetLimit.limit(for: .viruses)?.source, SourceRef.epaSWTR.sourceName)
        XCTAssertEqual(TargetLimit.limit(for: .cysts)?.source, SourceRef.epaSWTR.sourceName)
        XCTAssertEqual(TargetLimit.limit(for: .bacteria)?.source, SourceRef.epaRTCR.sourceName)
    }

    func testStandardsJSONMatchesCompiledValues() {
        for standard in CertificationStandard.allCases {
            XCTAssertNotNil(ReferenceStandards.table[standard], "\(standard) missing")
            XCTAssertEqual(standard.allowedTargets, standard.compiledAllowedTargets, "\(standard)")
        }
        XCTAssertEqual(CertificationStandard.nsf177.allowedTargets, [.freeChlorine])
    }

    func testVerificationRegisterHasEveryNote() {
        XCTAssertGreaterThanOrEqual(VerificationRegister.entries.count, 60)
        // An entry counts as checked only with an agency URL and the date it was checked.
        for entry in VerificationRegister.entries where !entry.needsVerification {
            XCTAssertNotNil(entry.sourceURL, entry.id)
            XCTAssertNotNil(entry.lastVerified, entry.id)
        }
        XCTAssertEqual(Set(VerificationRegister.entries.map(\.id)).count, VerificationRegister.entries.count)
    }

    @MainActor
    func testSampleFiltersLoadThroughReferenceStore() {
        let store = ReferenceDataStore()
        XCTAssertGreaterThanOrEqual(store.filterCatalogVersion, 1)
        XCTAssertFalse(store.sampleFilters.isEmpty)
        XCTAssertNotNil(store.product(id: "brita-tidal-ob06", custom: []))
        XCTAssertNil(store.product(id: "", custom: []))
    }
}
