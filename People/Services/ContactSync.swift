import Foundation
import SwiftData

enum Preferences {
    static let syncToAppleKey = "syncToApple"
    static let deleteFromAppleKey = "deleteFromApple"
    private static let ignoredKey = "ignoredAppleIDs"

    /// Push new and edited contacts to Apple Contacts (caller ID etc.).
    static var syncToApple: Bool {
        UserDefaults.standard.object(forKey: syncToAppleKey) as? Bool ?? true
    }

    /// Deleting here also removes the person from Apple Contacts.
    static var deleteFromApple: Bool {
        UserDefaults.standard.object(forKey: deleteFromAppleKey) as? Bool ?? true
    }

    /// Apple contacts you deleted here but kept on the iPhone. Import skips them.
    static var ignoredAppleIDs: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: ignoredKey) ?? [])
    }

    static func ignore(_ id: String) {
        var ids = ignoredAppleIDs
        ids.insert(id)
        UserDefaults.standard.set(Array(ids), forKey: ignoredKey)
    }
}

/// Moves data between this app and Apple Contacts. Blocking Contacts calls
/// run on a background thread; results are applied on the main actor.
@MainActor
enum ContactSync {
    static func ensureAccess() async -> Bool {
        if AppleContactsService.hasAccess { return true }
        if AppleContactsService.authorizationStatus == .notDetermined {
            _ = try? await AppleContactsService.requestAccess()
        }
        return AppleContactsService.hasAccess
    }

    /// Add this contact to Apple Contacts if it isn't there, or update it.
    static func push(_ contact: Contact, previous: PreviousValues? = nil) async {
        guard await ensureAccess() else {
            contact.syncError = AppleContactsError.accessDenied.errorDescription
            return
        }
        let payload = contact.payload(previous: previous)
        do {
            let id = try await Task.detached(priority: .userInitiated) {
                try AppleContactsService.upsert(payload)
            }.value
            contact.appleContactID = id
            contact.lastSyncedAt = Date()
            contact.syncError = nil
            contact.removedFromApple = false
        } catch {
            contact.syncError = "Couldn't save to iPhone Contacts: \(error.localizedDescription)"
        }
        try? contact.modelContext?.save()
    }

    static func removeFromApple(_ contact: Contact) async {
        guard let id = contact.appleContactID else { return }
        guard AppleContactsService.hasAccess else {
            contact.syncError = AppleContactsError.accessDenied.errorDescription
            return
        }
        do {
            try await Task.detached(priority: .userInitiated) {
                try AppleContactsService.delete(identifier: id)
            }.value
            contact.appleContactID = nil
            contact.removedFromApple = true
            contact.syncError = nil
        } catch {
            contact.syncError = "Couldn't delete from iPhone Contacts: \(error.localizedDescription)"
        }
        try? contact.modelContext?.save()
    }
}

/// Delete, undo, restore and purge.
@MainActor
enum ContactActions {
    /// How long Undo is offered before the Apple copy is removed.
    static let undoWindow: Duration = .seconds(5)
    static let keepDeletedDays = 30

    static func trash(_ contacts: [Contact], in context: ModelContext, toast: ToastCenter) {
        guard !contacts.isEmpty else { return }
        let now = Date()
        for c in contacts { c.deletedAt = now }
        try? context.save()

        let message = contacts.count == 1
            ? "Deleted \(contacts[0].displayName)"
            : "Deleted \(contacts.count) contacts"
        toast.show(message) {
            for c in contacts { c.deletedAt = nil }
            try? context.save()
        }

        // Wait out the Undo window before touching Apple Contacts, so an
        // undo never has to recreate the Apple card (which would lose
        // photos, birthdays and anything else only Apple stores).
        guard Preferences.deleteFromApple else { return }
        Task {
            try? await Task.sleep(for: undoWindow + .milliseconds(500))
            for c in contacts where c.deletedAt != nil {
                await ContactSync.removeFromApple(c)
            }
        }
    }

    static func restore(_ contacts: [Contact], in context: ModelContext) {
        for c in contacts {
            c.deletedAt = nil
            if c.removedFromApple && Preferences.syncToApple {
                Task { await ContactSync.push(c) }
            }
        }
        try? context.save()
    }

    static func deletePermanently(_ contacts: [Contact], in context: ModelContext) {
        for c in contacts {
            // Still on the iPhone (deleting from Apple is off, or it failed):
            // remember it so the next import doesn't bring it back.
            if let id = c.appleContactID { Preferences.ignore(id) }
            context.delete(c)
        }
        try? context.save()
    }

    static func purgeExpired(in context: ModelContext) {
        let descriptor = FetchDescriptor<Contact>(predicate: #Predicate<Contact> { $0.deletedAt != nil })
        guard let deleted = try? context.fetch(descriptor) else { return }
        let cutoff = Calendar.current.date(byAdding: .day, value: -keepDeletedDays, to: Date()) ?? Date()
        let expired = deleted.filter { ($0.deletedAt ?? Date()) < cutoff }
        deletePermanently(expired, in: context)
    }

    static func seedGroupsIfNeeded(in context: ModelContext) {
        let key = "seededGroups"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        let existing = (try? context.fetchCount(FetchDescriptor<ContextGroup>())) ?? 0
        if existing == 0 {
            for (i, name) in ContextGroup.starterNames.enumerated() {
                context.insert(ContextGroup(name: name, colorIndex: i))
            }
            try? context.save()
        }
        UserDefaults.standard.set(true, forKey: key)
    }
}

struct ImportResult {
    var added = 0
    var alreadyHere = 0
    var skipped = 0
    var needingContext = 0
}

@MainActor
enum ImportService {
    /// Copies iPhone contacts into the app. Nothing is written back to
    /// Apple during import. New people arrive without a context and wait
    /// in "Needs context".
    static func run(in context: ModelContext) async throws -> ImportResult {
        guard await ContactSync.ensureAccess() else { throw AppleContactsError.accessDenied }

        let snapshots = try await Task.detached(priority: .userInitiated) {
            try AppleContactsService.fetchAll()
        }.value

        let existing = try context.fetch(FetchDescriptor<Contact>())
        var byAppleID: [String: Contact] = [:]
        for c in existing {
            if let id = c.appleContactID { byAppleID[id] = c }
        }
        let ignored = Preferences.ignoredAppleIDs

        var result = ImportResult()
        for s in snapshots {
            if ignored.contains(s.identifier) { result.skipped += 1; continue }
            if let c = byAppleID[s.identifier] {
                c.fillBlanks(from: s)
                result.alreadyHere += 1
                continue
            }
            guard s.hasAnything else { result.skipped += 1; continue }
            context.insert(Contact(snapshot: s))
            result.added += 1
        }
        try context.save()

        let active = try context.fetch(FetchDescriptor<Contact>(predicate: #Predicate<Contact> { $0.deletedAt == nil }))
        result.needingContext = active.filter { !$0.hasContext }.count
        return result
    }
}
