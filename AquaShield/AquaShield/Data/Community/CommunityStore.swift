//
//  CommunityStore.swift
//  AquaShield
//
//  CloudKit public database for the community map and the sponsor count. Used only after the user turns on
//  "Community water map" (NetworkFeature.communityMap). Health, symptom and household data never go here.
//
//  CloudKit schema (container iCloud.com.aakarshkachalia.aquashieldnc, public database):
//    SharedResult   zip (String, Queryable + Sortable), month (String), source (String), method (String),
//                   bands (String, JSON {analyte: below|near|above}). World readable; creator can delete.
//    SponsorTally   county (String, Queryable), testsSponsored (Int64), partnerName (String),
//                   donateURL (String), updated (Date). Set Create/Write to the maintainer role only.
//

import CloudKit
import Foundation
import Observation

/// One result this phone shared, kept locally so the user can find and delete it.
nonisolated struct SharedEntry: Codable, Sendable, Identifiable, Equatable {
    let recordName: String
    let zip: String
    let month: String
    let sharedAt: Date
    /// Ties the entry to the lab result it came from (its creation time), so the Share button knows.
    let resultKey: String
    var id: String { recordName }
}

@MainActor
@Observable
final class CommunityStore {
    private(set) var areas: [CommunityArea] = []
    private(set) var tally: SponsorTally?
    private(set) var loading = false
    private(set) var problem: String?

    private let container = CKContainer(identifier: "iCloud.com.aakarshkachalia.aquashieldnc")
    private var database: CKDatabase { container.publicCloudDatabase }

    static let sharedEntriesKey = "communitySharedEntries"

    static func resultKey(_ result: LabResult) -> String {
        String(Int(result.createdAt.timeIntervalSince1970))
    }

    /// Loads every shared NC result (ZIPs start with 27 or 28) and aggregates on the phone.
    func refresh(county: String?) async {
        loading = true
        problem = nil
        defer { loading = false }
        do {
            var results: [SharedResult] = []
            let query = CKQuery(recordType: "SharedResult", predicate: NSPredicate(format: "zip BEGINSWITH %@", "2"))
            var (matches, cursor) = try await database.records(matching: query, resultsLimit: CKQueryOperation.maximumResults)
            results += matches.compactMap { try? $0.1.get() }.compactMap(Self.decode)
            while let next = cursor {
                (matches, cursor) = try await database.records(continuingMatchFrom: next)
                results += matches.compactMap { try? $0.1.get() }.compactMap(Self.decode)
            }
            areas = CommunityAggregate.areas(results)
            tally = try await fetchTally(county: county ?? "Wake")
        } catch {
            problem = Self.message(for: error)
        }
    }

    private func fetchTally(county: String) async throws -> SponsorTally? {
        let query = CKQuery(recordType: "SponsorTally", predicate: NSPredicate(format: "county == %@", county))
        let (matches, _) = try await database.records(matching: query, resultsLimit: 1)
        guard let record = matches.compactMap({ try? $0.1.get() }).first else { return nil }
        return SponsorTally(county: county,
                            testsSponsored: (record["testsSponsored"] as? Int64).map(Int.init) ?? 0,
                            partnerName: record["partnerName"] as? String ?? "",
                            donateURL: (record["donateURL"] as? String).flatMap(URL.init(string:)),
                            updated: record["updated"] as? Date)
    }

    /// Saves one result. Needs iCloud sign-in. Returns the entry to remember locally.
    func share(_ payload: SharedResult, resultKey: String) async throws -> SharedEntry {
        let status = try await container.accountStatus()
        guard status == .available else { throw CommunityError.noICloud }
        let record = CKRecord(recordType: "SharedResult")
        record["zip"] = payload.zip
        record["month"] = payload.month
        record["source"] = payload.source
        record["method"] = payload.method
        record["bands"] = String(data: try JSONEncoder().encode(payload.bands), encoding: .utf8)
        let saved = try await database.save(record)
        return SharedEntry(recordName: saved.recordID.recordName, zip: payload.zip, month: payload.month,
                           sharedAt: .now, resultKey: resultKey)
    }

    func delete(_ entry: SharedEntry) async throws {
        _ = try await database.deleteRecord(withID: CKRecord.ID(recordName: entry.recordName))
    }

    nonisolated static func decode(_ record: CKRecord) -> SharedResult? {
        guard let zip = record["zip"] as? String, let month = record["month"] as? String,
              let json = record["bands"] as? String, let data = json.data(using: .utf8),
              let bands = try? JSONDecoder().decode([String: ResultBand].self, from: data) else { return nil }
        return SharedResult(zip: zip, month: month, source: record["source"] as? String ?? "",
                            method: record["method"] as? String ?? "", bands: bands)
    }

    nonisolated static func message(for error: Error) -> String {
        if let ck = error as? CKError {
            switch ck.code {
            case .networkUnavailable, .networkFailure:
                return String(localized: "Can't reach iCloud. Check your connection.")
            case .notAuthenticated:
                return String(localized: "Sign in to iCloud in Settings to share. You can still view the map.")
            case .unknownItem:
                return String(localized: "No community results yet.")
            default: break
            }
        }
        if error is CommunityError { return (error as? CommunityError)?.message ?? "" }
        return String(localized: "The community map isn't available right now.")
    }
}

nonisolated enum CommunityError: Error {
    case noICloud
    var message: String { String(localized: "Sign in to iCloud in Settings to share. You can still view the map.") }
}
