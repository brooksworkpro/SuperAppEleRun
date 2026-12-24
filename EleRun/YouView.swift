import SwiftUI
import UIKit
import Darwin

private enum YouSheet: String, Identifiable {
    case profile, fresh, schedule
    var id: String { rawValue }
}
private enum YouPage { case fitness, science, faq, tips, voice, measurements, health, workout, privacy }

struct YouView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var sheet: YouSheet?
    @State private var page: YouPage?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var mailUnavailable = false
    @State private var feedbackMailUnavailable = false
    @State private var exporting = false
    @State private var restoring = false
    @State private var confirmErase = false
    @State private var exportingBeforeErase = false
    @State private var eraseProblem: String?
    private let shareText = "EleRun is a free walking and running app with workout plans, recorded coaching and workout history. Thought you might enjoy it!"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    profileCard
                    training
                    coaching
                    data
                    support
                    about
                    footer
                }.padding(20).padding(.bottom, 12)
                    .background(alignment: .top) { AmbientGlow() }
            }.emberScreen().toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { sheetContent($0) }
                .navigationPage(item: $page) { pageContent($0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
                .alert("Mail isn't available", isPresented: $mailUnavailable) { Button("OK", role: .cancel) { } }
                message: { Text("Use Share another way to send the invitation with an available app.") }
                .alert("Mail isn't available", isPresented: $feedbackMailUnavailable) {
                    Button("OK", role: .cancel) { }
                } message: { Text("Set up an email app, then try again.") }
                .journalExport(isPresented: $exporting) {
                    // Export first, then return to the erase question.
                    if exportingBeforeErase { exportingBeforeErase = false; confirmErase = true }
                }
                .journalRestore(isPresented: $restoring)
                .alert("Erase everything EleRun saved on this phone?", isPresented: $confirmErase) {
                    Button("Export backup file") { exportingBeforeErase = true; exporting = true }
                    Button("Erase", role: .destructive, action: erase)
                    Button("Cancel", role: .cancel) { }
                } message: { Text("Apple Health data isn't affected.") }
                .alert("Couldn’t erase", isPresented: Binding(get: { eraseProblem != nil }, set: { if !$0 { eraseProblem = nil } })) {
                    Button("OK", role: .cancel) { }
                } message: { Text(eraseProblem ?? "") }
        }
    }
    private var header: some View {
        HStack {
            Text("You").font(.largeTitle.bold())
            Spacer()
            if store.state.isDemo {
                Button { sheet = .fresh } label: { Text("Set up profile").minimumTapTarget() }
                    .font(RunType.footnote).foregroundStyle(RunStyle.accentText).frame(minHeight: 44)
            }
        }
    }
    private var profileCard: some View {
        Button { sheet = .profile } label: {
            HStack(spacing: 16) {
                avatar
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.displayName.isEmpty ? "My profile" : store.displayName).font(.title2.bold())
                    if !profileSummary.isEmpty {
                        Text(profileSummary).font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(RunStyle.tertiaryText)
            }.foregroundStyle(RunStyle.primaryText).emberCard(accentTop: true)
        }.buttonStyle(.plain)
    }
    private var avatar: some View {
        ZStack {
            Circle().fill(RunStyle.elevated)
            Circle().strokeBorder(AngularGradient(colors: [RunStyle.orange, RunStyle.goal, RunStyle.warmUp, RunStyle.orange], center: .center), lineWidth: 2)
            if let initial = store.displayName.first {
                Text(String(initial).uppercased()).font(.title.weight(.medium))
            } else {
                Image(systemName: "person.fill").font(.title2)
            }
        }.frame(width: 64, height: 64).accessibilityHidden(true)
    }
    private var profileSummary: String {
        var parts: [String] = []
        if store.profile.age > 0 { parts.append("\(store.profile.age) years") }
        if store.profile.weightKG.isFinite, store.profile.weightKG > 0 { parts.append(store.preferences.units.weight(store.profile.weightKG)) }
        if let days = store.profile.runDays, !days.isEmpty { parts.append("\(Set(days).count) days a week") }
        return parts.joined(separator: " · ")
    }
    private var training: some View {
        YouGroup(title: "Training", footer: "Pausing turns scheduled days into rest days.") {
            Button { sheet = .schedule } label: {
                YouRow(title: "Schedule", value: "\(store.runDays.count) days · \(store.sessionMinutes) min", icon: "calendar")
            }
            divider
            ReminderRows()
            divider
            Button { page = .fitness } label: {
                YouRow(title: "Fitness check", value: store.fitnessResults.last?.date.formatted(date: .abbreviated, time: .omitted) ?? "Not taken yet", icon: "gauge.with.dots.needle.67percent")
            }
            divider
            Button { requestCheckIn = true } label: {
                YouRow(title: "Weekly check-in", value: store.currentCheckIn == nil ? "How was your week?" : "Done", icon: "checklist")
            }
            divider
            Toggle(isOn: Binding(get: { store.preferences.planPaused }, set: { value in
                var preferences = store.preferences; preferences.planPaused = value; store.setPreferences(preferences)
            })) { YouRow(title: "Pause plan", icon: "pause.circle", chevron: false) }
        }.buttonStyle(.plain)
    }
    private var coaching: some View {
        YouGroup(title: "Coaching", footer: store.preferences.units.summary) {
            Button { page = .voice } label: { warmRow("Voice coach", value: store.workoutOptions.selectedCoach.name, icon: "waveform") }
            divider
            Button { page = .workout } label: { warmRow("Workout settings", value: "GPS, auto-pause", icon: "slider.horizontal.3") }
            divider
            Toggle(isOn: Binding(get: { store.preferences.hapticsEnabled ?? true }, set: { value in
                var preferences = store.preferences; preferences.hapticsEnabled = value; store.setPreferences(preferences)
            })) { warmRow("Haptics", icon: "waveform.path", chevron: false) }
                .accessibilityIdentifier("you.haptics")
            divider
            AdaptiveRow(spacing: 8) {
                warmRow("Units", icon: "ruler", chevron: false)
                Picker("Units", selection: Binding(get: { store.preferences.units }, set: setUnits).selectionFeedback()) {
                    ForEach(RunUnits.allCases) { Text($0.title).tag($0) }
                }.labelsHidden().pickerStyle(.menu).tint(RunStyle.primaryText).minimumTapTarget()
            }
        }.buttonStyle(.plain)
    }
    private var data: some View {
        YouGroup(title: "Data", footer: "Your EleRun data is included in your iPhone backup.") {
            Button { page = .health } label: {
                goalRow("Apple Health", value: store.preferences.healthRequested == true ? "Manage shared readings" : "Optional sharing", icon: "heart")
            }
            divider
            Button { page = .measurements } label: { goalRow("Measurements", value: "Edit anytime", icon: "ruler") }
            divider
            Button { exporting = true } label: {
                YouRow(title: "Export backup file", subtitle: lastExported, icon: "square.and.arrow.up",
                       tint: RunStyle.goal, ink: RunStyle.positiveText, chevron: false)
            }.accessibilityIdentifier("you.exportBackup")
            divider
            Button { restoring = true } label: {
                YouRow(title: "Restore from file", icon: "arrow.down.doc", tint: RunStyle.goal, ink: RunStyle.positiveText, chevron: false)
            }.accessibilityIdentifier("you.restoreBackup")
            divider
            Button { confirmErase = true } label: {
                YouRow(title: "Erase all data and start over", icon: "trash",
                       tint: RunStyle.secondaryText, ink: RunStyle.secondaryText, chevron: false)
            }.accessibilityIdentifier("you.eraseAllData")
        }.buttonStyle(.plain)
    }
    private var lastExported: String {
        guard let date = store.exportRecord.lastExported else { return "Never exported" }
        return "Last exported: \(date.formatted(date: .abbreviated, time: .omitted))"
    }
    private func erase() {
        Task {
            guard !(await store.eraseAllData()) else { return }
            eraseProblem = store.errorMessage ?? "EleRun couldn’t erase its data. Please try again."
            store.errorMessage = nil
        }
    }
    private var support: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Support").font(RunType.footnote).foregroundStyle(RunStyle.secondaryText).padding(.leading, 4)
            Button { page = .tips } label: {
                HStack(spacing: 12) {
                    Image(systemName: "heart.fill").foregroundStyle(RunStyle.accentText)
                        .frame(width: 30, height: 30).background(RunStyle.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Support EleRun").font(RunType.headline).foregroundStyle(RunStyle.primaryText)
                        Text("Every feature is free. Tips are optional.").font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(RunStyle.tertiaryText)
                }.padding(16).frame(minHeight: 76)
                    .background(LinearGradient(colors: [RunStyle.orange.opacity(0.08), RunStyle.goal.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: Radius.card))
                    .overlay(RoundedRectangle(cornerRadius: Radius.card).strokeBorder(RunStyle.orange.opacity(0.24), lineWidth: 1))
            }.buttonStyle(.plain).accessibilityIdentifier("you.supportEleRun")
        }
    }
    private var about: some View {
        YouGroup(title: "About") {
            Button { page = .privacy } label: { neutralRow("Privacy Policy", icon: "hand.raised") }
            divider
            Link(destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!) {
                neutralRow("Terms of Use", icon: "doc.text")
            }
            divider
            Button { page = .science } label: { neutralRow("How EleRun works", icon: "function") }
            divider
            Button { page = .faq } label: { neutralRow("Help & support", value: "FAQ", icon: "questionmark.bubble") }
            divider
            Button(action: sendFeedback) { neutralRow("Send feedback", icon: "bubble.left.and.text.bubble.right") }
                .accessibilityIdentifier("you.send-feedback")
            divider
            Menu {
                Button("Share EleRun by email", systemImage: "envelope", action: shareEmail)
                ShareLink(item: shareText) { Label("Share another way", systemImage: "square.and.arrow.up") }
            } label: { neutralRow("Share EleRun", icon: "square.and.arrow.up") }
        }.buttonStyle(.plain)
    }
    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Saved on this iPhone.")
            Text("Consult your doctor prior to exercise. This app is not health advice.")
            Text("EleRun \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                .foregroundStyle(RunStyle.tertiaryText)
        }.font(RunType.caption).foregroundStyle(RunStyle.secondaryText)
    }
    private var divider: some View { Rectangle().fill(RunStyle.border).frame(height: 1).accessibilityHidden(true) }
    private func warmRow(_ title: String, value: String? = nil, icon: String, chevron: Bool = true) -> some View {
        YouRow(title: title, value: value, icon: icon, tint: RunStyle.warmUp, ink: RunStyle.warmUpText, chevron: chevron)
    }
    private func goalRow(_ title: String, value: String? = nil, icon: String) -> some View {
        YouRow(title: title, value: value, icon: icon, tint: RunStyle.goal, ink: RunStyle.positiveText)
    }
    private func neutralRow(_ title: String, value: String? = nil, icon: String) -> some View {
        YouRow(title: title, value: value, icon: icon, tint: RunStyle.secondaryText, ink: RunStyle.secondaryText)
    }
    private func setUnits(_ units: RunUnits) {
        var preferences = store.preferences; preferences.units = units; store.setPreferences(preferences)
    }
    private func shareEmail() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.queryItems = [URLQueryItem(name: "subject", value: "A little motivation: EleRun"), URLQueryItem(name: "body", value: shareText)]
        guard let url = components.url else { return }
        openURL(url) { accepted in if !accepted { mailUnavailable = true } }
    }
    private func sendFeedback() {
        let bundle = Bundle.main
        let appName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "EleRun"
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let versionLabel = build.map { "\(version) (\($0))" } ?? version
        let device = UIDevice.current
        var systemInfo = utsname()
        let hardwareModel: String
        if uname(&systemInfo) == 0 {
            hardwareModel = withUnsafeBytes(of: &systemInfo.machine) { bytes in
                String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
            }
        } else { hardwareModel = device.model }
        let model = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? hardwareModel
        let body = """


        App: \(appName)
        Version: \(versionLabel)
        Device model: \(device.model) (\(model))
        OS version: \(device.systemName) \(device.systemVersion)
        Feedback ID: \(UUID().uuidString)
        """
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = "brooks.travis@icloud.com"
        components.queryItems = [URLQueryItem(name: "subject", value: "EleRun feedback"), URLQueryItem(name: "body", value: body)]
        guard let url = components.url else { feedbackMailUnavailable = true; return }
        openURL(url) { accepted in if !accepted { feedbackMailUnavailable = true } }
    }
    @ViewBuilder private func sheetContent(_ destination: YouSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .fresh: ProfileEditor(startFresh: true)
        case .schedule: ProfileEditor(startFresh: false)
        }
    }
    @ViewBuilder private func pageContent(_ destination: YouPage) -> some View {
        switch destination {
        case .fitness: FitnessView()
        case .science: ScienceView()
        case .faq: FAQView()
        case .tips: TipJarView()
        case .voice: YouControlsPage(content: .coach)
        case .measurements: MeasurementsView()
        case .health: AppleHealthView()
        case .workout: WorkoutSettingsView()
        case .privacy: PrivacyPolicyView()
        }
    }
}
