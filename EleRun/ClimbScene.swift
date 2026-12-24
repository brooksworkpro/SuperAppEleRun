import Observation
import SwiftUI

/// How far Today is scrolled, up to 260 points. Its own object, so scrolling redraws only the
/// number and the dimming, never the page.
@MainActor @Observable
final class ClimbScroll {
    static let distance: CGFloat = 260
    private(set) var offset: CGFloat = 0
    var progress: Double { offset / Self.distance }
    func moved(to offset: CGFloat) {
        let offset = min(Self.distance, max(0, offset))
        if offset != self.offset { self.offset = offset }
    }
}

/// Once per finished workout the trail fills with light, the first time Today shows after it's saved.
enum ClimbFill: Equatable {
    case none, waiting, running
    struct Key: Equatable {
        var workout: UUID?
        var isShowing: Bool
    }
}

/// The workouts whose light already filled in. In memory only: workouts that were saved before
/// EleRun opened are simply lit.
@MainActor
final class ClimbFills {
    static let shared = ClimbFills()
    private var seen: Set<UUID>?

    func next(_ key: ClimbFill.Key, still: Bool) -> ClimbFill {
        guard let workout = key.workout else {
            seen = seen ?? []
            return .none
        }
        guard let known = seen, !still else {
            seen = (seen ?? []).union([workout])
            return .none
        }
        guard !known.contains(workout) else { return .none }
        guard key.isShowing else { return .waiting }
        seen = known.union([workout])
        return .running
    }
}

/// The cards under the panel would show around the tab bar, so they come in as the page moves.
struct ClimbCardsFade: ViewModifier {
    let scroll: ClimbScroll
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    func body(content: Content) -> some View {
        // Never quite zero: hidden views would leave Voice Control and Switch Control too.
        content.opacity(voiceOver ? 1 : max(0.02, min(1, scroll.offset / 48)))
    }
}

/// The cardio age rising behind a mountain, with the trail to the goal on its summit. Shared by
/// Today, the welcome and the result screens; it knows only what it's given.
///
/// Everything is placed in the pictures' 402 × 874 space and scaled by the screen's width. It
/// starts at the very top of the screen and runs behind the bars. In a window wider than the
/// scene, its mirror image carries the range on to both edges.
struct ClimbScene: View {
    var time: ClimbTime
    /// Nil shows a question mark.
    var age: Double?
    var mountain = MountainRange.ember
    var summitLight = SummitLight.normal
    var lighting = ClimbLighting.unlit
    var runningInterval: DateInterval? = nil
    /// "Goal 42", on Today only.
    var goal: String? = nil
    var palette = BrandPalette.shared
    /// A small light runs up the lit part three times, then stops.
    var runs = false
    var animateSky = false
    var twilight: ClimbTwilight? = nil
    /// The trail fills with light from the panel up, then `filled` is called.
    var fill = ClimbFill.none
    var filled: () -> Void = { }
    /// The scene's own width and left edge, in points; nil fills the view.
    var width: CGFloat? = nil
    var x: CGFloat = 0
    /// Points the scene moves up to make room on a short screen.
    var lift: CGFloat = 0
    /// Points the number waits below its place, behind the mountain, and how much of it shows.
    var numberDrop: CGFloat = 0
    var numberOpacity = 1.0
    /// Each change lets the number swell once, as it lands.
    var numberPops = 0
    /// Smaller pictures of its own, for the theme preview. Nil shares the full-size ones.
    var pictureWidth: CGFloat? = nil
    var scroll: ClimbScroll? = nil
    var onReady: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pictures: ClimbPictures.Pair?
    /// Only while the next sky fades in over it.
    @State private var earlier: ClimbPictures.Pair?
    @State private var light: CGImage?
    @State private var unfilled: CGImage?
    @State private var blurred: CGImage?

