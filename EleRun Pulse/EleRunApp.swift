import SwiftUI

@main
struct EleRunApp: App {
    @State private var store = EleRunStore()
    var body: some Scene {
        WindowGroup {
            RootView().environment(store)
                .preferredColorScheme(colorScheme).tint(RunStyle.orange)
        }
    }
    private var colorScheme: ColorScheme? {
        switch store.state.appearance {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct RootView: View {
    @Environment(EleRunStore.self) private var store
    @State private var selection = 0
    var body: some View {
        TabView(selection: $selection) {
            HomeView().tabItem { Label("Today", systemImage: "record.circle") }.tag(0)
            PlanView().tabItem { Label("Plan", systemImage: "calendar") }.tag(1)
            HealthView().tabItem { Label("Health", systemImage: "heart.text.clipboard.fill") }.tag(2)
            AwardsView().tabItem { Label("Awards", systemImage: "medal.fill") }.tag(3)
            YouView().tabItem { Label("You", systemImage: "person.crop.circle.fill") }.tag(4)
        }
        .alert("Your journal", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) { Button("OK") { store.errorMessage = nil } }
        message: { Text(store.errorMessage ?? "") }
    }
}
