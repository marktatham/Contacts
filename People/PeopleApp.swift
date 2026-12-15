import SwiftData
import SwiftUI

@main
struct PeopleApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [Contact.self, ContextGroup.self])
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var toast = ToastCenter()

    var body: some View {
        NavigationStack {
            ContactListView()
        }
        .overlay { ToastOverlay() }
        .environment(toast)
        .task {
            ContactActions.seedGroupsIfNeeded(in: modelContext)
            ContactActions.purgeExpired(in: modelContext)
        }
    }
}
