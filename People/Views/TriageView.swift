import SwiftData
import SwiftUI

/// Proposal C3: go through contacts without a context one at a time.
/// Keep (with a context) or Delete. Swipe the card, or use the buttons.
struct TriageView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(filter: #Predicate<Contact> { $0.deletedAt == nil }) private var active: [Contact]
    @Query(sort: \ContextGroup.name) private var groups: [ContextGroup]

    @State private var skipped = Set<PersistentIdentifier>()
    @State private var total = 0
    @State private var group: ContextGroup?
    @State private var detail = ""
    @State private var drag: CGSize = .zero
    @State private var showingNewGroup = false
    @State private var newGroupName = ""
    @FocusState private var detailFocused: Bool

    private var queue: [Contact] {
        active
            .filter { !$0.hasContext }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var current: Contact? {
        queue.first { !skipped.contains($0.persistentModelID) }
    }

    private var position: Int {
        min(total, total - queue.count + skipped.count + 1)
    }

    private var canKeep: Bool { group != nil || !detail.trimmed.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            if let contact = current {
                ProgressView(value: Double(max(position - 1, 0)), total: Double(max(total, 1)))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                card(for: contact)
                    .padding(16)
                    .offset(x: drag.width)
                    .rotationEffect(.degrees(Double(drag.width) / 25))
                    .gesture(swipe(for: contact))
                Spacer(minLength: 0)
                buttons(for: contact)
            } else {
                ContentUnavailableView {
                    Label("Everyone has a context", systemImage: "checkmark.circle")
                } description: {
                    Text(skipped.isEmpty
                         ? "Nobody is waiting to be sorted."
                         : "You skipped \(skipped.count). They're still in Needs context for later.")
                } actions: {
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(current == nil ? "" : "\(position) of \(total)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Finish later") { dismiss() }
            }
            if let contact = current {
                ToolbarItem(placement: .primaryAction) {
                    Button("Skip") { advance(skipping: contact) }
                }
            }
        }
        .overlay { ToastOverlay() }
        .onAppear {
            total = queue.count
            prepare(for: current)
        }
        .onChange(of: current?.persistentModelID) {
            prepare(for: current)
        }
        .alert("New context group", isPresented: $showingNewGroup) {
            TextField("e.g. Climbing gym", text: $newGroupName)
            Button("Add") { addGroup() }
            Button("Cancel", role: .cancel) { newGroupName = "" }
        }
    }

    // MARK: Card

    private func card(for c: Contact) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Avatar(contact: c, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.displayName).font(.title2.bold())
                    if !c.company.trimmed.isEmpty && !c.fullName.isEmpty {
                        Text(c.company).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                if !c.phone.trimmed.isEmpty { Label(c.phone, systemImage: "phone") }
                if !c.email.trimmed.isEmpty { Label(c.email, systemImage: "envelope") }
                if c.hasAddress { Label(c.addressLines.joined(separator: ", "), systemImage: "mappin") }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            Divider()

            Text("How do you know \(c.firstName.trimmed.isEmpty ? "them" : c.firstName)?")
                .font(.caption.weight(.bold))
                .textCase(.uppercase)
                .foregroundStyle(Color.accentColor)
            GroupPicker(groups: orderedGroups(for: c), selection: $group) { showingNewGroup = true }
            TextField("Detail, e.g. letting agent for old flat", text: $detail)
                .focused($detailFocused)
                .submitLabel(.done)
                .onSubmit { if canKeep { keep(c) } }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        }
        .padding(20)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 24))
        .overlay(alignment: .topTrailing) { swipeHint }
    }

    @ViewBuilder
    private var swipeHint: some View {
        if drag.width > 40 {
            hintBadge(canKeep ? "KEEP" : "ADD CONTEXT", color: .accentColor)
        } else if drag.width < -40 {
            hintBadge("DELETE", color: Palette.danger)
        }
    }

    private func hintBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.heavy))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .foregroundStyle(color)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(color, lineWidth: 2))
            .padding(16)
    }

    private func buttons(for c: Contact) -> some View {
        HStack(spacing: 12) {
            Button(role: .destructive) { delete(c) } label: {
                Label("Delete", systemImage: "trash")
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.bordered)
            .tint(Palette.danger)

            Button { keep(c) } label: {
                Label("Keep", systemImage: "checkmark")
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canKeep)
        }
        .font(.headline)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    // MARK: Actions

    private func swipe(for c: Contact) -> some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { drag = $0.translation }
            .onEnded { value in
                let dx = value.translation.width
                if dx < -120 {
                    delete(c)
                } else if dx > 120 {
                    if canKeep { keep(c) } else { detailFocused = true }
                }
                withAnimation(.snappy) { drag = .zero }
            }
    }

    private func keep(_ c: Contact) {
        c.group = group
        c.contextDetail = detail.trimmed
        c.updatedAt = Date()
        try? modelContext.save()
    }

    private func delete(_ c: Contact) {
        ContactActions.trash([c], in: modelContext, toast: toast)
    }

    private func advance(skipping c: Contact) {
        skipped.insert(c.persistentModelID)
    }

    private func prepare(for c: Contact?) {
        detail = ""
        group = c.flatMap(suggestedGroup(for:))
    }

    /// Someone else at the same company already has a group: suggest it.
    private func suggestedGroup(for c: Contact) -> ContextGroup? {
        let company = c.company.trimmed
        guard !company.isEmpty else { return nil }
        return active.first {
            $0 !== c && $0.group != nil
                && $0.company.trimmed.caseInsensitiveCompare(company) == .orderedSame
        }?.group
    }

    private func orderedGroups(for c: Contact) -> [ContextGroup] {
        guard let suggested = suggestedGroup(for: c) else { return groups }
        return [suggested] + groups.filter { $0 != suggested }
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
}
