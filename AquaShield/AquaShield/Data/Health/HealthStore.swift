//
//  HealthStore.swift
//  AquaShield
//
//  Keeps the family health journal in one JSON file in Application Support:
//  - written with complete file protection (unreadable while the phone is locked),
//  - excluded from iCloud and computer backups,
//  - one file per scope, so Demo Mode never sees or changes the real family's data.
//  Nothing here talks to the network.
//

import Foundation
import Observation

@MainActor
@Observable
final class HealthStore {
    private(set) var journal = HealthJournal()
    private(set) var scope: String?
    /// Shown when the file couldn't be read or written.
    var problem: String?

    /// Loads the journal for a settings scope ("settings.real." or a demo persona). Cheap when unchanged.
    func load(scope: String) {
        guard scope != self.scope else { return }
        self.scope = scope
        problem = nil
        guard let url = try? Self.fileURL(scope: scope), FileManager.default.fileExists(atPath: url.path()) else {
            journal = HealthJournal()
            return
        }
        do {
            journal = try JSONDecoder().decode(HealthJournal.self, from: Data(contentsOf: url))
        } catch {
            journal = HealthJournal()
            problem = String(localized: "Your health journal couldn't be opened. Nothing was sent anywhere.")
        }
    }

    func update(_ change: (inout HealthJournal) -> Void) {
        change(&journal)
        save()
    }

    /// Removes every profile and symptom in this scope, and the file.
    func eraseAll() {
        journal = HealthJournal()
        if let scope, let url = try? Self.fileURL(scope: scope) { try? FileManager.default.removeItem(at: url) }
    }

    // MARK: Convenience

    func symptoms(for member: UUID) -> [SymptomEntry] {
        journal.symptoms.filter { $0.memberID == member }.sorted { $0.started > $1.started }
    }

    func profile(_ id: UUID) -> FamilyProfile? { journal.profiles.first { $0.id == id } }

    // MARK: File

    private func save() {
        guard let scope else { return }
        do {
            let url = try Self.fileURL(scope: scope)
            let data = try JSONEncoder().encode(journal)
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutable = url
            try mutable.setResourceValues(values)
            problem = nil
        } catch {
            problem = String(localized: "Your health journal couldn't be saved on this phone.")
        }
    }

    /// Application Support/Health/<scope>.json. The folder is excluded from backup too.
    nonisolated static func fileURL(scope: String) throws -> URL {
        var dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                              appropriateFor: nil, create: true)
            .appending(path: UITestSupport.isUITesting ? "HealthUITest" : "Health", directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: dir.path()) {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                    attributes: [.protectionKey: FileProtectionType.complete])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
        }
        let name = scope.replacingOccurrences(of: ".", with: "-").trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return dir.appending(path: "\(name).json")
    }
}
