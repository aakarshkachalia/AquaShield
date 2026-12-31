//
//  CorrelationEngine.swift
//  AquaShield
//
//  Feature 4: matches logged symptoms to what is known about the household's water. It screens for patterns;
//  it never diagnoses. Every match says "consistent with" (the water shows it) or "worth testing for" (not
//  tested yet), never "caused by", and always shows its reasoning: the contaminant, the level, and the source.
//
//  Red flags always come first, with a care prompt, before any water pattern or filter.
//
//  Each symptom → water mapping carries a SourceRef. Mappings a person has checked against the source page are
//  `needsVerification == false`; the rest are labelled in the app as "Under expert review".
//

import Foundation

// MARK: - Sources

extension SourceRef {
    /// Sources checked on 2026-12-31.
    nonisolated static let perkin2016 = utilityVerified(
        "Perkin MR et al. Domestic water hardness, chlorine, and atopic dermatitis risk in early life. J Allergy Clin Immunol 2016",
        url: "https://www.jacionline.org/article/S0091-6749(16)30187-7/pdf")
    nonisolated static let epaPrivateWellImpacts = utilityVerified(
        "EPA: Potential well water contaminants and their impacts",
        url: "https://www.epa.gov/privatewells/potential-well-water-contaminants-and-their-impacts")
    nonisolated static let atsdrNitrate = utilityVerified(
        "CDC/ATSDR Case Studies in Environmental Medicine: Nitrate/Nitrite toxicity, clinical assessment",
        url: "https://archive.cdc.gov/www_atsdr_cdc_gov/csem/nitrate-nitrite/clinical_assessment.html")
    nonisolated static let atsdrArsenic = utilityVerified(
        "ATSDR ToxFAQs: Arsenic",
        url: "https://wwwn.cdc.gov/TSP/ToxFAQs/ToxFAQsDetails.aspx?faqid=19&toxid=3")
    /// Not yet checked by a person against a source that states the symptom link.
    nonisolated static let healthMappingPending = SourceRef("Mapping under expert review: no source checked yet")
}

// MARK: - Water evidence

/// The water factors symptoms can be matched against.
nonisolated enum WaterFactor: String, CaseIterable, Sendable, Codable, Identifiable {
    case hardness, chlorine, chloramine, bacteria, nitrate, iron, copper, lead, arsenic, manganese
    var id: String { rawValue }

    var name: String {
        switch self {
        case .hardness: String(localized: "Hard water")
        case .chlorine: String(localized: "Chlorine")
        case .chloramine: String(localized: "Chloramine")
        case .bacteria: String(localized: "Bacteria")
        case .nitrate: String(localized: "Nitrate")
        case .iron: String(localized: "Iron")
        case .copper: String(localized: "Copper")
        case .lead: String(localized: "Lead")
        case .arsenic: String(localized: "Arsenic")
        case .manganese: String(localized: "Manganese")
        }
    }

    var treatment: TreatmentNeed {
        switch self {
        case .hardness: .hardness
        case .chlorine: .chlorine
        case .chloramine: .chloramine
        case .bacteria: .bacteria
        case .nitrate: .nitrate
        case .iron: .iron
        case .copper: .copper
        case .lead: .lead
        case .arsenic: .arsenic
        case .manganese: .manganese
        }
    }

    var target: ClaimTarget {
        switch self {
        case .hardness: .hardness
        case .chlorine: .freeChlorine
        case .chloramine: .chloramine
        case .bacteria: .bacteria
        case .nitrate: .nitrate
        case .iron: .iron
        case .copper: .copper
        case .lead: .lead
        case .arsenic: .arsenic
        case .manganese: .manganese
        }
    }
}

