//
//  HouseholdCheckView.swift
//  AquaShield
//
//  Feature 5: one household dashboard. The water's top next step, who and what uses the water (plants, pets,
//  garden, farm), advice for each, and one shared treatment plan by NSF/ANSI standard.
//

import SwiftData
import SwiftUI

extension WaterEvidence {
    /// What this home's water shows right now, from lab results, the utility report and the bundled lookup.
    @MainActor
    static func current(results: [LabResult], systems: [TreatmentSystem], settings: AppSettings)
        -> (snapshot: WaterSnapshot, evidence: [WaterFactor: WaterEvidence]) {
        let snapshot = WaterSnapshot.make(results: results, systems: systems, settings: settings)
        let disinfectant = settings.selectedUtilityPWSID.flatMap { UtilityQuality.entry(pwsid: $0) }?.system.ccr?.disinfectant
        let evidence = gather(readings: snapshot.readings, isCity: settings.waterSource == .publicWater, disinfectant: disinfectant)
        return (snapshot, evidence)
    }
}

struct HouseholdCheckView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \LabResult.date, order: .reverse) private var results: [LabResult]
    @Query(sort: \TreatmentSystem.addedAt) private var systems: [TreatmentSystem]

    private var kinds: Set<EcosystemKind> {
        Set(settings.scopedValue([EcosystemKind].self, EcosystemKind.storageKey) ?? [])
    }

    var body: some View {
        let (snapshot, evidence) = WaterEvidence.current(results: results, systems: systems, settings: settings)
        let isCity = settings.waterSource == .publicWater
        let hasSoftener = snapshot.filters.contains { $0.type == .softener }
        let advice = EcosystemEngine.advice(kinds: kinds, evidence: evidence, isCity: isCity, hasSoftener: hasSoftener)
        let needs = EcosystemEngine.householdNeeds(evidence: evidence,
                                                   includeDisinfectant: kinds.contains(where: \.isChlorineSensitive))
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text("Next step for the household").font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    Text(snapshot.topNextStep).font(DS.Typography.title).foregroundStyle(DS.Colors.textPrimary)
                        .accessibilityIdentifier("household.nextStep")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsCard()

                header(String(localized: "Who uses your water?"))
                ForEach(EcosystemKind.Group.allCases, id: \.self) { group in
                    Text(group.title).font(DS.Typography.subheadline.weight(.semibold))
                    TileGrid(columns: 2, spacing: DS.Space.s) {
                        ForEach(EcosystemKind.allCases.filter { $0.group == group }) { kind in toggle(kind) }
                    }
                }

                if !advice.isEmpty {
                    header(String(localized: "For your plants, pets and animals"))
                    ForEach(advice) { EcosystemAdviceCard(advice: $0) }
                }

                header(String(localized: "Family"))
                NavigationLink { HealthHomeView() } label: {
                    Label("Family health: symptoms and water patterns", systemImage: "stethoscope")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(DS.SecondaryButtonStyle())
                Text("Health notes stay locked in Family health and aren't shown here.")
                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)

                header(String(localized: "One plan for the whole household"))
                if needs.isEmpty {
                    Text(snapshot.hasReadings
                         ? String(localized: "Nothing in your results needs treatment right now. Keep testing on schedule.")
                         : String(localized: "Add a water test or look up your utility to get a plan."))
                        .font(DS.Typography.subheadline)
                } else {
                    ForEach(FilterEngine.householdPlan(needs)) { TreatmentCard(plan: $0) }
                    Text("Look for the standard and the contaminant on the product's NSF listing. AquaShield doesn't recommend brands and isn't paid by any.")
                        .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                }
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Colors.background)
        .navigationTitle("Household check")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func header(_ title: String) -> some View {
        Text(title).font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary).accessibilityAddTraits(.isHeader)
    }

    private func toggle(_ kind: EcosystemKind) -> some View {
        let on = kinds.contains(kind)
        return Button {
            var set = kinds
            if on { set.remove(kind) } else { set.insert(kind) }
            settings.setScopedValue(EcosystemKind.allCases.filter(set.contains), EcosystemKind.storageKey)
        } label: {
            Label(kind.title, systemImage: kind.symbol)
                .font(DS.Typography.subheadline)
                .frame(maxWidth: .infinity, minHeight: DS.Size.tapTarget, alignment: .leading)
                .padding(.horizontal, DS.Space.s)
                .background(on ? DS.Colors.accent.opacity(0.2) : DS.Colors.surfaceRaised,
                            in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                .overlay(RoundedRectangle(cornerRadius: DS.Corner.medium).strokeBorder(on ? DS.Colors.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("household.kind.\(kind.rawValue)")
    }
}

struct EcosystemAdviceCard: View {
    let advice: EcosystemAdvice

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Label(advice.kind.title, systemImage: advice.kind.symbol)
                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            Text(advice.title).font(DS.Typography.headline)
                .foregroundStyle(advice.level == .important ? Color.statusDanger : DS.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(advice.detail).font(DS.Typography.subheadline).fixedSize(horizontal: false, vertical: true)
            if !advice.reviewed {
                Text("Under expert review").font(DS.Typography.footnote.weight(.semibold)).foregroundStyle(Color.statusWatch)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard(padding: DS.Space.m)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("household.advice.\(advice.kind.rawValue)")
    }
}
