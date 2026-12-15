#if DEBUG
import Foundation
import SwiftData

/// Screenshot mode for the README. Debug builds only.
///
///   -demo            use an in-memory store filled with sample people
///   -screen <name>   open a screen on launch: add, triage, trash, settings, groups
///
/// Nothing is read from or written to Apple Contacts in this mode, and the
/// real store on the device is left alone.
enum DemoMode {
    static var isOn: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo")
    }

    static var initialSheet: AppSheet? {
        guard isOn, let name = UserDefaults.standard.string(forKey: "screen") else { return nil }
        return AppSheet(rawValue: name)
    }

    static func makeContainer() -> ModelContainer {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: Contact.self, ContextGroup.self, configurations: config)
        fill(ModelContext(container))
        return container
    }

    private static func fill(_ context: ModelContext) {
        let groups = ["Family", "Friends", "Work", "Neighbours", "Trades & services", "Climbing gym"]
            .enumerated()
            .map { ContextGroup(name: $1, colorIndex: $0) }
        groups.forEach(context.insert)
        func g(_ name: String) -> ContextGroup? { groups.first { $0.name == name } }

        let people: [(String, String, String?, String, String, String)] = [
            // first, last, group, detail, phone, company
            ("Alice", "Brennan", "Work", "design lead, Northwind", "+44 7700 900123", "Northwind"),
            ("Ben", "Carter", "Climbing gym", "route setter", "+44 7700 900456", ""),
            ("Chloe", "Davies", "Family", "cousin in Leeds", "+44 7700 900789", ""),
            ("Dev", "Patel", "Trades & services", "plumber, fixed the boiler", "+44 7700 900321", "Patel Plumbing"),
            ("Emma", "Fisher", nil, "Emma's Year 4 teacher", "", "St Mary's Primary"),
            ("Grace", "Holloway", "Neighbours", "number 14, has a spare key", "+44 7700 900654", ""),
            ("Hiro", "Tanaka", "Friends", "met at Sam's wedding", "+44 7700 900987", ""),
            ("Isla", "Morgan", "Work", "recruiter", "+44 7700 900111", "Talent Co"),
            ("Jack", "Nolan", "Climbing gym", "Tuesday bouldering", "+44 7700 900222", ""),
            ("Maya", "Okafor", "Friends", "uni flatmate", "+44 7700 900333", ""),
            ("Noah", "Reid", "Family", "brother-in-law", "+44 7700 900444", ""),
            ("Priya", "Shah", "Work", "ex-manager at Northwind", "+44 7700 900555", "Northwind"),
            ("Tom", "Walsh", "Trades & services", "electrician", "+44 7700 900666", "Walsh Electrical"),
        ]
        for p in people {
            let c = Contact()
            c.firstName = p.0; c.lastName = p.1
            c.group = p.2.flatMap(g); c.contextDetail = p.3
            c.phone = p.4; c.company = p.5
            c.email = "\(p.0.lowercased())@example.com"
            context.insert(c)
        }

        // Imported from the phone, waiting in "Needs context"
        for (first, last, phone) in [("Olivia", "Grant", "+44 7700 900777"),
                                     ("Sam", "Kerr", "+44 7700 900888"),
                                     ("Unknown", "Caller", "+44 7700 900999")] {
            let c = Contact()
            c.firstName = first; c.lastName = last; c.phone = phone
            c.importedFromApple = true
            context.insert(c)
        }

        // Recently deleted
        for (first, last, group, detail, daysAgo) in [("Lucas", "Bell", "Work", "temp contractor", 2),
                                                      ("Ruby", "Price", "Friends", "old gym buddy", 9)] {
            let c = Contact()
            c.firstName = first; c.lastName = last
            c.group = g(group); c.contextDetail = detail
            c.deletedAt = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())
            context.insert(c)
        }

        try? context.save()
        UserDefaults.standard.set(true, forKey: "seededGroups")
    }
}
#endif
