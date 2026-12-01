import RealityKit
import UIKit
import simd

@MainActor final class RunnerAvatar {
    let root = Entity()
    let hips = Entity()
    let torso = Entity()
    let head = Entity()
    var thighs: [Entity] = []
    var knees: [Entity] = []
    var shoulders: [Entity] = []
    var elbows: [Entity] = []
    var feet: [Entity] = []
    var hands: [ModelEntity] = []
    var traces: [Entity] = []
    let effect: RunnerReward
    private let skin: PhysicallyBasedMaterial
    private let fabric: PhysicallyBasedMaterial
    private let trim: PhysicallyBasedMaterial
    private let vault: RunnerVault

    init(vault: RunnerVault) {
        self.vault = vault
        let finish = vault.selection(.finish)
        let suit = vault.selection(.suit)
        effect = vault.selection(.effect)
        skin = RunnerGeometry.material(RunnerPalette.color(finish.palette), metal: finish.design == 2 ? 0.75 : 0.22,
                                       roughness: finish.design == 0 ? 0.38 : 0.28)
        let suitColor = suit.design == 4 ? RunnerPalette.color(suit.palette) : RunnerPalette.color("Graphite")
        fabric = RunnerGeometry.material(suitColor, metal: 0.05, roughness: 0.65)
        trim = RunnerGeometry.material(RunnerPalette.color(suit.palette), metal: 0.4, roughness: 0.3)
        root.addChild(hips)
        hips.position.y = 0.99
        hips.addChild(torso)
        buildBody()
        buildLegs()
        buildArms()
        RunnerEquipment.dress(self, vault: vault)
        buildEffects()
        pose(time: 0.17, moving: false)
    }

    private func buildBody() {
        RunnerGeometry.surface(torso, at: .zero, rings: [
            [-0.08, 0.01, 0.01], [-0.06, 0.15, 0.11], [0.06, 0.165, 0.115],
            [0.18, 0.14, 0.105], [0.30, 0.175, 0.12], [0.44, 0.218, 0.13],
            [0.51, 0.22, 0.105], [0.56, 0.16, 0.085], [0.58, 0.065, 0.06], [0.59, 0.01, 0.01]
        ], material: fabric)
        RunnerGeometry.ellipsoid(torso, at: [0, 0.615, 0], size: [0.055, 0.095, 0.055], material: skin)
        torso.addChild(head)
        head.position = [0, 0.79, 0.015]
        RunnerGeometry.ellipsoid(head, at: .zero, size: [0.116, 0.154, 0.116], material: skin)
        RunnerGeometry.ellipsoid(head, at: [0, -0.05, 0.042], size: [0.082, 0.087, 0.092], material: skin)
        // A deliberately faceless, sculptural character; the silhouette and materials do the work.
        let suit = vault.selection(.suit)
        if suit.design > 0 {
            for x: Float in [-0.145, 0.145] {
                let seam = RunnerGeometry.box(torso, at: [x, 0.31, 0.103], size: [0.012, 0.30, 0.016], material: trim, radius: 0.004)
                seam.orientation = simd_quatf(angle: x < 0 ? -0.12 : 0.12, axis: [0, 0, 1])
            }
            RunnerGeometry.box(torso, at: [0, 0.49, 0.114], size: [0.045, 0.012, 0.009], material: trim, radius: 0.003)
        }
        if suit.design == 3 {
            RunnerGeometry.box(torso, at: [0, 0.31, 0.127], size: [0.009, 0.43, 0.013], material: trim, radius: 0.003)
            RunnerGeometry.band(torso, at: [0, 0.56, 0], radius: 0.075, thickness: 0.012, material: fabric)
        }
        RunnerGeometry.band(torso, at: [0, 0.07, 0], radius: 0.16, thickness: 0.009, material: trim, depth: 0.73)
    }

    private func buildLegs() {
        for side: Float in [-1, 1] {
            let thigh = RunnerGeometry.joint(hips, at: [side * 0.095, 0, 0])
            RunnerGeometry.surface(thigh, at: .zero, rings: [
                [-0.41, 0.047, 0.05], [-0.34, 0.061, 0.064], [-0.20, 0.085, 0.082],
                [-0.07, 0.091, 0.089], [0, 0.04, 0.04]
            ], material: skin)
            RunnerGeometry.surface(thigh, at: .zero, rings: [
                [-0.19, 0.083, 0.083], [-0.14, 0.089, 0.087], [-0.03, 0.099, 0.098], [0.025, 0.068, 0.065]
            ], material: fabric)
            let knee = RunnerGeometry.joint(thigh, at: [0, -0.41, 0])
            RunnerGeometry.ellipsoid(knee, at: .zero, size: [0.048, 0.054, 0.052], material: skin)
            RunnerGeometry.surface(knee, at: .zero, rings: [
                [-0.41, 0.027, 0.031], [-0.33, 0.031, 0.039], [-0.18, 0.057, 0.064],
                [-0.09, 0.058, 0.06], [0, 0.044, 0.046]
            ], material: skin)
            let foot = RunnerGeometry.joint(knee, at: [0, -0.405, 0.015])
            thighs.append(thigh)
            knees.append(knee)
            feet.append(foot)
        }
    }

