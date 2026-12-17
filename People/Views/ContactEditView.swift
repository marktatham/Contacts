import SwiftData
import SwiftUI

/// Proposal B3: new or edited contact. Context comes first and is required.
struct ContactEditView: View {
    /// nil = new contact.
    let contact: Contact?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ContextGroup.name) private var groups: [ContextGroup]

    @State private var group: ContextGroup?
    @State private var contextDetail = ""
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var company = ""
    @State private var phone = ""
    @State private var email = ""
    @State private var street = ""
    @State private var city = ""
    @State private var postcode = ""
    @State private var country = ""
    /// Notes live in a plain reference box, not @State, so typing in the
    /// notes box never re-renders this whole form. Read once, on Save.
    @State private var notes = NotesBuffer()

    @State private var showingNewGroup = false
    @State private var newGroupName = ""

    init(contact: Contact?) {
        self.contact = contact
        if let c = contact {
            _group = State(initialValue: c.group)
            _contextDetail = State(initialValue: c.contextDetail)
            _firstName = State(initialValue: c.firstName)
            _lastName = State(initialValue: c.lastName)
            _company = State(initialValue: c.company)
            _phone = State(initialValue: c.phone)
            _email = State(initialValue: c.email)
            _street = State(initialValue: c.street)
            _city = State(initialValue: c.city)
            _postcode = State(initialValue: c.postcode)
            _country = State(initialValue: c.country)
            _notes = State(initialValue: NotesBuffer(c.notes))
        }
    }

    private var hasContext: Bool { group != nil || !contextDetail.trimmed.isEmpty }
    private var hasIdentity: Bool { !(firstName + lastName + company).trimmed.isEmpty }
    private var canSave: Bool { hasContext && hasIdentity }

    var body: some View {
        Form {
            Section {
                GroupPicker(groups: groups, selection: $group) { showingNewGroup = true }
                TextField("Detail, e.g. route setter, Emma's teacher", text: $contextDetail)
            } header: {
                Text("How do you know them?")
            } footer: {
                Text(hasContext ? "Shown as: \(preview)" : "Required. Pick a group, type a detail, or both.")
            }

            Section("Name") {
                TextField("First name", text: $firstName)
                    .textContentType(.givenName)
                TextField("Last name", text: $lastName)
                    .textContentType(.familyName)
                TextField("Company", text: $company)
                    .textContentType(.organizationName)
            }

            Section("Contact") {
                TextField("Phone", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            Section("Address") {
                TextField("Street", text: $street)
                    .textContentType(.fullStreetAddress)
                TextField("Town or city", text: $city)
                    .textContentType(.addressCity)
                TextField("Postcode", text: $postcode)
                    .textContentType(.postalCode)
                    .textInputAutocapitalization(.characters)
                TextField("Country", text: $country)
                    .textContentType(.countryName)
            }

            Section {
                NotesEditor(buffer: notes)
            } header: {
                Text("Notes")
            } footer: {
                if Preferences.syncToApple {
                    Text("Saving also adds this person to your iPhone Contacts (or updates them if they're already there), so calls and messages show their name. Notes and context stay in this app.")
                }
            }
        }
        .navigationTitle(contact == nil ? "New contact" : "Edit contact")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .bold()
                    .disabled(!canSave)
            }
        }
        .alert("New context group", isPresented: $showingNewGroup) {
            TextField("e.g. Climbing gym", text: $newGroupName)
            Button("Add") { addGroup() }
            Button("Cancel", role: .cancel) { newGroupName = "" }
        }
    }

    private var preview: String {
        [group?.name ?? "", contextDetail.trimmed].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func addGroup() {
        let name = newGroupName.trimmed
        newGroupName = ""
        guard !name.isEmpty else { return }
        if let existing = groups.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            group = existing
            return
        }
        let new = ContextGroup(name: name, colorIndex: groups.count)
        modelContext.insert(new)
        group = new
    }

    private func save() {
        let target: Contact
        var previous: PreviousValues?
        let before = contact?.payload(previous: nil).syncedFields
        if let contact {
            previous = PreviousValues(phone: contact.phone, email: contact.email, street: contact.street)
            target = contact
        } else {
            target = Contact()
            modelContext.insert(target)
        }

        target.group = group
        target.contextDetail = contextDetail.trimmed
        target.firstName = firstName.trimmed
        target.lastName = lastName.trimmed
        target.company = company.trimmed
        target.phone = phone.trimmed
        target.email = email.trimmed
        target.street = street.trimmed
        target.city = city.trimmed
        target.postcode = postcode.trimmed
        target.country = country.trimmed
        target.notes = notes.text.trimmed
        target.updatedAt = Date()
        try? modelContext.save()

        // Notes and context never go to Apple Contacts, so an edit that only
        // touched those skips the Contacts write entirely.
        let appleFieldsChanged = contact == nil || before != target.payload(previous: nil).syncedFields
        if Preferences.syncToApple && (appleFieldsChanged || target.appleContactID == nil || target.syncError != nil) {
            Task { await ContactSync.push(target, previous: previous) }
        }
        dismiss()
    }
}

/// Holds the notes text while editing. A class, so writing to it doesn't
/// invalidate the form that owns it.
final class NotesBuffer {
    var text: String
    init(_ text: String = "") { self.text = text }
}

/// Multi-line notes box. Keeps its own @State so each keystroke only
/// redraws this view, and uses TextEditor (UITextView) which stays fast
/// with long text, unlike a vertically growing TextField inside a Form.
private struct NotesEditor: View {
    let buffer: NotesBuffer
    @State private var text: String
    @FocusState private var focused: Bool

    init(buffer: NotesBuffer) {
        self.buffer = buffer
        _text = State(initialValue: buffer.text)
    }

    var body: some View {
        TextEditor(text: $text)
            .focused($focused)
            .frame(minHeight: 88)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Anything worth remembering")
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: text) { _, new in buffer.text = new }
            .toolbar {
                if focused {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focused = false }
                    }
                }
            }
    }
}
