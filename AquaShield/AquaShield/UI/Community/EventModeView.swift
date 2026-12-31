//
//  EventModeView.swift
//  AquaShield
//
//  Feature 3: Test Your Tap event mode. Create an event, add people as they arrive, see one shared trip fee
//  split, and print a sign-up sheet and intake list. Participant names stay on the organizer's phone.
//

import SwiftUI

struct EventModeView: View {
    @Environment(AppSettings.self) private var settings
    @State private var creating = false

    private var events: [TestEvent] { settings.scopedValue([TestEvent].self, TestEvent.storageKey) ?? [] }

    var body: some View {
        List {
            Section {
                Text("A simple way for a student or volunteer to run a testing day. Bottles come from the county lab; people collect at home and bring them back the same morning, or county staff collect them in one trip.")
                    .font(DS.Typography.subheadline)
            }
            Section("Your events") {
                ForEach(events) { event in
                    NavigationLink { EventDetailView(eventID: event.id) } label: {
                        VStack(alignment: .leading) {
                            Text(event.name).font(DS.Typography.headline)
                            Text("\(event.venue) · \(event.date.formatted(date: .abbreviated, time: .omitted)) · \(event.participants.count) samples")
                                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                        }
                    }
                }
                .onDelete { offsets in
                    var list = events
                    list.remove(atOffsets: offsets)
                    settings.setScopedValue(list, TestEvent.storageKey)
                }
                Button { creating = true } label: { Label("New event", systemImage: "plus") }
                    .accessibilityIdentifier("events.new")
            }
            Section { PrivacyNote() }
        }
        .navigationTitle("Test Your Tap events")
        .sheet(isPresented: $creating) {
            NavigationStack { NewEventForm { settings.setScopedValue(events + [$0], TestEvent.storageKey) } }
        }
    }
}

private struct NewEventForm: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (TestEvent) -> Void
    @State private var event = TestEvent(name: "", venue: "", date: .now)

    var body: some View {
        Form {
            TextField("Event name, e.g. Library Test Your Tap Day", text: $event.name)
            TextField("Place", text: $event.venue)
            DatePicker("Date", selection: $event.date, displayedComponents: .date)
            Toggle("County staff collect (one trip for everyone)", isOn: $event.staffCollect)
        }
        .navigationTitle("New event")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { onSave(event); dismiss() }.disabled(event.name.isEmpty)
            }
        }
    }
}

struct EventDetailView: View {
    @Environment(AppSettings.self) private var settings
    let eventID: UUID
    @State private var adding = false
    @State private var pdfURL: URL?

    private var events: [TestEvent] { settings.scopedValue([TestEvent].self, TestEvent.storageKey) ?? [] }
    private var event: TestEvent? { events.first { $0.id == eventID } }
    private var county: CountyTestingData.County? { CountyTesting.bundled?.county(named: event?.county) }

    var body: some View {
        if let event {
            let split = EventCosts.split(event, county: county)
            List {
                Section {
                    Toggle("County staff collect (one trip)", isOn: Binding(get: { event.staffCollect },
                                                                            set: { v in update { $0.staffCollect = v } }))
                    LabeledContent("Samples", value: "\(event.participants.count)")
                    LabeledContent("Tests", value: split.testsTotal.formatted(.currency(code: "USD")))
                    LabeledContent("Trip fee", value: split.tripFee.formatted(.currency(code: "USD")))
                    LabeledContent("Total", value: split.grandTotal.formatted(.currency(code: "USD")))
                        .font(DS.Typography.headline)
                        .accessibilityIdentifier("event.total")
                }
                Section("Intake list") {
                    ForEach(event.participants) { p in
                        let line = split.lines.first { $0.participantID == p.id }
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(p.sampleID) · \(p.name)").font(DS.Typography.subheadline.weight(.semibold))
                                Text(p.testIDs.compactMap { county?.fee($0)?.name }.joined(separator: ", "))
                                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text((line?.total ?? 0).formatted(.currency(code: "USD"))).monospacedDigit()
                                Button(p.paid ? String(localized: "Paid") : String(localized: "Not paid")) {
                                    update { e in
                                        if let i = e.participants.firstIndex(where: { $0.id == p.id }) { e.participants[i].paid.toggle() }
                                    }
                                }
                                .font(DS.Typography.footnote)
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                    .onDelete { offsets in update { $0.participants.remove(atOffsets: offsets) } }
                    Button { adding = true } label: { Label("Add a person", systemImage: "person.badge.plus") }
                        .disabled(event.participants.count >= TestEvent.maxParticipants)
                        .accessibilityIdentifier("event.add")
                }
                Section("Notes for the organizer") {
                    ForEach(EventCosts.batchNotes(event, county: county), id: \.self) { Text($0).font(DS.Typography.footnote) }
                    if let county { VerifiedLabel(county: county) }
                }
                Section {
                    Button { pdfURL = EventSheets.makePDF(event: event, county: county) } label: {
                        Label("Make printable sign-up sheet and intake list", systemImage: "printer")
                    }
                    .accessibilityIdentifier("event.pdf")
                    if let pdfURL {
                        ShareLink(item: pdfURL) { Label("Share or print PDF", systemImage: "square.and.arrow.up") }
                    }
                }
            }
            .navigationTitle(event.name)
            .sheet(isPresented: $adding) {
                NavigationStack {
                    ParticipantForm(sampleID: event.nextSampleID(), county: county) { p in update { $0.participants.append(p) } }
                }
            }
        } else {
            Text("This event was deleted.")
        }
    }

    private func update(_ change: (inout TestEvent) -> Void) {
        var list = events
        guard let i = list.firstIndex(where: { $0.id == eventID }) else { return }
        change(&list[i])
        settings.setScopedValue(list, TestEvent.storageKey)
    }
}

private struct ParticipantForm: View {
    @Environment(\.dismiss) private var dismiss
    let county: CountyTestingData.County?
    let onSave: (EventParticipant) -> Void
    @State private var p: EventParticipant

