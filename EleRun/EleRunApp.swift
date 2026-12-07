import AuthenticationServices
import SwiftUI

@main
struct EleRunApp: App {
    @State private var store = EleRunStore.shared
    @State private var tips = TipJarStore()
    @State private var backup = CloudBackupStore()
    @Environment(\.scenePhase) private var scenePhase
    init() { UIWindow.appearance().backgroundColor = .black }
    private var ownedColorway: String {
        let name = store.preferences.appTheme
        guard let colorway = AppColorway.all.first(where: { $0.name == name }), store.runnerVault.owns(colorway) else { return "Ember" }
        return name
    }
    var body: some Scene {
        WindowGroup {
            SprintLaunchGate(skip: store.state.activeSession != nil) { startupReady in
                RootView(startupReady: startupReady)
            }.environment(store).environment(tips).environment(backup)
                .preferredColorScheme(.dark).tint(RunStyle.orange)
                .foregroundStyle(RunStyle.primaryText, RunStyle.secondaryText, RunStyle.tertiaryText)
                .monospacedDigit()
                .background(Color.black.ignoresSafeArea())
                .onChange(of: ownedColorway, initial: true) { _, name in
                    BrandPalette.shared.name = name
                }
                .task {
                    if let session = store.state.activeSession { store.runtime.attach(to: session) }
                    await backup.start(journal: store)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        store.refreshCurrentDate()
                        Task { await backup.foreground() }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                    store.refreshCurrentDate()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    store.refreshCurrentDate()
                }
                .onReceive(NotificationCenter.default.publisher(for: ASAuthorizationAppleIDProvider.credentialRevokedNotification)) { _ in
                    backup.appleAccessChanged()
                }
        }
    }
}

private enum RootSheet: String, Identifiable {
    case workout, setup, account
    var id: String { rawValue }
}

struct RootView: View {
    var startupReady = true
    @Environment(EleRunStore.self) private var store
    @Environment(CloudBackupStore.self) private var backup
    @AppStorage("firstRunSampleChosen-v1") private var sampleChosen = false
    @State private var selection = 0
    @State private var sheet: RootSheet?
    @State private var offeredSetup = false
    @State private var firstRun = FirstRunPresentation()
    @State private var progressRequest: UUID?
    private var tabSelection: Binding<Int> {
        Binding(get: { selection }, set: { selection = $0 })
    }
    var body: some View {
        tabs
            .environment(firstRun)
            .sheet(item: $sheet, content: sheetContent)
            .fullScreenCover(item: Binding(get: { firstRun.entry }, set: { firstRun.entry = $0 })) { entry in
                FirstRunFlow(entry: entry) { firstRun.entry = nil; selection = 0 }
            }
            .task(id: startupReady) { if startupReady { offerSetup() } }
            .onChange(of: selection) { _, tab in
                if tab == 2 { Task { await store.health.prepare(journal: store) } }
            }
            .onOpenURL(perform: handleURL)
            .alert("Saved data", isPresented: Binding(
                get: { store.errorMessage != nil && firstRun.entry == nil },
                set: { if !$0 && firstRun.entry == nil { store.errorMessage = nil } }
            )) { Button("OK") { store.errorMessage = nil } }
            message: { Text(store.errorMessage ?? "") }
            .environment(\.progressRequest, $progressRequest)
            .onChange(of: progressRequest) { _, _ in sheet = nil; selection = 2 }
    }
    private var tabs: some View {
        TabView(selection: tabSelection) {
            HomeView().tabItem { Label("Today", systemImage: "circle.circle") }.tag(0)
            PlanView().tabItem { Label("Plan", systemImage: "calendar") }.tag(1)
            HealthView().tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }.tag(2)
            AwardsView().tabItem { Label("Awards", systemImage: "medal") }.tag(3)
            YouView().tabItem { Label("You", systemImage: "person.crop.circle") }.tag(4)
        }
        .modifier(PersistentTabBar()).toolbar(.visible, for: .tabBar)
    }
    @ViewBuilder private func sheetContent(_ destination: RootSheet) -> some View {
        switch destination {
        case .workout: WorkoutFlowView()
        case .setup: ProfileSetupPrompt()
        case .account:
            NavigationStack {
                AccountBackupView().toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton { sheet = nil } } }
            }
        }
    }
    private func offerSetup() {
        guard !offeredSetup else { return }
        offeredSetup = true
        guard store.state.activeSession == nil, store.errorMessage == nil, sheet == nil else { return }
        if store.state.isDemo {
            if !sampleChosen { firstRun.present(.welcome, store: store) }
        } else if !store.state.profile.hasBasicInfo { sheet = .setup }
    }
    private func handleURL(_ url: URL) {
        guard url.scheme == "elerun" else { return }
        if url.host == "workout", firstRun.entry == nil { selection = 0; sheet = .workout }
        if url.host == "auth" {
            let duringFirstRun = firstRun.entry != nil
            Task {
                await backup.handleCallback(url)
                guard !duringFirstRun, firstRun.entry == nil else { return }
                selection = 4
                if sheet != .workout { sheet = .account }
            }
        }
    }
}
