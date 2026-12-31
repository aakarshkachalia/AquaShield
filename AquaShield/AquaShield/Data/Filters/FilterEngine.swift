//
//  FilterEngine.swift
//  AquaShield
//
//  Cross-cutting filter recommendation engine: contaminant → treatment type and the NSF/ANSI standards a
//  product must be certified to, plus a low-cost interim step. Recommendations are by certification and
//  contaminant match only, never by brand. No prices are hard-coded: compare certified products yourself.
//
//  SOURCE: NSF/ANSI 42 (aesthetic: chlorine, chloramine), 53 (health: lead, PFAS, VOCs), 58 (reverse osmosis:
//  arsenic, nitrate, fluoride, PFAS), 55 (UV), 44 (softeners). nsf.org standards overview.
//

import Foundation

nonisolated enum TreatmentNeed: String, CaseIterable, Sendable, Identifiable, Codable {
    case lead, chlorine, chloramine, hardness, bacteria, arsenic, nitrate, pfas, fluoride, iron, manganese, copper
    var id: String { rawValue }

    var name: String {
        switch self {
        case .lead: String(localized: "Lead")
        case .chlorine: String(localized: "Chlorine")
        case .chloramine: String(localized: "Chloramine")
        case .hardness: String(localized: "Hard water")
        case .bacteria: String(localized: "Bacteria")
        case .arsenic: String(localized: "Arsenic")
        case .nitrate: String(localized: "Nitrate")
        case .pfas: String(localized: "PFAS")
        case .fluoride: String(localized: "Fluoride")
        case .iron: String(localized: "Iron")
        case .manganese: String(localized: "Manganese")
        case .copper: String(localized: "Copper")
        }
    }
}

nonisolated struct TreatmentPlan: Sendable, Identifiable, Equatable {
    let need: TreatmentNeed
    /// "NSF/ANSI 53 certified filter, or reverse osmosis (NSF/ANSI 58)"
    let treatment: String
    /// Standards a product must list for this contaminant.
    let standards: [String]
    /// Where it's installed: drinking tap, shower, or whole house.
    let whereText: String
    /// A low-cost step to take now, while saving for the system.
    let interim: String
    /// Warnings that matter for the household (softened water and sodium).
    let cautions: [String]
    /// How often the cartridge or media typically needs attention; the product's own schedule wins.
    let maintenance: String
    var id: TreatmentNeed { need }
}

