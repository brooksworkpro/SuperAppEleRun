import SwiftUI

struct RunnerStage: View {
    @Environment(EleRunStore.self) private var store
    private var bodyColor: Color { RunnerCollectible.color(store.preferences.runnerColor) }
    private var glowColor: Color { RunnerCollectible.color(store.preferences.appTheme) }
    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            ZStack {
                mascot(size: size * 0.94)
                Capsule().fill(glowColor.opacity(0.45))
                    .frame(width: size * 0.23, height: 1)
                    .shadow(color: glowColor.opacity(0.18), radius: 5)
                    .offset(y: size * 0.45)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.accessibilityLabel("Your \(store.preferences.runnerColor.lowercased()) runner, wearing \(store.preferences.headwear.lowercased())")
    }
    private func mascot(size: Double) -> some View {
        ZStack {
            Image("runner-mascot").resizable().scaledToFit().colorMultiply(bodyColor).saturation(0.65)
            if store.preferences.headwear != "Nothing" {
                headwear.frame(width: size * 0.27, height: size * 0.065).position(x: size * 0.53, y: size * 0.17)
            }
            if store.preferences.eyewear != "Nothing" {
                Image(systemName: "eyeglasses").font(.system(size: size * 0.105, weight: .bold))
                    .foregroundStyle(store.preferences.eyewear == "Aviators" ? .yellow : .black)
                    .position(x: size * 0.635, y: size * 0.255)
            }
        }.frame(width: size, height: size)
    }
    @ViewBuilder private var headwear: some View {
        if store.preferences.headwear == "Crown" {
            Image(systemName: "crown.fill").resizable().scaledToFit().foregroundStyle(.yellow).offset(y: -8)
        } else {
            Capsule().fill(.white).overlay(Capsule().fill(store.preferences.headwear == "Mint headband" ? RunStyle.green : RunStyle.orange).padding(.vertical, 4))
        }
    }
}

struct RunnerCollectible: Identifiable {
    let name: String
    let symbol: String
    let level: Int
    var id: String { name }
    static func color(_ name: String) -> Color {
        switch name {
        case "Ember": RunStyle.orange
        case "Sunrise", "Gold": Color(red: 1, green: 0.70, blue: 0.17)
        case "Ocean": Color(red: 0.2, green: 0.58, blue: 0.90)
        case "Mint", "Mint headband", "Forest": RunStyle.green
        case "Rose": Color(red: 0.89, green: 0.32, blue: 0.5)
        case "Violet", "Twilight": RunStyle.purple
        default: Color(white: 0.88)
        }
    }
    static let colors = [RunnerCollectible(name: "Stone", symbol: "circle.fill", level: 1),
        RunnerCollectible(name: "Ember", symbol: "circle.fill", level: 1), RunnerCollectible(name: "Ocean", symbol: "circle.fill", level: 6),
        RunnerCollectible(name: "Mint", symbol: "circle.fill", level: 9), RunnerCollectible(name: "Rose", symbol: "circle.fill", level: 12),
        RunnerCollectible(name: "Violet", symbol: "circle.fill", level: 15), RunnerCollectible(name: "Gold", symbol: "circle.fill", level: 22)]
    static let headwear = [RunnerCollectible(name: "Nothing", symbol: "circle.slash", level: 1),
        RunnerCollectible(name: "Mint headband", symbol: "circle.dashed", level: 1), RunnerCollectible(name: "Sweatband", symbol: "line.3.horizontal", level: 1),
        RunnerCollectible(name: "Crown", symbol: "crown.fill", level: 25)]
    static let eyewear = [RunnerCollectible(name: "Nothing", symbol: "circle.slash", level: 1),
        RunnerCollectible(name: "Aviators", symbol: "eyeglasses", level: 1), RunnerCollectible(name: "Sport shades", symbol: "eyeglasses", level: 10)]
    static let glows = [RunnerCollectible(name: "Ember", symbol: "sparkles", level: 1), RunnerCollectible(name: "Sunrise", symbol: "sunrise.fill", level: 1),
        RunnerCollectible(name: "Ocean", symbol: "water.waves", level: 6), RunnerCollectible(name: "Forest", symbol: "leaf.fill", level: 10),
        RunnerCollectible(name: "Rose", symbol: "heart.fill", level: 15), RunnerCollectible(name: "Twilight", symbol: "moon.stars.fill", level: 20)]
}
