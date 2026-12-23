//
//  SourcesView.swift
//  AquaShield
//
//  Settings > Data & Sources: every dataset with its date and link, which data is example data, help
//  programs and references, under a one-line "information only" disclaimer.
//

import SwiftUI

struct SourcesView: View {
    @State private var programs = HelpLibrary.loadBundled().programs
    @State private var countyData = CountyWellData.loadBundled()
    @State private var trends = CountyTrendData.loadBundled()

    private struct DataSource: Identifiable {
        let id: String
        let name: String
        let detail: String
        let isSample: Bool
    }

    private var datasets: [Dataset] {
        DataSources.all(filterProducts: ReferenceDataStore.shared.filterProducts(custom: []))
    }

    /// Data that isn't from a real source yet (or never will be), labeled "Example data".
    private var dataSources: [DataSource] {
        [
            DataSource(id: "county", name: String(localized: "County well facts (Risk Check)"),
                       detail: countyData?.source ?? "", isSample: countyData?.sample ?? true),
            DataSource(id: "trends", name: String(localized: "Seasonal trends and forecast"),
                       detail: String(localized: "Monthly county medians for the seasonal model. Example data: made-up values, not real test results."),
                       isSample: trends?.isSample ?? true),
            DataSource(id: "sampleReport", name: String(localized: "Sample lab report"),
                       detail: String(localized: "A made-up report for trying the scanner. Not a real test result."),
                       isSample: true),
            DataSource(id: "demo", name: String(localized: "Demo Mode personas"),
                       detail: String(localized: "Made-up households and results, kept separate from your real data."),
                       isSample: true),
        ]
    }

    private var references: [(String, URL)] {
        [
            (String(localized: "NC DHHS: private well testing"), WellResources.ncdhhsPrivateWells),
            (String(localized: "NC county health departments"), WellResources.ncCountyHealthDepartments),
            (String(localized: "NC State Laboratory of Public Health"), WellResources.ncStateLab),
            (String(localized: "EPA: private drinking water wells"), WellResources.epaPrivateWells),
            (String(localized: "EPA: primary drinking water standards"), WellResources.epaPrimaryStandards),
            (String(localized: "EPA: secondary drinking water standards"), WellResources.epaSecondaryStandards),
            (String(localized: "CDC: private water systems"), WellResources.cdcPrivateWells),
            (String(localized: "NC Radon Program"), WellResources.ncRadon),
            (String(localized: "NC Attorney General: report a scam"), WellResources.ncAttorneyGeneralComplaint),
        ]
    }

    var body: some View {
        List { Group {
            Section {
                Label(DataSources.disclaimer, systemImage: "info.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("data-sources-disclaimer")
            }

            Section("Datasets") {
                ForEach(datasets) { dataset in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(dataset.name).font(M.Font.section)
                            Text(dataset.detail)
                                .font(.subheadline)
                                .foregroundStyle(Color.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Label(dataset.dateText, systemImage: "calendar")
                                .font(.subheadline)
                                .foregroundStyle(Color.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                        Link(destination: dataset.url) {
                            Label(dataset.url.host() ?? dataset.url.absoluteString, systemImage: "arrow.up.right.square")
                                .font(.subheadline)
                                .frame(minHeight: TapTarget.minimum)
                        }
                        .accessibilityLabel(Text("Open source for \(dataset.name)"))
                    }
                    .padding(.vertical, Spacing.xs)
                    .accessibilityIdentifier("dataset-\(dataset.id)")
                }
            }

            Section("Example data") {
                ForEach(dataSources) { source in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        HStack {
                            Text(source.name).font(M.Font.section)
                            Spacer()
                            if source.isSample { SampleDataTag() }
                        }
                        Text(source.detail)
                            .font(.subheadline)
                            .foregroundStyle(Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, Spacing.xs)
                    .accessibilityElement(children: .combine)
                }
            }

            Section("Help programs") {
                ForEach(programs) { program in
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(program.name).font(M.Font.section)
                        Text(program.agency).font(.subheadline).foregroundStyle(Color.textSecondary)
                        if let phone = program.phone { Text(phone).font(.subheadline) }
                        if let email = program.email { Text(email).font(.subheadline) }
                        if let url = program.websiteURL {
                            Link(url.host() ?? url.absoluteString, destination: url)
                                .font(.subheadline)
                                .frame(minHeight: TapTarget.minimum)
                        }
                    }
                    .padding(.vertical, Spacing.xs)
                }
            }

            Section("References") {
                ForEach(references, id: \.1) { title, url in
                    Link(destination: url) {
                        Label(title, systemImage: "arrow.up.right.square")
                            .frame(minHeight: TapTarget.minimum)
                    }
                }
            }

            Section {
                Text(DisclaimerFooter.standardText)
                    .font(.subheadline)
                    .foregroundStyle(Color.textSecondary)
            }
        }
        .listRowBackground(M.Colors.surface)
        }
        .modernistList()
        .navigationTitle("Data & Sources")
    }
}
