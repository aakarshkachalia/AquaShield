//
//  TestingNearMeView.swift
//  AquaShield
//
//  Feature 2: Free Testing Near Me. Map and list of the nearest testing options, verified costs, the income
//  checker, the "What should I test?" wizard and the bottle guide. Works offline once locations are loaded.
//

import MapKit
import SwiftUI
import UserNotifications

struct TestingNearMeView: View {
    @Environment(AppSettings.self) private var settings
    @State private var coordinates: [String: CLLocationCoordinate2D] = LocationCoordinateCache.load()
    @State private var showWizard = false
    @State private var showSubsidy = false
    @State private var kindFilter: CountyTestingData.Location.Kind?

    private var data: CountyTestingData? { CountyTesting.bundled }
    /// Wake is the first county with a full program; others get the statewide routes.
    private var county: CountyTestingData.County? {
        data?.county(named: settings.county ?? settings.homeLocation?.county) ?? (settings.county == nil ? data?.counties.first : nil)
    }
    private var home: CLLocationCoordinate2D? {
        settings.homeLocation.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.xl) {
                if let county {
                    intro(county)
                    actions
                    locations(county)
                    costs(county)
                    if let staff = county.staffCollected { staffCard(staff) }
                    SampleGuideSection()
                    labs
                    contacts(county)
                } else {
                    otherCounty
                }
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(DS.Colors.background)
        .navigationTitle("Testing near me")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showWizard) {
            if let county { NavigationStack { TestWizardView(county: county) } }
        }
        .sheet(isPresented: $showSubsidy) {
            if let county, let subsidy = county.subsidy {
                NavigationStack { SubsidyCheckerView(county: county, subsidy: subsidy) }
            }
        }
        .task { await loadCoordinates() }
    }

    // MARK: Sections

    private func intro(_ county: CountyTestingData.County) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("\(county.county) County well testing")
                .font(DS.Typography.title).foregroundStyle(DS.Colors.textPrimary)
            if let households = county.facts["wellHouseholds"] {
                Text(households.prefix(1).capitalized + households.dropFirst() + ".")
                    .font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
            }
            if let eastern = county.facts["eastern"] {
                Text(eastern).font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
            }
            VerifiedLabel(county: county)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        VStack(spacing: DS.Space.m) {
            Button { showWizard = true } label: {
                Label("What should I test?", systemImage: "checklist").frame(maxWidth: .infinity)
            }
            .buttonStyle(DS.PrimaryButtonStyle())
            .accessibilityIdentifier("testing.wizard")
            if county?.subsidy != nil {
                Button { showSubsidy = true } label: {
                    Label("Check if I pay less", systemImage: "dollarsign.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(DS.SecondaryButtonStyle())
                .accessibilityIdentifier("testing.subsidy")
            }
        }
    }

    private func locations(_ county: CountyTestingData.County) -> some View {
        let ranked = NearestLocations.rank(county.locations, from: home, coordinates: coordinates, kind: kindFilter)
        return VStack(alignment: .leading, spacing: DS.Space.m) {
            Text("Nearest to you").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Picker("Show", selection: $kindFilter) {
                Text("All").tag(CountyTestingData.Location.Kind?.none)
                Text("Drop off").tag(CountyTestingData.Location.Kind?.some(.dropOff))
                Text("Get bottles").tag(CountyTestingData.Location.Kind?.some(.bottlePickup))
                Text("Free notary").tag(CountyTestingData.Location.Kind?.some(.notary))
            }
            .pickerStyle(.segmented)
            if !coordinates.isEmpty {
                Map {
                    if let home { Marker("Home", systemImage: "house.fill", coordinate: home).tint(DS.Colors.accent) }
                    ForEach(ranked) { item in
                        if let c = coordinates[item.id] {
                            Marker(item.location.name, systemImage: item.location.kinds.contains(.dropOff) ? "flask.fill" : "shippingbox.fill",
                                   coordinate: c)
                        }
                    }
                }
                .frame(height: 220)
                .clipShape(RoundedRectangle(cornerRadius: DS.Corner.large))
                .accessibilityLabel("Map of testing locations")
            }
            if home == nil {
                Text("Add your home address in Settings to sort by distance.")
                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            ForEach(ranked) { LocationCard(item: $0) }
        }
    }

    private func costs(_ county: CountyTestingData.County) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("What it costs").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(county.fees) { fee in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(fee.name).font(DS.Typography.subheadline.weight(.semibold)).foregroundStyle(DS.Colors.textPrimary)
                        Spacer()
                        Text(fee.price, format: .currency(code: "USD")).font(DS.Typography.subheadline.monospacedDigit())
                            .foregroundStyle(DS.Colors.textPrimary)
                    }
                    Text("\(fee.includes) · \(collectionText(fee.collection)) · \(fee.frequency)")
                        .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                }
                .padding(.vertical, DS.Space.xs)
                .accessibilityElement(children: .combine)
            }
            if let trip = county.staffCollected?.tripFee {
                Text("Add a \(trip.formatted(.currency(code: "USD"))) trip fee whenever county staff collect the sample.")
                    .font(DS.Typography.footnote.weight(.semibold)).foregroundStyle(DS.Colors.textPrimary)
            }
            VerifiedLabel(county: county)
        }
        .dsCard()
    }

    private func collectionText(_ c: CountyTestingData.Fee.Collection) -> String {
        switch c {
        case .either: String(localized: "you or staff collect")
        case .staff: String(localized: "staff collect")
        case .self: String(localized: "you collect")
        }
    }

    private func staffCard(_ staff: CountyTestingData.StaffCollected) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Have the county collect it").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
            Text(staff.how).font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("You can collect only these yourself: \(staff.selfCollectAllowed.joined(separator: ", ")).")
                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            if let url = URL(string: staff.portalURL) {
                Link(destination: url) { Label("Open Wake County's well testing page", systemImage: "arrow.up.right.square") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
        }
        .dsCard()
    }

    private var labs: some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("State-certified labs").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
            Text("Any lab certified by the NC Division of Public Health can test your well. Some take mail-in samples, others drop-off only: ask the lab before you collect.")
                .font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let s = data?.certifiedLabSearchURL, let url = URL(string: s) {
                Link(destination: url) { Label("Search the state's certified lab list", systemImage: "magnifyingglass") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
            if let s = data?.ncdhhsFAQURL, let url = URL(string: s) {
                Link(destination: url) { Label("NC DHHS well testing questions", systemImage: "questionmark.circle") }
                    .frame(minHeight: DS.Size.tapTarget)
            }
        }
        .dsCard()
    }

    private func contacts(_ county: CountyTestingData.County) -> some View {
        VStack(alignment: .leading, spacing: DS.Space.s) {
            Text("Questions?").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
            ForEach(county.contacts, id: \.self) { contact in
                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.name).font(DS.Typography.subheadline.weight(.semibold))
                    Text(contact.purpose).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                    HStack(spacing: DS.Space.l) {
                        if let phone = contact.phone, let url = URL(string: "tel:\(phone.filter(\.isNumber))") {
                            Link(destination: url) { Label(phone, systemImage: "phone.fill") }
                        }
                        if let email = contact.email, let url = URL(string: "mailto:\(email)") {
                            Link(destination: url) { Label(email, systemImage: "envelope.fill") }
                        }
                    }
                    .font(DS.Typography.footnote.weight(.semibold))
                    .frame(minHeight: DS.Size.tapTarget)
                }
            }
        }
        .dsCard()
    }

    private var otherCounty: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            DS.InfoCard(systemImage: "mappin.and.ellipse",
                        title: String(localized: "Your county health department tests wells"),
                        message: String(localized: "We have detailed prices for Wake County so far. Every NC county health department can help you test."),
                        level: nil)
            Link(destination: WellResources.ncCountyHealthDepartments) {
                Label("Find your county health department", systemImage: "arrow.up.right.square")
            }
            .frame(minHeight: DS.Size.tapTarget)
            labs
            SampleGuideSection()
        }
    }

    // MARK: Coordinates

    /// Looks up each address once with Apple Maps and keeps it on this phone, so the map works offline after.
    private func loadCoordinates() async {
        guard let county else { return }
        var changed = false
        for location in county.locations where coordinates[location.id] == nil {
            guard let request = MKGeocodingRequest(addressString: location.address),
                  let item = try? await request.mapItems.first else { continue }
            coordinates[location.id] = item.location.coordinate
            changed = true
        }
        if changed { LocationCoordinateCache.save(coordinates) }
    }
}

