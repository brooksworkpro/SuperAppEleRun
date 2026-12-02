import SwiftUI
import UIKit

struct RunnerSolidColor: Identifiable {
    let id: String
    let name: String
    let palette: String
    let hex: UInt32
    var color: Color { Color(hex: hex) }

    static let all: [RunnerSolidColor] = [
        .init(id: "finish-stone", name: "Stone", palette: "Stone", hex: 0x8E8E93),
        .init(id: "finish-ember", name: "Ember", palette: "Ember", hex: 0xFF5A1F),
        .init(id: "finish-moss", name: "Mint", palette: "Moss", hex: 0x34C98A),
        .init(id: "finish-cobalt", name: "Ocean", palette: "Cobalt", hex: 0x247BDA),
        .init(id: "finish-gold", name: "Gold", palette: "Champagne", hex: 0xD4AA52),
        .init(id: "finish-onyx", name: "Onyx", palette: "Obsidian", hex: 0x151921),
        .init(id: "finish-glacier", name: "Glacier", palette: "Glacier", hex: 0x86D7E5),
        .init(id: "finish-rose", name: "Rose", palette: "Copper", hex: 0xE96D9E),
        .init(id: "finish-prism", name: "Violet", palette: "Amethyst", hex: 0x9772E8),
        .init(id: "finish-silver", name: "Silver", palette: "Titanium", hex: 0xB6C4D4),
        .init(id: "finish-porcelain", name: "Porcelain", palette: "Porcelain", hex: 0xF4F3E9),
        .init(id: "finish-red", name: "Cherry", palette: "Cherry", hex: 0xD9404C)
    ]
}

enum RunnerPalette {
    static func hex(_ name: String) -> UInt32 {
        let canonical = name == "Graphite" ? "Obsidian" : name == "Slate" ? "Stone" : name
        return RunnerSolidColor.all.first { $0.palette == canonical }?.hex ?? 0x8E8E93
    }
    static func color(_ name: String) -> UIColor { UIColor(Color(hex: hex(name))) }
}

extension RunnerVault {
    func colorHex(_ slot: RunnerSlot) -> UInt32 {
        if let hex = gearColors?[slot.rawValue] {
            let solid = RunnerSolidColor.all.first { $0.hex == hex }
            if ownsColorWheel || solid.map({ $0.id == "finish-stone" || hasUnlocked($0.id) }) == true { return hex }
        }
        return RunnerPalette.hex(selection(slot).palette)
    }
    func color(_ slot: RunnerSlot) -> Color { Color(hex: colorHex(slot)) }
}
