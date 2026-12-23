//
//  ExampleDataTests.swift
//  AquaShieldTests
//
//  Made-up placeholder numbers must never be shown as if they were real.
//

import XCTest
@testable import AquaShield

final class ExampleDataTests: XCTestCase {
    func testExampleCountyMeansAreNeverTreatedAsReal() throws {
        let data = try XCTUnwrap(CountyWellData.loadBundled())
        for record in data.records where record.sample {
            XCTAssertFalse(record.hasRealMean, "\(record.county) \(record.contaminant) has an example mean")
        }
    }

    func testRealRecordKeepsItsMean() {
        let real = CountyWellRecord(county: "Wake", contaminant: "arsenic", pctAboveStandard: 1,
                                    meanConcentration: 2, unit: "ppb", nWells: 50, sample: false)
        XCTAssertTrue(real.hasRealMean)
    }

    func testBundledCountyTrendsAreFlaggedAsExampleData() throws {
        // The bundled CSV is synthetic: it must say so, so every chart shows the "Example data" tag.
        let trends = try XCTUnwrap(CountyTrendData.loadBundled())
        XCTAssertTrue(trends.isSample)
    }
}
