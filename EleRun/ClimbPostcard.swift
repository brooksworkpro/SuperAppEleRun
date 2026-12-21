import SwiftUI

/// The only workout fields the renderer receives. No workout object, metadata,
/// free text, identifiers, location, health values or calendar dates.
struct ClimbCardData: Equatable, Sendable {
    let active: String
    let distance: String?
    let unit: String?
    let pace: String?

    init?(_ record: WorkoutRecord, units: RunUnits, includeDistance: Bool) {
        guard (1...86_400).contains(record.seconds) else { return nil }
        let seconds = Int(record.seconds)
        active = seconds < 3600 ? WorkoutRecord.clock(record.seconds) :
            String(format: "%d:%02d:%02d", seconds / 3600, (seconds / 60) % 60, seconds % 60)
        if includeDistance, let km = record.completedDistanceKM, km <= 500,
           units.distanceValue(km) >= 0.01 {
            distance = units.distanceValue(km).formatted(.number.precision(.fractionLength(2)))
            unit = units.distanceSymbol
            pace = WorkoutRecord.clock((record.seconds / units.distanceValue(km)).rounded())
        } else {
            distance = nil
            unit = nil
            pace = nil
        }
    }

    var description: String {
        if let distance, let unit, let pace {
            return "\(distance) \(unit), active time \(active), average pace \(pace) per \(unit)."
        }
        return "Active time \(active)."
    }
}

/// Fixed 4:5 artwork. Render from decoded pictures so the preview and shared
/// image are identical, with no dependency on asynchronous SwiftUI tasks.
struct ClimbPostcard: View {
    let data: ClimbCardData
    let range: MountainRange
    let time: ClimbTime
    let sky: Image
    let mountain: Image
    static let width: CGFloat = 360
    static let height: CGFloat = 450
    private let ember = Color(hex: 0xFF8346)

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
            landscape
            LinearGradient(stops: [
                .init(color: .black.opacity(0.68), location: 0),
                .init(color: .black.opacity(0.28), location: 0.23),
                .init(color: .clear, location: 0.43),
                .init(color: .clear, location: 0.63),
                .init(color: .black.opacity(0.84), location: 0.84),
                .init(color: .black.opacity(0.96), location: 1)
            ], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "mountain.2.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(ember)
                    Text("EleRun").font(.system(size: 21, weight: .heavy, design: .rounded)).italic()
                    Spacer()
                    label(range.name, size: 10)
                }
                .padding(.top, 19)
                VStack(spacing: 0) {
                    Text(data.distance ?? data.active)
                        .font(.system(size: 82, weight: .bold, design: .rounded))
                        .monospacedDigit().tracking(-3).lineLimit(1).minimumScaleFactor(0.5)
                        .frame(height: 94)
                    label(data.unit.map { $0 == "mi" ? "Miles" : "Kilometers" } ?? "Active time", size: 12)
                }
                .shadow(color: .black.opacity(0.32), radius: 7, y: 2)
                .padding(.top, 6)
                Spacer(minLength: 0)
                if let pace = data.pace, let unit = data.unit {
                    HStack(spacing: 0) {
                        metric(data.active, caption: "Active time")
                        Rectangle().fill(.white.opacity(0.32)).frame(width: 1, height: 41)
                        metric(pace, caption: "Avg pace /\(unit)")
                    }.padding(.bottom, 23)
                }
                label("Elevate your run", size: 11).foregroundStyle(ember).padding(.bottom, 21)
            }.padding(.horizontal, 21)
        }
        .frame(width: Self.width, height: Self.height)
        .clipped().foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, .leftToRight)
    }

    @MainActor func render() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }

    private var landscape: some View {
        let trail = ClimbTrail.shared
        let scale = Self.width / trail.space[0]
        let height = trail.space[1] * scale
        return ZStack(alignment: .topLeading) {
            sky.resizable().scaledToFit().frame(width: Self.width)
            ClimbSkyDetails(time: time, range: range).frame(width: Self.width, height: height)
            ClimbRidges(time: time, mountain: range).frame(width: Self.width, height: height)
            mountain.resizable().frame(width: Self.width, height: height)
            // The signature switchbacks from the artwork, never the runner's route.
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                var trailLine = Path()
                trailLine.addLines(trail.trail)
                let style = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                var glow = context
                glow.addFilter(.blur(radius: 5))
                glow.stroke(trailLine, with: .color(ember), lineWidth: 7)
                let gradient = Gradient(colors: [Color(hex: 0xFFF6BB), ember, Color(hex: 0xFF4E1F)])
                context.stroke(trailLine, with: .linearGradient(gradient, startPoint: trail.summit,
                                                               endPoint: trail.trail.first ?? trail.summit), style: style)
                let peak = trail.summit
                let point = CGRect(x: peak.x - 3, y: peak.y - 3, width: 6, height: 6)
                context.fill(Path(ellipseIn: point), with: .color(.white))
                context.stroke(Path(ellipseIn: point.insetBy(dx: -4, dy: -4)), with: .color(.white.opacity(0.8)), lineWidth: 1)
            }.frame(width: Self.width, height: height)
        }
        .offset(y: 188 - trail.summit.y * scale)
        .frame(width: Self.width, height: Self.height, alignment: .top)
    }

    private func label(_ text: String, size: CGFloat) -> some View {
        Text(text.uppercased()).font(.system(size: size, weight: .bold, design: .rounded)).tracking(1.6)
            .lineLimit(1).minimumScaleFactor(0.8)
    }

    private func metric(_ value: String, caption: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 28, weight: .semibold, design: .rounded))
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
            label(caption, size: 10).foregroundStyle(.white.opacity(0.8))
        }.frame(maxWidth: .infinity)
    }
}

