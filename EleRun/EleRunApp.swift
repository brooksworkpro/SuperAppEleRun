import AuthenticationServices
import SwiftUI

#if !DEBUG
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
            RootView().environment(store).environment(tips).environment(backup)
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

#endif

private enum RootSheet: String, Identifiable {
    case workout, setup, welcome, account
    var id: String { rawValue }
}

struct RootView: View {
    @Environment(EleRunStore.self) private var store
    @Environment(CloudBackupStore.self) private var backup
    @AppStorage("appleBackupWelcomeSeen-v1") private var welcomeSeen = false
    @State private var selection = 0
    @State private var sheet: RootSheet?
    @State private var offeredSetup = false
    @State private var progressRequest: UUID?
    private var tabSelection: Binding<Int> {
        Binding(get: { selection }, set: { tab in
            selection = tab
        })
    }
    var body: some View {
        TabView(selection: tabSelection) {
            HomeView().tabItem { Label("Today", systemImage: "circle.circle") }.tag(0)
            PlanView().tabItem { Label("Plan", systemImage: "calendar") }.tag(1)
            HealthView().tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }.tag(2)
            AwardsView().tabItem { Label("Awards", systemImage: "medal") }.tag(3)
            YouView().tabItem { Label("You", systemImage: "person.crop.circle") }.tag(4)
        }
        .modifier(PersistentTabBar())
        .toolbar(.visible, for: .tabBar)
        .sheet(item: $sheet) { destination in
            switch destination {
            case .workout: WorkoutFlowView()
            case .setup: ProfileSetupPrompt()
            case .welcome: BackupWelcomeView().onDisappear { welcomeSeen = true }
            case .account: NavigationStack { AccountBackupView()
                .toolbar { ToolbarItem(placement: .topBarLeading) { AppBackButton { sheet = nil } } }
            }
            }
        }
        .task {
            guard !offeredSetup else { return }
            offeredSetup = true
            if !welcomeSeen, !backup.signedIn, store.state.activeSession == nil, store.errorMessage == nil {
                sheet = .welcome
            } else if store.needsProfileSetup, store.state.activeSession == nil, store.errorMessage == nil, sheet == nil {
                sheet = .setup
            }
        }
        .onChange(of: selection) { _, tab in
            if tab == 2 { Task { await store.health.prepare(journal: store) } }
        }
        .onOpenURL { url in
            if url.scheme == "elerun", url.host == "workout" { selection = 0; sheet = .workout }
            if url.scheme == "elerun", url.host == "auth" {
                Task {
                    await backup.handleCallback(url)
                    selection = 4
                    if sheet != .workout { sheet = .account }
                }
            }
        }
        .alert("Saved data", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) { Button("OK") { store.errorMessage = nil } }
        message: { Text(store.errorMessage ?? "") }
        .environment(\.progressRequest, $progressRequest)
        .onChange(of: progressRequest) { _, _ in
            sheet = nil
            selection = 2
        }
    }
}
