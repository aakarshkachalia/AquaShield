//
//  UtilityLookupView.swift
//  AquaShield
//
//  Feature 1: Instant Water Quality Lookup. Type an address or ZIP; see the public utility that serves it and
//  every contaminant it reported, against the EPA limit and the stricter health goal. Private wells get an
//  honest "not in any database" and a one-tap path to testing. All data is bundled: works offline.
//

import MapKit
import SwiftUI

struct UtilityLookupView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(TractStore.self) private var tractStore
    @State private var search = AddressSearch()
    @State private var result: UtilityLookupResult?
    @State private var selected: UtilityEntry?
    @State private var lookingUp = false
    @State private var placeName: String?
    @State private var nameQuery = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.xl) {
                header
                input
                if lookingUp {
                    ProgressView("Looking up your water…").frame(maxWidth: .infinity)
                } else if let result {
                    resultView(result)
                }
                PrivacyNote()
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Colors.background)
        .navigationTitle("Look up my water")
        .navigationBarTitleDisplayMode(.inline)
        .task { await restoreSaved() }
    }

    // MARK: Input

    private var header: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("City water is tested by law. Here's what your utility found.")
                .font(DS.Typography.title)
                .foregroundStyle(DS.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Free, no test needed. Works offline.")
                .font(DS.Typography.subheadline)
                .foregroundStyle(DS.Colors.textSecondary)
        }
    }

    private var input: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(DS.Colors.textSecondary).accessibilityHidden(true)
                TextField("Home address or ZIP code", text: $search.query)
                    .textContentType(.fullStreetAddress)
                    .submitLabel(.search)
                    .focused($fieldFocused)
                    .onSubmit { Task { await submitTyped() } }
                    .accessibilityIdentifier("lookup.field")
            }
            .padding(DS.Space.m)
            .frame(minHeight: DS.Size.tapTarget)
            .background(DS.Colors.surface, in: RoundedRectangle(cornerRadius: DS.Corner.medium))

            if UtilityQuality.isZIP(search.query.trimmingCharacters(in: .whitespaces)) {
                Button("Look up ZIP \(search.query.trimmingCharacters(in: .whitespaces))") { Task { await submitTyped() } }
                    .buttonStyle(DS.PrimaryButtonStyle())
                    .accessibilityIdentifier("lookup.zip")
            } else if !search.suggestions.isEmpty {
                VStack(spacing: 0) {
                    ForEach(search.suggestions, id: \.self) { suggestion in
                        Button { Task { await choose(suggestion) } } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title).foregroundStyle(DS.Colors.textPrimary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: DS.Size.tapTarget, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .dsCard(padding: DS.Space.m)
            }
            if let problem = search.problem {
                Label(problem.message, systemImage: problem.symbol)
                    .font(DS.Typography.footnote)
                    .foregroundStyle(DS.Colors.textSecondary)
            }
            if let home = settings.homeLocation, search.query.isEmpty {
                Button {
                    Task { await lookup(latitude: home.latitude, longitude: home.longitude, name: home.address) }
                } label: {
                    Label("Use my home address", systemImage: "house.fill")
                        .frame(minHeight: DS.Size.tapTarget)
                }
                .accessibilityIdentifier("lookup.home")
            }
        }
    }

    // MARK: Results

    @ViewBuilder
    private func resultView(_ result: UtilityLookupResult) -> some View {
        switch result {
        case .utilities(let entries):
            if entries.count > 1 {
                utilityPicker(entries)
            }
            if let entry = selected ?? entries.first {
                UtilityResultCard(entry: entry, placeName: placeName)
            }
        case .privateWell:
            wellCard
        case .outsideCoverage:
            DS.InfoCard(systemImage: "map", title: String(localized: "This address is outside North Carolina"),
                        message: String(localized: "Our utility data covers North Carolina. You can still see your ZIP on EWG's site."),
                        level: .fair)
            ewgLink(zip: nil)
        case .zipNotFound:
            DS.InfoCard(systemImage: "mappin.slash", title: String(localized: "No utility listed for this ZIP"),
                        message: String(localized: "Try your full street address, or type your utility's name from your water bill."),
                        level: .fair)
            nameSearch
        }
        if case .utilities = result {} else if case .zipNotFound = result {} else { nameSearch }
    }

    private func utilityPicker(_ entries: [UtilityEntry]) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("More than one utility serves this area. Check your water bill.")
                .font(DS.Typography.footnote)
                .foregroundStyle(DS.Colors.textSecondary)
            Picker("Utility", selection: Binding(get: { selected ?? entries[0] }, set: { pick($0) })) {
                ForEach(entries) { entry in Text(entry.displayName).tag(entry) }
            }
            .pickerStyle(.menu)
        }
    }

    private var wellCard: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            DS.InfoCard(systemImage: "drop.triangle.fill", title: String(localized: "Looks like a private well"),
                        message: UtilityLookup.wellMessage, level: .fair)
                .accessibilityIdentifier("lookup.wellMessage")
            NavigationLink { TestingNearMeView() } label: {
                Label("Find testing near me", systemImage: "mappin.and.ellipse")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(DS.PrimaryButtonStyle())
            .accessibilityIdentifier("lookup.findTesting")
            Text("Wrong? If you pay a water bill, you're on city water. Search your utility below.")
                .font(DS.Typography.footnote)
                .foregroundStyle(DS.Colors.textSecondary)
        }
    }

    /// Guided manual entry: the utility's name from a water bill.
    private var nameSearch: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Search by utility name")
                .font(DS.Typography.headline)
                .foregroundStyle(DS.Colors.textPrimary)
            TextField("Name on your water bill, e.g. Cary", text: $nameQuery)
                .padding(DS.Space.m)
                .frame(minHeight: DS.Size.tapTarget)
                .background(DS.Colors.surface, in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                .accessibilityIdentifier("lookup.name")
            ForEach(UtilityQuality.entries(nameContaining: nameQuery)) { entry in
                Button { pick(entry); result = .utilities([entry]); placeName = nil } label: {
                    HStack {
                        Text(entry.displayName).foregroundStyle(DS.Colors.textPrimary)
                        Spacer()
                        Text("\(entry.system.population.formatted()) people")
                            .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    }
                    .frame(minHeight: DS.Size.tapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .dsCard()
    }

    private func ewgLink(zip: String?) -> some View {
        Group {
            if let url = UtilityQuality.ewgURL(zip: zip) {
                Link(destination: url) {
                    Label("See EWG's Tap Water Database", systemImage: "arrow.up.right.square")
                        .frame(minHeight: DS.Size.tapTarget)
                }
            }
        }
    }

    // MARK: Actions

    private func pick(_ entry: UtilityEntry) {
        selected = entry
        settings.selectedUtilityPWSID = entry.hasResults ? entry.pwsid : nil
        settings.setScopedValue(entry.pwsid, Self.lastLookupKey)
    }

    static let lastLookupKey = "lastUtilityLookup"

    /// Show the last utility looked up right away (instant and offline on repeat visits).
    private func restoreSaved() async {
        guard result == nil else { return }
        let pwsid = settings.selectedUtilityPWSID ?? settings.scopedValue(String.self, Self.lastLookupKey)
        if let pwsid, let entry = UtilityQuality.entry(pwsid: pwsid) {
            selected = entry
            result = .utilities([entry])
        } else if settings.waterSource == .privateWell {
            result = .privateWell
        }
    }

    private func submitTyped() async {
        let text = search.query.trimmingCharacters(in: .whitespaces)
        fieldFocused = false
        if UtilityQuality.isZIP(text) {
            placeName = String(localized: "ZIP \(text)")
            selected = nil
            result = UtilityLookup.lookup(zip: text)
            if case .utilities(let entries) = result, let first = entries.first { pick(first) }
        } else if let first = search.suggestions.first {
            await choose(first)
        }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) async {
        fieldFocused = false
        guard let resolved = await search.resolve(suggestion) else { return }
        await lookup(latitude: resolved.coordinate.latitude, longitude: resolved.coordinate.longitude, name: resolved.address)
    }

    private func lookup(latitude: Double, longitude: Double, name: String) async {
        lookingUp = true
        defer { lookingUp = false }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let insideNC: Bool? = tractStore.database == nil ? nil : (await tractStore.database?.tractOffMain(containing: coordinate) != nil)
        // The service-area map parses once, off the main thread.
        let found = await Task.detached(priority: .userInitiated) {
            UtilityLookup.lookup(latitude: latitude, longitude: longitude, insideNC: insideNC, index: WaterSystemIndex.bundled)
        }.value
        placeName = name
        selected = nil
        result = found
        if case .utilities(let entries) = found, let first = entries.first { pick(first) }
    }
}

/// One utility's results: the label, every detected contaminant, violations, sources and next steps.
struct UtilityResultCard: View {
    let entry: UtilityEntry
    let placeName: String?

    private var rows: [UtilityRow] { UtilityRows.rows(for: entry) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.l) {
            VStack(alignment: .leading, spacing: DS.Space.xs) {
                if let placeName {
                    Text(placeName).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                }
                Text(entry.displayName)
                    .font(DS.Typography.title)
                    .foregroundStyle(DS.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("lookup.utilityName")
                Text(subtitle)
                    .font(DS.Typography.subheadline)
                    .foregroundStyle(DS.Colors.textSecondary)
            }

            Label(UtilityLookup.systemAverageLabel, systemImage: "info.circle.fill")
                .font(DS.Typography.footnote.weight(.semibold))
                .foregroundStyle(DS.Colors.textPrimary)
                .padding(DS.Space.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DS.Colors.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Corner.medium))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("lookup.systemAverage")

            summary

            if rows.isEmpty {
                DS.InfoCard(systemImage: "doc.questionmark",
                            title: String(localized: "No public test results bundled for this utility"),
                            message: String(localized: "Smaller systems aren't in EPA's national sampling. Ask your utility for its yearly report, or add its numbers yourself."),
                            level: .fair)
            } else {
                Text("What was found").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                ForEach(rows) { UtilityRowCard(row: $0) }
            }

            if let ccr = entry.system.ccr, !ccr.notDetected.isEmpty {
                VStack(alignment: .leading, spacing: DS.Space.xs) {
                    Text("Tested and not found").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                    Text(ccr.notDetected.map(UtilityContaminants.displayName).joined(separator: ", "))
                        .font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
                }
                .dsCard()
            }

            violations
            nextSteps
            sources
        }
    }

    private var subtitle: String {
        var parts = [String(localized: "Serves about \(entry.system.population.formatted()) people")]
        switch entry.system.sourceWater {
        case "surface": parts.append(String(localized: "river and lake water"))
        case "ground": parts.append(String(localized: "groundwater"))
        default: break
        }
        if entry.system.ccr?.disinfectant == "chloramine" { parts.append(String(localized: "treated with chloramine")) }
        return parts.joined(separator: " · ")
    }

    private var summary: some View {
        let worst = rows.map(\.status).max() ?? .belowAll
        let (title, level): (String, DS.Level) = switch worst {
        case .aboveLegal: (String(localized: "Something is above an EPA limit"), .unsafe)
        case .aboveHealthGoal: (String(localized: "Meets legal limits; some results are above health goals"), .fair)
        case .aboveAesthetic: (String(localized: "Meets health limits; a taste or appearance guideline is exceeded"), .good)
        case .belowAll: (String(localized: "Everything reported is below its limits"), .good)
        }
        return DS.InfoCard(systemImage: level.symbol, title: title,
                           message: rows.isEmpty ? nil : String(localized: "Health goals are EPA's levels with no known risk; many are zero."),
                           level: level)
    }

    @ViewBuilder
    private var violations: some View {
        let list = entry.system.violations
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Health-based violations since 2016").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if list.isEmpty {
                Text("None on record with EPA.").font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
            } else {
                ForEach(list) { v in
                    VStack(alignment: .leading, spacing: 2) {
                        Text([v.category, v.contaminant].compactMap { $0 }.joined(separator: ": "))
                            .font(DS.Typography.subheadline.weight(.semibold)).foregroundStyle(DS.Colors.textPrimary)
                        Text(violationLine(v)).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    }
                    .padding(.vertical, DS.Space.xs)
                }
            }
        }
        .dsCard()
    }

    private func violationLine(_ v: UtilityQualityData.Violation) -> String {
        let when = UtilityDates.monthYear(v.begin)
        let status = v.resolved.map { String(localized: "back in compliance \(UtilityDates.monthYear($0))") }
            ?? String(localized: "not marked resolved")
        return "\(v.rule) · \(when) · \(status)"
    }

    private var nextSteps: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            if let phone = entry.system.phone, let url = URL(string: "tel:\(phone.filter { $0.isNumber })") {
                Link(destination: url) { Label("Call \(entry.displayName): \(phone)", systemImage: "phone.fill") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
            if let ccr = entry.system.ccr, let url = URL(string: ccr.url) {
                Link(destination: url) { Label("Read the full \(String(ccr.dataYear)) report", systemImage: "doc.text") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
            if let url = UtilityQuality.epaURL(pwsid: entry.pwsid) {
                Link(destination: url) { Label("See EPA's record for this system", systemImage: "building.columns") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
            if let url = UtilityQuality.ewgURL(zip: entry.system.zips.first) {
                Link(destination: url) { Label("Compare on EWG's Tap Water Database", systemImage: "arrow.up.right.square") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
            NavigationLink { UtilityReportView() } label: {
                Label("Add numbers from your own report", systemImage: "square.and.pencil")
            }
            .frame(minHeight: DS.Size.tapTarget)
            NavigationLink { TestingNearMeView() } label: {
                Label("Test your own tap for lead", systemImage: "mappin.and.ellipse")
            }
            .frame(minHeight: DS.Size.tapTarget)
        }
        .font(DS.Typography.subheadline.weight(.semibold))
        .dsCard()
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text("Sources").font(DS.Typography.footnote.weight(.semibold)).foregroundStyle(DS.Colors.textPrimary)
            if let ccr = entry.system.ccr {
                Text("\(ccr.title), checked \(UtilityDates.dayText(ccr.lastVerified)).")
            }
            if let data = UtilityQuality.bundled {
                ForEach(data.sources, id: \.self) { Text($0.name) }
                Text("Bundled in the app on \(UtilityDates.dayText(data.built)). EWG's database is linked, not copied: its terms don't allow reuse.")
            }
        }
        .font(DS.Typography.footnote)
        .foregroundStyle(DS.Colors.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// One contaminant: level, legal limit, health guideline and what it means.
struct UtilityRowCard: View {
    let row: UtilityRow

    private var level: DS.Level {
        switch row.status {
        case .aboveLegal: .unsafe
        case .aboveHealthGoal: .fair
        case .aboveAesthetic: .good
        case .belowAll: .excellent
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(row.info.name).font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                Spacer()
                Text(levelText).font(DS.Typography.headline.monospacedDigit()).foregroundStyle(level.color)
            }
            Text(basisText).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            Grid(alignment: .leading, horizontalSpacing: DS.Space.m, verticalSpacing: DS.Space.xs) {
                GridRow {
                    Text("Legal limit").foregroundStyle(DS.Colors.textSecondary)
                    Text(row.info.legal?.label ?? row.info.noLimitNote ?? String(localized: "None"))
                }
                GridRow {
                    Text("Health guideline").foregroundStyle(DS.Colors.textSecondary)
                    Text(row.info.health?.label ?? row.info.healthNote ?? row.info.aesthetic?.label
                         ?? String(localized: "None set"))
                }
            }
            .font(DS.Typography.footnote)
            Text(row.meaningLine)
                .font(DS.Typography.subheadline)
                .foregroundStyle(DS.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .dsCard()
        .accessibilityElement(children: .combine)
    }

    private var levelText: String {
        if row.isBelowReporting { return String(localized: "Not detected") }
        let unit = row.info.unit
        return unit.isEmpty ? formatNumber(row.level) : "\(formatNumber(row.level)) \(unit)"
    }

    private var basisText: String {
        switch row.basis {
        case .reportAverage(let plants, let values, let year):
            let parts = zip(plants, values).map { "\($0): \(formatNumber($1))" }.joined(separator: ", ")
            return String(localized: "\(String(year)) yearly averages by plant (\(parts)). Higher one shown.")
        case .ucmr5(let average, let highest, let samples, let detects, let last):
            return String(localized: "EPA UCMR 5: average \(formatNumber(average)) over \(samples) samples (found in \(detects)), highest \(formatNumber(highest)). Last sampled \(UtilityDates.monthYear(last)).")
        case .ninetieth(let end):
            let period = end.map { String(localized: "monitoring period ending \(UtilityDates.monthYear($0))") } ?? ""
            return String(localized: "90th percentile of homes the utility sampled, \(period).")
        }
    }
}

nonisolated enum UtilityDates {
    private static func date(_ iso: String) -> Date? {
        var f = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
        f.timeZone = .gmt
        return try? f.parse(String(iso.prefix(10)))
    }

    static func monthYear(_ iso: String) -> String {
        guard let d = date(iso) else { return iso }
        var style = Date.FormatStyle.dateTime.month(.wide).year()
        style.timeZone = .gmt
        return d.formatted(style)
    }

    static func dayText(_ iso: String) -> String {
        guard let d = date(iso) else { return iso }
        var style = Date.FormatStyle(date: .long, time: .omitted)
        style.timeZone = .gmt
        return d.formatted(style)
    }
}
