//
//  DoctorVisitPDF.swift
//  AquaShield
//
//  A printable summary for one family member to bring to a doctor: symptoms, the water findings with sources,
//  water events, and the disclaimer. Made on the phone in a temporary file; only leaves if the user shares it.
//

import SwiftUI

enum DoctorVisitPDF {
    static let rowsPerPage = 14

    @MainActor
    static func make(profile: FamilyProfile, symptoms: [SymptomEntry], screening: ScreeningResult,
                     events: [WaterEvent], results: [LabResult]) -> URL? {
        let url = URL.temporaryDirectory.appending(path: "AquaShield-summary-\(profile.id.uuidString.prefix(6)).pdf")
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }

        var pages: [AnyView] = []
        let rows = symptoms.sorted { $0.started > $1.started }
        let chunks = stride(from: 0, to: max(rows.count, 1), by: rowsPerPage).map {
            Array(rows[min($0, rows.count)..<min($0 + rowsPerPage, rows.count)])
        }
        for (i, chunk) in chunks.enumerated() {
            pages.append(AnyView(SummaryPage(profile: profile, symptoms: chunk, page: i + 1, isFirst: i == 0,
                                             screening: i == 0 ? screening : nil)))
        }
        pages.append(AnyView(WaterPage(profile: profile, screening: screening, events: events,
                                       resultDates: results.map(\.date))))
        for page in pages {
            let renderer = ImageRenderer(content: page.frame(width: 612, height: 792))
            renderer.render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        // Keep the temporary file out of backups too.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutable = url
        try? mutable.setResourceValues(values)
        return url
    }
}

private struct SummaryPage: View {
    let profile: FamilyProfile
    let symptoms: [SymptomEntry]
    let page: Int
    let isFirst: Bool
    let screening: ScreeningResult?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Symptom and water notes: \(profile.nickname)").font(.system(size: 18, weight: .bold))
            Text("\(profile.role.title) · \(profile.ageBand.title) · made \(Date.now.formatted(date: .long, time: .omitted))")
                .font(.system(size: 11))
            if isFirst {
                Text(HealthJournal.localizedDisclaimer).font(.system(size: 11, weight: .semibold))
                if let screening, !screening.care.isEmpty {
                    Text("Urgent signs logged: \(screening.care.map(\.symptom.title).joined(separator: ", "))")
                        .font(.system(size: 11, weight: .bold))
                }
            }
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 0) {
                GridRow {
                    ForEach([String(localized: "Symptom"), String(localized: "Where"), String(localized: "Since"),
                             String(localized: "How often"), String(localized: "Severity"), String(localized: "Away from home")], id: \.self) {
                        Text($0).font(.system(size: 9, weight: .bold))
                    }
                }
                ForEach(symptoms) { s in
                    GridRow {
                        cell(s.kind.title)
                        cell(s.region.map { s.side == .back ? String(localized: "\($0.title), back") : $0.title } ?? "—")
                        cell(s.started.formatted(date: .abbreviated, time: .omitted))
                        cell(s.frequency.title)
                        cell(s.severity.title)
                        cell(s.awayFromHome.title)
                    }
                    if !s.notes.isEmpty {
                        GridRow { Text(s.notes).font(.system(size: 9)).gridCellColumns(6) }
                    }
                    Divider()
                }
            }
            Spacer()
            Text("Page \(page) · Made with AquaShield on the family's phone. Not a diagnosis.").font(.system(size: 8))
        }
        .padding(36)
        .foregroundStyle(.black)
        .background(.white)
    }

    private func cell(_ text: String) -> some View {
        Text(text).font(.system(size: 9)).frame(minHeight: 22, alignment: .leading)
    }
}

private struct WaterPage: View {
    let profile: FamilyProfile
    let screening: ScreeningResult
    let events: [WaterEvent]
    let resultDates: [Date]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Home water: what's known").font(.system(size: 16, weight: .bold))
            Text(HealthJournal.localizedDisclaimer).font(.system(size: 10, weight: .semibold))
            if screening.matches.isEmpty {
                Text("No water pattern matched the logged symptoms.").font(.system(size: 10))
            }
            ForEach(screening.matches.prefix(12)) { m in
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(m.symptom.title): \(m.phrase)").font(.system(size: 10, weight: .semibold))
                    ForEach(m.reasoning, id: \.self) { Text("• \($0)").font(.system(size: 9)) }
                    Text("Source: \(m.source.sourceName)\(m.reviewed ? "" : String(localized: " (under expert review)"))")
                        .font(.system(size: 8))
                }
            }
            if !events.isEmpty || !resultDates.isEmpty {
                Text("Water events").font(.system(size: 12, weight: .bold)).padding(.top, 6)
                ForEach(events.sorted { $0.date > $1.date }) { e in
                    Text("\(e.date.formatted(date: .abbreviated, time: .omitted)): \(e.kind.title)\(e.note.isEmpty ? "" : " — \(e.note)")")
                        .font(.system(size: 9))
                }
                ForEach(resultDates.sorted(by: >).prefix(6), id: \.self) { d in
                    Text("\(d.formatted(date: .abbreviated, time: .omitted)): \(String(localized: "Lab result added"))").font(.system(size: 9))
                }
            }
            Spacer()
        }
        .padding(36)
        .foregroundStyle(.black)
        .background(.white)
    }
}
