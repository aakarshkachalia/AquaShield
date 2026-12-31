//
//  HealthHomeView.swift
//  AquaShield
//
//  Feature 4 entry: family profiles, the first-use disclaimer, the optional Face ID / passcode lock, water events,
//  and erase-all. Health data never leaves this phone.
//

import LocalAuthentication
import SwiftData
import SwiftUI

struct HealthHomeView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @State private var store = HealthStore()
    @State private var unlocked = false
    @State private var lockError: String?
    @State private var addingMember = false
    @State private var addingEvent = false
    @State private var confirmErase = false

    private var scopeKey: String { settings.scopedKey("health") }
    private var journal: HealthJournal { store.journal }

    var body: some View {
        Group {
            if journal.lockEnabled && !unlocked {
                lockedView
            } else if !journal.hasSeenDisclaimer {
                firstUse
            } else {
                content
            }
        }
        .background(DS.Colors.background)
        .navigationTitle("Family health")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.load(scope: scopeKey) }
        .onChange(of: scopeKey) { _, new in unlocked = false; store.load(scope: new) }
        .onChange(of: scenePhase) { _, phase in if phase != .active { unlocked = false } }
        .sheet(isPresented: $addingMember) {
            NavigationStack { MemberForm { p in store.update { $0.profiles.append(p) } } }
        }
        .sheet(isPresented: $addingEvent) {
            NavigationStack { WaterEventForm { e in store.update { $0.waterEvents.append(e) } } }
        }
    }

    // MARK: First use

    private var firstUse: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Space.l) {
                DS.IconBadge(systemImage: "stethoscope")
                Text("Before you start").font(DS.Typography.title).foregroundStyle(DS.Colors.textPrimary)
                HealthDisclaimer()
                VStack(alignment: .leading, spacing: DS.Space.s) {
                    Label("Everything you log stays on this phone. It isn't backed up, shared, or used for ads or analytics.",
                          systemImage: "lock.shield")
                    Label("Use a first name or nickname. Only a parent or guardian adds a child.", systemImage: "person.2")
                    Label("Signs that need care now are always shown first.", systemImage: "cross.case")
                }
                .font(DS.Typography.subheadline)
                .foregroundStyle(DS.Colors.textPrimary)
                Button("I understand") { store.update { $0.hasSeenDisclaimer = true } }
                    .buttonStyle(DS.PrimaryButtonStyle())
                    .accessibilityIdentifier("health.acceptDisclaimer")
            }
            .dsScreen()
            .frame(maxWidth: DS.Size.readableWidth)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Lock

    private var lockedView: some View {
        VStack(spacing: DS.Space.l) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(DS.Colors.accent).accessibilityHidden(true)
            Text("Family health is locked").font(DS.Typography.headline)
            Button("Unlock") { Task { await unlock() } }
                .buttonStyle(DS.PrimaryButtonStyle())
                .accessibilityIdentifier("health.unlock")
            if let lockError { Text(lockError).font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary) }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await unlock() }
    }

    private func unlock() async {
        if await HealthLock.authenticate(reason: String(localized: "Unlock your family's health notes")) {
            unlocked = true
            lockError = nil
        } else {
            lockError = String(localized: "Not unlocked. Try again.")
        }
    }

    // MARK: Content

    private var content: some View {
        List {
            Section { HealthDisclaimer() }
            if let problem = store.problem {
                Section { Text(problem).foregroundStyle(Color.statusDanger) }
            }
            Section("Family") {
                ForEach(journal.profiles) { p in
                    NavigationLink { MemberHealthView(store: store, memberID: p.id) } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(p.nickname).font(DS.Typography.headline)
                                Text("\(p.role.title) · \(p.ageBand.title)")
                                    .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                            }
                            Spacer()
                            let count = journal.symptoms.filter { $0.memberID == p.id }.count
                            if count > 0 {
                                Text("\(count) logged").font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("health.member.\(p.nickname)")
                }
                .onDelete { offsets in
                    let ids = Set(offsets.map { journal.profiles[$0].id })
                    store.update { j in
                        j.profiles.removeAll { ids.contains($0.id) }
                        j.symptoms.removeAll { ids.contains($0.memberID) }
                    }
                }
                Button { addingMember = true } label: { Label("Add a family member", systemImage: "person.badge.plus") }
                    .accessibilityIdentifier("health.addMember")
            }
            Section {
                ForEach(journal.waterEvents.sorted { $0.date > $1.date }) { e in
                    Label {
                        VStack(alignment: .leading) {
                            Text(e.kind.title)
                            Text(e.date.formatted(date: .abbreviated, time: .omitted) + (e.note.isEmpty ? "" : " · \(e.note)"))
                                .font(DS.Typography.footnote).foregroundStyle(DS.Colors.textSecondary)
                        }
                    } icon: { Image(systemName: e.kind.symbol) }
                }
                .onDelete { offsets in
                    let sorted = journal.waterEvents.sorted { $0.date > $1.date }
                    let ids = Set(offsets.map { sorted[$0].id })
                    store.update { $0.waterEvents.removeAll { ids.contains($0.id) } }
                }
                Button { addingEvent = true } label: { Label("Add a water event", systemImage: "plus") }
            } header: {
                Text("Water events")
            } footer: {
                Text("A new filter, a storm or a flood. They appear on each person's timeline beside symptoms. Lab results you add appear automatically.")
            }
            Section {
                Toggle("Lock with Face ID or passcode", isOn: Binding(get: { journal.lockEnabled }, set: { on in
                    Task {
                        // Turning the lock on or off needs the owner to authenticate.
                        if await HealthLock.authenticate(reason: String(localized: "Change the lock for family health")) {
                            store.update { $0.lockEnabled = on }
                            unlocked = true
                        }
                    }
                }))
                .disabled(!HealthLock.isAvailable)
                Button("Erase all health data", role: .destructive) { confirmErase = true }
                    .confirmationDialog("Erase every profile, symptom and water event on this phone?",
                                        isPresented: $confirmErase, titleVisibility: .visible) {
                        Button("Erase", role: .destructive) { store.eraseAll() }
                    }
            } header: {
                Text("Privacy")
            } footer: {
                Text("Stored only on this phone, encrypted while it's locked, and left out of iCloud and computer backups. Never sent anywhere, never used for analytics or ads.")
            }
        }
    }
}

