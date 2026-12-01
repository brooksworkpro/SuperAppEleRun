import SwiftUI

private enum YouSheet: String, Identifiable {
    case profile, fresh, fitness, science, faq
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
    private let shareText = "I've been building a healthier movement habit with EleRun — a free running and walking app focused on consistency and heart health. Thought you might enjoy it too!"
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    profileCard
                    appearanceSection
                    freeCard
                    preferencesSection
                    healthSection
                    aboutSection
                    footer
                }.padding(20).padding(.bottom, 20)
            }.background(RunStyle.canvas(scheme)).navigationTitle("You").navigationBarTitleDisplayMode(.inline)
                .sheet(item: $sheet) { sheetContent($0) }
                .sheet(isPresented: $checkIn) { CheckInEditor() }
                .modifier(CheckInPrompt(presented: $checkIn, requested: $requestCheckIn))
                .alert("Mail isn't available", isPresented: $mailUnavailable) { Button("OK", role: .cancel) { } }
                message: { Text("Use Share another way to send the invitation with an available app.") }
        }
    }
    private var profileCard: some View {
        Button { sheet = .profile } label: {
            HStack(spacing: 14) {
                IconBubble(symbol: "person.crop.circle.fill")
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.profile.name.isEmpty ? "Your profile" : store.profile.name).font(.title2.weight(.medium)).tracking(-0.4)
                    Text(store.state.isDemo ? "Sample profile · tap to edit" : "Profile, run days & session time").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }.runCard()
        }.buttonStyle(.plain)
    }
    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Appearance")
            HStack {
                Image(systemName: "circle.lefthalf.filled").foregroundStyle(RunStyle.orange)
                Text("Light or dark").font(.subheadline)
                Spacer()
                Picker("Light or dark", selection: Binding(get: { store.state.appearance }, set: { store.setAppearance($0) })) {
                    ForEach(Appearance.allCases) { Text($0 == .system ? "Automatic" : $0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.menu)
            }.runCard()
            Text("Automatic follows your iPhone. Customize your runner in Awards › Your runner.")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
    }
    private var freeCard: some View {
        HStack(spacing: 14) {
            IconBubble(symbol: "checkmark.seal.fill")
            VStack(alignment: .leading, spacing: 5) {
                Text("Free. For every step.").font(.headline)
                Text("No subscription or purchases.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }.runCard()
    }
    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Preferences")
            HStack {
                Text("Units").font(.subheadline)
                Spacer()
                Picker("Units", selection: Binding(get: { store.preferences.units }, set: setUnits)) {
                    ForEach(RunUnits.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.menu)
            }.runCard()
            Eyebrow(text: "Time off").padding(.top, 10)
            Button(action: togglePlan) {
                HStack(spacing: 12) {
                    Image(systemName: store.preferences.planPaused ? "play.circle" : "pause.circle").foregroundStyle(RunStyle.orange)
                    Text(store.preferences.planPaused ? "Resume my plan" : "Pause my plan").font(.subheadline).foregroundStyle(RunStyle.orange)
                    Spacer()
                }.runCard()
            }.buttonStyle(.plain)
            Text("Travel, illness, life. Pausing turns scheduled days into rest days. Your saved history stays right here, and you can return when you're ready.")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
    }
    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Health")
            VStack(spacing: 0) {
                NavigationLink { MeasurementsView() } label: { row("My measurements", detail: "Your entries, always editable", icon: "ruler") }.buttonStyle(.plain)
                Divider().padding(.leading, 40)
                Button { sheet = .fitness } label: { row("Fitness check", detail: "Your VO₂max results & reference estimate", icon: "gauge.with.dots.needle.67percent") }.buttonStyle(.plain)
                Divider().padding(.leading, 40)
                Button { requestCheckIn = true } label: { row("Weekly check-in", detail: store.currentCheckIn == nil ? "How has your week felt?" : "Completed · view or edit", icon: "checklist") }.buttonStyle(.plain)
            }.padding(.horizontal, 18).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 26))
            Text("Apple Health is not connected in this version. All measurements shown are manually entered.").font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
    }
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "About")
            VStack(spacing: 0) {
                Button { sheet = .science } label: { row("How EleRun works", icon: "function") }.buttonStyle(.plain)
                Divider().padding(.leading, 40)
                Button { sheet = .faq } label: { row("Help & support", icon: "questionmark.bubble") }.buttonStyle(.plain)
                Divider().padding(.leading, 40)
                Button(action: shareEmail) { row("Share EleRun by email", icon: "envelope") }.buttonStyle(.plain)
                Divider().padding(.leading, 40)
                ShareLink(item: shareText) { row("Share another way", icon: "square.and.arrow.up") }.buttonStyle(.plain)
            }.padding(.horizontal, 18).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 26))
            if store.state.isDemo { Button("Start my own journal") { sheet = .fresh }.font(.subheadline.weight(.semibold)).padding(.top, 6) }
        }
    }
    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Everything stays on this iPhone. No account, no ads, no selling your data.")
            Text("Consult your doctor prior to exercise. This app is not medical advice.")
            Text("EleRun · Version 1.0").font(.caption2)
        }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
    }
    private func row(_ title: String, detail: String? = nil, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(RunStyle.orange).frame(width: 25)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.subheadline).foregroundStyle(.primary)
                if let detail { Text(detail).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }.padding(.vertical, 18).contentShape(Rectangle())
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
        case .profile: ProfileEditor(startFresh: false)
        case .fresh: ProfileEditor(startFresh: true)
        case .fitness: FitnessView()
        case .science: ScienceView()
        case .faq: FAQView()
        }
    }
}
