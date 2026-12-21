import SwiftUI

/// Isolate the short sky animation from the expensive trail, type and photos.
/// Previews, share images and the other climb screens use a still frame.
struct ClimbAtmosphere: View {
    let time: ClimbTime
    let range: MountainRange
    let animate: Bool
    let scroll: ClimbScroll?
    let twilight: ClimbTwilight?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @State private var savingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var started: Date?
    @State private var restingFrame = 0.0
    private static let duration = 21.0

    private var moving: Bool {
        animate && scenePhase == .active && !reduce && !spoken && !savingPower &&
            (scroll?.progress ?? 0) < 0.95
    }

    var body: some View {
        let season = ClimbSeason.at()
        Group {
            if moving, let started {
                TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { frame in
                    ClimbSkyDetails(time: time, range: range,
                                    seconds: min(Self.duration, max(0, frame.date.timeIntervalSince(started))),
                                    season: season, twilight: twilight, revealStars: twilight?.warmth == 0)
                }
            } else {
                ClimbSkyDetails(time: time, range: range, seconds: restingFrame, season: season, twilight: twilight)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            savingPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .task(id: moving) {
            guard moving else { started = nil; return }
            restingFrame = 0
            started = Date.now
            do { try await Task.sleep(for: .seconds(Self.duration)) } catch { return }
            restingFrame = Self.duration
            started = nil
        }
    }
}

/// A deterministic sky in the same space as the trail. Drift and parallax
/// depend on elapsed seconds, so dropping a frame never changes the wind.
struct ClimbSkyDetails: View {
    let time: ClimbTime
    let range: MountainRange
    var seconds = 0.0
    var season: ClimbSeason = .at()
    var twilight: ClimbTwilight? = nil
    var revealStars = false

    private static func scatter(_ i: Int, _ layer: Int) -> Double {
        let value = sin(Double(i * 193 + layer * 359)) * 43758.5453
        return value - floor(value)
    }

    var body: some View {
        let trail = ClimbTrail.shared
        let width = trail.space[0]
        let horizon = Double(trail.summit.y)
        let night = time == .night
        let seasonLight: Color = switch season {
        case .winter: Color(hex: 0x89C7FF)
        case .spring: Color(hex: 0xFFBCD1)
        case .summer: Color(hex: 0xFCE598)
        case .autumn: Color(hex: 0xFF8A38)
        }
        let tint: Color = switch time {
        case .morning: Color(hex: 0xFFE0AD)
        case .day: Color(hex: 0xD3EDFF)
        case .evening: Color(hex: 0xFFAC73)
        case .night: Color(hex: 0x699DCE)
        }
        return Canvas { context, size in
            context.scaleBy(x: size.width / width, y: size.width / width)
            let darkness = twilight?.nightFraction ?? (night ? 1.0 : 0.0)
            if let twilight, twilight.warmth > 0 {
                let sky = Path(CGRect(x: 0, y: 0, width: width, height: horizon + 80))
                let rim = CGPoint(x: width * (twilight.isDawn ? 0.23 : 0.75), y: horizon + 8)
                let warm = Color(hex: twilight.isDawn ? 0xFFCA88 : 0xFF7848)
                context.fill(sky, with: .linearGradient(Gradient(colors: [
                    Color(hex: 0x061332).opacity(darkness * twilight.warmth * 0.56), .clear
                ]), startPoint: .zero, endPoint: CGPoint(x: 0, y: horizon)))
                context.fill(sky, with: .radialGradient(Gradient(colors: [
                    warm.opacity(twilight.warmth * 0.45), .clear
                ]), center: rim, startRadius: 1, endRadius: 192))
            }
            if darkness > 0 {
                for i in 0..<68 {
                    let x = Self.scatter(i, 1) * width
                    let y = Self.scatter(i, 2) * (horizon - 42)
                    let brightness = Self.scatter(i, 3)
                    let visibility = ClimbTwilight.visibility(darkness: darkness, brightness: brightness,
                                                               seconds: revealStars ? seconds : nil)
                    guard visibility > 0 else { continue }
                    let radius = 0.28 + 0.69 * brightness
                    let glow = visibility * (0.53 + 0.25 * sin(seconds * 0.75 + Double(i)))
                    let star = CGRect(x: x, y: y, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: star), with: .color(.white.opacity(glow)))
                    if radius > 0.87 {
                        context.fill(Path(ellipseIn: star.insetBy(dx: -2, dy: -2)), with: .color(tint.opacity(glow * 0.22)))
                    }
                }
            }
            // Broad light beyond the ridge, with separate, low-contrast banks of mist.
            let center = CGPoint(x: width * (time == .evening ? 0.75 : 0.23), y: horizon + 5)
            let sunrise = time == .morning || time == .evening
            context.fill(Path(CGRect(x: 0, y: 0, width: width, height: horizon + 105)),
                         with: .radialGradient(Gradient(colors: [tint.opacity(sunrise ? 0.42 : 0.18), .clear]),
                                               center: center, startRadius: 1, endRadius: 150))
            let mist = Gradient(colors: [tint.opacity(night ? 0.13 : 0.20), tint.opacity(0.075), .clear])
            for i in 0..<11 {
                let side = i.isMultiple(of: 2) ? 1.0 : -1.0
                let x = width * Self.scatter(i, 7) + side * (seconds - 10) * (0.75 + 1.2 * Self.scatter(i, 9))
                let y = horizon - 73 + 110 * Self.scatter(i, 5)
                let radius = 78 + Self.scatter(i, 6) * 78
                var bank = context
                bank.translateBy(x: x, y: y)
                bank.rotate(by: .degrees(side * 3))
                bank.scaleBy(x: 1, y: 0.04 + 0.08 * Self.scatter(i, 8))
                let bounds = CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius)
                bank.fill(Path(ellipseIn: bounds), with: .radialGradient(mist, center: .zero,
                                                                       startRadius: 0, endRadius: radius))
            }
            let band = Path(CGRect(x: 0, y: 0, width: width, height: horizon + 80))
            context.fill(band, with: .linearGradient(Gradient(colors: [.clear, seasonLight.opacity(night ? 0.07 : 0.15), .clear]),
                                                     startPoint: CGPoint(x: 0, y: horizon * 0.35),
                                                     endPoint: CGPoint(x: 0, y: horizon + 80)))
            if range == .glacier || season == .winter {
                for i in 0..<(range == .glacier ? 55 : 25) {
                    let depth = Self.scatter(i, 12)
                    let y = (Self.scatter(i, 13) * horizon + seconds * (5 + depth * 9))
                        .truncatingRemainder(dividingBy: horizon + 40)
                    let x = Self.scatter(i, 14) * width + 3 * sin(seconds + Double(i)) + seconds * depth
                    let flake = CGRect(x: x, y: y, width: 0.7 + depth, height: 0.9 + depth * 1.4)
                    context.fill(Path(ellipseIn: flake), with: .color(.white.opacity(0.22 + 0.50 * depth)))
                }
            } else {
                // Small petals, summer points of light and copper leaves above the tree line.
                for i in 0..<17 {
                    let drift = Self.scatter(i, 17)
                    let summer = season == .summer
                    let y = (Self.scatter(i, 18) * horizon + seconds * (summer ? -1.5 : 4 + drift * 4) + horizon)
                        .truncatingRemainder(dividingBy: horizon)
                    let x = Self.scatter(i, 19) * width + 6 * sin(seconds * 0.7 + Double(i))
                    var fleck = context
                    fleck.translateBy(x: x, y: y)
                    fleck.rotate(by: .degrees(Double(i * 41) + seconds * 16))
                    let shape = Path(ellipseIn: CGRect(x: 0, y: 0, width: summer ? 1.7 : 2 + drift * 3, height: 1 + drift))
                    fleck.fill(shape, with: .color(seasonLight.opacity(0.28 + drift * 0.35)))
                }
            }
        }
    }
}