/// Coordinates of testing locations, cached on the phone (not household data: shared across scopes).
enum LocationCoordinateCache {
    private static let key = "testingLocationCoordinates.v1"

    static func load() -> [String: CLLocationCoordinate2D] {
        guard let raw = UITestSupport.defaults.dictionary(forKey: key) as? [String: [Double]] else { return [:] }
        return raw.compactMapValues { $0.count == 2 ? CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) : nil }
    }

    static func save(_ coordinates: [String: CLLocationCoordinate2D]) {
        UITestSupport.defaults.set(coordinates.mapValues { [$0.latitude, $0.longitude] }, forKey: key)
    }
}

/// "Verified Dec 31, 2026", with a maintainer warning once the re-check date passes.
struct VerifiedLabel: View {
    let county: CountyTestingData.County

    var body: some View {
        let overdue = CountyTesting.needsReverification(county)
        Label(overdue
              ? String(localized: "Verified \(UtilityDates.dayText(county.lastVerified)). May be out of date: confirm with the county.")
              : String(localized: "Verified \(UtilityDates.dayText(county.lastVerified)) with \(county.county) County"),
              systemImage: overdue ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
            .font(DS.Typography.footnote)
            .foregroundStyle(overdue ? Color.statusWatch : DS.Colors.textSecondary)
    }
}

struct LocationCard: View {
    let item: RankedLocation