    /// Pictures another screen already decoded show from the first frame.
    private var shown: ClimbPictures.Pair? {
        if let pictures { return pictures }
        guard pictureWidth == nil, let current = ClimbPictures.shared.current, current.time == time else { return nil }
        return current
    }
    private var isReady: Bool { shown != nil && (light != nil || lighting == .unlit) }
    private struct Blur: Equatable {
        let pictures: ClimbPictures.Pair?
        let light: CGImage?
    }

    var body: some View {
        GeometryReader { geometry in
            let width = width ?? geometry.size.width
            let scale = width / ClimbTrail.shared.space[0]
            let art = Art(shown: shown, light: light, earlier: earlier, unfilled: unfilled)
            ZStack(alignment: .topLeading) {
                Color.black
                ZStack(alignment: .topLeading) {
                    ClimbSides(x: x, width: width, window: geometry.size.width) {
                        ZStack(alignment: .topLeading) { distance(scale: scale, art: art); foreground(scale: scale, art: art) }
                            .compositingGroup()
                    }
                    layers(scale: scale, art: art, numberScroll: reduceMotion ? nil : scroll)
                        .frame(width: width, height: ClimbTrail.shared.space[1] * scale, alignment: .topLeading)
                        .compositingGroup()
                        .overlay(alignment: .bottom) {
                            // Moved up, the picture ends above the bottom of the screen: no hard edge there.
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                                .frame(height: lift * 2)
                        }
                        .offset(x: x)
                }
                .offset(y: -lift)
                // Never half drawn: the scene shows once its pictures and its light are ready.
                // An unlit trail fades in a moment later instead of holding the scene back.
                .opacity(isReady ? 1 : 0).animation(.easeOut(duration: 0.25), value: isReady)
                if let scroll {
                    ClimbDimming(scroll: scroll, blurred: reduceMotion ? nil : blurred, lift: lift, scale: scale,
                                 x: x, window: geometry.size.width)
                }
                // In a window taller than the picture (iPhone apps on iPad) it ends above the bottom too.
                let bottom = ClimbTrail.shared.space[1] * scale
                if lift == 0, bottom < geometry.size.height {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 160 * scale).offset(y: bottom - 160 * scale)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading).clipped()
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .onChange(of: isReady, initial: true) { _, ready in if ready { onReady?() } }
        .task(id: time) {
            let loaded = if let pictureWidth { await ClimbPictures.decode(time, width: pictureWidth) }
                else { await ClimbPictures.shared.load(time) }
            guard let pair = loaded, !Task.isCancelled else { return }
            withAnimation(pictures == nil || !animateSky || reduceMotion ? nil : .easeInOut(duration: 0.8)) {
                earlier = pictures
                pictures = pair
            } completion: {
                earlier = nil
            }
        }
        .task(id: recipe(lighting)) {
            let image = await ClimbLight.image(recipe(lighting))
            guard !Task.isCancelled else { return }
            withAnimation(light == nil && lighting == .unlit ? .easeOut(duration: 0.25) : nil) { light = image }
        }
        .task(id: fill != .none) {
            unfilled = fill != .none ? await ClimbLight.image(recipe(.unfilled)) : nil
        }
        .task(id: Blur(pictures: pictures, light: light)) {
            guard scroll != nil, let pictures, let light else { return }
            let image = await ClimbLight.blurred(sky: pictures.sky, mountain: pictures.mountain, light: light)
            if !Task.isCancelled { blurred = image }
        }
    }

    /// The trail's light is soft and lands through a picture 880 pixels wide, so it's drawn at that size.
    func recipe(_ lighting: ClimbLighting) -> ClimbLight.Recipe {
        var lit = lighting
        lit.marker = nil
        // Only the colors it uses, so an unlit trail is the same picture in every colorway.
        let tints = Set(lit.stretches.map(\.tint) + [lit.lead.tint])
        func hex(_ tint: ClimbStretch.Tint, _ color: Color) -> UInt32 { tints.contains(tint) ? color.hex : 0 }
        return ClimbLight.Recipe(lighting: lit, warmUp: hex(.warmUp, palette.warmUp), walk: hex(.walk, palette.walk),
                                 jog: hex(.jog, palette.accent), width: 880)
    }

    /// All decoded layers for a frame, including the optional transitions.
    struct Art {
        let shown: ClimbPictures.Pair?
        let light: CGImage?
        var earlier: ClimbPictures.Pair?
        var unfilled: CGImage?

        /// The new sky fades in over the old one, which stays solid underneath. Two half-transparent
        /// pictures would let the sky show through the mountain.
        @MainActor func crossfade(@ViewBuilder _ layer: (ClimbPictures.Pair) -> some View) -> some View {
            ZStack(alignment: .topLeading) {
                if let earlier { layer(earlier).transition(.identity) }
                if let shown {
                    layer(shown).id(shown.time).transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
            }
        }
    }

    func layers(scale: CGFloat, art: Art, numberScroll: ClimbScroll? = nil) -> some View {
        ZStack(alignment: .topLeading) {
            distance(scale: scale, art: art)
            art.crossfade {
                ClimbNumberLayer(value: age, time: $0.time, scale: scale, drop: numberDrop, pops: numberPops,
                                 scroll: numberScroll).opacity(numberOpacity)
            }
            foreground(scale: scale, art: art)
            ClimbTrailLight(light: art.light, unfilled: art.unfilled, fill: fill, lighting: lighting,
                            runningInterval: runningInterval, scale: scale, filled: filled)
            ClimbSummit(color: palette.goal, base: lighting.start, lit: lighting.finish, runs: runs, scale: scale)
            if let goal {
                ClimbCapsule { HStack(spacing: 6) {
                    Circle().fill(palette.goal).frame(width: 7, height: 7)
                    Text(goal)
                } }
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .position(x: 289 * scale, y: 365 * scale)
            }
        }
    }

    /// Everything behind the number: the sky, its light and the ridges.
    @ViewBuilder private func distance(scale: CGFloat, art: Art) -> some View {
        let width = ClimbTrail.shared.space[0] * scale, height = ClimbTrail.shared.space[1] * scale
        art.crossfade { Image(uiImage: $0.sky).resizable().scaledToFit().frame(width: width) }
        art.crossfade { pair in
            ClimbAtmosphere(time: pair.time, range: mountain, animate: animateSky && isReady, scroll: scroll,
                            twilight: twilight)
                .frame(width: width, height: height)
        }
        art.crossfade { ClimbRidges(time: $0.time, mountain: mountain, light: summitLight).frame(width: width, height: height) }
    }

    private func foreground(scale: CGFloat, art: Art) -> some View {
        art.crossfade {
            Image(uiImage: $0.mountain).resizable()
                .frame(width: ClimbTrail.shared.space[0] * scale, height: ClimbTrail.shared.space[1] * scale)
        }
    }
}

/// What the window shows beside the scene: its mirror image, again and again, so the edges meet.
/// Nothing on a screen the scene fills.
private struct ClimbSides<Content: View>: View {
    let x: CGFloat
    let width: CGFloat
    let window: CGFloat
    @ViewBuilder let content: Content
    private var tiles: [Int] {
        guard width > 1 else { return [] }
        let left = Int(max(0, (x - 0.5) / width).rounded(.up)), right = Int(max(0, (window - x - width - 0.5) / width).rounded(.up))
        return Array(-left..<0) + Array(1..<(right + 1))
    }
    var body: some View {
        ForEach(tiles, id: \.self) { tile in
            content.scaleEffect(x: tile.isMultiple(of: 2) ? 1 : -1).offset(x: x + CGFloat(tile) * width)
        }
    }
}

/// Reads the scroll itself, so the rest of the scene stays as it is while the page moves.
private struct ClimbNumberLayer: View {
    let value: Double?
    let time: ClimbTime
    let scale: CGFloat
    let drop: CGFloat
    let pops: Int
    let scroll: ClimbScroll?
    /// The middle of the digits.
    nonisolated private static let middle = UnitPoint(x: 205.8 / 402, y: 259.0 / 874)
    var body: some View {
        ClimbNumber(value: value, time: time, scale: scale)
            .keyframeAnimator(initialValue: 1.0, trigger: pops) { number, size in
                number.scaleEffect(size, anchor: Self.middle)
            } keyframes: { _ in
                CubicKeyframe(1.07, duration: 0.18)
                CubicKeyframe(1.0, duration: 0.32)
            }
            .offset(y: drop * scale - (scroll?.offset ?? 0) / 2)
            .opacity(1 - (scroll?.progress ?? 0))
    }
}

/// Over the first 260 points of scrolling the scene blurs and darkens to 62%.
private struct ClimbDimming: View {
    let scroll: ClimbScroll
    /// Nil with Reduce Motion, which only darkens.
    let blurred: CGImage?
    let lift: CGFloat
    let scale: CGFloat
    let x: CGFloat
    let window: CGFloat
    var body: some View {
        if let blurred {
            let width = ClimbTrail.shared.space[0] * scale
            let picture = Image(decorative: blurred, scale: 1).resizable()
                .frame(width: width, height: ClimbTrail.shared.space[1] * scale)
            ZStack(alignment: .topLeading) {
                ClimbSides(x: x, width: width, window: window) { picture }
                picture.offset(x: x)
            }.offset(y: -lift).opacity(scroll.progress)
        }
        Color.black.opacity(0.62 * scroll.progress)
    }
}

private struct ClimbTrailLight: View {
    let light: CGImage?
    let unfilled: CGImage?
    let fill: ClimbFill
    let lighting: ClimbLighting
    let runningInterval: DateInterval?
    let scale: CGFloat
    let filled: () -> Void
    @State private var progress = 1.0
    @State private var landed = true

    var body: some View {
        let size = CGSize(width: ClimbTrail.shared.space[0] * scale, height: ClimbTrail.shared.space[1] * scale)
        ZStack(alignment: .topLeading) {
            if let light {
                if progress >= 1 {
                    Image(decorative: light, scale: 1).resizable().frame(width: size.width, height: size.height)
                        .blendMode(.screen)
                } else {
                    if let unfilled {
                        Image(decorative: unfilled, scale: 1).resizable().frame(width: size.width, height: size.height)
                            .blendMode(.screen)
                    }
                    Image(decorative: light, scale: 1).resizable().frame(width: size.width, height: size.height)
                        .mask { ClimbReveal(progress: progress, scale: scale, base: lighting.start, finish: lighting.finish) }
                        .blendMode(.screen)
                }
            }
            if let marker = lighting.marker {
                if let runningInterval, marker < lighting.finish {
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        dot(at: lighting.position(at: tick.date, in: runningInterval))
                    }
                } else {
                    dot(at: marker)
                }
            }
        }
        .onChange(of: fill, initial: true) { _, fill in
            // The trail waits in white until Today is open.
            if fill != .none, landed { (progress, landed) = (0, false) }
            if fill == .none, !landed { (progress, landed) = (1, true) }
        }
        .onChange(of: fill == .running && light != nil && unfilled != nil, initial: true) { _, ready in if ready { run() } }
    }

    private func dot(at marker: Double) -> some View {
        let point = ClimbTrail.shared.point(at: marker)
        return ClimbDot(size: 8, glow: 24, color: .white)
            .overlay(Circle().stroke(.white.opacity(0.9), lineWidth: 1.5).frame(width: 15, height: 15))
            .scaleEffect(scale * (landed ? 1 : 2.2)).opacity(landed ? 1 : 0)
            .position(x: point.x * scale, y: point.y * scale)
    }

    private func run() {
        withAnimation(.easeInOut(duration: 1.6).delay(0.35)) { progress = 1 } completion: {
            guard fill == .running else { return }
            withAnimation(.spring(duration: 0.35, bounce: 0.3)) { landed = true }
            filled()
        }
    }
}

/// The part of the trail already filled with light, from the bottom of the screen up.
private struct ClimbReveal: View, Animatable {
    nonisolated var progress: Double
    let scale: CGFloat
    let base, finish: Double
    nonisolated init(progress: Double, scale: CGFloat, base: Double, finish: Double) {
        self.progress = progress
        self.scale = scale
        self.base = base
        self.finish = finish
    }
    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        Canvas { context, _ in
            let trail = ClimbTrail.shared
            let last = Double(trail.trail.count - 1)
            let from = max(0, Int(base * last) - 4)
            let to = min(trail.trail.count - 1, Int(finish * last) + 2)
            guard from < to else { return }
            let points = trail.trail[from...to]
            context.addFilter(.blur(radius: 5 * scale))
            context.scaleBy(x: scale, y: scale)
            for (start, end) in zip(points, points.dropFirst()).prefix(Int(Double(points.count) * progress)) {
                var line = Path()
                line.move(to: start)
                line.addLine(to: end)
                context.stroke(line, with: .color(.white), style: StrokeStyle(
                    lineWidth: 14 + trail.lightWidth(at: (start.y + end.y) / 2) * 0.9, lineCap: .round))
            }
        }
    }
}

