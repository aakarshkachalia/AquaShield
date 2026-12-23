//
//  SharedScoreRuleTests.swift
//  AquaShieldTests
//
//  The Well Health Score and the Water Health Score share one germ rule and one manganese rule, so the
//  same water can't get two different answers. Also covers the "EPA limit" / "Low" wording.
//

import XCTest
@testable import AquaShield

final class SharedScoreRuleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func waterScore(_ readings: [Reading?]) -> WaterHealthScoreResult {
        WellHealthScore.waterHealthScore(tap: .kitchen, source: .privateWell, readings: readings.compactMap { $0 },
                                         filters: [], now: now)
    }

    /// Every key test on file and clean, plus whatever the test adds.
    private func wellInput(_ extra: (inout WellHealthScore.Input) -> Void) -> WellHealthScore.Input {
        var input = WellHealthScore.Input()
        input.values = [.nitrate: 0.1, .arsenic: 0.1, .lead: 0.1, .manganese: 1, .pH: 7.2]
        input.presence = [.totalColiform: false, .eColi: false]
        extra(&input)
        return input
    }

    // MARK: S1 — germs

    func testGermCapRule() {
        XCTAssertEqual(WellHealthScore.germCap(eColi: true, coliform: true), 10)
        XCTAssertEqual(WellHealthScore.germCap(eColi: true, coliform: false), 10)
        XCTAssertEqual(WellHealthScore.germCap(eColi: false, coliform: true), 40)
        XCTAssertNil(WellHealthScore.germCap(eColi: false, coliform: false))
    }

    func testBothScoresAgreeOnEColi() {
        let well = WellHealthScore.compute(wellInput { $0.presence = [.totalColiform: true, .eColi: true] })
        let tap = waterScore([.presence(.bacteria, present: true, eColi: true)])
        XCTAssertLessThanOrEqual(well.score ?? 100, 10)
        XCTAssertLessThanOrEqual(tap.score, 10)
    }

    func testBothScoresAgreeOnColiformWithoutEColi() {
        let well = WellHealthScore.compute(wellInput { $0.presence = [.totalColiform: true, .eColi: false] })
        let tap = waterScore([.presence(.bacteria, present: true, eColi: false)])
        XCTAssertEqual(well.score, 40)
        XCTAssertEqual(tap.score, 40)
    }

    func testStoredEColiResultReachesTheWaterScore() {
        let result = LabResult(date: now)
        result.totalColiform = .present
        result.eColi = .present
        let reading = result.tapReadings().first { $0.target == .bacteria }
        XCTAssertEqual(reading?.isEColi, true)

        result.eColi = .absent
        XCTAssertEqual(result.tapReadings().first { $0.target == .bacteria }?.isEColi, false)
    }

    func testShowerIsNotCappedForGerms() {
        let shower = WellHealthScore.waterHealthScore(tap: TapLocation(kind: .shower), source: .privateWell,
                                                      readings: [.presence(.bacteria, present: true, eColi: true)],
                                                      filters: [], now: now)
        XCTAssertGreaterThan(shower.score, 10)
    }

    // MARK: S2 — manganese

    func testManganesePenaltyParts() {
        // 25 ppb: half the staining guideline, well under the health advisory.
        var parts = WellHealthScore.manganesePenalty(ppb: 25)
        XCTAssertEqual(parts.aesthetic, 5, accuracy: 1e-9)
        XCTAssertEqual(parts.health, 30 * 25 / 300, accuracy: 1e-9)

        // 150 ppb: 3× the staining guideline → staining capped at 10; half the advisory → 15 health.
        parts = WellHealthScore.manganesePenalty(ppb: 150)
        XCTAssertEqual(parts.aesthetic, 10, accuracy: 1e-9)
        XCTAssertEqual(parts.health, 15, accuracy: 1e-9)

        // At or above 300 ppb the health part maxes out at 30.
        parts = WellHealthScore.manganesePenalty(ppb: 600)
        XCTAssertEqual(parts.health, 30, accuracy: 1e-9)
        XCTAssertEqual(parts.aesthetic, 10, accuracy: 1e-9)
    }

    func testBothScoresTakeTheSameManganesePoints() {
        for ppb in [10.0, 49, 50, 120, 299] {
            let expected = WellHealthScore.manganesePenalty(ppb: ppb)
            XCTAssertEqual(WellHealthScore.penalty(for: .manganese, value: ppb), expected.health + expected.aesthetic,
                           accuracy: 1e-9, "Well score at \(ppb) ppb")

            let tap = waterScore([.amount(.manganese, ppb)])
            let item = tap.items.first { $0.target == .manganese }
            XCTAssertEqual(item?.penalty ?? -1, expected.health, accuracy: 1e-9, "tap health at \(ppb) ppb")
            XCTAssertEqual(item?.stainingPenalty ?? -1, expected.aesthetic, accuracy: 1e-9, "tap staining at \(ppb) ppb")
        }
    }

    func testTapStainingStillSharesTheTenPointAestheticCap() {
        // Iron at 3× its guideline and manganese at 3× its staining guideline: together at most 10 points.
        let tap = waterScore([.amount(.iron, 900), .amount(.manganese, 150)])
        let health = tap.items.first { $0.target == .manganese }?.penalty ?? 0
        XCTAssertEqual(Double(100 - tap.score), health + WellHealthScore.tapAestheticMaxTotal, accuracy: 0.5)
    }

    func testManganeseAboveStainingGuidelineIsFlaggedAtTheTap() {
        let tap = waterScore([.amount(.manganese, 80)])
        XCTAssertEqual(tap.items.first { $0.target == .manganese }?.level, .poor)
        let unsafe = waterScore([.amount(.manganese, 320)])
        XCTAssertEqual(unsafe.items.first { $0.target == .manganese }?.level, .unsafe)
    }

    // MARK: One aesthetic cap (iron, pH, manganese staining, hardness, …)

    func testAestheticTotalIsCappedAtTen() {
        XCTAssertEqual(WellHealthScore.aestheticTotal([]), 0)
        XCTAssertEqual(WellHealthScore.aestheticTotal([3, 4]), 7, accuracy: 1e-9)
        XCTAssertEqual(WellHealthScore.aestheticTotal([15, 15, 5]), 10, accuracy: 1e-9)
        XCTAssertEqual(WellHealthScore.tapAestheticMaxTotal, WellHealthScore.aestheticMaxTotal)
    }

    func testPHAndHardnessAreAestheticOnly() {
        let lowPH = WellHealthScore.penaltyParts(for: .pH, value: 5.0)
        XCTAssertEqual(lowPH.health, 0)
        XCTAssertEqual(lowPH.aesthetic, 15, accuracy: 1e-9)
        let iron = WellHealthScore.penaltyParts(for: .iron, value: 900)
        XCTAssertEqual(iron.health, 0)
        XCTAssertGreaterThan(iron.aesthetic, 10)
        XCTAssertEqual(WellHealthScore.penaltyParts(for: .hardness, value: 250).health, 0)
    }

    func testWellScoreTakesAtMostTenForAllNuisanceIssuesCombined() {
        // Iron 3×, pH 1.5 units low, very hard, manganese 3× staining: 15 + 15 + 5 + 10 raw nuisance points.
        let input = wellInput {
            $0.values[.iron] = 900
            $0.values[.pH] = 5.0
            $0.values[.hardness] = 250
            $0.values[.manganese] = 150
        }
        let result = WellHealthScore.compute(input)
        let health = input.values.reduce(0) { $0 + WellHealthScore.penaltyParts(for: $1.key, value: $1.value).health }
        XCTAssertEqual(result.rawScore, 100 - health - 10, accuracy: 1e-9)
        XCTAssertEqual(result.factors.reduce(0) { $0 + $1.aestheticPenalty }, 45, accuracy: 1e-9)
    }

    func testIronAloneStillCountsUpToTheCap() {
        let result = WellHealthScore.compute(wellInput { $0.values[.iron] = 900 })
        let clean = WellHealthScore.compute(wellInput { _ in })
        XCTAssertEqual(clean.rawScore - result.rawScore, 10, accuracy: 0.5)
    }

    func testBothScoresCapTheSameNuisanceMix() {
        let tap = waterScore([.amount(.iron, 900), .amount(.manganese, 150)])
        let wellParts = [WellHealthScore.penaltyParts(for: .iron, value: 900),
                         WellHealthScore.penaltyParts(for: .manganese, value: 150)]
        let wellPoints = wellParts.reduce(0) { $0 + $1.health } + WellHealthScore.aestheticTotal(wellParts.map(\.aesthetic))
        XCTAssertEqual(Double(100 - tap.score), wellPoints, accuracy: 0.5)
    }

    func testLowPHDetailMentionsLeadAndCopper() {
        let low = Interpretation.interpret(.pH, value: 5.8)
        XCTAssertTrue(low.sentence.contains("Low pH can pull lead and copper from pipes. Test for both."))
        XCTAssertFalse(Interpretation.interpret(.pH, value: 9.0).sentence.contains("Low pH"))
        XCTAssertFalse(Interpretation.interpret(.pH, value: 7.0).sentence.contains("Low pH"))
    }

    // MARK: W1 — wording

    func testLowChipAndEPALimitWording() {
        let low = Interpretation.interpret(.arsenic, value: 2)
        XCTAssertEqual(low.chipLabel, "Low")
        XCTAssertTrue(low.sentence.contains("EPA limit"))
        XCTAssertFalse(low.sentence.contains("safe limit"))
        XCTAssertNotEqual(low.chipLabel, "Not detected")
    }

    func testNotDetectedOnlyForLabNonDetects() {
        XCTAssertEqual(Interpretation.interpretNonDetect(.arsenic, detectionLimit: 1).chipLabel, "Not detected")
        XCTAssertEqual(Interpretation.interpret(.arsenic, value: 0).chipLabel, "Low")
        XCTAssertEqual(Interpretation.interpret(.totalColiform, present: false).chipLabel, "Absent")
    }

    func testQuestAnswerSaysLowButKeepsItsStoredValue() {
        XCTAssertEqual(QuestAnswer.safe.label, "Low")
        XCTAssertEqual(QuestAnswer.safe.rawValue, "safe")
    }
}
