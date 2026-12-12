import Contacts
import Foundation

/// Plain-value copy of an Apple contact, safe to pass between threads.
struct AppleContactSnapshot: Sendable {
    var identifier: String
    var firstName: String
    var lastName: String
    var company: String
    var phones: [String]
    var emails: [String]
    var street: String
    var city: String
    var postcode: String
    var country: String

    init(_ c: CNContact) {
        identifier = c.identifier
        firstName = c.givenName
        lastName = c.familyName
        company = c.organizationName
        phones = c.phoneNumbers.map { $0.value.stringValue }
        emails = c.emailAddresses.map { $0.value as String }
        let address = c.postalAddresses.first?.value
        street = address?.street ?? ""
        city = address?.city ?? ""
        postcode = address?.postalCode ?? ""
        country = address?.country ?? ""
    }

    var hasAnything: Bool {
        !(firstName + lastName + company).trimmed.isEmpty || !phones.isEmpty || !emails.isEmpty
    }
}

/// What we send to Apple Contacts for one person.
struct ContactPayload: Sendable {
    var appleID: String?
    var firstName: String
    var lastName: String
    var company: String
    var phone: String
    var email: String
    var street: String
    var city: String
    var postcode: String
    var country: String
    var previousPhone: String?
    var previousEmail: String?
    var previousStreet: String?

    var hasAddress: Bool {
        !(street + city + postcode + country).trimmed.isEmpty
    }
}

enum AppleContactsError: LocalizedError {
    case accessDenied

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            return "People can't reach your iPhone Contacts. Turn on access in Settings › Apps › People › Contacts."
        }
    }
}

/// All direct work with Apple's Contacts database. These calls block, so
/// run them off the main thread (see `ContactSync`).
///
/// Notes are never read or written: Apple only allows that with a special
/// entitlement, so notes stay inside this app.
enum AppleContactsService {
    static var authorizationStatus: CNAuthorizationStatus {
        CNContactStore.authorizationStatus(for: .contacts)
    }

    static var hasAccess: Bool {
        let status = authorizationStatus
        if status == .authorized { return true }
        if #available(iOS 18.0, *) { return status == .limited }
        return false
    }

    static func requestAccess() async throws -> Bool {
        try await CNContactStore().requestAccess(for: .contacts)
    }

    private static var keys: [CNKeyDescriptor] {
        [CNContactIdentifierKey, CNContactGivenNameKey, CNContactFamilyNameKey,
         CNContactOrganizationNameKey, CNContactPhoneNumbersKey,
         CNContactEmailAddressesKey, CNContactPostalAddressesKey] as [CNKeyDescriptor]
    }

    // MARK: Read

    static func fetchAll() throws -> [AppleContactSnapshot] {
        let store = CNContactStore()
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .givenName
        var result: [AppleContactSnapshot] = []
        try store.enumerateContacts(with: request) { contact, _ in
            result.append(AppleContactSnapshot(contact))
        }
        return result
    }

    // MARK: Write

    /// Makes sure this person exists in Apple Contacts and returns its identifier.
    ///
    /// 1. Already linked and still there: update it (this app's values win).
    /// 2. Not linked, but a match exists by phone, email or exact name:
    ///    link to it and only fill in what Apple is missing.
    /// 3. Otherwise: create a new Apple contact.
    static func upsert(_ p: ContactPayload) throws -> String {
        let store = CNContactStore()

        if let id = p.appleID,
           let existing = try? store.unifiedContact(withIdentifier: id, keysToFetch: keys) {
            try update(existing, with: p, overwrite: true, store: store)
            return existing.identifier
        }

        if let match = try findMatch(for: p, in: store) {
            try update(match, with: p, overwrite: false, store: store)
            return match.identifier
        }

        let new = CNMutableContact()
        apply(p, to: new, overwrite: true)
        let request = CNSaveRequest()
        request.add(new, toContainerWithIdentifier: nil)
        try store.execute(request)
        return new.identifier
    }

