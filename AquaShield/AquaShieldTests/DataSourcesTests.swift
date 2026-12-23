//
//  DataSourcesTests.swift
//  AquaShieldTests
//
//  Settings > Data & Sources lists every dataset with a date and a link, under a one-line disclaimer.
//

import XCTest
@testable import AquaShield

final class DataSourcesTests: XCTestCase {

    @MainActor
    private var bundled: [Dataset] {
        DataSources.all(filterProducts: ReferenceDataStore.shared.filterProducts(custom: []))
    }

    @MainActor
    func testListsTheFourDatasets() {
        XCTAssertEqual(bundled.map(\.id), ["epa-service-areas", "ncwell", "epa-limits", "nsf-listings"])
    }

    @MainActor
    func testEveryDatasetHasADateAndAnHTTPSLink() {
        for dataset in bundled {
            XCTAssertEqual(dataset.url.scheme, "https", dataset.id)
            XCTAssertFalse(dataset.dateText.isEmpty, dataset.id)
            XCTAssertFalse(dataset.dateText.contains("unknown"), dataset.id)
            XCTAssertFalse(dataset.dateText.contains("Not yet"), dataset.id)
        }
    }

    @MainActor
    func testLinksPointAtTheRightPublishers() {
        let hosts = Dictionary(uniqueKeysWithValues: bundled.map { ($0.id, $0.url.host() ?? "") })
        XCTAssertEqual(hosts["epa-service-areas"], "www.epa.gov")
        XCTAssertEqual(hosts["ncwell"], "doi.org")
        XCTAssertEqual(hosts["epa-limits"], "www.epa.gov")
        XCTAssertEqual(hosts["nsf-listings"], "info.nsf.org")
    }

    func testDatesComeFromTheBundledMetadata() throws {
        let info = WaterSystemDataInfo(sourceName: "EPA", sourceURL: "https://www.epa.gov/x", version: "v",
                                       downloaded: "2026-10-24", systems: 12)
        let list = DataSources.all(waterSystems: info, limitSources: [SourceRef.epaNPDWR], filterProducts: [])
        let systems = try XCTUnwrap(list.first { $0.id == "epa-service-areas" })
        XCTAssertEqual(systems.dateText, "Downloaded \(DataSources.dayText(try XCTUnwrap(DataSources.isoDay("2026-10-24"))))")
        XCTAssertTrue(systems.detail.contains("12"))
        let limits = try XCTUnwrap(list.first { $0.id == "epa-limits" })
        XCTAssertEqual(limits.dateText, "Checked \(DataSources.dayText(SourceRef.limitsLastVerified))")
        // With no checked filter products, it says so rather than inventing a date.
        XCTAssertEqual(list.first { $0.id == "nsf-listings" }?.dateText, "Not yet checked")
    }

    func testUnverifiedLimitsDoNotSetTheCheckedDate() {
        let list = DataSources.all(waterSystems: nil, limitSources: [SourceRef("Unchecked")], filterProducts: [])
        XCTAssertEqual(list.first { $0.id == "epa-limits" }?.dateText, "Not yet checked")
        XCTAssertEqual(list.first { $0.id == "epa-service-areas" }?.dateText, "Download date unknown")
    }

    func testDayTextKeepsTheUTCDay() {
        // Stored as UTC midnight; must not slip to the 22nd in US time zones.
        XCTAssertTrue(DataSources.dayText(SourceRef.limitsLastVerified).contains("23"))
    }

    func testDisclaimerIsOneLineAboutCertifiedLabs() {
        XCTAssertTrue(DataSources.disclaimer.contains("information only"))
        XCTAssertTrue(DataSources.disclaimer.contains("certified lab"))
        XCTAssertFalse(DataSources.disclaimer.contains("\n"))
    }
}