/// The goal on the summit, and the light that runs up to it.
private struct ClimbSummit: View {
    let color: Color
    let base: Double
    /// How far up the trail is lit.
    let lit: Double
    let runs: Bool
    let scale: CGFloat
    private static let run = 7.0, count = 3.0
    @State private var start: Date?

    var body: some View {
        let summit = ClimbTrail.shared.summit
        ZStack(alignment: .topLeading) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: start == nil)) { context in ZStack(alignment: .topLeading) {
                let elapsed = start.map { max(0, context.date.timeIntervalSince($0)) } ?? 0
                // The glow breathes twice a run and ends where it started.
                let breath = start == nil ? 0 : 0.5 - 0.5 * cos(elapsed / Self.run * 4 * .pi)
                ClimbDot(size: 8, glow: 28, color: color)
                    .overlay(Circle().stroke(.white.opacity(0.84), lineWidth: 1.3).frame(width: 14, height: 14))
                    .overlay(Circle().stroke(color.opacity(0.40), lineWidth: 1).frame(width: 23, height: 23))
                    .scaleEffect(scale)
                    .background { Circle().fill(RadialGradient(colors: [color.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 24 * scale))
                        .frame(width: 48 * scale, height: 48 * scale).opacity(breath) }
                    .position(x: summit.x * scale, y: summit.y * scale)
                if start != nil, lit > 0 {
                    let along = (elapsed / Self.run).truncatingRemainder(dividingBy: 1)
                    let point = ClimbTrail.shared.point(at: base + along * (lit - base))
                    ClimbDot(size: 8, glow: 22, color: .white).scaleEffect(scale * (22 - 17 * along) / 22)
                        .opacity(min(1, along / 0.06, (1 - along) / 0.08))
                        .position(x: point.x * scale, y: point.y * scale)
                }
            } }
        }
        .task(id: runs) {
            start = runs ? .now : nil
            guard runs else { return }
            try? await Task.sleep(for: .seconds(Self.run * Self.count))
            if !Task.isCancelled { start = nil }
        }
    }
}

/// A dot with a soft glow around it.
private struct ClimbDot: View {
    let size: CGFloat
    let glow: CGFloat
    let color: Color
    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .background {
                // Solid near the dot, gone a little past the glow's width.
                Circle().fill(RadialGradient(stops: [.init(color: color.opacity(0.6), location: 0),
                                                     .init(color: color.opacity(0.45), location: 0.35),
                                                     .init(color: color.opacity(0.18), location: 0.7),
                                                     .init(color: .clear, location: 1)],
                                             center: .center, startRadius: 0, endRadius: glow * 0.6))
                    .frame(width: glow * 1.2, height: glow * 1.2)
            }
    }
}

extension Color {
    /// The sRGB value, without opacity.
    var hex: UInt32 {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        UIColor(self).getRed(&red, green: &green, blue: &blue, alpha: nil)
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(1, max(0, value)) * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