nonisolated enum FilterEngine {
    static func plan(for need: TreatmentNeed) -> TreatmentPlan {
        switch need {
        case .lead:
            TreatmentPlan(need: need, treatment: String(localized: "A filter certified to NSF/ANSI 53 for lead, or reverse osmosis (NSF/ANSI 58)."),
                          standards: ["NSF/ANSI 53", "NSF/ANSI 58"], whereText: String(localized: "Kitchen tap for drinking and cooking"),
                          interim: String(localized: "A pitcher certified to NSF/ANSI 53 for lead. Use only cold water for drinking and cooking. Don't boil to remove lead."),
                          cautions: [], maintenance: String(localized: "Replace cartridges on the label's schedule; an old cartridge can stop removing lead."))
        case .chlorine:
            TreatmentPlan(need: need, treatment: String(localized: "Activated carbon certified to NSF/ANSI 42 for chlorine."),
                          standards: ["NSF/ANSI 42"], whereText: String(localized: "Kitchen tap, or a shower filter for skin"),
                          interim: String(localized: "Let a jug of tap water sit uncovered for 24 hours; free chlorine mostly escapes."),
                          cautions: [], maintenance: String(localized: "Carbon cartridges usually need changing every 2–6 months."))
        case .chloramine:
            TreatmentPlan(need: need, treatment: String(localized: "Catalytic carbon certified to NSF/ANSI 42 for chloramine."),
                          standards: ["NSF/ANSI 42"], whereText: String(localized: "Kitchen tap, or a shower filter for skin"),
                          interim: String(localized: "Chloramine doesn't escape by letting water sit. A vitamin C (ascorbic acid) shower filter or dechlorinating drops neutralize it."),
                          cautions: [], maintenance: String(localized: "Catalytic carbon wears out faster than for chlorine; follow the label."))
        case .hardness:
            TreatmentPlan(need: need, treatment: String(localized: "An ion-exchange water softener."),
                          standards: ["NSF/ANSI 44"], whereText: String(localized: "Whole house"),
                          interim: String(localized: "A shower filter won't soften water. Wiping fixtures with vinegar removes scale in the meantime."),
                          cautions: [softenerSodiumWarning],
                          maintenance: String(localized: "Add salt regularly; have the resin checked every few years."))
        case .bacteria:
            TreatmentPlan(need: need, treatment: String(localized: "UV purification plus a sediment filter before it, after the well is disinfected and the source of germs is fixed."),
                          standards: ["NSF/ANSI 55 Class A"], whereText: String(localized: "Whole house, where water enters"),
                          interim: String(localized: "Boil drinking water for 1 minute, or use bottled water, until a retest is clear."),
                          cautions: [String(localized: "Class B UV units are not for unsafe water.")],
                          maintenance: String(localized: "Replace the UV lamp yearly and clean the sleeve."))
        case .arsenic:
            TreatmentPlan(need: need, treatment: String(localized: "Reverse osmosis (NSF/ANSI 58) or adsorptive media (NSF/ANSI 53), certified for arsenic."),
                          standards: ["NSF/ANSI 58", "NSF/ANSI 53"], whereText: String(localized: "Kitchen tap for drinking and cooking"),
                          interim: String(localized: "Use bottled water for drinking and cooking. Boiling doesn't remove arsenic."),
                          cautions: [String(localized: "Arsenic comes in two forms; ask the lab which you have, since some systems only remove one form well.")],
                          maintenance: String(localized: "Retest treated water every year."))
        case .nitrate:
            TreatmentPlan(need: need, treatment: String(localized: "Reverse osmosis (NSF/ANSI 58) or ion exchange, certified for nitrate."),
                          standards: ["NSF/ANSI 58"], whereText: String(localized: "Kitchen tap"),
                          interim: String(localized: "Use bottled water for drinking, and always for baby formula. Never boil to remove nitrate: boiling concentrates it."),
                          cautions: [], maintenance: String(localized: "Retest treated water every year."))
        case .pfas:
            TreatmentPlan(need: need, treatment: String(localized: "Activated carbon (NSF/ANSI 53) or reverse osmosis (NSF/ANSI 58), certified for PFOA and PFOS."),
                          standards: ["NSF/ANSI 53", "NSF/ANSI 58"], whereText: String(localized: "Kitchen tap"),
                          interim: String(localized: "A pitcher certified to NSF/ANSI 53 for PFOA/PFOS. Boiling doesn't remove PFAS."),
                          cautions: [], maintenance: String(localized: "Change carbon on schedule; used carbon can release PFAS back."))
        case .fluoride:
            TreatmentPlan(need: need, treatment: String(localized: "Reverse osmosis (NSF/ANSI 58) or activated alumina, certified for fluoride."),
                          standards: ["NSF/ANSI 58"], whereText: String(localized: "Kitchen tap"),
                          interim: String(localized: "Use bottled water low in fluoride for young children's drinking water."),
                          cautions: [], maintenance: String(localized: "Retest treated water every year."))
        case .iron, .manganese:
            TreatmentPlan(need: need, treatment: String(localized: "Oxidation and filtration (such as greensand), or a softener rated for it at low levels."),
                          standards: ["NSF/ANSI 42"], whereText: String(localized: "Whole house"),
                          interim: String(localized: "Run the tap until the water clears before using it."),
                          cautions: need == .manganese ? [String(localized: "Use a different water source for infant formula if manganese is high.")] : [],
                          maintenance: String(localized: "Backwash and regenerate on the manufacturer's schedule."))
        case .copper:
            TreatmentPlan(need: need, treatment: String(localized: "Reverse osmosis (NSF/ANSI 58) or a filter certified to NSF/ANSI 53 for copper; check for corrosive water."),
                          standards: ["NSF/ANSI 58", "NSF/ANSI 53"], whereText: String(localized: "Kitchen tap"),
                          interim: String(localized: "Run cold water for 30 seconds before drinking when it has sat in the pipes."),
                          cautions: [], maintenance: String(localized: "Retest after fixing corrosion."))
        }
    }

    static var softenerSodiumWarning: String {
        String(localized: "Softened water is high in sodium: not for people on low-sodium diets, and don't use it on plants or gardens.")
    }

    /// One shared plan for the household, most protective first (health before aesthetic), without duplicates.
    static func householdPlan(_ needs: Set<TreatmentNeed>) -> [TreatmentPlan] {
        let order: [TreatmentNeed] = [.bacteria, .nitrate, .arsenic, .lead, .pfas, .fluoride, .copper, .manganese,
                                      .chloramine, .chlorine, .iron, .hardness]
        return order.filter(needs.contains).map(plan)
    }
}