    var body: some View {
        let l = item.location
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(l.name).font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                Spacer()
                if let miles = item.miles {
                    Text("\(miles, format: .number.precision(.fractionLength(1))) mi")
                        .font(DS.Typography.subheadline.monospacedDigit()).foregroundStyle(DS.Colors.textSecondary)
                }
            }
            Text(l.address).font(DS.Typography.subheadline).foregroundStyle(DS.Colors.textSecondary)
            if let room = l.room { Text(room).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary) }
            Text(l.kinds.map(kindText).joined(separator: " · "))
                .font(DS.Typography.footnote.weight(.semibold)).foregroundStyle(DS.Colors.accent)
            if let hours = l.hours { Label(hours, systemImage: "clock").font(DS.Typography.footnote) }
            if !l.tests.isEmpty {
                Text("Tests: \(l.tests.joined(separator: ", "))").font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            }
            ForEach(l.rules, id: \.self) { Text($0).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary) }
            HStack(spacing: DS.Space.l) {
                if let url = URL(string: "maps://?daddr=\(l.address.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") {
                    Link(destination: url) { Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                }
                if let phone = l.phone, let url = URL(string: "tel:\(phone.filter(\.isNumber))") {
                    Link(destination: url) { Label("Call", systemImage: "phone.fill") }
                }
            }
            .font(DS.Typography.subheadline.weight(.semibold))
            .frame(minHeight: DS.Size.tapTarget)
        }
        .fixedSize(horizontal: false, vertical: true)
        .dsCard()
    }

    private func kindText(_ k: CountyTestingData.Location.Kind) -> String {
        switch k {
        case .dropOff: String(localized: "Drop off samples")
        case .bottlePickup: String(localized: "Pick up bottles")
        case .notary: String(localized: "Free notary")
        }
    }
}

