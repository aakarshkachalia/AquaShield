//
//  Ecosystem.swift
//  AquaShield
//
//  Feature 5: the household ecosystem check. Plants, pets, the garden and farm animals use the same water as the
//  family. Advice is matched to what the water shows, with a source; links not yet checked by a person are
//  labelled "Under expert review" in the app.
//

import Foundation

nonisolated enum EcosystemKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case houseplants, vegetableGarden, dogOrCat, bird, fish, amphibianOrReptile, livestock, poultry
    var id: String { rawValue }

    var title: String {
        switch self {
        case .houseplants: String(localized: "Houseplants")
        case .vegetableGarden: String(localized: "Vegetable garden")
        case .dogOrCat: String(localized: "Dogs or cats")
        case .bird: String(localized: "Birds")
        case .fish: String(localized: "Fish tank or pond")
        case .amphibianOrReptile: String(localized: "Frogs, turtles or reptiles")
        case .livestock: String(localized: "Livestock")
        case .poultry: String(localized: "Chickens or other poultry")
        }
    }

    var symbol: String {
        switch self {
        case .houseplants: "leaf.fill"
        case .vegetableGarden: "carrot.fill"
        case .dogOrCat: "pawprint.fill"
        case .bird: "bird.fill"
        case .fish: "fish.fill"
        case .amphibianOrReptile: "tortoise.fill"
        case .livestock: "hare.fill"
        case .poultry: "bird"
        }
    }

    var group: Group {
        switch self {
        case .houseplants, .vegetableGarden: .plants
        case .dogOrCat, .bird, .fish, .amphibianOrReptile: .pets
        case .livestock, .poultry: .farm
        }
    }

    enum Group: String, CaseIterable, Sendable {
        case plants, pets, farm
        var title: String {
            switch self {
            case .plants: String(localized: "Plants and garden")
            case .pets: String(localized: "Pets")
            case .farm: String(localized: "Farm")
            }
        }
    }

    /// Chlorine and chloramine are toxic to fish and amphibians: they breathe through gills or skin.
    var isChlorineSensitive: Bool { self == .fish || self == .amphibianOrReptile }

    static let storageKey = "ecosystemKinds"
}

nonisolated struct EcosystemAdvice: Sendable, Identifiable, Equatable {
    enum Level: Int, Sendable, Comparable {
        case info = 0, caution, important
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }
    let kind: EcosystemKind
    let level: Level
    let title: String
    let detail: String
    let source: SourceRef
    var reviewed: Bool { !source.needsVerification }
    var id: String { "\(kind.rawValue)-\(title)" }
}

extension SourceRef {
    nonisolated static let ecosystemPending = SourceRef("Household guidance under expert review: no source checked yet")
}

nonisolated enum EcosystemEngine {
    /// - Parameters:
    ///   - evidence: from `WaterEvidence.gather`.
    ///   - isCity: public water is always disinfected, so tap water meeting fish always gets the warning.
    ///   - hasSoftener: a softener is installed (sodium warning for plants and the garden).
    static func advice(kinds: Set<EcosystemKind>, evidence: [WaterFactor: WaterEvidence], isCity: Bool,
                       hasSoftener: Bool) -> [EcosystemAdvice] {
        func shows(_ f: WaterFactor) -> Bool { (evidence[f]?.status ?? .notTested) >= .present }
        func above(_ f: WaterFactor) -> Bool { evidence[f]?.status == .aboveLimit }
        let unsafeToDrink = [WaterFactor.bacteria, .nitrate, .lead, .arsenic].filter(above)
        var out: [EcosystemAdvice] = []

        for kind in kinds {
            // Fish and amphibians: wherever tap water meets them.
            if kind.isChlorineSensitive {
                let chloramine = shows(.chloramine)
                let disinfected = isCity || shows(.chlorine) || chloramine
                out.append(EcosystemAdvice(
                    kind: kind, level: disinfected ? .important : .caution,
                    title: String(localized: "Treat tap water before it touches fish or amphibians"),
                    detail: chloramine
                        ? String(localized: "Your water uses chloramine. It's toxic to fish and amphibians and doesn't go away by letting water sit. Use a water conditioner labelled for chloramine every time you add tap water.")
                        : String(localized: "Chlorine and chloramine in tap water are toxic to fish and amphibians. Use a water conditioner labelled for chlorine and chloramine every time you add tap water, including for a frog's or turtle's soaking water."),
                    source: .ecosystemPending))
            }

            switch kind.group {
            case .pets:
                if !unsafeToDrink.isEmpty, !kind.isChlorineSensitive {
                    out.append(EcosystemAdvice(
                        kind: kind, level: .important,
                        title: String(localized: "Give pets the same safe water you drink"),
                        detail: String(localized: "Your water is above the limit for \(unsafeToDrink.map { $0.name.lowercased() }.formatted(.list(type: .and))). Until it's fixed, use the same bottled or treated water for pets' bowls."),
                        source: .ecosystemPending))
                }
            case .plants:
                if hasSoftener {
                    out.append(EcosystemAdvice(
                        kind: kind, level: .important,
                        title: String(localized: "Don't water plants with softened water"),
                        detail: FilterEngine.softenerSodiumWarning
                            + " " + String(localized: "Use an outdoor spigot that bypasses the softener, or rainwater."),
                        source: .ecosystemPending))
                }
                if kind == .vegetableGarden, above(.bacteria) {
                    out.append(EcosystemAdvice(
                        kind: kind, level: .important,
                        title: String(localized: "Don't wash or water vegetables you eat raw with this water"),
                        detail: String(localized: "Germs were found. Use safe water to rinse produce, and water at the soil, not the leaves, until a retest is clear."),
                        source: .ecosystemPending))
                }
                if kind == .houseplants, shows(.hardness) {
                    out.append(EcosystemAdvice(
                        kind: kind, level: .info,
                        title: String(localized: "Hard water can leave a white crust"),
                        detail: String(localized: "Flush pots with plenty of water now and then so minerals don't build up in the soil."),
                        source: .ecosystemPending))
                }
            case .farm:
                if above(.nitrate) {
                    out.append(EcosystemAdvice(
                        kind: kind, level: .important,
                        title: String(localized: "High nitrate can harm animals too"),
                        detail: String(localized: "Ask your county Extension office about safe levels for your animals and their feed."),
                        source: .ecosystemPending))
                }
                if above(.bacteria) {
                    out.append(EcosystemAdvice(
                        kind: kind, level: .caution,
                        title: String(localized: "Germs in the water"),
                        detail: String(localized: "Keep animals and manure away from the wellhead, and clean waterers often."),
                        source: .ecosystemPending))
                }
            }
        }
        return out.sorted { $0.level != $1.level ? $0.level > $1.level : $0.id < $1.id }
    }

    /// One shared treatment plan for the household: every factor the water shows that has a treatment.
    /// Chlorine and chloramine are listed only when someone in the household logged skin or hair symptoms or there
    /// are fish (they're added on purpose by the utility and are within limits).
    static func householdNeeds(evidence: [WaterFactor: WaterEvidence], includeDisinfectant: Bool) -> Set<TreatmentNeed> {
        var needs = Set<TreatmentNeed>()
        for (factor, ev) in evidence where ev.status >= .present {
            if factor == .chlorine || factor == .chloramine, !includeDisinfectant { continue }
            // Hardness and iron are worth treating once they're noticeable; health factors when above the limit.
            switch factor {
            case .hardness, .iron, .manganese, .chlorine, .chloramine: needs.insert(factor.treatment)
            default: if ev.status == .aboveLimit { needs.insert(factor.treatment) }
            }
        }
        return needs
    }
}