/// Changes to lighting and privacy are local to this preview. Only an explicit
/// ShareLink tap can hand the new image to another app.
struct ClimbShareSheet: View {
    let full: ClimbCardData
    let timeOnly: ClimbCardData
    let range: MountainRange
    @Environment(\.dismiss) private var dismiss
    @State private var time = ClimbTime.evening
    @State private var includeDistance = true
    @State private var rendered: Rendered?
    @State private var failed: Choice?
    @State private var attempt = 0

    private struct Choice: Equatable {
        let data: ClimbCardData
        let time: ClimbTime
        let range: MountainRange
        let attempt: Int
    }
    private struct Rendered {
        let choice: Choice
        let image: Image
    }
    private var choice: Choice {
        Choice(data: includeDistance ? full : timeOnly, time: time, range: range, attempt: attempt)
    }

    var body: some View {
        let selection = choice
        return NavigationStack {
            ScrollView {
                VStack(spacing: Space.x16) {
                    Group {
                        if let rendered, rendered.choice == selection {
                            rendered.image.resizable().scaledToFit()
                                .accessibilityLabel("\(range.name). \(selection.data.description)")
                        } else if failed == selection {
                            Button("Try creating the card again") { attempt += 1 }
                        } else {
                            ProgressView("Preparing your card")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .aspectRatio(4.0 / 5.0, contentMode: .fit)
                    .frame(maxWidth: 360)
                    .background(RunStyle.surface).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    Picker("Sky", selection: $time) {
                        ForEach(ClimbTime.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    if full.distance != nil {
                        Toggle("Include distance and pace", isOn: $includeDistance).tint(RunStyle.orange)
                            .accessibilityIdentifier("share.distance")
                    }
                    Text("The trail is artwork. Your route, name, notes, date, heart rate and cardio age stay off the card.")
                        .font(RunType.footnote).foregroundStyle(RunStyle.secondaryText)
                    if let rendered, rendered.choice == selection {
                        ShareLink(item: rendered.image, preview: SharePreview("EleRun", image: rendered.image)) {
                            Label("Share image", systemImage: "square.and.arrow.up")
                        }.buttonStyle(ClimbButtonStyle()).accessibilityIdentifier("share.image")
                    }
                }.padding(Space.x20)
            }
            .emberScreen().navigationTitle("Share your climb").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task(id: selection) {
            guard let pair = await ClimbPictures.decode(selection.time, width: 1080) else {
                if !Task.isCancelled { failed = selection }
                return
            }
            guard !Task.isCancelled else { return }
            let card = ClimbPostcard(data: selection.data, range: selection.range, time: selection.time,
                                     sky: Image(uiImage: pair.sky), mountain: Image(uiImage: pair.mountain))
            guard let bitmap = card.render() else { failed = selection; return }
            rendered = Rendered(choice: selection, image: Image(uiImage: bitmap))
        }
    }
}
