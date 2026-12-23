//
//  ErrorStateTests.swift
//  AquaShieldTests
//
//  Error and empty states: an address outside the maps is never called a private well, network
//  failures say "offline" instead of "not found", and OCR failures say what went wrong and what to do.
//

import MapKit
import XCTest
@testable import AquaShield

final class ErrorStateTests: XCTestCase {

    // MARK: Address outside the EPA service-area data

    private let emptyIndex = WaterSystemIndex(areas: [])

    func testOutsideCoverageIsNotCalledAPrivateWell() {
        // Atlanta, GA: no NC system and no NC tract.
        let estimate = WaterSourceEstimate.estimate(latitude: 33.749, longitude: -84.388, index: emptyIndex,
                                                    insideCoverage: false)
        XCTAssertEqual(estimate.kind, .outsideCoverage)
        XCTAssertNil(estimate.suggestedSource)
        XCTAssertEqual(estimate.confidence, .none)
        XCTAssertTrue(estimate.headline.contains("outside North Carolina"))
        XCTAssertNotNil(estimate.nextStep)
    }

    func testInsideCoverageWithNoSystemIsStillLikelyWell() {
        let estimate = WaterSourceEstimate.estimate(latitude: 35.5, longitude: -79.4, index: emptyIndex,
                                                    insideCoverage: true)
        XCTAssertEqual(estimate.kind, .likelyWell)
        XCTAssertNil(estimate.nextStep)
    }

    func testUnknownCoverageKeepsTheOldBehavior() {
        let estimate = WaterSourceEstimate.estimate(latitude: 35.5, longitude: -79.4, index: emptyIndex)
        XCTAssertEqual(estimate.kind, .likelyWell)
    }

    func testNoAddressGivesANextStep() {
        let estimate = WaterSourceEstimate.estimate(latitude: nil, longitude: nil, index: emptyIndex)
        XCTAssertEqual(estimate.kind, .unknown)
        XCTAssertNotNil(estimate.nextStep)
    }

    func testOutsideCoverageRoundTripsThroughStorage() throws {
        let data = try JSONEncoder().encode(WaterSourceEstimate(kind: .outsideCoverage))
        XCTAssertEqual(try JSONDecoder().decode(WaterSourceEstimate.self, from: data).kind, .outsideCoverage)
    }

    // MARK: No network

    func testNetworkErrorsAreOffline() {
        typealias Problem = AddressSearch.Problem
        XCTAssertEqual(Problem.classify(URLError(.notConnectedToInternet)), .offline)
        XCTAssertEqual(Problem.classify(URLError(.timedOut)), .offline)
        XCTAssertEqual(Problem.classify(NSError(domain: MKError.errorDomain, code: Int(MKError.Code.serverFailure.rawValue))),
                       .offline)
        // A network error wrapped inside another error still counts.
        let wrapped = NSError(domain: "GEOErrorDomain", code: -8,
                              userInfo: [NSUnderlyingErrorKey: URLError(.networkConnectionLost) as NSError])
        XCTAssertEqual(Problem.classify(wrapped), .offline)
    }

    func testOtherErrorsAreNotFound() {
        typealias Problem = AddressSearch.Problem
        XCTAssertEqual(Problem.classify(NSError(domain: MKError.errorDomain, code: Int(MKError.Code.placemarkNotFound.rawValue))),
                       .notFound)
        XCTAssertEqual(Problem.classify(nil), .notFound)
    }

    func testProblemMessagesGiveANextStep() {
        XCTAssertTrue(AddressSearch.Problem.offline.message.contains("connection"))
        XCTAssertTrue(AddressSearch.Problem.offline.message.contains("county"))
        XCTAssertTrue(AddressSearch.Problem.notFound.message.contains("county"))
    }

    // MARK: OCR failure

    func testOCRFailuresAreSpecificAndOfferManualEntry() {
        let unreadable = ReportOCR.OCRError.unreadable
        let noResults = ReportOCR.OCRError.noResults
        XCTAssertNotEqual(unreadable.title, noResults.title)
        XCTAssertNotEqual(unreadable.errorDescription, noResults.errorDescription)
        for error in [unreadable, noResults] {
            XCTAssertTrue(error.errorDescription?.contains("by hand") == true, "\(error)")
        }
        XCTAssertTrue(unreadable.errorDescription?.contains("light") == true)
        XCTAssertTrue(noResults.errorDescription?.contains("results") == true)
    }
}
