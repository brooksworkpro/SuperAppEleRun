import SwiftUI
import UIKit

enum RunnerPalette {
    static func color(_ name: String) -> UIColor {
        switch name {
        case "Graphite": UIColor(red: 0.12, green: 0.15, blue: 0.19, alpha: 1)
        case "Obsidian": UIColor(red: 0.045, green: 0.055, blue: 0.075, alpha: 1)
        case "Stone": UIColor(red: 0.67, green: 0.70, blue: 0.72, alpha: 1)
        case "Slate": UIColor(red: 0.28, green: 0.36, blue: 0.43, alpha: 1)
        case "Ember": UIColor(red: 0.98, green: 0.29, blue: 0.10, alpha: 1)
        case "Glacier": UIColor(red: 0.56, green: 0.78, blue: 0.82, alpha: 1)
        case "Cobalt": UIColor(red: 0.14, green: 0.35, blue: 0.74, alpha: 1)
        case "Moss": UIColor(red: 0.32, green: 0.51, blue: 0.43, alpha: 1)
        case "Amethyst": UIColor(red: 0.48, green: 0.35, blue: 0.65, alpha: 1)
        case "Copper": UIColor(red: 0.72, green: 0.40, blue: 0.29, alpha: 1)
        case "Titanium": UIColor(red: 0.63, green: 0.70, blue: 0.77, alpha: 1)
        case "Champagne": UIColor(red: 0.81, green: 0.66, blue: 0.43, alpha: 1)
        case "Porcelain": UIColor(red: 0.88, green: 0.90, blue: 0.88, alpha: 1)
        default: UIColor.lightGray
        }
    }
}