/// What the household knows about one factor.
nonisolated struct WaterEvidence: Sendable, Equatable {
    enum Status: Int, Sendable, Comparable {
        case belowLimit = 0, notTested, present, aboveLimit
        static func < (a: Status, b: Status) -> Bool { a.rawValue < b.rawValue }
    }
    let factor: WaterFactor
    let status: Status
    /// "12 mg/L", "Present", or nil when not tested.
    let levelText: String?
    /// "10 mg/L · EPA National Primary Drinking Water Regulations"
    let limitText: String?
    /// Where the number came from: "Your lab result" / "Your utility".
    let fromText: String?

    /// Builds evidence for every factor from the household's readings. City water is disinfected, so chlorine or
    /// chloramine is present even when not measured; `disinfectant` comes from the utility report when known.
    static func gather(readings: [Reading], isCity: Bool, disinfectant: String?) -> [WaterFactor: WaterEvidence] {
        var out: [WaterFactor: WaterEvidence] = [:]
        for factor in WaterFactor.allCases {
            guard let reading = readings.first(where: { $0.target == factor.target }) else {
                out[factor] = WaterEvidence(factor: factor, status: .notTested, levelText: nil, limitText: nil, fromText: nil)
                continue
            }
            let limit = TargetLimit.limit(for: factor.target)
            let from = reading.method == .utilityReport ? String(localized: "Your utility") : String(localized: "Your test")
            let limitText = limit.map { l in
                l.kind == .mustBeAbsent ? String(localized: "Must be absent · \(l.source)")
                    : "\(formatNumber(l.value)) \(ReadingUnit.canonical(for: factor.target).label) · \(l.source)"
            }
            let status: Status
            let level: String
            if let present = reading.present {
                status = present ? .aboveLimit : .belowLimit
                level = present ? String(localized: "Present") : String(localized: "Absent")
            } else if let value = reading.value {
                level = reading.isNonDetect ? String(localized: "Not detected")
                    : "\(formatNumber(value)) \(ReadingUnit.canonical(for: factor.target).label)"
                if reading.isNonDetect { status = .belowLimit }
                else if let limit, limit.kind != .mustBeAbsent, value >= limit.value { status = .aboveLimit }
                else if factor == .hardness { status = value >= Self.hardWaterMgL ? .present : .belowLimit }
                // Taste and staining effects start at the guideline, so under it counts as tested fine.
                else if let limit, limit.kind == .aesthetic { status = .belowLimit }
                else { status = value > 0 ? .present : .belowLimit }
            } else { continue }
            out[factor] = WaterEvidence(factor: factor, status: status, levelText: level, limitText: limitText, fromText: from)
        }
        if isCity {
            // A utility adds one disinfectant. When the report names it, mark it present; otherwise both stay
            // "worth testing for".
            let name = disinfectant?.lowercased() ?? ""
            let known: WaterFactor? = name.contains("chloramine") ? .chloramine : (name.contains("chlorine") ? .chlorine : nil)
            if let known, out[known]?.status == .notTested {
                out[known] = WaterEvidence(factor: known, status: .present,
                                           levelText: String(localized: "Used to disinfect your water"),
                                           limitText: nil, fromText: String(localized: "Your utility's report"))
            }
        } else {
            // Wells aren't disinfected: chlorine and chloramine don't apply unless the household chlorinates.
            for f in [WaterFactor.chlorine, .chloramine] where out[f]?.status == .notTested { out[f] = nil }
        }
        return out
    }

    /// USGS "hard" classification starts at 121 mg/L as CaCO₃ (Perkin 2016 used >250 mg/L for its high group).
    static let hardWaterMgL = 121.0
}

// MARK: - Mappings

nonisolated struct SymptomMapping: Sendable {
    let symptoms: Set<SymptomKind>
    let factor: WaterFactor
    /// What the source says, in one plain sentence.
    let basis: String
    let source: SourceRef
    /// Shown with any match: a reason to see a clinician soon, not someday.
    var clinicianNote: String? = nil
    var reviewed: Bool { !source.needsVerification }
}

