import SwiftUI

@main
struct EleRunApp: App {
    @State private var store = EleRunStore.shared
    @State private var tips = TipJarStore()
    @Environment(\.scenePhase) private var scenePhase
    init() {
        // Once, after updating: remove what the retired cloud account left on this phone.
        LegacyCloudCleanup.runIfNeeded()
        // Every launch: the Apple Watch app mirrors its workout session here.
        WatchWorkoutLink.shared.configure(health: EleRunStore.shared.health.store)
        if #available(iOS 26, *) {
            Task { await BackgroundWorkoutSession.endLeftover(health: EleRunStore.shared.health.store) }
        }
        UIWindow.appearance().backgroundColor = .black
    }
    /// Saving runs in the background; ask iOS for time to finish it before suspending.
    private func finishSavingInBackground() {
        guard store.hasPendingWrites else { return }
        let task = BackgroundSaveTask()
        Task {
            await store.waitUntilSaved()
            task.end()
        }
    }
    var body: some Scene {
        WindowGroup {
            SprintLaunchGate(skip: store.state.activeSession != nil) { startupReady in
                RootView(startupReady: startupReady)
            }.environment(store).environment(tips)
                .preferredColorScheme(.dark).tint(RunStyle.orange)
                .foregroundStyle(RunStyle.primaryText, RunStyle.secondaryText, RunStyle.tertiaryText)
                .monospacedDigit()
                .background(Color.black.ignoresSafeArea())
                .onChange(of: store.ownedColorway, initial: true) { _, name in
                    BrandPalette.shared.name = name
                }
                .task {
                    if let session = store.state.activeSession { store.runtime.attach(to: session) }
                }
                .onChange(of: store.eraseCount) { _, _ in WatchWorkoutLink.shared.revokeOffline(erase: true) }
                .onChange(of: store.planVersion, initial: true) {
                    store.refreshUpcoming()
                    WatchWorkoutLink.shared.applyWatchPolicy(store)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        store.refreshCurrentDate()
                        store.retrySavingIfNeeded()
                        Task {
                            await store.reminders.checkPermission()
                            store.refreshUpcoming()
                        }
                    }
                    if phase == .background { finishSavingInBackground() }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
                    store.refreshCurrentDate()
                    store.refreshUpcoming()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                    store.refreshCurrentDate()
                    store.refreshUpcoming()
                }
        }
    }
}

@MainActor private final class BackgroundSaveTask {
    private var identifier = UIBackgroundTaskIdentifier.invalid
    init() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Save EleRun data") { [weak self] in self?.end() }
    }
    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}

private enum RootSheet: String, Identifiable {
    case workout, setup
    var id: String { rawValue }
}

struct RootView: View {
    var startupReady = true
    @Environment(EleRunStore.self) private var store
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
            .onChange(of: StartRequest.shared.count, initial: true) { _, _ in
                if StartRequest.shared.take() { openWorkout() }
            }
            .alert("Saved data", isPresented: Binding(
                get: { store.errorMessage != nil && firstRun.entry == nil },
                set: { if !$0 && firstRun.entry == nil { store.errorMessage = nil } }
            )) { Button("OK") { store.errorMessage = nil } }
            message: { Text(store.errorMessage ?? "") }
            .environment(\.progressRequest, $progressRequest)
            .onChange(of: progressRequest) { _, _ in sheet = nil; selection = 2 }
            .onChange(of: store.eraseCount) { _, _ in startOver() }
    }
    private var tabs: some View {
        TabView(selection: tabSelection) {
            HomeView(isCovered: !startupReady || sheet != nil || firstRun.entry != nil)
                .tabItem { Label("Today", systemImage: "mountain.2") }.tag(0)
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
        switch url.host {
        case "workout": openWorkout()
        case "today": if firstRun.entry == nil { selection = 0 }
        default: break
        }
    }
    /// From the Live Activity, the widget or the shortcut.
    private func openWorkout() {
        // Until someone sets up EleRun or chooses the sample, the welcome comes first.
        guard firstRun.entry == nil, sampleChosen || !store.state.isDemo else { return }
        selection = 0
        sheet = .workout
    }
    /// After Erase all data, the fresh sample journal opens the first-run welcome again.
    private func startOver() {
        sheet = nil
        selection = 0
        sampleChosen = false
        firstRun.present(.welcome, store: store)
    }
}
