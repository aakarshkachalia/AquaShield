//
//  MemberHealthView.swift
//  AquaShield
//
//  One family member: the 3D body to log symptoms, what's logged, water patterns, timeline and doctor-visit PDF.
//

import SwiftData
import SwiftUI

/// What a log sheet is for: a tapped body part, something felt inside, or urgent signs.
struct SymptomLogTarget: Identifiable {
    var region: BodyRegion?
    var side: BodySide = .front
    var kinds: [SymptomKind]
    var title: String
    var id: String { "\(region?.rawValue ?? title)-\(side.rawValue)" }
}

struct MemberHealthView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \LabResult.date, order: .reverse) private var results: [LabResult]
    @Query(sort: \TreatmentSystem.addedAt) private var systems: [TreatmentSystem]
    let store: HealthStore
    let memberID: UUID
    @State private var logging: SymptomLogTarget?
    @State private var pdfURL: URL?

    private var profile: FamilyProfile? { store.profile(memberID) }
    private var symptoms: [SymptomEntry] { store.symptoms(for: memberID) }
    private var logged: Set<BodyRegion> { Set(symptoms.compactMap(\.region)) }

    var body: some View {
        if let profile {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.l) {
                    HealthDisclaimer().dsCard()
                    let care = CorrelationEngine.care(for: symptoms, profile: profile)
                    if !care.isEmpty { CarePromptList(prompts: care) }

                    Text("Tap where it is").font(DS.Typography.headline).accessibilityAddTraits(.isHeader)
                    BodyModelView(logged: logged) { region, side in open(region, side: side) }
                    BodyRegionList(logged: logged) { open($0, side: .front) }

                    HStack(spacing: DS.Space.s) {
                        Button {
                            logging = SymptomLogTarget(kinds: SymptomKind.internalSymptoms, title: String(localized: "Something you feel"))
                        } label: { Label("Something you feel", systemImage: "waveform.path.ecg").frame(maxWidth: .infinity) }
                            .buttonStyle(DS.SecondaryButtonStyle())
                            .accessibilityIdentifier("health.logInternal")
                        Button {
                            logging = SymptomLogTarget(kinds: SymptomKind.redFlags, title: String(localized: "Urgent signs"))
                        } label: { Label("Urgent signs", systemImage: "exclamationmark.triangle.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(DS.SecondaryButtonStyle())
                            .accessibilityIdentifier("health.logUrgent")
                    }

                    loggedSection

                    NavigationLink {
                        ScreeningResultView(profile: profile, symptoms: symptoms, evidence: evidence)
                    } label: {
                        Label("See water patterns", systemImage: "drop.triangle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DS.PrimaryButtonStyle())
                    .disabled(symptoms.isEmpty)
                    .accessibilityIdentifier("health.patterns")

                    NavigationLink {
                        HealthTimelineView(profile: profile, symptoms: symptoms, events: store.journal.waterEvents, results: results)
                    } label: {
                        Label("Timeline", systemImage: "calendar").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DS.SecondaryButtonStyle())

                    Button {
                        let screening = CorrelationEngine.screen(symptoms: symptoms, profile: profile, evidence: evidence)
                        pdfURL = DoctorVisitPDF.make(profile: profile, symptoms: symptoms, screening: screening,
                                                     events: store.journal.waterEvents, results: results)
                    } label: {
                        Label("Make a doctor-visit summary (PDF)", systemImage: "doc.text").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DS.SecondaryButtonStyle())
                    .disabled(symptoms.isEmpty)
                    .accessibilityIdentifier("health.pdf")
                    if let pdfURL {
                        ShareLink(item: pdfURL) { Label("Share or print the summary", systemImage: "square.and.arrow.up") }
                        Text("The PDF is made on this phone. It only leaves if you share it.")
                            .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    }
                }
                .dsScreen()
                .frame(maxWidth: DS.Size.readableWidth)
                .frame(maxWidth: .infinity)
            }
            .background(DS.Colors.background)
            .navigationTitle(profile.nickname)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $logging) { target in
                NavigationStack {
                    SymptomLogSheet(profile: profile, target: target) { entries in
                        store.update { $0.symptoms.append(contentsOf: entries) }
                    }
                }
                .presentationDetents([.large])
            }
        } else {
            Text("This profile was removed.")
        }
    }

    private var loggedSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Logged").font(DS.Typography.headline).accessibilityAddTraits(.isHeader)
            if symptoms.isEmpty {
                Text("Nothing logged yet.").font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            ForEach(symptoms) { s in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.kind.title).font(DS.Typography.subheadline.weight(.semibold))
                        Text(SymptomText.detail(s)).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        store.update { $0.symptoms.removeAll { $0.id == s.id } }
                    } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete \(s.kind.title)")
                }
                .dsCard(padding: DS.Space.m)
            }
        }
    }

    private func open(_ region: BodyRegion, side: BodySide) {
        logging = SymptomLogTarget(region: region, side: side, kinds: SymptomKind.forRegion(region), title: region.title)
    }

    /// What this home's water shows, for the pattern screen.
    private var evidence: [WaterFactor: WaterEvidence] {
        _ = settings.scopedRevision
        let snapshot = WaterSnapshot.make(results: results, systems: systems, settings: settings)
        let disinfectant = settings.selectedUtilityPWSID.flatMap { UtilityQuality.entry(pwsid: $0) }?.system.ccr?.disinfectant
        return WaterEvidence.gather(readings: snapshot.readings, isCity: settings.waterSource == .publicWater,
                                    disinfectant: disinfectant)
    }
}

