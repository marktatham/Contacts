import SwiftData
import SwiftUI
import UIKit

// MARK: Recently deleted

struct RecentlyDeletedView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Contact> { $0.deletedAt != nil },
           sort: [SortDescriptor(\Contact.deletedAt, order: .reverse)])
    private var deleted: [Contact]

    @State private var confirmingEmpty = false

    var body: some View {
        List {
            Section {
                ForEach(deleted) { c in
                    HStack(spacing: 12) {
                        Avatar(contact: c, size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.displayName).font(.body.weight(.semibold))
                            Text(daysLeft(c)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Restore") { ContactActions.restore([c], in: modelContext) }
                            .tint(.accentColor)
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Delete now", role: .destructive) {
                            ContactActions.deletePermanently([c], in: modelContext)
                        }
                    }
                }
            } footer: {
                if !deleted.isEmpty {
                    Text("Swipe right to restore. People here are removed for good after \(ContactActions.keepDeletedDays) days. Restoring someone you also deleted from iPhone Contacts adds them back there with the details stored in this app.")
                }
            }
        }
        .overlay {
            if deleted.isEmpty {
                ContentUnavailableView("Nothing deleted", systemImage: "trash")
            }
        }
        .navigationTitle("Recently deleted")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            ToolbarItem(placement: .primaryAction) {
                Button("Empty", role: .destructive) { confirmingEmpty = true }
                    .disabled(deleted.isEmpty)
            }
        }
        .confirmationDialog("Remove \(deleted.count) for good?", isPresented: $confirmingEmpty,
                            titleVisibility: .visible) {
            Button("Delete for good", role: .destructive) {
                ContactActions.deletePermanently(deleted, in: modelContext)
            }
        }
    }

    private func daysLeft(_ c: Contact) -> String {
        guard let d = c.deletedAt else { return "" }
        let used = Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0
        let left = max(ContactActions.keepDeletedDays - used, 0)
        return left == 1 ? "1 day left" : "\(left) days left"
    }
}

// MARK: Context groups

struct ContextGroupsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ContextGroup.name) private var groups: [ContextGroup]

    @State private var showingNew = false
    @State private var newName = ""

    var body: some View {
        List {
            Section {
                ForEach(groups) { GroupRow(group: $0) }
                    .onDelete { offsets in
                        for i in offsets { modelContext.delete(groups[i]) }
                        try? modelContext.save()
                    }
            } footer: {
                Text("Deleting a group keeps the people in it. Anyone left with no context goes back to Needs context.")
            }
        }
        .navigationTitle("Contexts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            ToolbarItem(placement: .primaryAction) {
                Button { showingNew = true } label: {
                    Image(systemName: "plus").accessibilityLabel("New group")
                }
            }
        }
        .alert("New context group", isPresented: $showingNew) {
            TextField("e.g. Climbing gym", text: $newName)
            Button("Add") {
                let name = newName.trimmed
                if !name.isEmpty {
                    modelContext.insert(ContextGroup(name: name, colorIndex: groups.count))
                }
                newName = ""
            }
            Button("Cancel", role: .cancel) { newName = "" }
        }
    }
}

private struct GroupRow: View {
    @Bindable var group: ContextGroup

    var body: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(Palette.all.indices, id: \.self) { i in
                    Button {
                        group.colorIndex = i
                    } label: {
                        Label(Palette.all[i].name,
                              systemImage: group.colorIndex == i ? "checkmark.circle.fill" : "circle")
                    }
                }
            } label: {
                Circle()
                    .fill(Palette.color(group.colorIndex).foreground)
                    .frame(width: 24, height: 24)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Colour")
            }
            TextField("Name", text: $group.name)
            Text("\(group.activeCount)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

// MARK: Settings

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage(Preferences.syncToAppleKey) private var syncToApple = true
    @AppStorage(Preferences.deleteFromAppleKey) private var deleteFromApple = true
    @State private var hasAccess = AppleContactsService.hasAccess

    var body: some View {
        Form {
            Section {
                Toggle("Save to iPhone Contacts", isOn: $syncToApple)
                Toggle("Deleting here also deletes from iPhone Contacts", isOn: $deleteFromApple)
            } header: {
                Text("iPhone Contacts")
            } footer: {
                Text("Saving adds new people to iPhone Contacts, or updates them if they're already there, so calls and messages show their name. It never removes phone numbers or emails from iPhone Contacts. Context and notes stay in this app.")
            }

            Section("Access") {
                HStack {
                    Text("Contacts access")
                    Spacer()
                    Text(hasAccess ? "Allowed" : "Not allowed")
                        .foregroundStyle(hasAccess ? Color.secondary : Palette.danger)
                }
                if !hasAccess {
                    Button("Allow access") {
                        Task {
                            hasAccess = await ContactSync.ensureAccess()
                            if !hasAccess, let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }
}
