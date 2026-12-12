import SwiftData
import SwiftUI

/// Proposal A2: everything about one person, delete one tap away.
struct ContactDetailView: View {
    let contact: Contact

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(ToastCenter.self) private var toast

    @State private var editing = false
    @State private var retrying = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header
                actions
                fields
                if !contact.notes.trimmed.isEmpty { notes }
                syncStatus
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { editing = true }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    ContactActions.trash([contact], in: modelContext, toast: toast)
                    dismiss()
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(Palette.danger)
                        .accessibilityLabel("Delete contact")
                }
            }
        }
        .sheet(isPresented: $editing) {
            NavigationStack { ContactEditView(contact: contact) }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            Avatar(contact: contact, size: 84)
            Text(contact.displayName)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            if contact.hasContext {
                Label(contact.contextLabel, systemImage: "tag")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.color(contact.colorIndex).foreground)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Palette.color(contact.colorIndex).background, in: Capsule())
            } else {
                Text("No context yet. Tap Edit to add one.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.danger)
            }
            if !contact.company.trimmed.isEmpty && !contact.fullName.isEmpty {
                Text(contact.company)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 8)
    }

    private var actions: some View {
        let digits = contact.phone.filter { $0.isNumber || $0 == "+" }
        return HStack(spacing: 10) {
            ActionButton(title: "Call", systemImage: "phone", enabled: !digits.isEmpty) {
                if let url = URL(string: "tel:\(digits)") { openURL(url) }
            }
            ActionButton(title: "Message", systemImage: "message", enabled: !digits.isEmpty) {
                if let url = URL(string: "sms:\(digits)") { openURL(url) }
            }
            ActionButton(title: "Email", systemImage: "envelope", enabled: !contact.email.trimmed.isEmpty) {
                if let url = URL(string: "mailto:\(contact.email.trimmed)") { openURL(url) }
            }
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !contact.phone.trimmed.isEmpty {
                FieldRow(label: "Mobile", value: contact.phone, tinted: true)
            }
            if !contact.email.trimmed.isEmpty {
                FieldRow(label: "Email", value: contact.email, tinted: true)
            }
            if contact.hasAddress {
                FieldRow(label: "Address", value: contact.addressLines.joined(separator: "\n"))
            }
            if !contact.company.trimmed.isEmpty {
                FieldRow(label: "Company", value: contact.company)
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NOTES")
                .font(.caption.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
            Text(contact.notes)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var syncStatus: some View {
        if let error = contact.syncError {
            VStack(spacing: 8) {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Palette.danger)
                    .multilineTextAlignment(.center)
                Button(retrying ? "Trying…" : "Try again") {
                    retrying = true
                    Task {
                        await ContactSync.push(contact)
                        retrying = false
                    }
                }
                .disabled(retrying)
            }
        } else if contact.appleContactID != nil {
            Label(contact.importedFromApple ? "Imported from iPhone Contacts" : "Saved to iPhone Contacts",
                  systemImage: "checkmark.icloud")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Text("Only in this app")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

private struct ActionButton: View {
    let title: String
    let systemImage: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: systemImage).font(.title3)
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        }
        .disabled(!enabled)
    }
}

private struct FieldRow: View {
    let label: String
    let value: String
    var tinted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
            Text(value)
                .foregroundStyle(tinted ? Color.accentColor : Color.primary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Divider().padding(.leading, 16)
        }
    }
}