enum SymptomText {
    static func detail(_ s: SymptomEntry) -> String {
        var parts: [String] = []
        if let r = s.region { parts.append(s.side == .back ? String(localized: "\(r.title), back") : r.title) }
        parts.append(String(localized: "since \(s.started.formatted(date: .abbreviated, time: .omitted))"))
        parts.append(s.frequency.title)
        parts.append(s.severity.title)
        if s.awayFromHome != .notSure { parts.append(s.awayFromHome.title) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Logging (designed to take under 10 seconds: tap, tap, Save)

struct SymptomLogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let profile: FamilyProfile
    let target: SymptomLogTarget
    let onSave: ([SymptomEntry]) -> Void

    enum Started: CaseIterable, Identifiable {
        case today, thisWeek, thisMonth, longer
        var id: Self { self }
        var title: String {
            switch self {
            case .today: String(localized: "Today")
            case .thisWeek: String(localized: "This week")
            case .thisMonth: String(localized: "This month")
            case .longer: String(localized: "Longer")
            }
        }
        var date: Date {
            let days: Int
            switch self {
            case .today: days = 0
            case .thisWeek: days = 3
            case .thisMonth: days = 14
            case .longer: days = 60
            }
            return Calendar.current.date(byAdding: .day, value: -days, to: .now) ?? .now
        }
    }

    @State private var chosen: Set<SymptomKind> = []
    @State private var started: Started = .thisWeek
    @State private var frequency: SymptomFrequency = .comesAndGoes
    @State private var severity: Severity = .mild
    @State private var away: AwayFromHome = .notSure
    @State private var notes = ""

    private var draft: [SymptomEntry] {
        target.kinds.filter(chosen.contains).map {
            SymptomEntry(memberID: profile.id, kind: $0, region: target.region, side: target.side, started: started.date,
                         frequency: frequency, severity: severity, awayFromHome: away, notes: notes)
        }
    }

    var body: some View {
        Form {
            let care = CorrelationEngine.care(for: draft, profile: profile)
            if !care.isEmpty {
                Section { CarePromptList(prompts: care) }
            }
            Section("What is it?") {
                SymptomChips(items: target.kinds, selected: $chosen)
            }
            if !target.kinds.allSatisfy(\.isRedFlag) {
                Section("When did it start?") {
                    Picker("Started", selection: $started) { ForEach(Started.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented)
                }
                Section("How bad, how often") {
                    Picker("Severity", selection: $severity) { ForEach(Severity.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented)
                    Picker("How often", selection: $frequency) { ForEach(SymptomFrequency.allCases) { Text($0.title).tag($0) } }
                }
                Section {
                    Picker("Away from home", selection: $away) { ForEach(AwayFromHome.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented)
                } header: {
                    Text("Better when away from home?")
                } footer: {
                    Text("On a trip or at someone else's house for a few days.")
                }
                Section { TextField("Notes (optional)", text: $notes) }
            }
        }
        .navigationTitle(target.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { onSave(draft); dismiss() }
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("health.saveSymptom")
            }
        }
    }
}

/// Tappable symptom chips that wrap onto several lines.
struct SymptomChips: View {
    let items: [SymptomKind]
    @Binding var selected: Set<SymptomKind>

    var body: some View {
        TileGrid(columns: 2, spacing: DS.Space.s) {
            ForEach(items) { kind in
                let on = selected.contains(kind)
                Button {
                    if on { selected.remove(kind) } else { selected.insert(kind) }
                } label: {
                    Text(kind.title)
                        .font(DS.Typography.subheadline)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, minHeight: DS.Size.tapTarget, alignment: .leading)
                        .padding(.horizontal, DS.Space.s)
                        .background(on ? DS.Colors.accent.opacity(0.2) : DS.Colors.surfaceRaised,
                                    in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                        .overlay(RoundedRectangle(cornerRadius: DS.Corner.medium)
                            .strokeBorder(on ? DS.Colors.accent : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("health.symptom.\(kind.rawValue)")
            }
        }
    }
}

// MARK: - Care prompts (always first)

struct CarePromptList: View {
    let prompts: [CarePrompt]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            ForEach(prompts) { p in
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    Label(p.urgency == .emergency ? String(localized: "Get care now") : String(localized: "See a doctor today"),
                          systemImage: "cross.case.fill")
                        .font(DS.Typography.headline)
                    Text(p.message).font(DS.Typography.subheadline).fixedSize(horizontal: false, vertical: true)
                    if p.urgency == .emergency, let url = URL(string: "tel:911") {
                        Link(destination: url) { Label("Call 911", systemImage: "phone.fill").frame(maxWidth: .infinity) }
                            .buttonStyle(DS.PrimaryButtonStyle())
                    }
                }
                .foregroundStyle(.white)
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.statusDanger, in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("health.care.\(p.symptom.rawValue)")
            }
        }
    }
}
