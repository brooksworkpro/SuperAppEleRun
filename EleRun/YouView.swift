import SwiftUI

private enum YouSheet: String, Identifiable {
    case profile, fresh, fitness, science, faq, tips
    var id: String { rawValue }
}

struct YouView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @State private var sheet: YouSheet?
    @State private var checkIn = false
    @State private var requestCheckIn = false
    @State private var mailUnavailable = false
    private let shareText = "EleRun is a free walking and running app with workout plans, recorded coaching and an activity journal. Thought you might enjoy it!"

    var body: some View {
        NavigationStack {
            List {
                AccountBackupSection()
                profileSection
                appearanceSection
                freeSection
                preferencesSection
                CoachVoiceSection()
                timeOffSection
                healthSection
                aboutSection
                supportSection
                if store.state.isDemo {
                    Section { Button("Start my own journal") { sheet = .fresh } }
                }
                Section { footer }.listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped).scrollContentBackground(.hidden)
            .background(RunStyle.canvas(scheme)).navigationTitle("You").navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { sheetContent($0) }
            .sheet(isPresented: $checkIn) { CheckInEditor() }
            .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
            .alert("Mail isn't available", isPresented: $mailUnavailable) { Button("OK", role: .cancel) { } }
            message: { Text("Use Share another way to send the invitation with an available app.") }
        }
    }

    private var profileSection: some View {
        Section {
            Button { sheet = .profile } label: {
                row(store.displayName.isEmpty ? "My profile" : store.displayName,
                    detail: store.needsProfileSetup ? "Enter your name & basic info" : "Profile, run days & session time", icon: "person.crop.circle")
            }
            NavigationLink { MeasurementsView() } label: { row("My measurements", detail: "Your entries, always editable", icon: "ruler", chevron: false) }
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var appearanceSection: some View {
        Section {
            Picker(selection: Binding(get: { store.state.appearance }, set: { store.setAppearance($0) }).selectionFeedback()) {
                ForEach(Appearance.allCases) { Text($0 == .system ? "Automatic" : $0.rawValue).tag($0) }
            } label: { Label("Light or dark", systemImage: "circle.lefthalf.filled") }
        } header: { Text("Appearance") }
        footer: { Text("Automatic follows your iPhone. Colors and runner themes live in Awards › Your runner.") }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var freeSection: some View {
        Section {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Free. For every step.").font(.headline)
                    Text("Every feature is free. Tips are optional.").font(.caption).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(RunStyle.orange) }
                .padding(.vertical, 5)
            Button { sheet = .tips } label: {
                row("Support EleRun", detail: "Help keep the lights on · optional one-time tip", icon: "heart")
            }
            .accessibilityIdentifier("you.supportEleRun")
            ExternalSupportLink()
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var preferencesSection: some View {
        Section("Preferences") {
            Picker("Units", selection: Binding(get: { store.preferences.units }, set: setUnits).selectionFeedback()) {
                ForEach(RunUnits.allCases) { Text($0.title).tag($0) }
            }
            Text(store.preferences.units.summary).font(.caption).foregroundStyle(.secondary)
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var timeOffSection: some View {
        Section {
            Button(action: togglePlan) {
                Label(store.preferences.planPaused ? "Resume my plan" : "Pause my plan", systemImage: store.preferences.planPaused ? "play.circle" : "pause.circle")
            }.foregroundStyle(RunStyle.orange)
        } header: { Text("Time off") }
        footer: { Text("Travel, illness, life. Pausing turns scheduled days into rest days. Your saved history stays right here.") }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var healthSection: some View {
        Section {
            Button { sheet = .fitness } label: { row("Fitness check", detail: "Guided walk, jog & run tests", icon: "gauge.with.dots.needle.67percent") }
            Button { requestCheckIn = true } label: { row("Weekly check-in", detail: store.currentCheckIn == nil ? "How has your week felt?" : "Completed · view or edit", icon: "checklist") }
            NavigationLink { AppleHealthView() } label: { row("Apple Health", detail: store.preferences.healthRequested == true ? "Manage shared data & manual priority" : "Optional · choose what to share", icon: "heart", chevron: false) }
            NavigationLink { WorkoutSettingsView() } label: { row("Workout & coaching", detail: "GPS, voice, auto-pause & adaptive plan", icon: "slider.horizontal.3", chevron: false) }
        } header: { Text("Health") }
        footer: { Text("Shared Health readings are used automatically after setup. Editing a measurement makes that field manual again. Workout exports are always your choice.") }
            .listRowBackground(RunStyle.card(scheme))
    }

    private var aboutSection: some View {
        Section("About") {
            Button { sheet = .science } label: { row("How EleRun works", icon: "function") }
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var supportSection: some View {
        Section("Support & sharing") {
            Button { sheet = .faq } label: { row("Help & support", detail: "Search the frequently asked questions", icon: "questionmark.bubble") }
            Button(action: shareEmail) { row("Share EleRun by email", icon: "envelope") }
            ShareLink(item: shareText) { row("Share another way", icon: "square.and.arrow.up") }
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your journal is saved on this iPhone. An optional email account backs it up for a new phone. Apple Health sharing is separate.")
            Text("Consult your doctor prior to exercise. This app is not health advice.")
            Text("EleRun · Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown")").font(.caption2)
        }.font(.caption).foregroundStyle(.secondary).listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
    }

    private func row(_ title: String, detail: String? = nil, icon: String, chevron: Bool = true) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.body).foregroundStyle(RunStyle.orange).frame(width: 25)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if chevron { Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary) }
        }.padding(.vertical, 5).contentShape(Rectangle())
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
    @ViewBuilder private func sheetContent(_ destination: YouSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .fresh: ProfileEditor(startFresh: true)
        case .fitness: FitnessView()
        case .science: ScienceView()
        case .faq: FAQView()
        case .tips: TipJarView()
        }
    }
}
