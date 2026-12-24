import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension View {
    /// Shares “EleRun Backup yyyy-MM-dd.elerun”: the journal and every workout file. `onFinish`
    /// runs after the share sheet (or its error) has closed.
    func journalExport(isPresented: Binding<Bool>, onFinish: (() -> Void)? = nil) -> some View {
        modifier(JournalExportModifier(isPresented: isPresented, onFinish: onFinish))
    }

    /// Picks a backup file (.elerun, or a .json from EleRun 1.1), checks all of it, confirms,
    /// keeps a safety copy of the current data and then loads the backup. `onRestored` runs only
    /// after a successful restore.
    func journalRestore(isPresented: Binding<Bool>, confirmSuccess: Bool = true,
                        onRestored: (() -> Void)? = nil) -> some View {
        modifier(JournalRestoreModifier(isPresented: isPresented, confirmSuccess: confirmSuccess, onRestored: onRestored))
    }

    /// Asks first and offers a backup file, then erases everything EleRun saved on this phone.
    func eraseAllData(isPresented: Binding<Bool>) -> some View {
        modifier(EraseAllDataModifier(isPresented: isPresented))
    }
}

private struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}

private struct JournalExportModifier: ViewModifier {
    @Binding var isPresented: Bool
    let onFinish: (() -> Void)?
    @Environment(EleRunStore.self) private var store
    @State private var file: ExportFile?
    @State private var problem: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: isPresented) { _, presented in if presented { prepare() } }
            .sheet(item: $file, onDismiss: { onFinish?() }) { file in
                // The share sheet may close itself before it reports, so record the result here.
                ActivityShareSheet(url: file.url) { done in
                    if done { store.exportRecord.recordExport() }
                    JournalFile.removeTemporaryExports()
                    self.file = nil
                }.ignoresSafeArea().presentationDetents([.medium, .large])
            }
            .alert("Couldn’t export", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) { onFinish?() }
            } message: { Text(problem ?? "") }
    }

    private func prepare() {
        isPresented = false
        Task {
            do { file = ExportFile(url: try await store.exportBackup()) }
            catch BackupArchive.ExportProblem.unreadableJournal {
                problem = "The data saved on this phone couldn’t be opened, so it can’t be exported. The original file is preserved."
            } catch { problem = "EleRun couldn’t create the backup file. Please try again." }
        }
    }
}

/// The system share sheet, which reports whether the person actually saved or sent the file.
private struct ActivityShareSheet: UIViewControllerRepresentable {
    let url: URL
    let completion: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        controller.completionWithItemsHandler = { _, completed, _, _ in completion(completed) }
        return controller
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}

private struct PendingRestore: Identifiable {
    let id = UUID()
    let backup: RestorableBackup
}

private struct JournalRestoreModifier: ViewModifier {
    @Binding var isPresented: Bool
    let confirmSuccess: Bool
    let onRestored: (() -> Void)?
    @Environment(EleRunStore.self) private var store
    @State private var pending: PendingRestore?
    @State private var problem: String?
    @State private var restored = false

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.eleRunBackup, .json]) { result in
                switch result {
                case .success(let url):
                    Task {
                        do {
                            let backup = try await Task.detached { try JournalFile.readBackup(contentsOf: url) }.value
                            pending = PendingRestore(backup: backup)
                        } catch { problem = error.localizedDescription }
                    }
                case .failure:
                    problem = JournalFile.ReadError.inaccessible.localizedDescription
                }
            }
            .alert("Replace the data on this phone with this backup?",
                   isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                   presenting: pending) { backup in
                Button("Replace", role: .destructive) { restore(backup.backup) }
                Button("Cancel", role: .cancel) { }
            } message: { backup in Text(summary(backup.backup.state)) }
            .alert("Couldn’t restore", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) { }
            } message: { Text(problem ?? "") }
            .alert("Backup restored", isPresented: $restored) {
                Button("OK", role: .cancel) { }
            } message: { Text("This phone now has the data from your backup file.") }
    }

    private func summary(_ backup: SavedState) -> String {
        let count = backup.workouts.count
        let workouts = count == 1 ? "1 workout" : "\(count) workouts"
        return "This backup has \(workouts). EleRun keeps a safety copy of this phone’s current data first."
    }

    private func restore(_ backup: RestorableBackup) {
        pending = nil
        Task {
            if await store.restoreBackup(backup) {
                if confirmSuccess { restored = true }
                onRestored?()
            } else {
                // Show the reason here rather than in the app-wide saved-data alert.
                problem = store.errorMessage ?? "Your backup couldn’t be restored. Nothing on this phone was changed."
                store.errorMessage = nil
            }
        }
    }
}

private struct EraseAllDataModifier: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(EleRunStore.self) private var store
    @State private var exporting = false
    @State private var problem: String?

    func body(content: Content) -> some View {
        content
            // Export first, then return to the question.
            .journalExport(isPresented: $exporting) { isPresented = true }
            .alert("Erase everything EleRun saved on this phone?", isPresented: $isPresented) {
                Button("Export backup file") { exporting = true }
                Button("Erase", role: .destructive, action: erase)
                Button("Cancel", role: .cancel) { }
            } message: { Text("Apple Health data isn't affected.") }
            .alert("Couldn’t erase", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK", role: .cancel) { }
            } message: { Text(problem ?? "") }
    }

    private func erase() {
        Task {
            guard !(await store.eraseAllData()) else { return }
            problem = store.errorMessage ?? "EleRun couldn’t erase its data. Please try again."
            store.errorMessage = nil
        }
    }
}

/// Today: shown at most once a month after a completed workout or fitness test, when the
/// data hasn't been exported for over 30 days.
struct ExportReminderRow: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var exporting = false

    var body: some View {
        if store.exportRecord.reminderDue && !store.state.isDemo {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: Space.x16))
            layout {
                Button { exporting = true } label: {
                    Label("Save a backup", systemImage: "square.and.arrow.up").stackedTapTarget(typeSize.isAccessibilitySize)
                }.foregroundStyle(RunStyle.accentText)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                Button { store.exportRecord.dismissReminder() } label: { Text("Not now").stackedTapTarget(typeSize.isAccessibilitySize) }
                    .foregroundStyle(RunStyle.secondaryText)
            }.font(RunType.subheadline).buttonStyle(.plain)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .journalExport(isPresented: $exporting)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("today.exportReminder")
        }
    }
}
