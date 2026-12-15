import SwiftData
import SwiftUI
import UIKit

/// "Import from iPhone" menu item.
struct ImportView: View {
    var onStartTriage: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private enum Phase {
        case ready, working, done(ImportResult), denied, failed(String)
    }

    @State private var phase: Phase = .ready

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            switch phase {
            case .ready:
                intro
            case .working:
                ProgressView("Reading your iPhone contacts…")
            case .done(let result):
                summary(result)
            case .denied:
                denied
            case .failed(let message):
                ContentUnavailableView("Import didn't finish", systemImage: "exclamationmark.triangle",
                                       description: Text(message))
                Button("Try again") { run() }
            }
            Spacer()
        }
        .padding(24)
        .navigationTitle("Import from iPhone")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Close") { dismiss() }
            }
        }
    }

    private var intro: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
            Text("Copy your iPhone contacts into People")
                .font(.title3.bold())
                .multilineTextAlignment(.center)
            Text("Nothing on your iPhone changes. People you already have here are skipped. Everyone new arrives without a context, and you can sort them one by one afterwards.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button { run() } label: {
                Text("Import contacts").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func summary(_ r: ImportResult) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(Color.accentColor)
            Text(r.added == 0 ? "You're up to date" : "Imported \(r.added) \(r.added == 1 ? "person" : "people")")
                .font(.title3.bold())
            VStack(alignment: .leading, spacing: 6) {
                if r.alreadyHere > 0 { Text("\(r.alreadyHere) were already here") }
                if r.skipped > 0 { Text("\(r.skipped) skipped (empty, or deleted here before)") }
                Text("\(r.needingContext) need a context")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if r.needingContext > 0 {
                Button { onStartTriage() } label: {
                    Text("Start sorting").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                Button("Later") { dismiss() }
            } else {
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
            }
        }
    }

    private var denied: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("People needs access to Contacts")
                .font(.title3.bold())
            Text("Open Settings, find People, and allow full access to Contacts. Then come back and import again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func run() {
        phase = .working
        Task {
            do {
                let result = try await ImportService.run(in: modelContext)
                phase = .done(result)
            } catch AppleContactsError.accessDenied {
                phase = .denied
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}
