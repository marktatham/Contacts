import Foundation
import SwiftData

/// A person in the address book. Every contact should carry a context
/// (a group, a free-text detail, or both) that says how you know them.
/// Contacts imported from the iPhone start without one and wait in
/// "Needs context" until they are sorted.
@Model
final class Contact {
    var firstName: String = ""
    var lastName: String = ""

    /// Free-text detail, e.g. "route setter" or "Emma's Year 4 teacher".
    var contextDetail: String = ""
    /// Optional broad group, e.g. "Climbing gym".
    var group: ContextGroup?

    var phone: String = ""
    var email: String = ""
    var street: String = ""
    var city: String = ""
    var postcode: String = ""
    var country: String = ""
    var company: String = ""
    var notes: String = ""

    // Apple Contacts link
    var appleContactID: String?
    var importedFromApple: Bool = false
    var lastSyncedAt: Date?
    var syncError: String?
    /// True when we removed the Apple copy because this contact was deleted here.
    var removedFromApple: Bool = false

    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// Set when moved to Recently Deleted.
    var deletedAt: Date?

    init() {}

    init(snapshot s: AppleContactSnapshot) {
        firstName = s.firstName
        lastName = s.lastName
        company = s.company
        phone = s.phones.first ?? ""
        email = s.emails.first ?? ""
        street = s.street
        city = s.city
        postcode = s.postcode
        country = s.country
        appleContactID = s.identifier
        importedFromApple = true
        lastSyncedAt = Date()
    }

    /// Fill only the fields that are empty here from a fresh Apple snapshot.
    func fillBlanks(from s: AppleContactSnapshot) {
        if firstName.trimmed.isEmpty { firstName = s.firstName }
        if lastName.trimmed.isEmpty { lastName = s.lastName }
        if company.trimmed.isEmpty { company = s.company }
        if phone.trimmed.isEmpty { phone = s.phones.first ?? "" }
        if email.trimmed.isEmpty { email = s.emails.first ?? "" }
        if street.trimmed.isEmpty && city.trimmed.isEmpty && postcode.trimmed.isEmpty {
            street = s.street; city = s.city; postcode = s.postcode; country = s.country
        }
    }
}

extension Contact {
    var hasContext: Bool {
        group != nil || !contextDetail.trimmed.isEmpty
    }

    var fullName: String {
        "\(firstName.trimmed) \(lastName.trimmed)".trimmed
    }

    var displayName: String {
        if !fullName.isEmpty { return fullName }
        if !company.trimmed.isEmpty { return company.trimmed }
        if !phone.trimmed.isEmpty { return phone.trimmed }
        if !email.trimmed.isEmpty { return email.trimmed }
        return "No name"
    }

    /// "Climbing gym · route setter"
    var contextLabel: String {
        [group?.name.trimmed ?? "", contextDetail.trimmed]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    var initials: String {
        let parts = [firstName.trimmed, lastName.trimmed].filter { !$0.isEmpty }
        let source = parts.isEmpty ? [displayName] : parts
        return source.compactMap { $0.first.map(String.init) }.prefix(2).joined().uppercased()
    }

    var sectionLetter: String {
        guard let first = displayName.first, first.isLetter else { return "#" }
        return String(first).uppercased()
    }

    var addressLines: [String] {
        let line2 = [city.trimmed, postcode.trimmed].filter { !$0.isEmpty }.joined(separator: " ")
        return [street.trimmed, line2, country.trimmed].filter { !$0.isEmpty }
    }

    var hasAddress: Bool { !addressLines.isEmpty }

    var colorIndex: Int? { group?.colorIndex }

    func matches(_ query: String) -> Bool {
        let q = query.trimmed
        if q.isEmpty { return true }
        let fields = [firstName, lastName, fullName, contextDetail, group?.name ?? "",
                      company, notes, email, phone, city]
        return fields.contains { $0.localizedCaseInsensitiveContains(q) }
    }

    func payload(previous: PreviousValues?) -> ContactPayload {
        ContactPayload(
            appleID: appleContactID,
            firstName: firstName, lastName: lastName, company: company,
            phone: phone, email: email,
            street: street, city: city, postcode: postcode, country: country,
            previousPhone: previous?.phone, previousEmail: previous?.email,
            previousStreet: previous?.street
        )
    }
}

extension ContactPayload {
    /// The fields that are written to Apple Contacts, for spotting edits
    /// that don't need a sync.
    var syncedFields: [String] {
        [firstName, lastName, company, phone, email, street, city, postcode, country]
    }
}

/// Values before an edit, so the matching entry in Apple Contacts is
/// replaced instead of a second number or email being added.
struct PreviousValues {
    var phone: String
    var email: String
    var street: String
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