nonisolated enum HealthMappings {
    static let skin: Set<SymptomKind> = [.drySkin, .eczemaFlare, .itching, .rash, .crackedSkin, .redness, .patches]
    static let hair: Set<SymptomKind> = [.hairDryness, .hairLoss, .brittleNails]
    static let stomach: Set<SymptomKind> = [.stomachUpset, .diarrhea, .nausea]

    static var all: [SymptomMapping] {
        [
            SymptomMapping(symptoms: skin, factor: .hardness,
                           basis: String(localized: "A UK study of infants linked hard water and higher chlorine at home with eczema (atopic dermatitis)."),
                           source: .perkin2016),
            SymptomMapping(symptoms: skin, factor: .chlorine,
                           basis: String(localized: "A UK study of infants linked hard water and higher chlorine at home with eczema (atopic dermatitis)."),
                           source: .perkin2016),
            SymptomMapping(symptoms: skin, factor: .chloramine,
                           basis: String(localized: "Some people report skin irritation from chloramine. This link hasn't been checked against a source yet."),
                           source: .healthMappingPending),
            SymptomMapping(symptoms: hair, factor: .hardness,
                           basis: String(localized: "Hard-water minerals can leave hair and nails dry. This link hasn't been checked against a source yet."),
                           source: .healthMappingPending),
            SymptomMapping(symptoms: hair, factor: .chlorine,
                           basis: String(localized: "Chlorine can dry out hair. This link hasn't been checked against a source yet."),
                           source: .healthMappingPending),
            SymptomMapping(symptoms: stomach, factor: .bacteria,
                           basis: String(localized: "EPA: germs in well water can cause stomach and intestinal illness."),
                           source: .epaPrivateWellImpacts),
            SymptomMapping(symptoms: stomach, factor: .arsenic,
                           basis: String(localized: "ATSDR: swallowing arsenic can cause nausea and vomiting."),
                           source: .atsdrArsenic),
            SymptomMapping(symptoms: [.metallicTaste], factor: .iron,
                           basis: String(localized: "EPA lists a metallic taste for iron above its guideline."),
                           source: .epaSecondary),
            SymptomMapping(symptoms: [.metallicTaste], factor: .copper,
                           basis: String(localized: "EPA lists a metallic taste for copper above its guideline."),
                           source: .epaSecondary),
            SymptomMapping(symptoms: [.headache, .fatigue], factor: .lead,
                           basis: String(localized: "Lead is often linked with headaches and tiredness, but these symptoms have many causes. This link hasn't been checked against a source yet."),
                           source: .healthMappingPending),
            SymptomMapping(symptoms: [.discoloration, .patches], factor: .arsenic,
                           basis: String(localized: "ATSDR: long-term arsenic can darken skin and cause small corns or warts on the palms, soles and torso."),
                           source: .atsdrArsenic,
                           clinicianNote: String(localized: "Skin changes like these should be checked by a clinician promptly, whatever the water shows.")),
            SymptomMapping(symptoms: [.blueSkinOrLips], factor: .nitrate,
                           basis: String(localized: "CDC/ATSDR: nitrate can cause blue skin around the eyes and mouth in babies under about 6 months (blue baby syndrome)."),
                           source: .atsdrNitrate),
        ]
    }
}

// MARK: - Results

nonisolated struct CarePrompt: Sendable, Equatable, Identifiable {
    enum Urgency: Int, Sendable, Comparable {
        case today = 0, emergency
        static func < (a: Urgency, b: Urgency) -> Bool { a.rawValue < b.rawValue }
    }
    let symptom: SymptomKind
    let urgency: Urgency
    let message: String
    var id: SymptomKind { symptom }
}

nonisolated struct PatternMatch: Sendable, Identifiable, Equatable {
    let symptom: SymptomKind
    let factor: WaterFactor
    let status: WaterEvidence.Status
    /// "Consistent with chlorine in your water" / "Worth testing for arsenic"
    let phrase: String
    /// The reasoning, shown every time: level and limit, then what the source says, then away-from-home.
    let reasoning: [String]
    let source: SourceRef
    let reviewed: Bool
    let clinicianNote: String?
    let betterAway: Bool
    var id: String { "\(symptom.rawValue)-\(factor.rawValue)" }
}

nonisolated struct ScreeningResult: Sendable, Equatable {
    /// Always shown first. Never suggests waiting for a water test.
    let care: [CarePrompt]
    /// Strongest first: water shows it, then not tested. Matches where the water tested fine are left out of
    /// `matches` and listed in `lessLikely`.
    let matches: [PatternMatch]
    let lessLikely: [PatternMatch]
    /// Symptoms with no known water link.
    let unmatched: [SymptomKind]
    /// One plan per factor the water shows, most protective first. Always shown after the care prompts.
    let treatments: [TreatmentPlan]
    let disclaimer: String

    var needsCareFirst: Bool { !care.isEmpty }
}

