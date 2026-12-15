import SwiftUI

/// "Deleted Tom Price · Undo" banner shown for a few seconds.
@MainActor
@Observable
final class ToastCenter {
    struct Toast: Identifiable {
        let id = UUID()
        let message: String
        let undo: (() -> Void)?
    }

    private(set) var current: Toast?
    private var dismissTask: Task<Void, Never>?

    func show(_ message: String, undo: (() -> Void)? = nil) {
        let toast = Toast(message: message, undo: undo)
        withAnimation(.snappy) { current = toast }
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: ContactActions.undoWindow)
            guard !Task.isCancelled else { return }
            self?.dismiss(toast.id)
        }
    }

    func performUndo() {
        guard let toast = current else { return }
        toast.undo?()
        dismiss(toast.id)
    }

    func dismiss(_ id: UUID) {
        guard current?.id == id else { return }
        withAnimation(.snappy) { current = nil }
    }
}

struct ToastOverlay: View {
    @Environment(ToastCenter.self) private var toast

    var body: some View {
        VStack {
            Spacer()
            if let current = toast.current {
                HStack {
                    Text(current.message)
                        .font(.subheadline)
                        .lineLimit(1)
                    Spacer()
                    if current.undo != nil {
                        Button("Undo") { toast.performUndo() }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(light: 0x7FD8CF, dark: 0x0F5C57))
                            .frame(minHeight: 44)
                    }
                }
                .padding(.leading, 16)
                .padding(.trailing, 12)
                .frame(minHeight: 52)
                .foregroundStyle(Color(light: 0xFFFFFF, dark: 0x15171C))
                .background(Color(light: 0x15171C, dark: 0xF2F3F5), in: RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .allowsHitTesting(toast.current != nil)
    }
}