    private func buildArms() {
        let design = vault.selection(.suit).design
        for side: Float in [-1, 1] {
            let shoulder = RunnerGeometry.joint(torso, at: [side * 0.232, 0.49, 0])
            RunnerGeometry.ellipsoid(shoulder, at: [0, -0.035, 0], size: [0.067, 0.091, 0.07], material: skin)
            RunnerGeometry.surface(shoulder, at: .zero, rings: [
                [-0.285, 0.036, 0.038], [-0.20, 0.047, 0.05], [-0.09, 0.06, 0.06], [0, 0.045, 0.045]
            ], material: skin)
            let elbow = RunnerGeometry.joint(shoulder, at: [0, -0.285, 0])
            RunnerGeometry.surface(elbow, at: .zero, rings: [
                [-0.265, 0.026, 0.031], [-0.19, 0.034, 0.04], [-0.08, 0.044, 0.046], [0, 0.036, 0.038]
            ], material: skin)
            if design == 2 || design == 3 {
                RunnerGeometry.ellipsoid(shoulder, at: [0, -0.115, 0], size: [0.067, 0.18, 0.069], material: fabric)
                RunnerGeometry.ellipsoid(elbow, at: [0, -0.12, 0], size: [0.045, 0.15, 0.048], material: fabric)
                RunnerGeometry.band(elbow, at: [0, -0.24, 0], radius: 0.033, thickness: 0.006, material: trim)
            }
            let hand = RunnerGeometry.ellipsoid(elbow, at: [0, -0.29, 0.012], size: [0.036, 0.055, 0.038], material: skin)
            shoulder.orientation = simd_quatf(angle: side * -0.09, axis: [0, 0, 1])
            shoulders.append(shoulder)
            elbows.append(elbow)
            hands.append(hand)
        }
    }

    private func buildEffects() {
        guard effect.design > 0 else { return }
        let color = RunnerPalette.color(effect.palette)
        let material = UnlitMaterial(color: color.withAlphaComponent(0.55))
        let count = effect.design == 5 ? 8 : (effect.design == 3 ? 4 : 3)
        for i in 0..<count {
            let node: ModelEntity
            if effect.design == 4 {
                node = RunnerGeometry.band(root, at: [0, 0.06, -0.2], radius: 0.18, thickness: 0.004, material: material)
            } else {
                node = RunnerGeometry.ellipsoid(root, at: [0, 0.1, 0], size: [0.006, 0.006, 0.12], material: material)
            }
            node.name = "Motion signature \(i)"
            traces.append(node)
        }
    }

    func pose(time: Double, moving: Bool) {
        let t = Float(time) * 2 * Float.pi / 0.88
        hips.position.y = 1.025 + (moving ? 0.032 * cos(2 * t) : 0)
        torso.orientation = simd_quatf(angle: 0.10, axis: [1, 0, 0]) * simd_quatf(angle: sin(t) * 0.06, axis: [0, 1, 0])
        head.orientation = simd_quatf(angle: -0.07, axis: [1, 0, 0])
        for i in 0..<2 {
            let phase = t + Float(i) * .pi
            let swing = sin(phase)
            thighs[i].orientation = simd_quatf(angle: -0.18 - swing * 0.65, axis: [1, 0, 0])
            knees[i].orientation = simd_quatf(angle: 0.38 + max(0, -cos(phase)) * 1.25, axis: [1, 0, 0])
            feet[i].orientation = simd_quatf(angle: -0.16 - max(0, -swing) * 0.35, axis: [1, 0, 0])
            shoulders[i].orientation = simd_quatf(angle: 0.10 + swing * 0.60, axis: [1, 0, 0])
                * simd_quatf(angle: i == 0 ? -0.10 : 0.10, axis: [0, 0, 1])
            elbows[i].orientation = simd_quatf(angle: -1.25 + swing * 0.18, axis: [1, 0, 0])
        }
        for (i, trace) in traces.enumerated() {
            trace.isEnabled = moving
            let phase = (Float(time) * 1.6 + Float(i) / Float(traces.count)).truncatingRemainder(dividingBy: 1)
            trace.position = [i.isMultiple(of: 2) ? -0.14 : 0.14, 0.08 + (effect.design == 2 ? phase * 0.18 : 0), -phase * 1.0]
            if effect.design == 4 { trace.scale = SIMD3(repeating: 0.4 + phase * 1.8) }
            else { trace.scale = [1, 1, 0.5 + phase] }
        }
    }
}