enum HealthLock {
    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// Face ID, Touch ID, or the device passcode.
    static func authenticate(reason: String) async -> Bool {
        if UITestSupport.isUITesting { return true }
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

/// The permanent disclaimer: shown on first use and on every result screen.
struct HealthDisclaimer: View {
    var body: some View {
        Label(HealthJournal.localizedDisclaimer, systemImage: "info.circle.fill")
            .font(DS.Typography.subheadline.weight(.semibold))
            .foregroundStyle(DS.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("health.disclaimer")
    }
}

private struct MemberForm: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (FamilyProfile) -> Void
    @State private var profile = FamilyProfile(nickname: "", ageBand: .adult, role: .adult)

    var body: some View {
        Form {
            Section {
                TextField("First name or nickname", text: $profile.nickname)
                    .textContentType(.nickname)
                    .accessibilityIdentifier("health.nickname")
                Picker("Age", selection: $profile.ageBand) {
                    ForEach(AgeBand.allCases) { Text($0.title).tag($0) }
                }
                Picker("Who", selection: $profile.role) {
                    ForEach(FamilyRole.allCases) { Text($0.title).tag($0) }
                }
            } footer: {
                Text("No last names, birthdays or photos needed.")
            }
            if profile.role.needsGuardian || profile.ageBand == .infant || profile.ageBand == .child {
                Section {
                    Toggle("I'm this child's parent or guardian", isOn: $profile.guardianConfirmed)
                        .accessibilityIdentifier("health.guardian")
                } footer: {
                    Text("Only a parent or guardian can add a child's profile.")
                }
            }
        }
        .navigationTitle("Add a family member")
        .onChange(of: profile.ageBand) { _, band in
            if band == .infant { profile.role = .infant } else if band == .child, profile.role == .adult { profile.role = .child }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add") { onSave(profile); dismiss() }
                    .disabled(!Self.canSave(profile))
                    .accessibilityIdentifier("health.saveMember")
            }
        }
    }

    static func canSave(_ p: FamilyProfile) -> Bool {
        let isChild = p.role.needsGuardian || p.ageBand == .infant || p.ageBand == .child
        return !p.nickname.trimmingCharacters(in: .whitespaces).isEmpty && (!isChild || p.guardianConfirmed)
    }
}

private struct WaterEventForm: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (WaterEvent) -> Void
    @State private var event = WaterEvent(kind: .filterInstalled, date: .now)

    var body: some View {
        Form {
            Picker("What happened", selection: $event.kind) {
                ForEach(WaterEvent.Kind.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            DatePicker("Date", selection: $event.date, in: ...Date.now, displayedComponents: .date)
            TextField("Note (optional)", text: $event.note)
        }
        .navigationTitle("Water event")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(event); dismiss() } }
        }
    }
}
