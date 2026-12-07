import SwiftUI

struct StepSevenRunnerReview: View {
    @State private var dark = false
    @State private var mid = false
    private var vault: RunnerVault {
        var vault = RunnerVault()
        for step in RunnerUnlockPath.all { vault.record(step) }
        vault.equipped[RunnerSlot.headwear.rawValue] = "headwear-visor"
        vault.equipped[RunnerSlot.eyewear.rawValue] = "eyewear-smoke"
        vault.equipped[RunnerSlot.finish.rawValue] = dark ? "finish-onyx" : "finish-stone"
        return vault
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Runner review · non-saving").font(.headline)
                Toggle("Onyx finish", isOn: $dark)
                Toggle("Mid-stride", isOn: $mid)
                ForEach(RunnerBody.allCases) { body in
                    Text(body.title)
                    RunnerAvatar(vault: vault, phase: mid ? 0.40 : 0.09, animated: false, glow: RunStyle.orange, bodyChoice: body)
                        .frame(height: 250)
                    RunnerAvatar(vault: vault, phase: mid ? 0.40 : 0.09, animated: false, glow: RunStyle.orange, bodyChoice: body)
                        .frame(width: 44, height: 44)
                }
            }.padding(.horizontal, 20)
        }.background(.black)
    }
}