nonisolated enum CorrelationEngine {
    /// Care prompts for red flags and severe symptoms. Emergency first.
    static func care(for symptoms: [SymptomEntry], profile: FamilyProfile) -> [CarePrompt] {
        var prompts: [SymptomKind: CarePrompt] = [:]
        for s in symptoms {
            switch s.kind {
            case .blueSkinOrLips:
                prompts[s.kind] = CarePrompt(symptom: s.kind, urgency: .emergency, message: profile.isInfant
                    ? String(localized: "A baby with blue-tinged skin or lips needs emergency care now. Call 911. Don't wait for a water test, and don't give tap or well water until a doctor says it's safe.")
                    : String(localized: "Blue-tinged skin or lips needs emergency care now. Call 911."))
            case .fainting:
                prompts[s.kind] = CarePrompt(symptom: s.kind, urgency: .emergency,
                                             message: String(localized: "Fainting needs medical care now. Call 911 if they don't wake quickly or have trouble breathing."))
            case .bloodInStoolOrVomit:
                prompts[s.kind] = CarePrompt(symptom: s.kind, urgency: .emergency,
                                             message: String(localized: "Blood in stool or vomit needs medical care today. Go to urgent care or the emergency room."))
            case .severeDehydration:
                prompts[s.kind] = CarePrompt(symptom: s.kind, urgency: .emergency,
                                             message: String(localized: "Severe dehydration needs medical care now, especially for babies, young children and older adults."))
            case .rashWithFever:
                prompts[s.kind] = CarePrompt(symptom: s.kind, urgency: .emergency,
                                             message: String(localized: "A sudden severe rash with fever needs medical care now."))
            default:
                // Severe, or a baby with stomach symptoms: see a doctor today, alongside any water steps.
                let infantStomach = profile.isInfant && HealthMappings.stomach.contains(s.kind)
                if (s.severity == .severe || infantStomach), prompts[s.kind] == nil {
                    prompts[s.kind] = CarePrompt(symptom: s.kind, urgency: .today, message: infantStomach
                        ? String(localized: "Babies can get dehydrated quickly. Call your pediatrician today about \(s.kind.title.lowercased()).")
                        : String(localized: "\(s.kind.title) is severe. See a doctor today; don't wait for a water test."))
                }
            }
        }
        return prompts.values.sorted { ($0.urgency, $1.symptom.rawValue) > ($1.urgency, $0.symptom.rawValue) }
    }

    static func screen(symptoms: [SymptomEntry], profile: FamilyProfile,
                       evidence: [WaterFactor: WaterEvidence]) -> ScreeningResult {
        let care = care(for: symptoms, profile: profile)
        var matches: [PatternMatch] = []
        var lessLikely: [PatternMatch] = []
        var unmatched: [SymptomKind] = []
        let kinds = uniqueKinds(symptoms)
        for kind in kinds {
            let entries = symptoms.filter { $0.kind == kind }
            let betterAway = entries.contains { $0.awayFromHome == .better }
            let maps = HealthMappings.all.filter { $0.symptoms.contains(kind) }
            var any = false
            for map in maps {
                // A factor that doesn't apply to this home (chlorine on an untreated well) is skipped.
                guard let ev = evidence[map.factor] else { continue }
                any = true
                let match = PatternMatch(symptom: kind, factor: map.factor, status: ev.status,
                                         phrase: phrase(for: map.factor, status: ev.status),
                                         reasoning: reasoning(ev, map: map, betterAway: betterAway),
                                         source: map.source, reviewed: map.reviewed,
                                         clinicianNote: map.clinicianNote, betterAway: betterAway)
                if ev.status == .belowLimit { lessLikely.append(match) } else { matches.append(match) }
            }
            if !any { unmatched.append(kind) }
        }
        // Strongest water evidence first; reviewed mappings before unreviewed; "better away" before not.
        matches.sort {
            if $0.status != $1.status { return $0.status > $1.status }
            if $0.reviewed != $1.reviewed { return $0.reviewed }
            if $0.betterAway != $1.betterAway { return $0.betterAway }
            return $0.id < $1.id
        }
        let needs = Set(matches.filter { $0.status >= .present }.map(\.factor.treatment))
        return ScreeningResult(care: care, matches: matches, lessLikely: lessLikely, unmatched: unmatched,
                               treatments: FilterEngine.householdPlan(needs), disclaimer: HealthJournal.localizedDisclaimer)
    }

    /// Never "caused by".
    static func phrase(for factor: WaterFactor, status: WaterEvidence.Status) -> String {
        switch status {
        case .aboveLimit: String(localized: "Consistent with \(factor.name.lowercased()) above the limit in your water")
        case .present: String(localized: "Consistent with \(factor.name.lowercased()) in your water")
        case .notTested: String(localized: "Worth testing for \(factor.name.lowercased())")
        case .belowLimit: String(localized: "Less likely: \(factor.name.lowercased()) tested below the limit")
        }
    }

    static func reasoning(_ ev: WaterEvidence, map: SymptomMapping, betterAway: Bool) -> [String] {
        var lines: [String] = []
        if let level = ev.levelText {
            let from = ev.fromText.map { " (\($0))" } ?? ""
            lines.append(String(localized: "Level: \(level)\(from)"))
        } else {
            lines.append(String(localized: "Level: not tested yet"))
        }
        if let limit = ev.limitText { lines.append(String(localized: "Limit: \(limit)")) }
        lines.append(map.basis)
        if betterAway {
            lines.append(String(localized: "You said it's better away from home, which fits something at home, such as water, but also soaps, pets or air."))
        }
        return lines
    }

    private static func uniqueKinds(_ symptoms: [SymptomEntry]) -> [SymptomKind] {
        var seen = Set<SymptomKind>()
        return symptoms.map(\.kind).filter { seen.insert($0).inserted }
    }
}
