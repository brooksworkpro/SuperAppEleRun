import SwiftUI

private enum YouSheet: String, Identifiable {
    case profile, fresh, fitness, checkIn, science, faq
    var id: String { rawValue }
}

struct YouView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @State private var sheet: YouSheet?
    @State private var completedCheckIn = false
    @State private var mailUnavailable = false
    private let shareText = "I've been building a healthier movement habit with EleRun — a free running and walking app focused on consistency and heart health. Thought you might enjoy it too!"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    profileCard
                    appearanceCard
                    healthSection
                    aboutSection
                    footer
                }.padding(22).padding(.bottom, 20)
            }
            .background(RunStyle.canvas(scheme)).toolbar(.hidden, for: .navigationBar)
            .sheet(item: $sheet) { sheetContent($0) }
            .alert("You're checked in for this week", isPresented: $completedCheckIn) {
                Button("Edit check-in") { sheet = .checkIn }
                Button("Not now", role: .cancel) { }
            } message: { Text("Your answers are saved. Would you like to view or change them?") }
            .alert("Mail isn't available", isPresented: $mailUnavailable) {
                Button("OK", role: .cancel) { }
            } message: { Text("You can use Share another way to send the same invitation with an available app.") }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: "Made for your life")
            Text("Your pace.\nYour kind of strong.").font(.system(.largeTitle, design: .rounded, weight: .bold)).tracking(-1)
        }
    }
    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 15) {
                Image(systemName: "person.crop.circle.fill").font(.system(size: 52)).foregroundStyle(RunStyle.orange.gradient)
                VStack(alignment: .leading, spacing: 5) {
                    Text(store.profile.name.isEmpty ? "Your journal" : store.profile.name).font(.title2.bold())
                    Text(store.state.isDemo ? "Sample profile · explore freely" : "Your personal movement journal")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            if store.state.isDemo {
                PrimaryButton(title: "Make it yours", symbol: "arrow.right") { sheet = .fresh }
            } else {
                Button("Edit your measurements") { sheet = .profile }.font(.subheadline.weight(.semibold))
            }
            Label("Stored on this iPhone · no account needed", systemImage: "lock.shield")
                .font(.caption).foregroundStyle(.secondary)
        }.runCard()
    }

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Your look", systemImage: "circle.lefthalf.filled").font(.headline)
            Picker("Appearance", selection: Binding(get: { store.state.appearance }, set: { store.setAppearance($0) })) {
                ForEach(Appearance.allCases) { appearance in Text(appearance.rawValue).tag(appearance) }
            }.pickerStyle(.segmented)
        }.runCard()
    }

    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Your health, in your hands")
            VStack(spacing: 0) {
                menuRow("Measurements", detail: "Height, weight, waist & baseline", icon: "ruler") { sheet = .profile }
                Divider().padding(.leading, 52)
                menuRow("Fitness check", detail: "VO₂max results & estimated fitness age", icon: "heart.text.square") { sheet = .fitness }
                Divider().padding(.leading, 52)
                menuRow("Weekly check-in", detail: store.currentCheckIn == nil ? "Make room to listen to your body" : "Completed · view or edit", icon: "heart.text.clipboard") {
                    if store.currentCheckIn != nil { completedCheckIn = true } else { sheet = .checkIn }
                }
            }.padding(.horizontal, 16).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
        }
    }
    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "A little more EleRun")
            VStack(spacing: 0) {
                menuRow("How EleRun works", detail: "The methods. The evidence. The limits.", icon: "atom") { sheet = .science }
                Divider().padding(.leading, 52)
                menuRow("Help & support", detail: "Answers to your everyday questions", icon: "questionmark.circle") { sheet = .faq }
                Divider().padding(.leading, 52)
                menuRow("Share EleRun by email", detail: "A little encouragement goes a long way", icon: "envelope") { shareEmail() }
                Divider().padding(.leading, 52)
                ShareLink(item: shareText) {
                    HStack {
                        Image(systemName: "square.and.arrow.up").foregroundStyle(RunStyle.orange).frame(width: 26)
                        Text("Share another way").font(.subheadline.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }.foregroundStyle(.primary).padding(.vertical, 18)
                }
            }.padding(.horizontal, 16).background(RunStyle.card(scheme), in: RoundedRectangle(cornerRadius: 24))
        }
    }
    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Consult your doctor prior to exercise. This app is not medical advice.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Text("EleRun · Version 1.0")
                Spacer()
                Text("Free. For every step.")
            }.font(.caption2).foregroundStyle(.tertiary)
        }.padding(.horizontal, 4)
    }
    private func menuRow(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Image(systemName: icon).font(.title3).foregroundStyle(RunStyle.orange).frame(width: 26)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.padding(.vertical, 17).contentShape(Rectangle())
        }.buttonStyle(.plain)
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
        case .checkIn: CheckInEditor()
        case .science: ScienceView()
        case .faq: FAQView()
        }
    }
}
