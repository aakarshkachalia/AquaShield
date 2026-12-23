//
//  NitrateBasisTests.swift
//  AquaShieldTests
//
//  Nitrate can be reported "as N" (what EPA's 10 mg/L limit uses) or "as NO₃" (about 4.43× higher).
//  Lines below use the wording real NC and commercial lab reports print.
//

import XCTest
@testable import AquaShield

final class NitrateBasisTests: XCTestCase {
    private typealias Basis = LabReportParser.NitrateBasis

    private func nitrateRow(_ line: String) throws -> LabReportParser.ParsedRow {
        let row = try XCTUnwrap(LabReportParser.parseRow(line), "no row for \(line)")
        XCTAssertEqual(row.contaminant, .nitrate, line)
        return row
    }

    // MARK: Detecting the basis

    func testNitrogenBasisWordings() throws {
        for line in ["Nitrate as N  2.3  mg/L  EPA 300.0",
                     "Nitrate-N  2.3  ppm",
                     "NO3-N  2.3  mg/L",
                     "Nitrate-Nitrogen  2.3  mg/L",
                     "Nitrate (as N)  2.3  mg/L",
                     "Nitrate/Nitrite (as N)  2.3  mg/L",
                     "Nitrate  2.3  mg/L as N"] {
            let row = try nitrateRow(line)
            XCTAssertEqual(row.nitrateBasis, .asNitrogen, line)
            XCTAssertEqual(row.normalizedValue ?? -1, 2.3, accuracy: 1e-9, line)
        }
    }

    func testNitrateIonBasisIsDividedBy443() throws {
        for line in ["Nitrate as NO3  44.3  mg/L",
                     "Nitrate (as NO3)  44.3  mg/L",
                     "Nitrate  44.3  mg/L as NO3",
                     "Nitrate as NO₃  44.3  mg/L"] {
            let row = try nitrateRow(line)
            XCTAssertEqual(row.nitrateBasis, .asNitrate, line)
            XCTAssertEqual(row.normalizedValue ?? -1, 10.0, accuracy: 1e-9, line)
            XCTAssertTrue(row.notes.contains { $0.text.contains("4.43") }, line)
        }
    }

    func testPlainNitrateOrNO3IsUnknownAndFlagged() throws {
        for line in ["Nitrate  20  mg/L", "NO3  20  mg/L", "Nitrate, NO3  20  mg/L"] {
            let row = try nitrateRow(line)
            XCTAssertEqual(row.nitrateBasis, .unknown, line)
            XCTAssertTrue(row.needsReview, line)
        }
    }

    func testBelowDetectionLimitIsConvertedToo() throws {
        let row = try nitrateRow("Nitrate as NO3  <0.443  mg/L")
        XCTAssertEqual(row.normalizedDetectionLimit ?? -1, 0.1, accuracy: 1e-9)
    }

    func testNotDetectedNeedsNoBasis() throws {
        let row = try nitrateRow("Nitrate  ND  mg/L")
        XCTAssertNil(row.nitrateBasis)
        XCTAssertFalse(ReviewRow(parsed: row).needsNitrateBasis)
    }

    func testOtherContaminantsAreUnaffected() throws {
        let row = try XCTUnwrap(LabReportParser.parseRow("Arsenic as As  0.004  mg/L"))
        XCTAssertNil(row.nitrateBasis)
        XCTAssertEqual(row.normalizedValue ?? -1, 4, accuracy: 1e-9)
    }

    // MARK: Asking the user

    func testUnknownBasisShowsBothReadingsAndBlocksSaving() throws {
        var review = ReviewRow(parsed: try nitrateRow("Nitrate  20  mg/L"))
        XCTAssertTrue(review.needsNitrateBasis)
        XCTAssertTrue(review.needsReview)
        XCTAssertFalse(review.isSavable)
        XCTAssertNil(review.preview)

        let options = review.nitrateAlternatives
        XCTAssertEqual(options.map(\.basis), [.asNitrogen, .asNitrate])
        XCTAssertEqual(options[0].interpretation.tier, .above)        // 20 mg/L as N: twice the limit
        XCTAssertEqual(options[1].interpretation.tier, .safe)         // 20 ÷ 4.43 ≈ 4.5 mg/L as N
        XCTAssertEqual(options[1].interpretation.chipLabel, "Low")

        review.nitrateBasis = .asNitrate
        XCTAssertFalse(review.needsNitrateBasis)
        XCTAssertTrue(review.isSavable)
        XCTAssertEqual(review.normalized ?? -1, 20 / 4.43, accuracy: 1e-9)
        XCTAssertTrue(review.nitrateAlternatives.isEmpty)
    }

    func testChoosingNitrogenKeepsTheNumber() throws {
        var review = ReviewRow(parsed: try nitrateRow("NO3  6  mg/L"))
        review.nitrateBasis = .asNitrogen
        XCTAssertEqual(review.normalized ?? -1, 6, accuracy: 1e-9)
        XCTAssertTrue(review.isSavable)
    }

    func testBlankRowSwitchedToNitrateMustChooseABasis() {
        var review = ReviewRow()
        review.contaminant = .nitrate
        review.valueText = "5"
        review.unit = .mgL
        XCTAssertTrue(review.needsNitrateBasis)
        XCTAssertFalse(review.isSavable)
    }

    @MainActor
    func testSavedValueIsNitrogenBasis() throws {
        var review = ReviewRow(parsed: try nitrateRow("Nitrate as NO3  44.3  mg/L"))
        review.edited = true
        let result = ScanDraft.makeResult(rows: [review], date: .now, labName: "")
        let analyte = try XCTUnwrap(Analyte.allCases.first { $0.contaminant == .nitrate })
        XCTAssertEqual(result.value(for: analyte) ?? -1, 10, accuracy: 1e-9)
    }
}
