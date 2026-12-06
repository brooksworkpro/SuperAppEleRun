import SwiftUI
import UIKit
import Darwin

private enum YouSheet: String, Identifiable {
    case profile, fresh
    var id: String { rawValue }
}

private enum YouPage { case fitness, science, faq, tips }

struct YouView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @State private var sheet: YouSheet?
    @State private var page: YouPage?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var mailUnavailable = false
    @State private var feedbackMailUnavailable = false
    private let shareText = "EleRun is a free walking and running app with workout plans, recorded coaching and workout history. Thought you might enjoy it!"

    var body: some View {
        NavigationStack {
            List {
                profileSection
                AccountBackupSection()
                appearanceSection
                freeSection
                preferencesSection
                CoachVoiceSection()
                timeOffSection
                healthSection
                aboutSection
                supportSection
                if store.state.isDemo {
                    Section { Button("Set up profile") { sheet = .fresh } }
                }
                Section { footer }.listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped).scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 68)
            .listSectionSpacing(30)
            .background(RunStyle.canvas(scheme)).navigationTitle("You").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { sheetContent($0) }
            .navigationPage(item: $page) { destination in
                switch destination {
                case .fitness: FitnessView()
                case .science: ScienceView()
                case .faq: FAQView()
                case .tips: TipJarView()
                }
            }
            .sheet(isPresented: $checkIn) { CheckInEditor() }
            .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
            .alert("Mail isn't available", isPresented: $mailUnavailable) { Button("OK", role: .cancel) { } }
            message: { Text("Use Share another way to send the invitation with an available app.") }
        }
    }

    private var profileSection: some View {
        Section {
            Button { sheet = .profile } label: {
                HStack(spacing: 20) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 60, weight: .light))
                        .foregroundStyle(.primary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(store.displayName.isEmpty ? "My profile" : store.displayName)
                            .font(.title.bold()).foregroundStyle(.primary)
                        Text("Name, schedule, and basics").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }.padding(.vertical, 20).contentShape(Rectangle())
            }
            NavigationLink { MeasurementsView() } label: { row("My measurements", detail: "Edit anytime", icon: "ruler", chevron: false) }
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var appearanceSection: some View {
        Section {
            Picker(selection: Binding(get: { store.state.appearance }, set: { store.setAppearance($0) }).selectionFeedback()) {
                ForEach(Appearance.allCases) { Text($0 == .system ? "Automatic" : $0.rawValue).tag($0) }
            } label: { SettingsRow(title: "Light or dark", icon: "circle.lefthalf.filled") }
        } header: { Text("Appearance") }
        footer: { Text("Follows your iPhone.") }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var freeSection: some View {
        Section {
            SettingsRow(title: "Free. For every step.", detail: "All features are free. Tips are optional.", icon: "checkmark.seal.fill")
            Button { page = .tips } label: {
                row("Support EleRun", detail: "Optional tip", icon: "heart")
            }
            .accessibilityIdentifier("you.supportEleRun")
            ExternalSupportLink()
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var preferencesSection: some View {
        Section {
            Picker(selection: Binding(get: { store.preferences.units }, set: setUnits).selectionFeedback()) {
                ForEach(RunUnits.allCases) { Text($0.title).tag($0) }
            } label: { SettingsRow(title: "Units", icon: "ruler") }
            Toggle(isOn: Binding(get: { store.preferences.hapticsEnabled ?? true }, set: { enabled in
                var preferences = store.preferences
                preferences.hapticsEnabled = enabled
                store.setPreferences(preferences)
            })) {
                SettingsRow(title: "Haptics", icon: "waveform")
            }
            .accessibilityIdentifier("you.haptics")
        } header: { Text("Preferences") }
        footer: { Text(store.preferences.units.summary) }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var timeOffSection: some View {
        Section {
            Button(action: togglePlan) {
                SettingsRow(title: store.preferences.planPaused ? "Resume my plan" : "Pause my plan",
                            icon: store.preferences.planPaused ? "play.circle" : "pause.circle")
            }
        } header: { Text("Time off") }
        footer: { Text("Pausing turns scheduled days into rest days.") }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var healthSection: some View {
        Section {
            Button { page = .fitness } label: { row("Fitness check", detail: "Walk, jog, or run tests", icon: "gauge.with.dots.needle.67percent") }
            Button { requestCheckIn = true } label: { row("Weekly check-in", detail: store.currentCheckIn == nil ? "How was your week?" : "Done · tap to edit", icon: "checklist") }
            NavigationLink { AppleHealthView() } label: { row("Apple Health", detail: store.preferences.healthRequested == true ? "Manage shared readings" : "Optional sharing", icon: "heart", chevron: false) }
            NavigationLink { WorkoutSettingsView() } label: { row("Workout & coaching", detail: "GPS, voice, and auto-pause", icon: "slider.horizontal.3", chevron: false) }
        } header: { Text("Health") }
        footer: { Text("Health readings are optional.") }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var aboutSection: some View {
        Section("About") {
            Button { page = .science } label: { row("How EleRun works", icon: "function") }
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var supportSection: some View {
        Section("Support & sharing") {
            Button { page = .faq } label: { row("Help & support", detail: "FAQ", icon: "questionmark.bubble") }
            Button(action: sendFeedback) { row("Send feedback", icon: "bubble.left.and.text.bubble.right") }
                .accessibilityIdentifier("you.send-feedback")
                .alert("Mail isn't available", isPresented: $feedbackMailUnavailable) {
                    Button("OK", role: .cancel) { }
                } message: {
                    Text("Set up an email app, then try again.")
                }
            Button(action: shareEmail) { row("Share EleRun by email", icon: "envelope") }
            ShareLink(item: shareText) { row("Share another way", icon: "square.and.arrow.up") }
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Saved on this iPhone. Optional backup lets you restore on another phone.")
            Text("Consult your doctor prior to exercise. This app is not health advice.")
        }.font(.caption).foregroundStyle(.secondary).listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
    }

    private func row(_ title: String, detail: String? = nil, icon: String, chevron: Bool = true) -> some View {
        SettingsRow(title: title, detail: detail, icon: icon, chevron: chevron)
    }
    private func setUnits(_ units: RunUnits) {
        var preferences = store.preferences; preferences.units = units; store.setPreferences(preferences)
    }
    private func togglePlan() {
        var preferences = store.preferences; preferences.planPaused.toggle(); store.setPreferences(preferences)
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
        } else {
            hardwareModel = device.model
        }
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
        components.queryItems = [
            URLQueryItem(name: "subject", value: "EleRun feedback"),
            URLQueryItem(name: "body", value: body)
        ]
        guard let url = components.url else { feedbackMailUnavailable = true; return }
        openURL(url) { accepted in if !accepted { feedbackMailUnavailable = true } }
    }

    @ViewBuilder private func sheetContent(_ destination: YouSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .fresh: ProfileEditor(startFresh: true)
        }
    }
}
