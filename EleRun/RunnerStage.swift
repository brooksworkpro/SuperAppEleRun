import SwiftUI

struct RunnerStage: View {
    @Environment(EleRunStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    var preview: RunnerReward? = nil
    var pose: String? = nil
    var animated = true
    var colors: [String: UInt32]? = nil
    var bodyChoice: RunnerBody? = nil
    var looping = false
    var playbackPaused = false
    var interactive = false
    var accent: Color? = nil
    @State private var visible = false
    @State private var started: Date?
    @State private var runID = UUID()
    /// The look the last run played since the screen opened; scrolling back or unrelated saved
    /// changes don't replay it.
    @State private var playedLook: RunnerLook?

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

    var body: some View {
        // One snapshot per update: frames draw from these values and never read the store.
        let vault = loadout
        let figure = resolvedBody
        let look = RunnerLook(vault: vault, pose: pose ?? vault.currentPose, body: figure)
        artwork(vault, figure: figure, pose: look.pose)
            .contentShape(Rectangle())
            // Opening the screen plays the runner once: now, or when first scrolled into view if it
            // appears off screen (hence after the first layout).
            .onAppear { visible = true; playedLook = nil; Task { playIfNew(look) } }
            .onDisappear { visible = false; started = nil }
            .onGeometryChange(for: Bool.self) { proxy in
                guard let viewport = proxy.bounds(of: .scrollView) else { return true }
                return viewport.intersects(CGRect(origin: .zero, size: proxy.size))
            } action: { showing in
                visible = showing
                if showing { playIfNew(look) } else { started = nil }
            }
            // Only a new look (gear, colors, pose or body) starts the run again.
            .onChange(of: look) { play(look) }
            .onChange(of: scenePhase) { if scenePhase == .active { playIfNew(look) } else { started = nil } }
            .onChange(of: reduceMotion) { playIfNew(look) }
            .onChange(of: playbackPaused) { play(look) }
            .gesture(TapGesture().onEnded { play(look) }, including: interactive ? .all : .none)
            .allowsHitTesting(interactive)
            .task(id: runID) {
                guard started != nil, !looping else { return }
                // A moment past the end, so the last frames show the settled pose.
                do { try await Task.sleep(for: .seconds(RunnerMotion.runLength(look.pose) + 0.1)) } catch { return }
                started = nil
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your runner, \(figure.rawValue), wearing your selected gear.")
            .accessibilityValue(moving ? "Running illustration" : "Still illustration")
            .accessibilityActions {
                if interactive { Button("Play animation") { play(look) } }
            }
    }

    @ViewBuilder private func artwork(_ vault: RunnerVault, figure: RunnerBody, pose current: String) -> some View {
        if moving, let started {
            let looping = looping, cycle = RunnerMotion.duration(current)
            // Runs at the display's rate.
            TimelineView(.animation) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(started))
                let run = looping ? (phase: RunnerMotion.still + elapsed / cycle, ending: 0.0) : RunnerMotion.run(elapsed, pose: current)
                avatar(vault, figure: figure, phase: run.phase, ending: run.ending, moving: true)
            }
        } else { avatar(vault, figure: figure, phase: RunnerMotion.still, ending: 0, moving: false, stillLines: animated && reduceMotion) }
    }
    private func avatar(_ vault: RunnerVault, figure: RunnerBody, phase: Double, ending: Double, moving: Bool, stillLines: Bool = false) -> some View {
        RunnerAvatar(vault: vault, phase: phase, animated: moving, glow: accent ?? RunStyle.orange,
                     pose: pose, bodyChoice: figure, accent: accent, ending: ending, stillLines: stillLines)
    }
    /// Starts the run once for each look; a looping stage resumes whenever it is stopped.
    private func playIfNew(_ look: RunnerLook) {
        if looping ? started == nil : playedLook != look { play(look) }
    }
    private func play(_ look: RunnerLook) {
        guard animated, visible, scenePhase == .active, !reduceMotion, !playbackPaused else { started = nil; return }
        started = Date(); runID = UUID(); playedLook = look
    }
}

/// What a run shows: the gear and colors in every slot, the pose and the body.
struct RunnerLook: Equatable {
    let gear: [String]
    let colors: [UInt32]
    let picked: [UInt32?]
    let pose: String
    let body: RunnerBody

    init(vault: RunnerVault, pose: String, body: RunnerBody) {
        gear = RunnerSlot.allCases.map { vault.selection($0).id }
        colors = RunnerSlot.allCases.map { vault.colorHex($0) }
        // A picked color can equal the gear's own and still change the starter trail's lines.
        picked = RunnerSlot.allCases.map { vault.chosenColorHex($0) }
        self.pose = pose
        self.body = body
    }
}