// MARK: - Subsidy checker

struct SubsidyCheckerView: View {
    @Environment(\.dismiss) private var dismiss
    let county: CountyTestingData.County
    let subsidy: CountyTestingData.Subsidy
    @State private var size = 4
    @State private var income: Double?

    private var result: SubsidyResult? {
        income.flatMap { SubsidyChecker.check(householdSize: size, annualIncome: $0, subsidy: subsidy) }
    }

    var body: some View {
        Form {
            Section {
                Stepper("People in household: \(size)", value: $size, in: 1...20)
                    .accessibilityIdentifier("subsidy.size")
                HStack {
                    Text("Yearly household income")
                    Spacer()
                    TextField("$0", value: $income, format: .currency(code: "USD").precision(.fractionLength(0)))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("subsidy.income")
                }
            } footer: {
                Text("Stays on this phone. Nothing is sent to the county until you mail the form yourself.")
            }
            if let result {
                Section {
                    if let tier = result.tier {
                        Label("You likely qualify: \(tier.price.formatted(.currency(code: "USD")))", systemImage: "checkmark.circle.fill")
                            .font(DS.Typography.headline)
                            .foregroundStyle(Color.statusSafe)
                            .accessibilityIdentifier("subsidy.result")
                        Text("\(tier.label). Limit for \(result.householdSize) people: \(result.limit.formatted(.currency(code: "USD").precision(.fractionLength(0)))).")
                        Text(subsidy.covers + ".").foregroundStyle(DS.Colors.textSecondary)
                    } else {
                        Label("Above the income limit", systemImage: "info.circle")
                            .font(DS.Typography.headline)
                            .accessibilityIdentifier("subsidy.result")
                        Text("The limit for \(result.householdSize) people is \(result.limit.formatted(.currency(code: "USD").precision(.fractionLength(0)))). Regular prices still start at $25 for bacteria.")
                    }
                }
                if result.tier != nil {
                    Section("How to apply") {
                        ForEach(Array(subsidy.steps.enumerated()), id: \.offset) { i, step in
                            Label { Text(step) } icon: { Text("\(i + 1)").font(.headline.monospacedDigit()) }
                        }
                        ForEach(["en", "es"], id: \.self) { lang in
                            if let s = subsidy.formURLs[lang], let url = URL(string: s) {
                                Link(lang == "en" ? String(localized: "Affidavit and request form (English)")
                                                  : String(localized: "Affidavit and request form (Spanish)"), destination: url)
                            }
                        }
                        let notaries = county.locations.filter { subsidy.notaryLocationIDs.contains($0.id) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Free notary").font(DS.Typography.subheadline.weight(.semibold))
                            ForEach(notaries) { Text("\($0.name), \($0.address)").font(DS.Typography.footnote) }
                        }
                    }
                }
            }
            Section { VerifiedLabel(county: county) }
        }
        .navigationTitle(subsidy.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

// MARK: - What should I test?

struct TestWizardView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppSettings.self) private var settings
    let county: CountyTestingData.County
    @State private var situations: Set<TestingSituation> = []
    @State private var odd: OddWater = .other
    @State private var staffCollect = false

    /// Zebulon, Wendell, Knightdale and Rolesville ZIPs: the county's "Eastern Wake" area for radioactivity.
    private var easternWake: Bool {
        guard let address = settings.homeLocation?.address else { return false }
        return ["27597", "27591", "27545", "27571", "Zebulon", "Wendell", "Knightdale", "Rolesville"].contains { address.contains($0) }
    }

    private var recommendations: [TestRecommendation] {
        TestWizard.recommend(situations, odd: situations.contains(.tasteSmellColor) ? odd : nil, easternWake: easternWake)
    }

    var body: some View {
        Form {
            Section("What's going on?") {
                ForEach(TestingSituation.allCases) { s in
                    Toggle(isOn: Binding(get: { situations.contains(s) },
                                         set: { if $0 { situations.insert(s) } else { situations.remove(s) } })) {
                        Label(s.title, systemImage: s.symbol)
                    }
                    .accessibilityIdentifier("wizard.\(s.rawValue)")
                }
                if situations.contains(.tasteSmellColor) {
                    Picker("What do you notice?", selection: $odd) {
                        ForEach(OddWater.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            if !situations.isEmpty {
                Section {
                    ForEach(recommendations) { rec in
                        if let fee = county.fee(rec.feeID) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(fee.name).font(DS.Typography.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(fee.price, format: .currency(code: "USD"))
                                }
                                Text(rec.why).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                            }
                        }
                    }
                    Toggle("County staff collect it", isOn: $staffCollect)
                    HStack {
                        Text("Estimated total").font(DS.Typography.headline)
                        Spacer()
                        Text(TestWizard.total(recommendations, county: county, staffCollect: staffCollect), format: .currency(code: "USD"))
                            .font(DS.Typography.headline.monospacedDigit())
                            .accessibilityIdentifier("wizard.total")
                    }
                } header: {
                    Text("Recommended tests")
                } footer: {
                    Text("Includes the trip fee when staff collect. Ask about income-based pricing if cost is a barrier.")
                }
            }
            Section { VerifiedLabel(county: county) }
        }
        .navigationTitle("What should I test?")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

// MARK: - Bottle & sample guide

struct SampleGuideSection: View {
    @Environment(AppSettings.self) private var settings
    @State private var reminderSet: String?

    private var checked: Set<String> { settings.scopedValue(Set<String>.self, "sampleGuideChecked") ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.m) {
            Text("Bottle and sample guide").font(DS.Typography.headline).foregroundStyle(DS.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("General steps. The instructions in your kit come first.")
                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
            ForEach(SampleGuide.guides()) { guide in
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: DS.Space.s) {
                        Text(guide.bottle).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                        ForEach(Array(guide.steps.enumerated()), id: \.offset) { i, step in
                            let key = "\(guide.id).\(i)"
                            Button { toggle(key) } label: {
                                Label { Text(step).foregroundStyle(DS.Colors.textPrimary).multilineTextAlignment(.leading) }
                                icon: { Image(systemName: checked.contains(key) ? "checkmark.circle.fill" : "circle") }
                                    .frame(minHeight: DS.Size.tapTarget, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                            .accessibilityValue(checked.contains(key) ? Text("Done") : Text("Not done"))
                        }
                        Label(guide.validFor, systemImage: "hourglass").font(DS.Typography.footnote)
                        Label(guide.returnTo, systemImage: "arrow.uturn.backward").font(DS.Typography.footnote)
                        if let hours = guide.reminderHours {
                            Button(reminderSet == guide.id ? String(localized: "Reminder set") : String(localized: "Remind me to drop it off")) {
                                Task { await remind(guide, after: hours) }
                            }
                            .disabled(reminderSet == guide.id)
                            .frame(minHeight: DS.Size.tapTarget)
                        }
                    }
                    .padding(.top, DS.Space.s)
                } label: {
                    Text(guide.title).font(DS.Typography.subheadline.weight(.semibold)).foregroundStyle(DS.Colors.textPrimary)
                }
                .dsCard()
            }
        }
    }

    private func toggle(_ key: String) {
        var set = checked
        if set.contains(key) { set.remove(key) } else { set.insert(key) }
        settings.setScopedValue(set, "sampleGuideChecked")
    }

    private func remind(_ guide: SampleGuide, after hours: Int) async {
        guard await NotificationScheduler.requestAuthorization() else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Drop off your water sample")
        content.body = "\(guide.title): \(guide.validFor)"
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(hours * 3600), repeats: false)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "sample.\(guide.id)", content: content, trigger: trigger))
        reminderSet = guide.id
    }
}
