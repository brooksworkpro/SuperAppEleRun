import SwiftUI

struct RunnerStage: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.reviewReduceMotion) private var reviewReduceMotion
    private var reduceMotion: Bool { reviewReduceMotion ?? systemReduceMotion }
    @Environment(\.scenePhase) private var scenePhase
    var preview: RunnerReward? = nil
    var pose: String? = nil
    var animated = true
    var colors: [String: UInt32]? = nil
    var bodyChoice: RunnerBody? = nil
    var looping = false
    var playbackPaused = false
    var interactive = false
    @State private var visible = false
    @State private var started: Date?
    @State private var runID = UUID()

    private var resolvedBody: RunnerBody { bodyChoice ?? store.runnerBody }
    private var loadout: RunnerVault {
        var vault = store.runnerVault
        if let preview {
            vault.equipped[preview.slot.rawValue] = preview.id
            vault.gearColors?[preview.slot.rawValue] = nil
            // Preview ownership is a throwaway value; no step is saved or equipped.
            if let step = RunnerUnlockPath.step(preview.id) {
                for earlier in RunnerUnlockPath.all.prefix(step.number) { vault.record(earlier) }
            } else if !vault.earned.contains(preview.id) { vault.earned.append(preview.id) }
        }
        if let colors { vault.gearColors = (vault.gearColors ?? [:]).merging(colors) { _, new in new } }
        return vault
    }
    private var moving: Bool { started != nil && animated && visible && scenePhase == .active && !reduceMotion && !playbackPaused }
    private var cycle: Double { RunnerMotion.duration(pose ?? loadout.currentPose) }
    private var duration: Double { floor(5 / cycle) * cycle }

    var body: some View {
        artwork
            .contentShape(Rectangle())
            .onAppear { visible = true; play() }
            .onDisappear { visible = false; started = nil }
            .onGeometryChange(for: Bool.self) { proxy in
                guard let viewport = proxy.bounds(of: .scrollView) else { return true }
                return viewport.intersects(CGRect(origin: .zero, size: proxy.size))
            } action: { showing in
                visible = showing
                if showing { play() } else { started = nil }
            }
            .onChange(of: loadout) { play() }
            .onChange(of: pose) { play() }
            .onChange(of: resolvedBody) { play() }
            .onChange(of: scenePhase) { if scenePhase == .active { play() } else { started = nil } }
            .onChange(of: reduceMotion) { play() }
            .onChange(of: playbackPaused) { play() }
            .gesture(TapGesture().onEnded { play() }, including: interactive ? .all : .none)
            .allowsHitTesting(interactive)
            .task(id: runID) {
                guard started != nil, !looping else { return }
                do { try await Task.sleep(for: .seconds(duration)) } catch { return }
                started = nil
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your runner, \(resolvedBody.rawValue), wearing your selected gear.")
            .accessibilityValue(moving ? "Running illustration" : "Still illustration")
            .accessibilityActions {
                if interactive { Button("Play animation") { play() } }
            }
    }

    @ViewBuilder private var artwork: some View {
        if moving, let started {
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(started))
                let p = RunnerMotion.still + (looping ? elapsed : min(elapsed, duration)) / cycle
                avatar(p, moving: true)
            }
        } else { avatar(RunnerMotion.still, moving: false) }
    }
    private func avatar(_ p: Double, moving: Bool) -> some View {
        RunnerAvatar(vault: loadout, phase: p, animated: moving, glow: RunStyle.orange, pose: pose, bodyChoice: resolvedBody)
    }
    private func play() {
        guard animated, visible, scenePhase == .active, !reduceMotion, !playbackPaused else { started = nil; return }
        started = Date(); runID = UUID()
    }
}
