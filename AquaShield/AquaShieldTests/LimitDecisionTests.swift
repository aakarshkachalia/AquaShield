//
//  LimitDecisionTests.swift
//  AquaShieldTests
//
//  Lead at 10 ppb with any detection a caution; radon scored at 4,000 with 300 explained; GenX kept at
//  10 ppt with its rescission status and the NC DHHS 140 ppt goal explained.
//

import XCTest
@testable import AquaShield

final class LimitDecisionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Lead

    func testLeadActionLevelIs10() {
        let info = ContaminantInfo.info(for: .lead)
        XCTAssertEqual(info.maximumLimit, 10)
        XCTAssertTrue(info.limitSource.contains("Lead and Copper Rule Improvements"))
        XCTAssertTrue(info.limitSource.contains("Nov 2027"))
        XCTAssertTrue(info.plainSummary.contains("zero"))
        XCTAssertEqual(Interpretation.interpret(.lead, value: 10).tier, .above)
        XCTAssertEqual(Interpretation.interpret(.lead, value: 12).chipLabel, "Above limit")
    }

    func testAnyDetectedLeadIsACaution() {
        for ppb in [0.5, 1, 3, 4.9] {
            let i = Interpretation.interpret(.lead, value: ppb)
            XCTAssertEqual(i.tier, .watch, "\(ppb) ppb")
            XCTAssertEqual(i.chipLabel, "Caution", "\(ppb) ppb")
            XCTAssertTrue(i.sentence.contains("no known safe level"), "\(ppb) ppb")
        }
        XCTAssertEqual(Interpretation.interpret(.lead, value: 6).chipLabel, "Watch")
    }

    func testLeadNonDetectAndZeroAreNotCautions() {
        XCTAssertEqual(Interpretation.interpretNonDetect(.lead, detectionLimit: 1).tier, .safe)
        XCTAssertEqual(Interpretation.interpret(.lead, value: 0).tier, .safe)
    }

    func testOtherContaminantsKeepTheLowChip() {
        XCTAssertEqual(Interpretation.interpret(.arsenic, value: 1).chipLabel, "Low")
    }

    func testTapLeadDetectionIsAtLeastFair() {
        func level(_ reading: Reading?) -> TapItem.Level? {
            WellHealthScore.waterHealthScore(tap: .kitchen, source: .privateWell, readings: [reading].compactMap { $0 },
                                             filters: [], now: now).items.first { $0.target == .lead }?.level
        }
        XCTAssertEqual(level(.amount(.lead, 1)), .fair)
        XCTAssertEqual(level(.amount(.lead, 1, nonDetect: true)), .good)
        XCTAssertEqual(level(.amount(.lead, 0)), .good)
        XCTAssertEqual(level(.amount(.lead, 10)), .unsafe)
    }

    func testCityLeadLimitIs10() {
        XCTAssertEqual(UtilityReportRules.limit(for: .lead).value, 10)
    }

    // MARK: Radon

    func testRadonScoredAt4000With300Explained() {
        let info = ContaminantInfo.info(for: .radon)
        XCTAssertEqual(info.maximumLimit, 4000)
        XCTAssertTrue(info.limitSource.contains("never finalized"))
        XCTAssertTrue(info.limitSource.contains("no enforceable federal limit"))
        XCTAssertTrue(info.plainSummary.contains("300 pCi/L"))
        // 300–3,999 is not scored as over the limit.
        XCTAssertFalse(Interpretation.interpret(.radon, value: 1500).isHealthExceedance)
        XCTAssertTrue(Interpretation.interpret(.radon, value: 4000).isHealthExceedance)
    }

    // MARK: GenX

    func testGenXKeptAt10WithStatusAndNCGoal() {
        let info = ContaminantInfo.info(for: .genx)
        XCTAssertEqual(info.maximumLimit, 10)
        XCTAssertEqual(info.limitSource, "EPA 2024 limit, proposed for rescission in May 2026")
        XCTAssertTrue(info.plainSummary.contains("140 ppt"))
        XCTAssertEqual(ContaminantInfo.info(for: .pfoa).limitSource, "EPA MCL (2024 PFAS rule)")
        XCTAssertFalse(ContaminantInfo.info(for: .pfoa).plainSummary.contains("140 ppt"))
    }

    // MARK: Sources

    func testCorrectedGermSources() {
        XCTAssertTrue(ContaminantInfo.info(for: .totalColiform).limitSource.contains("Revised Total Coliform Rule"))
        XCTAssertTrue(ContaminantInfo.info(for: .totalColiform).limitSource.contains("NC DHHS"))
        XCTAssertTrue(ContaminantInfo.info(for: .eColi).limitSource.contains("Revised Total Coliform Rule"))
    }
}
