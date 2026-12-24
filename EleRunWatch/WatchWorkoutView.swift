import SwiftUI

/// Ember colors on the watch, matching the iPhone's signature theme.
enum WatchTheme {
    static let ember = Color(red: 1, green: 0x6B / 255, blue: 0x2C / 255)
    static let emberText = Color(red: 1, green: 0x8A / 255, blue: 0x57 / 255)
    static let walk = Color(red: 0x2B / 255, green: 0xD9 / 255, blue: 0xC6 / 255)
    static let warmUp = Color(red: 0x5E / 255, green: 0x5C / 255, blue: 0xE6 / 255)
    static let warmUpText = Color(red: 0x9C / 255, green: 0x9B / 255, blue: 0xFF / 255)
    static let primaryText = Color(red: 0xF5 / 255, green: 0xF5 / 255, blue: 0xF7 / 255)
    static let secondaryText = Color(red: 0xA1 / 255, green: 0xA1 / 255, blue: 0xA6 / 255)
    /// In range reads in the same teal as the iPhone's positive text.
    static let positive = walk

    static func dot(_ style: WatchLink.Style) -> Color {
        switch style {
        case .hard, .jog: ember
        case .walk: walk
        case .warmUp, .coolDown: warmUp
        case .done: primaryText
        }
    }

    static func text(_ style: WatchLink.Style) -> Color {
        switch style {
        case .hard, .jog: emberText
        case .walk: walk
        case .warmUp, .coolDown: warmUpText
        case .done: primaryText
        }
    }
}

struct WatchWorkoutView: View {
    private let manager = WatchWorkoutManager.shared

    var body: some View {
        Group {
            if OfflineRun.shared.run != nil {
                OfflineWorkoutScreen()
            } else if manager.active && !manager.independent {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    WatchWorkoutScreen(manager: manager, now: context.date)
                }
            } else {
                idle
            }
        }
        .background(Color.black)
        // Health access is for workouts, so it's asked once workouts are open here.
        .task(id: OfflineRun.shared.subscribed) {
            if OfflineRun.shared.subscribed { await manager.requestAccessIfNeeded() }
        }
    }

    private var idle: some View { OfflineStartScreen() }
}

private struct WatchWorkoutScreen: View {
    let manager: WatchWorkoutManager
    let now: Date
    /// Matches the iPhone: a reading older than this shows dimmed.
    private let staleAfter: TimeInterval = 30

    @State private var page = 0

    private var expedition: WatchLink.Expedition? {
        guard !manager.screen.isStale(at: now) else { return nil }
        return manager.status?.visibleExpedition(at: now, receivedAt: manager.statusReceivedAt)
    }

