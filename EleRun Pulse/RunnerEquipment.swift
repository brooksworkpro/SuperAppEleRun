import RealityKit
import UIKit
import simd

@MainActor enum RunnerEquipment {
    static func dress(_ avatar: RunnerAvatar, vault: RunnerVault) {
        shoes(avatar, item: vault.selection(.shoes))
        headwear(avatar.head, item: vault.selection(.headwear))
        eyewear(avatar.head, item: vault.selection(.eyewear))
        equipment(avatar, item: vault.selection(.accessory))
    }

    private static func shoes(_ avatar: RunnerAvatar, item: RunnerReward) {
        let upper = RunnerGeometry.material(RunnerPalette.color(item.palette), metal: item.design == 4 ? 0.6 : 0.1, roughness: 0.4)
        let sole = RunnerGeometry.material(RunnerPalette.color(item.design == 0 ? "Slate" : "Porcelain"), roughness: 0.6)
        let carbon = RunnerGeometry.material(RunnerPalette.color("Obsidian"), metal: 0.4)
        for foot in avatar.feet {
            let height: Float = item.design >= 3 ? 0.067 : 0.043
            let length: Float = item.design == 2 ? 0.27 : 0.25
            RunnerGeometry.box(foot, at: [0, -0.015, 0.05], size: [0.115, height, length], material: sole, radius: 0.018)
            RunnerGeometry.ellipsoid(foot, at: [0, 0.027, 0.055], size: [0.058, 0.053, length * 0.48], material: upper)
            if item.design >= 3 {
                RunnerGeometry.box(foot, at: [0, -0.016, 0.055], size: [0.119, 0.009, length * 0.94], material: carbon, radius: 0.004)
                RunnerGeometry.box(foot, at: [0, 0.006, -0.07], size: [0.095, 0.08, 0.035], material: upper)
            }
            if item.design == 2 {
                for z: Float in [-0.035, 0.015, 0.065, 0.115] {
                    RunnerGeometry.box(foot, at: [0, -0.044, z], size: [0.106, 0.014, 0.02], material: carbon, radius: 0.003)
                }
            }
            for z: Float in [0.01, 0.033, 0.056] {
                RunnerGeometry.box(foot, at: [0, 0.072, z], size: [0.063, 0.007, 0.007], material: sole, radius: 0.002)
            }
        }
    }

    private static func headwear(_ head: Entity, item: RunnerReward) {
        guard item.design > 0 else { return }
        let material = RunnerGeometry.material(RunnerPalette.color(item.palette), metal: item.design == 5 ? 0.7 : 0.1)
        if item.design == 1 || item.design == 5 {
            RunnerGeometry.band(head, at: [0, 0.055, 0], radius: 0.111, thickness: item.design == 5 ? 0.008 : 0.014, material: material)
            if item.design == 5 {
                for x: Float in [-0.065, -0.035, 0, 0.035, 0.065] {
                    let detail = RunnerGeometry.box(head, at: [x, 0.066, 0.104], size: [0.014, 0.032, 0.008], material: material, radius: 0.003)
                    detail.orientation = simd_quatf(angle: x * -3, axis: [0, 0, 1])
                }
            }
        } else {
            RunnerGeometry.band(head, at: [0, 0.063, 0], radius: 0.112, thickness: 0.013, material: material)
            if item.design == 3 || item.design == 4 {
                RunnerGeometry.surface(head, at: .zero, rings: [
                    [0.06, 0.116, 0.116], [0.11, 0.10, 0.10], [0.15, 0.055, 0.055], [0.17, 0.001, 0.001]
                ], material: material)
            }
            if item.design != 4 {
                let brim = RunnerGeometry.box(head, at: [0, 0.062, 0.135], size: [0.23, 0.014, 0.14], material: material, radius: 0.006)
                brim.orientation = simd_quatf(angle: 0.1, axis: [1, 0, 0])
            }
        }
    }

    private static func eyewear(_ head: Entity, item: RunnerReward) {
        guard item.design > 0 else { return }
        let frame = RunnerGeometry.material(RunnerPalette.color("Obsidian"), metal: 0.4, roughness: 0.24)
        let lens = RunnerGeometry.material(RunnerPalette.color(item.palette), metal: 0.8, roughness: 0.12)
        let y: Float = 0.012
        if item.design == 3 {
            RunnerGeometry.box(head, at: [0, y, 0.106], size: [0.226, 0.066, 0.055], material: frame, radius: 0.026)
            RunnerGeometry.box(head, at: [0, y + 0.002, 0.134], size: [0.206, 0.048, 0.014], material: lens, radius: 0.014)
        } else {
            for x: Float in [-0.057, 0.057] {
                RunnerGeometry.box(head, at: [x, y, 0.111], size: [0.108, item.design == 2 ? 0.041 : 0.053, 0.04], material: frame, radius: 0.016)
                RunnerGeometry.box(head, at: [x, y + 0.002, 0.134], size: [0.095, 0.035, 0.01], material: lens, radius: 0.004)
            }
            RunnerGeometry.box(head, at: [0, y + 0.009, 0.123], size: [0.036, 0.008, 0.013], material: frame, radius: 0.003)
        }
        for x: Float in [-0.111, 0.111] {
            RunnerGeometry.box(head, at: [x, y + 0.012, 0.025], size: [0.009, 0.012, 0.16], material: frame, radius: 0.004)
        }
    }

    private static func equipment(_ avatar: RunnerAvatar, item: RunnerReward) {
        guard item.design > 0 else { return }
        let material = RunnerGeometry.material(RunnerPalette.color(item.palette), metal: item.design == 1 ? 0.7 : 0.1)
        let black = RunnerGeometry.material(RunnerPalette.color("Obsidian"), roughness: 0.6)
        switch item.design {
        case 1:
            let arm = avatar.elbows[0]
            RunnerGeometry.band(arm, at: [0, -0.205, 0], radius: 0.038, thickness: 0.009, material: black)
            RunnerGeometry.box(arm, at: [-0.033, -0.205, 0.015], size: [0.025, 0.063, 0.057], material: material, radius: 0.009)
            RunnerGeometry.box(arm, at: [-0.047, -0.205, 0.015], size: [0.003, 0.046, 0.04], material: black, radius: 0.001)
        case 2:
            RunnerGeometry.band(avatar.torso, at: [0, 0.10, 0], radius: 0.168, thickness: 0.018, material: material, depth: 0.72)
            RunnerGeometry.box(avatar.torso, at: [0, 0.10, 0.132], size: [0.14, 0.065, 0.035], material: material)
        case 3:
            for arm in avatar.elbows {
                for y: Float in [-0.18, -0.20, -0.22, -0.24] {
                    RunnerGeometry.band(arm, at: [0, y, 0], radius: 0.035, thickness: 0.007, material: material)
                }
            }
        case 4:
            for hand in avatar.hands { hand.model?.materials = [material] }
        default:
            for x: Float in [-0.126, 0.126] {
                RunnerGeometry.box(avatar.torso, at: [x, 0.34, 0.118], size: [0.065, 0.31, 0.045], material: material, radius: 0.021)
            }
            RunnerGeometry.box(avatar.torso, at: [0, 0.34, 0.14], size: [0.25, 0.02, 0.016], material: black, radius: 0.003)
            if item.design == 6 {
                RunnerGeometry.box(avatar.torso, at: [0, 0.34, -0.15], size: [0.24, 0.35, 0.095], material: material, radius: 0.03)
            }
        }
    }
}
