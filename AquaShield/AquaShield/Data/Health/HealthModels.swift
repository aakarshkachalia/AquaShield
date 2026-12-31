//
//  HealthModels.swift
//  AquaShield
//
//  Feature 4: family profiles and symptom logs. On this phone only: stored in a protected file that is excluded
//  from backups, never sent anywhere, never used for analytics or ads.
//

import Foundation

nonisolated enum AgeBand: String, Codable, CaseIterable, Sendable, Identifiable {
    case infant, child, teen, adult, olderAdult
    var id: String { rawValue }
    var title: String {
        switch self {
        case .infant: String(localized: "Under 1")
        case .child: String(localized: "1–12")
        case .teen: String(localized: "13–17")
        case .adult: String(localized: "18–64")
        case .olderAdult: String(localized: "65+")
        }
    }
}

nonisolated enum FamilyRole: String, Codable, CaseIterable, Sendable, Identifiable {
    case adult, child, infant, pregnant
    var id: String { rawValue }
    var title: String {
        switch self {
        case .adult: String(localized: "Adult")
        case .child: String(localized: "Child")
        case .infant: String(localized: "Infant")
        case .pregnant: String(localized: "Pregnant")
        }
    }
    /// Children's and infants' profiles are created and managed by a parent or guardian.
    var needsGuardian: Bool { self == .child || self == .infant }
}

nonisolated struct FamilyProfile: Codable, Sendable, Identifiable, Equatable, Hashable {
    var id = UUID()
    /// First name or nickname only.
    var nickname: String
    var ageBand: AgeBand
    var role: FamilyRole
    /// For child and infant profiles: the adult confirmed they are the parent or guardian.
    var guardianConfirmed: Bool = false
    var createdAt = Date()

    var isInfant: Bool { role == .infant || ageBand == .infant }
}

nonisolated enum BodyRegion: String, Codable, CaseIterable, Sendable, Identifiable {
    case scalp, face, arms, torso, legs, hands, feet
    var id: String { rawValue }
    var title: String {
        switch self {
        case .scalp: String(localized: "Scalp and hair")
        case .face: String(localized: "Face")
        case .arms: String(localized: "Arms")
        case .torso: String(localized: "Torso")
        case .legs: String(localized: "Legs")
        case .hands: String(localized: "Hands and nails")
        case .feet: String(localized: "Feet")
        }
    }
}

nonisolated enum BodySide: String, Codable, Sendable { case front, back }

nonisolated enum SymptomKind: String, Codable, CaseIterable, Sendable, Identifiable {
    // External (visible)
    case patches, rash, itching, drySkin, eczemaFlare, redness, hives, crackedSkin, blisters, discoloration
    case hairDryness, hairLoss, brittleNails
    // Internal (felt)
    case stomachUpset, diarrhea, nausea, headache, fatigue, metallicTaste, jointPain, dizziness, frequentThirst
    // Red flags
    case blueSkinOrLips, bloodInStoolOrVomit, severeDehydration, rashWithFever, fainting

    var id: String { rawValue }

    enum Category: Sendable { case external, internalFelt, redFlag }

    var category: Category {
        switch self {
        case .patches, .rash, .itching, .drySkin, .eczemaFlare, .redness, .hives, .crackedSkin, .blisters,
             .discoloration, .hairDryness, .hairLoss, .brittleNails: .external
        case .stomachUpset, .diarrhea, .nausea, .headache, .fatigue, .metallicTaste, .jointPain, .dizziness,
             .frequentThirst: .internalFelt
        case .blueSkinOrLips, .bloodInStoolOrVomit, .severeDehydration, .rashWithFever, .fainting: .redFlag
        }
    }

    var isRedFlag: Bool { category == .redFlag }

    var title: String {
        switch self {
        case .patches: String(localized: "Patches")
        case .rash: String(localized: "Rash")
        case .itching: String(localized: "Itching")
        case .drySkin: String(localized: "Dry or flaky skin")
        case .eczemaFlare: String(localized: "Eczema flare-up")
        case .redness: String(localized: "Redness")
        case .hives: String(localized: "Hives")
        case .crackedSkin: String(localized: "Cracked skin")
        case .blisters: String(localized: "Blisters")
        case .discoloration: String(localized: "Dark patches or discoloration")
        case .hairDryness: String(localized: "Dry or brittle hair")
        case .hairLoss: String(localized: "Hair thinning or loss")
        case .brittleNails: String(localized: "Brittle nails")
        case .stomachUpset: String(localized: "Stomach upset")
        case .diarrhea: String(localized: "Diarrhea")
        case .nausea: String(localized: "Nausea")
        case .headache: String(localized: "Headaches")
        case .fatigue: String(localized: "Fatigue")
        case .metallicTaste: String(localized: "Metallic taste in mouth")
        case .jointPain: String(localized: "Joint pain")
        case .dizziness: String(localized: "Dizziness")
        case .frequentThirst: String(localized: "Frequent thirst")
        case .blueSkinOrLips: String(localized: "Blue-tinged skin or lips")
        case .bloodInStoolOrVomit: String(localized: "Blood in stool or vomit")
        case .severeDehydration: String(localized: "Severe dehydration")
        case .rashWithFever: String(localized: "Sudden severe rash with fever")
        case .fainting: String(localized: "Fainting")
        }
    }

    /// Symptoms offered for a tapped region (red flags are always offered too).
    static func forRegion(_ region: BodyRegion) -> [SymptomKind] {
        switch region {
        case .scalp: [.hairDryness, .hairLoss, .itching, .drySkin, .rash, .redness, .patches]
        case .face: [.rash, .redness, .drySkin, .itching, .eczemaFlare, .hives, .discoloration, .blisters, .metallicTaste]
        case .hands: [.drySkin, .crackedSkin, .eczemaFlare, .itching, .rash, .brittleNails, .discoloration, .blisters]
        case .feet: [.drySkin, .crackedSkin, .itching, .rash, .discoloration, .patches]
        case .arms, .legs: [.rash, .itching, .drySkin, .eczemaFlare, .redness, .hives, .patches, .blisters, .discoloration, .jointPain]
        case .torso: [.rash, .itching, .drySkin, .eczemaFlare, .redness, .hives, .patches, .discoloration,
                      .stomachUpset, .diarrhea, .nausea]
        }
    }

    static let internalSymptoms: [SymptomKind] = allCases.filter { $0.category == .internalFelt }
    static let redFlags: [SymptomKind] = allCases.filter(\.isRedFlag)
}

