import SwiftUI

enum RunnerBody: String, Codable, CaseIterable, Identifiable {
    case female, male
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    static func following(_ group: ReferenceSex) -> RunnerBody { group == .female ? .female : .male }
}

/// Angles are degrees from down; children add their parent's angle.
struct RunnerMotion {
    struct Limb { var upper: Double; var lower: Double; var foot: Double = 0 }
    var nearArm: Limb
    var farArm: Limb
    var nearLeg: Limb
    var farLeg: Limb
    var bob: Double
    var lean: Double
    var ponytail: Double
    var shadow: Double
    static let still = 0.09

    static func duration(_ pose: String) -> Double {
        pose == "jog" ? 0.9 : pose == "sprint" ? 0.58 : 0.72
    }

    /// A run lasts about five seconds: whole strides, then a last one that slows to a stop.
    static func runLength(_ pose: String) -> Double {
        let stride = duration(pose)
        return (max(1, floor(5 / stride)) + 0.5) * stride
    }

    /// Where a run is after `elapsed` seconds: full speed, then the last stride eases out and
    /// stops exactly on the still pose. `ending` goes from 0 to 1 over that last stride.
    static func run(_ elapsed: Double, pose: String) -> (phase: Double, ending: Double) {
        let stride = duration(pose), length = runLength(pose), cruise = length - stride
        let t = min(max(0, elapsed), length)
        guard t > cruise else { return (still + t / stride, 0) }
        let u = (t - cruise) / stride
        // Speed falls linearly to zero, covering half a stride; the run ends on a whole stride.
        return (still + cruise / stride + u - u * u / 2, u)
    }

    static func frame(_ phase: Double, pose: String) -> RunnerMotion {
        let p = phase - floor(phase)
        let twice = (1 - cos(p * 4 * .pi)) / 2
        var result = RunnerMotion(nearArm: arm(p), farArm: arm((p + 0.5).truncatingRemainder(dividingBy: 1)),
                                  nearLeg: leg(p), farLeg: leg((p + 0.5).truncatingRemainder(dividingBy: 1)),
                                  bob: 1 - 4 * twice, lean: 0, ponytail: -10 + 24 * twice, shadow: 1 - 0.12 * twice)
        if pose == "victory" || pose == "wave" {
            let sway = sin((p - still) * 2 * .pi) * 4
            result.nearLeg = Limb(upper: 0, lower: 0, foot: 0)
            result.farLeg = Limb(upper: 0, lower: 0, foot: 0)
            result.nearArm = pose == "victory" ? Limb(upper: -145 + sway, lower: -5) : Limb(upper: -140, lower: -35 + sway * 5)
            result.farArm = pose == "victory" ? Limb(upper: 145 + sway, lower: 5) : Limb(upper: 8, lower: -12)
            result.bob = 0; result.lean = 0; result.ponytail = 0; result.shadow = 1
        } else if pose == "jog" || pose == "sprint" {
            let scale = pose == "jog" ? 0.65 : 1.15
            result.nearLeg.upper *= scale; result.farLeg.upper *= scale
            result.nearLeg.lower *= scale; result.farLeg.lower *= scale
            result.nearArm.upper *= scale; result.farArm.upper *= scale
            result.bob *= pose == "jog" ? 0.6 : 1
            result.lean = pose == "jog" ? -3 : 6
        }
        return result
    }

    private static func leg(_ p: Double) -> Limb {
        Limb(upper: sample(p, [(0,-32),(0.15,-18),(0.40,14),(0.55,30),(0.75,5),(1,-32)]),
             lower: sample(p, [(0,8),(0.15,18),(0.40,14),(0.55,40),(0.75,105),(0.90,45),(1,8)]),
             foot: sample(p, [(0,-18),(0.15,-6),(0.40,6),(0.55,30),(0.75,20),(1,-18)]))
    }
    private static func arm(_ p: Double) -> Limb {
        Limb(upper: sample(p, [(0,40),(0.5,-45),(1,40)], eased: true),
             lower: sample(p, [(0,-70),(0.5,-100),(1,-70)], eased: true))
    }
    private static func sample(_ p: Double, _ keys: [(Double,Double)], eased: Bool = false) -> Double {
        for i in 1..<keys.count where p <= keys[i].0 {
            let a = keys[i - 1], b = keys[i]
            let t = (p - a.0) / (b.0 - a.0)
            let blend = eased ? (1 - cos(t * .pi)) / 2 : t
            return a.1 + (b.1 - a.1) * blend
        }
        return keys.last!.1
    }
}