    var body: some View {
        if let status = manager.status, let expedition, let peak = expedition.peak {
            TabView(selection: $page) {
                metrics(showSummit: true).tag(0)
                ScrollView {
                    VStack(spacing: 3) {
                        Button { page = 0 } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "chevron.left").font(.caption2.bold())
                                Text(status.paused ? "Paused" : status.phase).lineLimit(1)
                                Spacer(minLength: 2)
                                Text(Self.clock(status.secondsLeft(at: now) ?? 0, roundingUp: true))
                                    .monospacedDigit().lineLimit(1)
                            }
                            .font(.footnote.bold())
                            .foregroundStyle(status.paused ? WatchTheme.secondaryText : WatchTheme.text(status.style))
                            .frame(minHeight: 32).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Return to workout controls")
                        WatchExpeditionCard(peak: peak, expedition: expedition).equatable()
                    }
                }.tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onDisappear { page = 0 }
        } else {
            metrics(showSummit: false)
        }
    }

    private func metrics(showSummit: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                if let status = manager.status, !manager.screen.isStale(at: now) {
                    header(status)
                    Text(status.secondsLeft(at: now).map { Self.clock($0, roundingUp: true) }
                         ?? Self.clock(status.elapsed(at: now), roundingUp: false))
                        .font(.system(size: 46, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(status.paused ? WatchTheme.secondaryText : WatchTheme.primaryText)
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .accessibilityLabel(status.phaseSecondsLeft == nil ? "Time" : "Time left in this phase")
                    heartRateRow
                    if let target = status.target { targetRow(target) }
                    if let plan = status.plan, status.style != .done, manager.iPhoneInReach(at: now),
                       let left = status.secondsLeft(at: now), left > 0 {
                        let next = plan.next.map { "Next \($0)" } ?? "Finish"
                        ProgressView(value: plan.fraction(elapsed: status.elapsed(at: now)))
                            .progressViewStyle(.linear).tint(WatchTheme.dot(status.style))
                            .accessibilityLabel("Workout progress")
                        Text("\(plan.index)/\(plan.count) · \(next)")
                            .font(.caption2).monospacedDigit().foregroundStyle(WatchTheme.primaryText)
                            .lineLimit(2)
                            .accessibilityLabel("Phase \(plan.index) of \(plan.count). \(next)")
                    }
                    if status.phaseSecondsLeft != nil {
                        Text("\(Self.clock(status.elapsed(at: now), roundingUp: false)) elapsed")
                            .font(.footnote).foregroundStyle(WatchTheme.secondaryText)
                    }
                    if manager.screen.canControl(at: now) {
                        Button(status.paused ? "Resume" : "Pause") { manager.requestPause(!status.paused) }
                            .tint(WatchTheme.ember).padding(.top, 6)
                    } else if manager.screen.usingBackup && status.canPause {
                        Text("Controls on iPhone").font(.footnote).foregroundStyle(WatchTheme.secondaryText)
                    }
                    if showSummit {
                        Button { page = 1 } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "mountain.2.fill")
                                Text("Expedition")
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                            }
                            .font(.footnote.bold()).foregroundStyle(WatchTheme.emberText)
                            .frame(minHeight: 36).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("View your virtual summit and elevation gain")
                    }
                } else {
                    Text(manager.status == nil ? "Connecting to iPhone…" : "Reconnecting…")
                        .font(.headline).foregroundStyle(WatchTheme.secondaryText)
                    heartRateRow
                    if manager.screen.needsRefresh(at: now) {
                        Text("Keep EleRun open on iPhone.").font(.footnote).foregroundStyle(WatchTheme.secondaryText)
                        Button("Retry connection") { manager.refreshScreen(manual: true) }
                            .disabled(!manager.screen.canRetry(at: now)).tint(WatchTheme.ember)
                    }
                }
                if !manager.iPhoneInReach(at: now) {
                    Text("Check your workout on iPhone before ending here.")
                        .font(.footnote).foregroundStyle(WatchTheme.secondaryText).padding(.top, 6)
                    Button("End on watch", role: .destructive) { manager.end() }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func header(_ status: WatchLink.Status) -> some View {
        HStack(spacing: 6) {
            Circle().fill(WatchTheme.dot(status.style)).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(status.phase).font(.headline).foregroundStyle(WatchTheme.text(status.style)).lineLimit(1)
            Spacer(minLength: 4)
            if status.paused { Text("Paused").font(.footnote).foregroundStyle(WatchTheme.secondaryText) }
        }
    }

    private var currentReading: WatchLink.Reading? { manager.heartRate }
    private var readingIsStale: Bool { currentReading.map { now.timeIntervalSince($0.date) > staleAfter } ?? true }

    private var heartRateRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "heart.fill").font(.footnote).foregroundStyle(WatchTheme.ember).accessibilityHidden(true)
            Text(currentReading.map { "\(Int($0.bpm.rounded()))" } ?? "--")
                .font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                .foregroundStyle(WatchTheme.primaryText)
            Text("bpm").font(.footnote).foregroundStyle(WatchTheme.secondaryText)
        }
        .opacity(currentReading != nil && readingIsStale ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Heart rate")
        .accessibilityValue(currentReading.map { "\(Int($0.bpm.rounded())) beats per minute" + (readingIsStale ? ", over 30 seconds old" : "") } ?? "not available")
    }

    private func targetRow(_ target: WatchLink.Target) -> some View {
        let zone = readingIsStale ? nil : currentReading.map { HeartRateZone($0.bpm, lower: target.lower, upper: target.upper) }
        return (Text("\(target.lower)–\(target.upper) · ")
            + Text(zone?.title ?? "Waiting for a reading")
                .foregroundColor(zone == .within ? WatchTheme.positive : WatchTheme.primaryText))
            .font(.footnote).foregroundStyle(WatchTheme.secondaryText)
            .accessibilityLabel("Heart rate target")
            .accessibilityValue("\(target.lower) to \(target.upper) beats per minute, \((zone?.title ?? "waiting for a reading").lowercased())")
    }

    /// Time left rounds up and elapsed time down, as on iPhone.
    private static func clock(_ seconds: Double, roundingUp: Bool) -> String {
        let whole = Int(max(0, seconds).rounded(roundingUp ? .up : .down))
        return whole >= 3600
            ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60)
            : String(format: "%02d:%02d", whole / 60, whole % 60)
    }
}
