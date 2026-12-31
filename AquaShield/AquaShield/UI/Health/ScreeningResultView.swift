//
//  ScreeningResultView.swift
//  AquaShield
//
//  Results: disclaimer → care prompts (always first) → patterns with reasoning and sources → what to do now
//  → what to test next → treatment options (by certification, never brand) → disclaimer again.
//

import SwiftUI

struct ScreeningResultView: View {
    let profile: FamilyProfile
    let symptoms: [SymptomEntry]
    let evidence: [WaterFactor: WaterEvidence]

    private var result: ScreeningResult { CorrelationEngine.screen(symptoms: symptoms, profile: profile, evidence: evidence) }

    var body: some View {
        let result = result
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                HealthDisclaimer().dsCard()
                if result.needsCareFirst { CarePromptList(prompts: result.care) }

                section(String(localized: "Possible water patterns"))
                if result.matches.isEmpty {
                    Text("No water pattern matches what's logged.").font(DS.Typography.subheadline)
                }
                ForEach(result.matches) { PatternCard(match: $0) }

                if !result.lessLikely.isEmpty {
                    section(String(localized: "Less likely, based on your tests"))
                    ForEach(result.lessLikely) { PatternCard(match: $0) }
                }
                if !result.unmatched.isEmpty {
                    Text("No known water link for: \(result.unmatched.map(\.title).joined(separator: ", ")). If it continues or worries you, see a doctor.")
                        .font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                let untested = Array(Set(result.matches.filter { $0.status == .notTested }.map(\.factor)))
                    .sorted { $0.rawValue < $1.rawValue }
                if !untested.isEmpty {
                    section(String(localized: "Test next"))
                    Text("Test for \(untested.map { $0.name.lowercased() }.formatted(.list(type: .and))).")
                        .font(DS.Typography.subheadline)
                    NavigationLink { TestingNearMeView() } label: {
                        Label("Find testing near me", systemImage: "testtube.2").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DS.SecondaryButtonStyle())
                }

                if !result.treatments.isEmpty {
                    section(String(localized: "What you can do now"))
                    Text("Never boil water to remove lead or nitrate. Boiling doesn't remove lead, and it concentrates nitrate.")
                        .font(DS.Typography.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(result.treatments) { TreatmentCard(plan: $0) }
                    Text("Look for the standard and the contaminant on the product's NSF listing. AquaShield doesn't recommend brands and isn't paid by any.")
                        .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                }

                HealthDisclaimer().dsCard()
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Colors.background)
        .navigationTitle("Water patterns")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ title: String) -> some View {
        Text(title).font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary).accessibilityAddTraits(.isHeader)
    }
}

struct PatternCard: View {
    let match: PatternMatch

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(match.symptom.title).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            Text(match.phrase).font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(match.reasoning, id: \.self) { line in
                Label(line, systemImage: "arrow.turn.down.right")
                    .font(DS.Typography.footnote)
                    .foregroundStyle(DS.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note = match.clinicianNote {
                Label(note, systemImage: "stethoscope").font(DS.Typography.footnote.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if let url = match.source.sourceURL {
                    Link(match.source.sourceName, destination: url).font(DS.Typography.footnote)
                } else {
                    Text(match.source.sourceName).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                }
            }
            if !match.reviewed {
                Text("Under expert review").font(DS.Typography.footnote.weight(.semibold)).foregroundStyle(Color.statusWatch)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard(padding: DS.Space.m)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("health.match.\(match.id)")
    }
}

struct TreatmentCard: View {
    let plan: TreatmentPlan

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(plan.need.name).font(DS.Typography.headline)
            Label(plan.interim, systemImage: "clock.arrow.circlepath").font(DS.Typography.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            Text(plan.treatment).font(DS.Typography.subheadline).fixedSize(horizontal: false, vertical: true)
            Text("\(plan.whereText) · \(plan.standards.joined(separator: ", "))")
                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            ForEach(plan.cautions, id: \.self) {
                Label($0, systemImage: "exclamationmark.triangle").font(DS.Typography.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(plan.maintenance).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dsCard(padding: DS.Space.m)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Timeline

struct HealthTimelineView: View {
    let profile: FamilyProfile
    let symptoms: [SymptomEntry]
    let events: [WaterEvent]
    let results: [LabResult]

    struct Item: Identifiable {
        let id: String
        let date: Date
        let symbol: String
        let title: String
        let detail: String
        let isWater: Bool
    }

    static func items(symptoms: [SymptomEntry], events: [WaterEvent], resultDates: [Date]) -> [Item] {
        var items = symptoms.map {
            Item(id: $0.id.uuidString, date: $0.started, symbol: "person.fill", title: $0.kind.title,
                 detail: SymptomText.detail($0), isWater: false)
        }
        items += events.map {
            Item(id: $0.id.uuidString, date: $0.date, symbol: $0.kind.symbol, title: $0.kind.title, detail: $0.note, isWater: true)
        }
        items += resultDates.enumerated().map { i, d in
            Item(id: "lab-\(i)", date: d, symbol: "flask.fill", title: String(localized: "Lab result added"), detail: "", isWater: true)
        }
        return items.sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            Section { HealthDisclaimer() }
            ForEach(Self.items(symptoms: symptoms, events: events, resultDates: results.map(\.date))) { item in
                HStack(alignment: .top, spacing: DS.Space.m) {
                    Image(systemName: item.symbol)
                        .foregroundStyle(item.isWater ? DS.Colors.accent : Color.statusWatch)
                        .frame(width: 24)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(DS.Typography.subheadline.weight(.semibold))
                        Text(item.date.formatted(date: .abbreviated, time: .omitted))
                            .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                        if !item.detail.isEmpty {
                            Text(item.detail).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle("\(profile.nickname)'s timeline")
    }
}
