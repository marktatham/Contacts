import Foundation
import SwiftData

/// A broad way you know people: "Climbing gym", "Northwind (ex-work)".
@Model
final class ContextGroup {
    var name: String = ""
    var colorIndex: Int = 0
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \Contact.group)
    var contacts: [Contact] = []

    init(name: String, colorIndex: Int) {
        self.name = name
        self.colorIndex = colorIndex
    }

    var activeCount: Int {
        contacts.filter { $0.deletedAt == nil }.count
    }

    static let starterNames = ["Family", "Friends", "Work", "Neighbours", "Trades & services"]
}
