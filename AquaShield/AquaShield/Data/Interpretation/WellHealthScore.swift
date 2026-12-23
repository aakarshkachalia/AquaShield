//
//  WellHealthScore.swift
//  AquaShield
//
//  Pure, documented scoring function. No UI, no SwiftData, so it is fully unit-testable.
//

import Foundation

/// # Well Health Score (0–100)
///
/// Start at 100 and subtract a penalty for each reading on file:
///
/// | Reading                         | Penalty                                              |
/// |---------------------------------|------------------------------------------------------|
/// | Health-based, numeric           | `30 × min(value / limit, 1)`                         |
/// | Aesthetic guideline, numeric    | `10 × min(value / guideline, 1.5)` (taste/staining)  |
/// | Manganese                       | `10 × value / 50 ppb` (staining) **plus** `30 × min(value / 300 ppb advisory, 1)` (health) |
/// | pH outside 6.5–8.5              | `10 × min(pH units outside the range, 1.5)` (taste/corrosion) |
/// | Hardness                        | Hard: 3, Very hard: 5, otherwise 0 (scale)           |
/// | Bacteria detected               | 30                                                   |
///
/// All taste/staining points together (iron, pH, manganese staining, hardness, …) take at most 10
/// (`aestheticTotal`, shared with the Water Health Score). Health points are not capped this way.
///
/// Then apply hard caps, in this order:
/// 1. Any health-based limit (or health advisory) met or exceeded → score ≤ 40 (always the "Unsafe" band).
/// 2. Germs (`germCap`, shared with the Water Health Score): E. coli → score ≤ 10, and the "Do not drink
///    untreated" banner is shown; total coliform without E. coli → score ≤ 40.
///
/// Missing key tests are **never** scored as zero or as safe. If any key test is missing and no cap
/// applies, the score is `nil` and the UI shows "Incomplete — X of Y key tests on file". If a cap
/// applies, the capped score is still shown, because a known exceedance is reliable bad news.
nonisolated enum WellHealthScore {
    // MARK: Constants (documented above)

    static let healthWeight = 30.0
    static let aestheticWeight = 10.0
    static let aestheticMaxFraction = 1.5
    static let pHWeight = 10.0
    static let pHMaxUnits = 1.5
    static let hardPenalty = 3.0
    static let veryHardPenalty = 5.0
    static let bacteriaPenalty = 30.0
    static let healthExceedanceCap = 40
    static let eColiCap = 10
    /// The most points all taste and staining issues together can take, in both scores.
    static let aestheticMaxTotal = 10.0

    // MARK: Shared rules (Well Health Score and Water Health Score)

    /// The one aesthetic rule both scores use: taste and staining points (iron, pH, manganese staining,
    /// hardness, …) are added together and capped at `aestheticMaxTotal`, so nuisance issues alone can
    /// never pull a score below 90.
    static func aestheticTotal(_ penalties: [Double]) -> Double {
        min(penalties.reduce(0, +), aestheticMaxTotal)
    }

    /// The one germ rule both scores use, so they can't drift apart: E. coli → at most 10; total coliform
    /// without E. coli → at most 40 (a health exceedance). Nil when no germs were found.
    static func germCap(eColi: Bool, coliform: Bool) -> Int? {
        if eColi { return eColiCap }
        if coliform { return healthExceedanceCap }
        return nil
    }

    /// The one manganese rule both scores use: a health penalty against the 300 ppb EPA health advisory
    /// (up to 30), plus a staining/taste penalty against the 50 ppb secondary standard, capped at 10
    /// (and shared with the other aesthetic points through `aestheticTotal`).
    static let manganeseAestheticCap = 10.0

    static func manganesePenalty(ppb value: Double) -> (health: Double, aesthetic: Double) {
        let info = ContaminantID.manganese.info
        guard let guideline = info.maximumLimit, guideline > 0 else { return (0, 0) }
        let advisory = info.healthAdvisory?.value ?? 0
        let health = advisory > 0 ? healthWeight * min(value / advisory, 1) : 0
        let aesthetic = min(aestheticWeight * value / guideline, manganeseAestheticCap)
        return (health, aesthetic)
    }

    // MARK: Types

    /// The latest reading for each contaminant.
    struct Input: Sendable {
        var values: [ContaminantID: Double] = [:]
        /// Bacteria: true = present.
        var presence: [ContaminantID: Bool] = [:]

        func has(_ id: ContaminantID) -> Bool { values[id] != nil || presence[id] != nil }
    }

    /// The core tests every NC well should have on file.
    // SOURCE vr-030 (needs verification, see VerificationRegister.json): chosen from NC DHHS new-well testing guidance (bacteria, nitrate/nitrite, arsenic, lead,
    // manganese, pH among others). Confirm the list matches current NC DHHS recommendations.
    enum KeyTest: String, CaseIterable, Sendable {
        case bacteria, nitrate, arsenic, lead, manganese, pH

        var name: String {
            switch self {
            case .bacteria: String(localized: "Bacteria (total coliform / E. coli)")
            case .nitrate: ContaminantID.nitrate.info.name
            case .arsenic: ContaminantID.arsenic.info.name
            case .lead: ContaminantID.lead.info.name
            case .manganese: ContaminantID.manganese.info.name
            case .pH: ContaminantID.pH.info.name
            }
        }

        func isSatisfied(by input: Input) -> Bool {
            switch self {
            case .bacteria: input.has(.totalColiform) || input.has(.eColi)
            case .nitrate: input.has(.nitrate)
            case .arsenic: input.has(.arsenic)
            case .lead: input.has(.lead)
            case .manganese: input.has(.manganese)
            case .pH: input.has(.pH)
            }
        }
    }

    enum Band: Sendable, Codable {
        case good, fair, poor, unsafe

        /// 80–100 Good, 60–79 Fair, 41–59 Poor, 0–40 Unsafe. The exceedance cap (40) always lands in Unsafe.
        static func from(score: Int) -> Band {
            switch score {
            case 80...: .good
            case 60..<80: .fair
            case 41..<60: .poor
            default: .unsafe
            }
        }

        var label: String {
            switch self {
            case .good: String(localized: "Good")
            case .fair: String(localized: "Fair")
            case .poor: String(localized: "Poor")
            case .unsafe: String(localized: "Unsafe")
            }
        }
    }

    struct Factor: Sendable, Identifiable {
        let id: ContaminantID
        let penalty: Double
        let interpretation: Interpretation
        /// The taste/staining part of `penalty`, before the shared aesthetic cap.
        var aestheticPenalty = 0.0
        var nextAction: String { interpretation.nextAction }
    }

    struct Result: Sendable {
        /// Nil when incomplete and no cap applies.
        let score: Int?
        let band: Band?
        /// The uncapped, unrounded score, for transparency and tests.
        let rawScore: Double
        let keyTestsOnFile: Int
        let keyTestsTotal: Int
        let missingKeyTests: [KeyTest]
        /// All contributing factors, largest penalty first.
        let factors: [Factor]
        let eColiPositive: Bool
        let healthLimitExceeded: Bool

        var isComplete: Bool { missingKeyTests.isEmpty }
        var topFactors: [Factor] { Array(factors.prefix(3)) }
    }

    // MARK: Formula

    static func compute(_ input: Input) -> Result {
        var factors: [Factor] = []

        for (id, value) in input.values {
            let interpretation = Interpretation.interpret(id, value: value)
            let parts = penaltyParts(for: id, value: value)
            if parts.health + parts.aesthetic > 0 {
                factors.append(Factor(id: id, penalty: parts.health + parts.aesthetic, interpretation: interpretation,
                                      aestheticPenalty: parts.aesthetic))
            }
        }
        for (id, present) in input.presence where present {
            factors.append(Factor(id: id, penalty: bacteriaPenalty,
                                  interpretation: Interpretation.interpret(id, present: true)))
        }

        let eColiPositive = input.presence[.eColi] == true
        let healthExceeded = factors.contains { $0.interpretation.isHealthExceedance }

        let healthPoints = factors.reduce(0) { $0 + $1.penalty - $1.aestheticPenalty }
        let raw = max(0, 100 - healthPoints - aestheticTotal(factors.map(\.aestheticPenalty)))
        var score = Int(raw.rounded())
        if healthExceeded { score = min(score, healthExceedanceCap) }
        if let cap = germCap(eColi: eColiPositive, coliform: input.presence[.totalColiform] == true) {
            score = min(score, cap)
        }

        let missing = KeyTest.allCases.filter { !$0.isSatisfied(by: input) }
        let capped = healthExceeded || eColiPositive
        let shownScore: Int? = (missing.isEmpty || capped) ? score : nil

        // E. coli first, then other exceedances, then by penalty.
        factors.sort { a, b in
            if (a.id == .eColi) != (b.id == .eColi) { return a.id == .eColi }
            if a.interpretation.isHealthExceedance != b.interpretation.isHealthExceedance {
                return a.interpretation.isHealthExceedance
            }
            return a.penalty > b.penalty
        }

        return Result(score: shownScore, band: shownScore.map(Band.from(score:)), rawScore: raw,
                      keyTestsOnFile: KeyTest.allCases.count - missing.count,
                      keyTestsTotal: KeyTest.allCases.count, missingKeyTests: missing,
                      factors: factors, eColiPositive: eColiPositive, healthLimitExceeded: healthExceeded)
    }

    /// One reading's points before any cap (health + taste/staining).
    static func penalty(for id: ContaminantID, value: Double) -> Double {
        let parts = penaltyParts(for: id, value: value)
        return parts.health + parts.aesthetic
    }

    /// One reading's points, split into health and taste/staining. pH and hardness are aesthetic only:
    /// low pH can free lead and copper from pipes, but those are scored on their own readings.
    static func penaltyParts(for id: ContaminantID, value: Double) -> (health: Double, aesthetic: Double) {
        if id == .manganese { return manganesePenalty(ppb: value) }
        let info = id.info
        switch info.limit {
        case .maximum(let limit):
            var health = 0.0
            var aesthetic = 0.0
            switch info.limitType {
            case .health: health = healthWeight * min(value / limit, 1)
            case .aesthetic: aesthetic = aestheticWeight * min(value / limit, aestheticMaxFraction)
            }
            if let advisory = info.healthAdvisory {
                health += healthWeight * min(value / advisory.value, 1)
            }
            return (health, aesthetic)
        case .range(let low, let high):
            let outside = value < low ? low - value : (value > high ? value - high : 0)
            return (0, pHWeight * min(outside, pHMaxUnits))
        case .none:
            let band = info.classBands.firstIndex { b in b.upTo.map { value <= $0 } ?? true }
            switch band {
            case 2: return (0, hardPenalty)
            case 3: return (0, veryHardPenalty)
            default: return (0, 0)
            }
        case .mustBeAbsent:
            return (value > 0 ? bacteriaPenalty : 0, 0)
        }
    }
}
