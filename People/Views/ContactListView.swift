import SwiftData
import SwiftUI

enum AppSheet: String, Identifiable {
    case add, importer, triage, groups, trash, settings
    var id: String { rawValue }
}

/// Home screen (proposal A1 with B2's bulk select).
struct ContactListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ToastCenter.self) private var toast

    @Query(filter: #Predicate<Contact> { $0.deletedAt == nil }) private var contacts: [Contact]
    @Query(sort: \ContextGroup.name) private var groups: [ContextGroup]

    @State private var search = ""
    @State private var groupFilter: ContextGroup?
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<PersistentIdentifier>()
    @State private var sheet: AppSheet?

    private var isSelecting: Bool { editMode.isEditing }

    private var filtered: [Contact] {
        contacts
            .filter { groupFilter == nil || $0.group == groupFilter }
            .filter { $0.matches(search) }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private struct LetterSection: Identifiable {
        let letter: String
        let contacts: [Contact]
        var id: String { letter }
    }

    private var sections: [LetterSection] {
        let grouped = Dictionary(grouping: filtered, by: \.sectionLetter)
        return grouped.keys
            .sorted { a, b in
                if a == "#" { return false }
                if b == "#" { return true }
                return a < b
            }
            .map { LetterSection(letter: $0, contacts: grouped[$0] ?? []) }
    }

    private var needsContextCount: Int {
        contacts.filter { !$0.hasContext }.count
    }

    var body: some View {
        List(selection: $selection) {
            if !isSelecting && needsContextCount > 0 && search.isEmpty {
                Section {
                    Button { sheet = .triage } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "tag")
                                .foregroundStyle(Palette.danger)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(needsContextCount) need a context")
                                    .font(.subheadline.weight(.semibold))
                                Text("Sort them one by one")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
            }

            if !groups.isEmpty && !contacts.isEmpty {
                Section {
                    filterChips
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                }
            }

            ForEach(sections) { section in
                Section(section.letter) {
                    ForEach(section.contacts) { contact in
                        NavigationLink(value: contact) {
                            ContactRow(contact: contact)
                        }
                        .tag(contact.persistentModelID)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                ContactActions.trash([contact], in: modelContext, toast: toast)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .overlay {
            if contacts.isEmpty {
                EmptyListView(onImport: { sheet = .importer }, onAdd: { sheet = .add })
            } else if filtered.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .navigationTitle(isSelecting ? "\(selection.count) selected" : "People")
        .navigationBarTitleDisplayMode(isSelecting ? .inline : .large)
        .searchable(text: $search, prompt: "Name, context, company, notes")
        .environment(\.editMode, $editMode)
        .navigationDestination(for: Contact.self) { ContactDetailView(contact: $0) }
        .toolbar { toolbar }
        .sheet(item: $sheet) { which in
            sheetContent(which)
                .environment(toast)
        }
        #if DEBUG
        .onAppear { if let demo = DemoMode.initialSheet { sheet = demo } }
        #endif
    }

    // MARK: Pieces

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { groupFilter = nil } label: {
                    ContextChip(title: "All \(contacts.count)", colorIndex: nil, selected: groupFilter == nil)
                }
                .buttonStyle(.plain)
                ForEach(groups) { group in
                    Button { groupFilter = (groupFilter == group) ? nil : group } label: {
                        ContextChip(title: group.name, colorIndex: group.colorIndex, selected: groupFilter == group)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                Button(selection.count == filtered.count ? "Select none" : "Select all") {
                    if selection.count == filtered.count {
                        selection.removeAll()
                    } else {
                        selection = Set(filtered.map(\.persistentModelID))
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { endSelecting() }.bold()
            }
            ToolbarItem(placement: .bottomBar) {
                Button(role: .destructive) {
                    let chosen = contacts.filter { selection.contains($0.persistentModelID) }
                    ContactActions.trash(chosen, in: modelContext, toast: toast)
                    endSelecting()
                } label: {
                    Label(selection.isEmpty ? "Delete" : "Delete \(selection.count)", systemImage: "trash")
                        .labelStyle(.titleAndIcon)
                }
                .tint(Palette.danger)
                .disabled(selection.isEmpty)
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Button { sheet = .importer } label: {
                        Label("Import from iPhone", systemImage: "square.and.arrow.down.on.square")
                    }
                    Button { sheet = .triage } label: {
                        Label("Needs context (\(needsContextCount))", systemImage: "tag")
                    }
                    .disabled(needsContextCount == 0)
                    Divider()
                    Button { withAnimation { editMode = .active } } label: {
                        Label("Select & delete", systemImage: "checkmark.circle")
                    }
                    Button { sheet = .groups } label: {
                        Label("Manage contexts", systemImage: "list.bullet")
                    }
                    Button { sheet = .trash } label: {
                        Label("Recently deleted", systemImage: "trash")
                    }
                    Divider()
                    Button { sheet = .settings } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel("Menu")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { sheet = .add } label: {
                    Image(systemName: "plus")
                        .accessibilityLabel("Add contact")
                }
            }
        }
    }

    @ViewBuilder
    private func sheetContent(_ which: AppSheet) -> some View {
        switch which {
        case .add:
            NavigationStack { ContactEditView(contact: nil) }
        case .importer:
            NavigationStack { ImportView(onStartTriage: { sheet = .triage }) }
        case .triage:
            NavigationStack { TriageView() }
        case .groups:
            NavigationStack { ContextGroupsView() }
        case .trash:
            NavigationStack { RecentlyDeletedView() }
        case .settings:
            NavigationStack { SettingsView() }
        }
    }

    private func endSelecting() {
        selection.removeAll()
        withAnimation { editMode = .inactive }
    }
}

struct ContactRow: View {
    let contact: Contact

    var body: some View {
        HStack(spacing: 12) {
            Avatar(contact: contact)
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.displayName)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                if contact.hasContext {
                    Text(contact.contextLabel)
                        .font(.subheadline)
                        .foregroundStyle(Palette.color(contact.colorIndex).foreground)
                        .lineLimit(1)
                } else {
                    Text("Needs context")
                        .font(.subheadline)
                        .foregroundStyle(Palette.danger)
                }
            }
            Spacer(minLength: 0)
            if contact.syncError != nil {
                Image(systemName: "exclamationmark.icloud")
                    .foregroundStyle(Palette.danger)
                    .accessibilityLabel("Not synced to iPhone Contacts")
            }
        }
        .padding(.vertical, 2)
    }
}

struct EmptyListView: View {
    var onImport: () -> Void
    var onAdd: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("No contacts yet", systemImage: "person.2")
        } description: {
            Text("Bring in your iPhone contacts and give each one a context, or add someone new.")
        } actions: {
            Button("Import from iPhone", action: onImport)
                .buttonStyle(.borderedProminent)
            Button("Add a contact", action: onAdd)
        }
    }
}
