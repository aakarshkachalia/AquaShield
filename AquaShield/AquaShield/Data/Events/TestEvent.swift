//
//  TestEvent.swift
//  AquaShield
//
//  Feature 3: "Test Your Tap" event mode, for a library, school or church testing day. A volunteer with no lab
//  background can run sign-up, intake and one shared trip fee. Everything stays on the organizer's phone.
//

import Foundation

nonisolated struct EventParticipant: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    /// "TYT-007": written on the bottle.
    var sampleID: String
    /// As the person wants it on the list (first name and last initial is enough).
    var name: String
    var phone: String = ""
    var zip: String = ""
    var isWell: Bool = true
    /// County fee IDs (CountyTesting.json), e.g. ["bacteria"].
    var testIDs: [String] = ["bacteria"]
    var paid: Bool = false
    var notes: String = ""
}

nonisolated struct TestEvent: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var venue: String
    var date: Date
    var county: String = "Wake"
    /// One staff trip for the whole event instead of one per home.
    var staffCollect: Bool = false
    var participants: [EventParticipant] = []

    static let storageKey = "testEvents"
    static let maxParticipants = 200

    func nextSampleID() -> String {
        let used = Set(participants.map(\.sampleID))
        var n = participants.count + 1
        while used.contains(Self.sampleID(n)) { n += 1 }
        return Self.sampleID(n)
    }

    static func sampleID(_ n: Int) -> String { String(format: "TYT-%03d", n) }
}

/// Each participant's share of the cost.
nonisolated struct EventCostLine: Sendable, Equatable, Identifiable {
    let participantID: UUID
    let sampleID: String
    let tests: Double
    let tripShare: Double
    var total: Double { tests + tripShare }
    var id: UUID { participantID }
}

nonisolated struct EventCostSplit: Sendable, Equatable {
    let lines: [EventCostLine]
    let tripFee: Double
    var testsTotal: Double { lines.map(\.tests).reduce(0, +) }
    var grandTotal: Double { testsTotal + tripFee }
}

nonisolated enum EventCosts {
    /// Splits one trip fee evenly in cents; leftover cents go to the first participants, so it always adds up.
    static func split(_ event: TestEvent, county: CountyTestingData.County?) -> EventCostSplit {
        let tripFee = event.staffCollect ? (county?.staffCollected?.tripFee ?? 0) : 0
        let n = event.participants.count
        let tripCents = Int((tripFee * 100).rounded())
        let base = n > 0 ? tripCents / n : 0
        let remainder = n > 0 ? tripCents % n : 0
        let lines = event.participants.enumerated().map { index, p in
            let tests = p.testIDs.compactMap { county?.fee($0)?.price }.reduce(0, +)
            let share = Double(base + (index < remainder ? 1 : 0)) / 100
            return EventCostLine(participantID: p.id, sampleID: p.sampleID, tests: tests, tripShare: share)
        }
        return EventCostSplit(lines: lines, tripFee: n > 0 ? tripFee : 0)
    }

    /// Plain notes for the organizer about batching.
    static func batchNotes(_ event: TestEvent, county: CountyTestingData.County?) -> [String] {
        var notes = [
            String(localized: "Call the county lab a week ahead to say how many bottles you need and when you'll drop them off."),
            String(localized: "Bacteria samples must reach the lab the same day they're collected, and not the day before a holiday."),
            String(localized: "Label every bottle with its sample ID before handing it out."),
        ]
        if event.staffCollect, let trip = county?.staffCollected?.tripFee {
            notes.append(String(localized: "One staff trip fee (\(trip.formatted(.currency(code: "USD")))) is split across everyone. Confirm with the county that one trip can cover the event."))
        } else {
            notes.append(String(localized: "Self-collected bacteria and inorganic tests have no trip fee."))
        }
        notes.append(String(localized: "Ask about income-based pricing for anyone who needs it."))
        return notes
    }
}