    init(sampleID: String, county: CountyTestingData.County?, onSave: @escaping (EventParticipant) -> Void) {
        self.county = county
        self.onSave = onSave
        _p = State(initialValue: EventParticipant(sampleID: sampleID, name: ""))
    }

    private var selfCollectable: [CountyTestingData.Fee] {
        (county?.fees ?? []).filter { ["bacteria", "nitrate", "single", "inorganic", "ironSediment"].contains($0.id) }
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Sample ID", value: p.sampleID)
                TextField("Name (first name and last initial is fine)", text: $p.name)
                TextField("Phone for results (optional)", text: $p.phone).keyboardType(.phonePad)
                TextField("ZIP", text: $p.zip).keyboardType(.numberPad)
                Toggle("Private well", isOn: $p.isWell)
            }
            Section("Tests") {
                ForEach(selfCollectable) { fee in
                    Toggle(isOn: Binding(get: { p.testIDs.contains(fee.id) }, set: { on in
                        if on { p.testIDs.append(fee.id) } else { p.testIDs.removeAll { $0 == fee.id } }
                    })) {
                        LabeledContent(fee.name, value: fee.price.formatted(.currency(code: "USD")))
                    }
                }
            }
            Section { TextField("Notes", text: $p.notes) }
        }
        .navigationTitle("Add a person")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") { onSave(p); dismiss() }.disabled(p.name.isEmpty || p.testIDs.isEmpty)
            }
        }
    }
}

/// Printable PDF: a blank sign-up sheet, then the intake list with the cost split. US Letter, 20 rows a page.
enum EventSheets {
    static let rowsPerPage = 20

    @MainActor
    static func makePDF(event: TestEvent, county: CountyTestingData.County?) -> URL? {
        let url = URL.temporaryDirectory.appending(path: "TestYourTap-\(event.id.uuidString.prefix(6)).pdf")
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdf = CGContext(url as CFURL, mediaBox: &box, nil) else { return nil }
        let split = EventCosts.split(event, county: county)
        let signUpPages = max(1, Int((Double(max(event.participants.count, rowsPerPage)) / Double(rowsPerPage)).rounded(.up)))
        var pages: [AnyView] = (0..<signUpPages).map { page in
            AnyView(SheetPage(title: String(localized: "Sign-up sheet"), event: event,
                              rows: (0..<rowsPerPage).map { i in
                                  let n = page * rowsPerPage + i + 1
                                  return [TestEvent.sampleID(n), "", "", "", ""]
                              },
                              headers: [String(localized: "Sample ID"), String(localized: "Name"), String(localized: "Phone"),
                                        String(localized: "ZIP"), String(localized: "Tests")]))
        }
        let intake = event.participants.map { p -> [String] in
            let line = split.lines.first { $0.participantID == p.id }
            return [p.sampleID, p.name, p.testIDs.compactMap { county?.fee($0)?.name }.joined(separator: ", "),
                    (line?.total ?? 0).formatted(.currency(code: "USD")), p.paid ? "✓" : ""]
        }
        for start in stride(from: 0, to: max(intake.count, 1), by: rowsPerPage) {
            let chunk = Array(intake[min(start, intake.count)..<min(start + rowsPerPage, intake.count)])
            let isLast = start + rowsPerPage >= intake.count
            pages.append(AnyView(SheetPage(
                title: String(localized: "Intake list"), event: event, rows: chunk,
                headers: [String(localized: "Sample ID"), String(localized: "Name"), String(localized: "Tests"),
                          String(localized: "Owes"), String(localized: "Paid")],
                footer: isLast ? String(localized: "Tests \(split.testsTotal.formatted(.currency(code: "USD"))) + trip fee \(split.tripFee.formatted(.currency(code: "USD"))) = \(split.grandTotal.formatted(.currency(code: "USD")))") : nil)))
        }
        for page in pages {
            let renderer = ImageRenderer(content: page.frame(width: 612, height: 792))
            renderer.render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        return url
    }
}

private struct SheetPage: View {
    let title: String
    let event: TestEvent
    let rows: [[String]]
    let headers: [String]
    var footer: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(event.name) — \(title)").font(.system(size: 18, weight: .bold))
            Text("\(event.venue) · \(event.date.formatted(date: .long, time: .omitted))").font(.system(size: 11))
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 0) {
                GridRow { ForEach(headers, id: \.self) { Text($0).font(.system(size: 10, weight: .bold)) } }
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(cell).font(.system(size: 10)).frame(minWidth: 60, minHeight: 26, alignment: .leading)
                        }
                    }
                    Divider()
                }
            }
            if let footer { Text(footer).font(.system(size: 11, weight: .semibold)) }
            Spacer()
            Text("Bacteria samples must reach the lab the same day. Ask the lab to send each household its own results.")
                .font(.system(size: 9))
        }
        .padding(36)
        .foregroundStyle(.black)
        .background(.white)
    }
}
