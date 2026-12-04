import SwiftUI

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
    private let shareText = "EleRun is a free walking and running app with workout plans, recorded coaching and workout history. Thought you might enjoy it!"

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
                    Section { Button("Set up profile") { sheet = .fresh } }
                }
                Section { footer }.listRowBackground(Color.clear)
            }
            .listStyle(.insetGrouped).scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 60)
            .listSectionSpacing(RunStyle.sectionSpacing)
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
                HStack(spacing: 16) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 48, weight: .light))
                        .foregroundStyle(.secondary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.displayName.isEmpty ? "My profile" : store.displayName)
                            .font(.title2.bold()).foregroundStyle(.primary)
                        Text("Name, schedule, and basics").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                }.padding(.vertical, 12).contentShape(Rectangle())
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
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Free. For every step.").font(.headline)
                    Text("All features are free. Tips are optional.").font(.caption).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(RunStyle.orange) }
                .padding(.vertical, 5)
            Button { page = .tips } label: {
                row("Support EleRun", detail: "Optional tip", icon: "heart")
            }
            .accessibilityIdentifier("you.supportEleRun")
            ExternalSupportLink()
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var preferencesSection: some View {
        Section("Preferences") {
            Picker(selection: Binding(get: { store.preferences.units }, set: setUnits).selectionFeedback()) {
                ForEach(RunUnits.allCases) { Text($0.title).tag($0) }
            } label: { SettingsRow(title: "Units", icon: "ruler") }
            Text(store.preferences.units.summary).font(.caption).foregroundStyle(.secondary)
        }.listRowBackground(RunStyle.card(scheme))
    }

    private var timeOffSection: some View {
        Section {
            Button(action: togglePlan) {
                Label(store.preferences.planPaused ? "Resume my plan" : "Pause my plan", systemImage: store.preferences.planPaused ? "play.circle" : "pause.circle")
            }.foregroundStyle(RunStyle.orange)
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
    @ViewBuilder private func sheetContent(_ destination: YouSheet) -> some View {
        switch destination {
        case .profile: ProfileEditor(startFresh: store.state.isDemo)
        case .fresh: ProfileEditor(startFresh: true)
        }
    }
}