    static func delete(identifier: String) throws {
        let store = CNContactStore()
        let contact: CNContact
        do {
            contact = try store.unifiedContact(
                withIdentifier: identifier,
                keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])
        } catch {
            return // already gone from Apple Contacts
        }
        guard let mutable = contact.mutableCopy() as? CNMutableContact else { return }
        let request = CNSaveRequest()
        request.delete(mutable)
        try store.execute(request)
    }

    // MARK: Matching

    private static func findMatch(for p: ContactPayload, in store: CNContactStore) throws -> CNContact? {
        let phone = p.phone.trimmed
        if !phone.isEmpty {
            let predicate = CNContact.predicateForContacts(matching: CNPhoneNumber(stringValue: phone))
            if let found = try store.unifiedContacts(matching: predicate, keysToFetch: keys).first {
                return found
            }
        }

        let email = p.email.trimmed
        if !email.isEmpty {
            let predicate = CNContact.predicateForContacts(matchingEmailAddress: email)
            if let found = try store.unifiedContacts(matching: predicate, keysToFetch: keys).first {
                return found
            }
        }

        let first = p.firstName.trimmed, last = p.lastName.trimmed
        let name = "\(first) \(last)".trimmed
        guard !name.isEmpty else { return nil }
        let candidates = try store.unifiedContacts(
            matching: CNContact.predicateForContacts(matchingName: name), keysToFetch: keys)
        return candidates.first { c in
            let sameName = c.givenName.trimmed.caseInsensitiveCompare(first) == .orderedSame
                && c.familyName.trimmed.caseInsensitiveCompare(last) == .orderedSame
            // Two different "John Smith"s: if both have phone numbers and none
            // matched above, treat them as different people.
            let noPhoneConflict = phone.isEmpty || c.phoneNumbers.isEmpty
            return sameName && noPhoneConflict
        }
    }

    // MARK: Merging

    private static func update(_ contact: CNContact, with p: ContactPayload,
                               overwrite: Bool, store: CNContactStore) throws {
        guard let mutable = contact.mutableCopy() as? CNMutableContact else { return }
        apply(p, to: mutable, overwrite: overwrite)
        let request = CNSaveRequest()
        request.update(mutable)
        try store.execute(request)
    }

    /// Never removes anything from Apple Contacts. Extra phone numbers,
    /// emails, photos, birthdays and so on stay as they are.
    private static func apply(_ p: ContactPayload, to m: CNMutableContact, overwrite: Bool) {
        func merged(_ current: String, _ new: String) -> String {
            let value = new.trimmed
            if value.isEmpty { return current }
            return (overwrite || current.trimmed.isEmpty) ? value : current
        }
        m.givenName = merged(m.givenName, p.firstName)
        m.familyName = merged(m.familyName, p.lastName)
        m.organizationName = merged(m.organizationName, p.company)

        let phone = p.phone.trimmed
        if !phone.isEmpty {
            var phones = m.phoneNumbers
            if !phones.contains(where: { PhoneMatcher.same($0.value.stringValue, phone) }) {
                let newValue = CNPhoneNumber(stringValue: phone)
                if let previous = p.previousPhone?.trimmed, !previous.isEmpty,
                   let i = phones.firstIndex(where: { PhoneMatcher.same($0.value.stringValue, previous) }) {
                    phones[i] = phones[i].settingValue(newValue)
                } else {
                    phones.append(CNLabeledValue(label: CNLabelPhoneNumberMobile, value: newValue))
                }
                m.phoneNumbers = phones
            }
        }

        let email = p.email.trimmed
        if !email.isEmpty {
            var emails = m.emailAddresses
            let same: (CNLabeledValue<NSString>, String) -> Bool = {
                ($0.value as String).caseInsensitiveCompare($1) == .orderedSame
            }
            if !emails.contains(where: { same($0, email) }) {
                if let previous = p.previousEmail?.trimmed, !previous.isEmpty,
                   let i = emails.firstIndex(where: { same($0, previous) }) {
                    emails[i] = emails[i].settingValue(email as NSString)
                } else {
                    emails.append(CNLabeledValue(label: CNLabelHome, value: email as NSString))
                }
                m.emailAddresses = emails
            }
        }

        if p.hasAddress {
            let address = CNMutablePostalAddress()
            address.street = p.street.trimmed
            address.city = p.city.trimmed
            address.postalCode = p.postcode.trimmed
            address.country = p.country.trimmed

            var addresses = m.postalAddresses
            let sameStreet: (CNLabeledValue<CNPostalAddress>, String) -> Bool = {
                !$1.isEmpty && $0.value.street.trimmed.caseInsensitiveCompare($1) == .orderedSame
                    && !$0.value.street.trimmed.isEmpty
            }
            let alreadyThere = addresses.contains {
                sameStreet($0, address.street)
                    && $0.value.postalCode.trimmed.caseInsensitiveCompare(address.postalCode) == .orderedSame
            }
            if !alreadyThere {
                if let previous = p.previousStreet?.trimmed,
                   let i = addresses.firstIndex(where: { sameStreet($0, previous) }) {
                    addresses[i] = addresses[i].settingValue(address)
                } else {
                    addresses.append(CNLabeledValue<CNPostalAddress>(label: CNLabelHome, value: address))
                }
                m.postalAddresses = addresses
            }
        }
    }
}

enum PhoneMatcher {
    /// Compares the last 9 digits, so "+44 7700 900418" matches "07700 900418".
    static func same(_ a: String, _ b: String) -> Bool {
        let da = a.filter(\.isNumber), db = b.filter(\.isNumber)
        guard da.count >= 6, db.count >= 6 else { return !da.isEmpty && da == db }
        let n = min(9, da.count, db.count)
        return da.suffix(n) == db.suffix(n)
    }
}