nonisolated enum Severity: String, Codable, CaseIterable, Sendable, Identifiable {
    case mild, moderate, severe
    var id: String { rawValue }
    var title: String {
        switch self {
        case .mild: String(localized: "Mild")
        case .moderate: String(localized: "Moderate")
        case .severe: String(localized: "Severe")
        }
    }
}

nonisolated enum SymptomFrequency: String, Codable, CaseIterable, Sendable, Identifiable {
    case once, comesAndGoes, weekly, daily, constant
    var id: String { rawValue }
    var title: String {
        switch self {
        case .once: String(localized: "Once")
        case .comesAndGoes: String(localized: "Comes and goes")
        case .weekly: String(localized: "Weekly")
        case .daily: String(localized: "Daily")
        case .constant: String(localized: "All the time")
        }
    }
}

nonisolated enum AwayFromHome: String, Codable, CaseIterable, Sendable, Identifiable {
    case better, same, notSure
    var id: String { rawValue }
    var title: String {
        switch self {
        case .better: String(localized: "Better away from home")
        case .same: String(localized: "Same away from home")
        case .notSure: String(localized: "Not sure")
        }
    }
}

nonisolated struct SymptomEntry: Codable, Sendable, Identifiable, Equatable {
    var id = UUID()
    var memberID: UUID
    var kind: SymptomKind
    var region: BodyRegion?
    var side: BodySide = .front
    var started: Date
    var frequency: SymptomFrequency = .comesAndGoes
    var severity: Severity = .mild
    var awayFromHome: AwayFromHome = .notSure
    var notes: String = ""
    var loggedAt = Date()
}

/// Something that happened to the water, for the timeline.
nonisolated struct WaterEvent: Codable, Sendable, Identifiable, Equatable {
    enum Kind: String, Codable, Sendable, CaseIterable {
        case newTest, filterInstalled, stormOrFlood, other
        var title: String {
            switch self {
            case .newTest: String(localized: "New water test")
            case .filterInstalled: String(localized: "Filter installed")
            case .stormOrFlood: String(localized: "Storm or flood")
            case .other: String(localized: "Other water event")
            }
        }
        var symbol: String {
            switch self {
            case .newTest: "flask.fill"
            case .filterInstalled: "line.3.horizontal.decrease.circle.fill"
            case .stormOrFlood: "cloud.heavyrain.fill"
            case .other: "drop.fill"
            }
        }
    }
    var id = UUID()
    var kind: Kind
    var date: Date
    var note: String = ""
}

nonisolated struct HealthJournal: Codable, Sendable, Equatable {
    var profiles: [FamilyProfile] = []
    var symptoms: [SymptomEntry] = []
    var waterEvents: [WaterEvent] = []
    var hasSeenDisclaimer = false
    var lockEnabled = false

    static let disclaimer = "AquaShield screens for patterns. It does not diagnose disease. Only a clinician can diagnose you. If you are worried, see a doctor."
    static var localizedDisclaimer: String {
        String(localized: "AquaShield screens for patterns. It does not diagnose disease. Only a clinician can diagnose you. If you are worried, see a doctor.")
    }
}
