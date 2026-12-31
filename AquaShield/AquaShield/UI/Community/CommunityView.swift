//
//  CommunityView.swift
//  AquaShield
//
//  Feature 3 hub: the opt-in community water map, Sponsor-a-Test, test-strip screening and event mode.
//

import MapKit
import SwiftData
import SwiftUI

struct CommunityView: View {
    @Environment(AppSettings.self) private var settings
    @Query(sort: \LabResult.date, order: .reverse) private var results: [LabResult]
    @State private var store = CommunityStore()
    @State private var zipCoordinates: [String: CLLocationCoordinate2D] = ZIPCoordinateCache.load()
    @State private var shareError: String?
    @State private var sharing = false

    private var optedIn: Bool { settings.isOptedIn(.communityMap) }
    private var entries: [SharedEntry] { settings.scopedValue([SharedEntry].self, CommunityStore.sharedEntriesKey) ?? [] }
    private var homeZIP: String? { SharedResult.zip(in: settings.homeLocation?.address) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.xl) {
                Text("Share what you learn. Help a neighbor test.")
                    .font(DS.Typography.title).foregroundStyle(DS.Colors.textPrimary)
                if optedIn {
                    mapSection
                    shareSection
                } else {
                    OptInCard(feature: .communityMap)
                }
                sponsorSection
                NavigationLink { StripScreeningView() } label: {
                    hubRow("eyedropper.halffull", String(localized: "Test-strip screening"),
                           String(localized: "Free first look with a store-bought strip"))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("community.strips")
                NavigationLink { EventModeView() } label: {
                    hubRow("person.3.sequence.fill", String(localized: "Run a Test Your Tap event"),
                           String(localized: "For a library, school or church"))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("community.events")
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Colors.background)
        .navigationTitle("Community")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: optedIn) {
            if optedIn {
                await store.refresh(county: settings.county)
                await loadZIPCoordinates()
            }
        }
    }

    // MARK: Map

    private var mapSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text("Community water map").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Label(CommunityAggregate.guideLabel, systemImage: "info.circle.fill")
                .font(DS.Typography.footnote.weight(.semibold))
                .foregroundStyle(DS.Colors.textPrimary)
                .accessibilityIdentifier("community.guideLabel")
            if store.loading { ProgressView().frame(maxWidth: .infinity) }
            if let problem = store.problem {
                Text(problem).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            if !store.areas.isEmpty {
                Map {
                    ForEach(store.areas) { area in
                        if let c = zipCoordinates[area.zip] {
                            Annotation(area.zip, coordinate: c) {
                                Text("\(area.tests)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .padding(6)
                                    .background(area.patterns.isEmpty ? Color.statusSafe : Color.statusWatch, in: Circle())
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                }
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: DS.Corner.large))
                .accessibilityLabel("Map of ZIP codes with shared results")
                ForEach(store.areas) { CommunityAreaRow(area: $0) }
            } else if !store.loading && store.problem == nil {
                Text("No area has \(SharedResult.minimumTests) shared results yet. Areas appear once they do, so no single home can be picked out.")
                    .font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
            }
        }
    }

    // MARK: Share

    private var shareSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text("Your shared results").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Nothing is shared until you tap Share. Shared: ZIP, month, well or city, and below / near / above for each result. You can delete any time.")
                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if settings.demoEnabled {
                Text("Turn off Demo Mode to share. Sample results are never shared.")
                    .font(DS.Typography.footnote.weight(.semibold))
            } else if homeZIP == nil {
                Text("Add your home address (with ZIP) in Settings to share.")
                    .font(DS.Typography.footnote.weight(.semibold))
            }
            ForEach(results) { result in
                let key = CommunityStore.resultKey(result)
                let entry = entries.first { $0.resultKey == key }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(result.date, format: .dateTime.month(.wide).year()).font(DS.Typography.subheadline.weight(.semibold))
                        Text(entry == nil ? String(localized: "Not shared") : String(localized: "Shared to ZIP \(entry?.zip ?? "")"))
                            .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    }
                    Spacer()
                    if let entry {
                        Button(role: .destructive) { Task { await delete(entry) } } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .accessibilityIdentifier("community.delete")
                    } else {
                        Button("Share") { Task { await share(result) } }
                            .disabled(sharing || settings.demoEnabled || homeZIP == nil)
                            .accessibilityIdentifier("community.share")
                    }
                }
                .frame(minHeight: DS.Size.tapTarget)
                .dsCard(padding: DS.Space.m)
            }
            if results.isEmpty {
                Text("Add a lab result first.").font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            if let shareError {
                Text(shareError).font(DS.Typography.footnote).foregroundStyle(Color.statusDanger)
            }
            Toggle("Community water map", isOn: Binding(get: { optedIn }, set: { on in
                if on { settings.networkOptIns.insert(.communityMap) } else { settings.networkOptIns.remove(.communityMap) }
            }))
            .font(DS.Typography.footnote)
        }
    }

    private func share(_ result: LabResult) async {
        guard !settings.demoEnabled,
              let payload = SharedResult.make(from: result, zip: homeZIP, source: settings.waterSource) else {
            shareError = String(localized: "This result has nothing to share.")
            return
        }
        sharing = true
        defer { sharing = false }
        do {
            let entry = try await store.share(payload, resultKey: CommunityStore.resultKey(result))
            settings.setScopedValue(entries + [entry], CommunityStore.sharedEntriesKey)
            shareError = nil
            await store.refresh(county: settings.county)
        } catch {
            shareError = CommunityStore.message(for: error)
        }
    }

    private func delete(_ entry: SharedEntry) async {
        do {
            try await store.delete(entry)
            settings.setScopedValue(entries.filter { $0 != entry }, CommunityStore.sharedEntriesKey)
            shareError = nil
            await store.refresh(county: settings.county)
        } catch {
            shareError = CommunityStore.message(for: error)
        }
    }

    // MARK: Sponsor

    private var sponsorSection: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Sponsor a test").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Pay for a neighbor's $25 bacteria test. You'll only ever see a county total, never who was helped.")
                .font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let tally = store.tally {
                Text(tally.headline).font(DS.Typography.title.monospacedDigit()).foregroundStyle(DS.Colors.textPrimary)
                    .accessibilityIdentifier("community.tally")
                if let url = tally.donateURL {
                    Link(destination: url) {
                        Label("Sponsor through \(tally.partnerName)", systemImage: "heart.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DS.PrimaryButtonStyle())
                }
                Text("Donations go to \(tally.partnerName), not to \(AppName.display). The app collects no payment and no names.")
                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            } else {
                Text(optedIn
                     ? String(localized: "A local partner hasn't been set up yet. Check back soon.")
                     : String(localized: "Turn on the community map to see the sponsor count."))
                    .font(DS.Typography.footnote.weight(.semibold))
            }
        }
        .dsCard()
    }

    private func hubRow(_ symbol: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: DS.Space.m) {
            DS.IconBadge(systemImage: symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                Text(subtitle).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(DS.Colors.textSecondary).accessibilityHidden(true)
        }
        .dsCard()
    }

    private func loadZIPCoordinates() async {
        var changed = false
        for area in store.areas where zipCoordinates[area.zip] == nil {
            guard let request = MKGeocodingRequest(addressString: "\(area.zip), NC"),
                  let item = try? await request.mapItems.first else { continue }
            zipCoordinates[area.zip] = item.location.coordinate
            changed = true
        }
        if changed { ZIPCoordinateCache.save(zipCoordinates) }
    }
}

struct CommunityAreaRow: View {
    let area: CommunityArea

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            HStack {
                Text("ZIP \(area.zip)").font(DS.Typography.headline)
                Spacer()
                Text("\(area.tests) tests · latest \(UtilityDates.monthYear(area.latestMonth + "-01"))")
                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            if area.patterns.isEmpty {
                Text("No shared result was above a limit.").font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            } else {
                ForEach(area.patterns, id: \.id) { p in
                    Text("\(CommunityAreaRow.name(p.id)): above the limit in \(p.above) of \(p.tested)")
                        .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textPrimary)
                }
            }
        }
        .dsCard(padding: DS.Space.m)
        .accessibilityElement(children: .combine)
    }

    static func name(_ id: String) -> String {
        switch id {
        case "totalColiform": String(localized: "Coliform bacteria")
        case "eColi": String(localized: "E. coli")
        default: Analyte(rawValue: id)?.contaminant.info.name ?? id
        }
    }
}

/// ZIP centers for the community map, looked up once with Apple Maps and kept on the phone.
enum ZIPCoordinateCache {
    private static let key = "communityZIPCoordinates.v1"
    static func load() -> [String: CLLocationCoordinate2D] {
        guard let raw = UITestSupport.defaults.dictionary(forKey: key) as? [String: [Double]] else { return [:] }
        return raw.compactMapValues { $0.count == 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil }
    }
    static func save(_ c: [String: CLLocationCoordinate2D]) {
        UITestSupport.defaults.set(c.mapValues { [$0.latitude, $0.longitude] }, forKey: key)
    }
}
